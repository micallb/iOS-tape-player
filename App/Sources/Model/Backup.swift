import AppleArchive
import Foundation
import System
import UniformTypeIdentifiers

extension UTType {
    /// A whole Spindle collection in one file: Settings › Your tapes › Back up.
    static let spindleBackup = UTType(exportedAs: "com.micallb.spindle.backup", conformingTo: .archive)
}

/// Everything Spindle keeps — every tape, recording, cover, setting and the radio dial —
/// in one file, and back again. Spindle has no accounts and no servers, so this is how a
/// collection moves to a new iPhone (or between copies of Spindle) and survives a reset.
///
/// The file is an Apple Archive (lz4-compressed) of a folder holding:
///   manifest.json   what it is (format, date, app version, how many tapes)
///   library.json    the tapes themselves
///   defaults.plist  Spindle's settings, dial and the tape that was in the deck
///   Music/          imported songs and recorded podcast episodes
///   Artwork/        covers, scans and imagined J-cards
/// It's streamed to and from disk, so a library of any size never has to fit in memory.
enum Backup {
    static let fileExtension = "spindlebackup"
    /// Bumped if the layout above ever changes; older Spindles refuse newer backups.
    static let format = 1

    struct Manifest: Codable {
        var format: Int
        var created: Date
        var appVersion: String
        var tapes: Int
    }

    enum Failure: LocalizedError {
        case noSpace, cantWrite, notABackup, newer
        var errorDescription: String? {
            switch self {
            case .noSpace: "There isn't enough free space on this iPhone for the backup."
            case .cantWrite: "The backup couldn't be written."
            case .notABackup: "That file isn't a Spindle backup, or it's damaged."
            case .newer: "That backup is from a newer Spindle. Update Spindle, then restore it."
            }
        }
    }

    private static var bundleID: String { Bundle.main.bundleIdentifier ?? "com.micallb.spindle" }

    // MARK: back up

    /// Write a backup file into the temporary folder and return it, ready to save to Files.
    /// The caller removes it once it has been saved.
    @MainActor
    static func make(library: TapeLibrary, settings: AppSettings) async throws -> URL {
        settings.save()
        library.save()
        library.waitForSaves()
        let manifest = Manifest(format: format, created: Date(), appVersion: appVersion, tapes: library.tapes.count)
        let defaults = UserDefaults.standard.persistentDomain(forName: bundleID) ?? [:]
        let data = library.dataURL, music = library.musicDir, artwork = library.artworkDir
        return try await Task.detached(priority: .userInitiated) {
            try write(manifest: manifest, defaults: defaults, data: data, music: music, artwork: artwork)
        }.value
    }

    private static func write(manifest: Manifest, defaults: [String: Any], data: URL, music: URL, artwork: URL) throws -> URL {
        let fm = FileManager.default
        let tmp = fm.temporaryDirectory
        let staging = tmp.appendingPathComponent("SpindleBackup-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: staging) }
        do {
            try fm.createDirectory(at: staging, withIntermediateDirectories: true)
            let enc = JSONEncoder()
            enc.dateEncodingStrategy = .iso8601
            try enc.encode(manifest).write(to: staging.appendingPathComponent("manifest.json"))
            try fm.copyItem(at: data, to: staging.appendingPathComponent("library.json"))
            try PropertyListSerialization.data(fromPropertyList: defaults, format: .binary, options: 0)
                .write(to: staging.appendingPathComponent("defaults.plist"))
            try gather(music, into: staging.appendingPathComponent("Music", isDirectory: true))
            try gather(artwork, into: staging.appendingPathComponent("Artwork", isDirectory: true))
        } catch {
            throw isOutOfSpace(error) ? Failure.noSpace : Failure.cantWrite
        }

        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "yyyy-MM-dd"
        let out = tmp.appendingPathComponent("Spindle Backup \(day.string(from: manifest.created)).\(fileExtension)")
        try? fm.removeItem(at: out)
        do {
            try archive(staging, to: out)
        } catch {
            try? fm.removeItem(at: out)
            throw isOutOfSpace(error) ? Failure.noSpace : Failure.cantWrite
        }
        return out
    }

    /// The files of a folder, gathered for the archive: hard links where possible (no
    /// second copy of a big library on the phone), copies where not.
    private static func gather(_ from: URL, into: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: into, withIntermediateDirectories: true)
        let items = (try? fm.contentsOfDirectory(at: from, includingPropertiesForKeys: [.isRegularFileKey])) ?? []
        for item in items where (try? item.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
            let to = into.appendingPathComponent(item.lastPathComponent)
            if (try? fm.linkItem(at: item, to: to)) == nil {
                try fm.copyItem(at: item, to: to)
            }
        }
    }

    private static func archive(_ folder: URL, to file: URL) throws {
        guard let fileStream = ArchiveByteStream.fileStream(path: FilePath(file.path), mode: .writeOnly,
                                                            options: [.create, .truncate],
                                                            permissions: FilePermissions(rawValue: 0o644)) else {
            throw Failure.cantWrite
        }
        defer { try? fileStream.close() }
        guard let compressed = ArchiveByteStream.compressionStream(using: .lz4, writingTo: fileStream) else {
            throw Failure.cantWrite
        }
        defer { try? compressed.close() }
        guard let encoder = ArchiveStream.encodeStream(writingTo: compressed) else { throw Failure.cantWrite }
        defer { try? encoder.close() }
        guard let keys = ArchiveHeader.FieldKeySet("TYP,PAT,LNK,DEV,DAT,MOD,FLG,MTM") else { throw Failure.cantWrite }
        try encoder.writeDirectoryContents(archiveFrom: FilePath(folder.path), keySet: keys)
    }

    // MARK: restore

    /// Read a backup and check it's one this Spindle can restore, without touching
    /// anything: returns its manifest and the folder it was unpacked into (which the
    /// caller hands to `replace` or removes).
    static func open(_ url: URL) async throws -> (Manifest, URL) {
        try await Task.detached(priority: .userInitiated) {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let fm = FileManager.default
            let folder = fm.temporaryDirectory.appendingPathComponent("SpindleRestore-\(UUID().uuidString)", isDirectory: true)
            do {
                try fm.createDirectory(at: folder, withIntermediateDirectories: true)
                try unarchive(url, into: folder)
            } catch {
                try? fm.removeItem(at: folder)
                throw isOutOfSpace(error) ? Failure.noSpace : Failure.notABackup
            }
            let dec = JSONDecoder()
            dec.dateDecodingStrategy = .iso8601
            guard let m = try? Data(contentsOf: folder.appendingPathComponent("manifest.json")),
                  let manifest = try? dec.decode(Manifest.self, from: m) else {
                try? fm.removeItem(at: folder)
                throw Failure.notABackup
            }
            guard manifest.format <= format else {
                try? fm.removeItem(at: folder)
                throw Failure.newer
            }
            guard let lib = try? Data(contentsOf: folder.appendingPathComponent("library.json")),
                  TapeLibrary.isLibrary(lib) else {
                try? fm.removeItem(at: folder)
                throw Failure.notABackup
            }
            return (manifest, folder)
        }.value
    }

    private static func unarchive(_ file: URL, into folder: URL) throws {
        // A zip-format backup, made off the phone (the demo tapes: scripts/make_demo_backup.py).
        if isZip(file) {
            try unzip(file, into: folder)
            return
        }
        guard let fileStream = ArchiveByteStream.fileStream(path: FilePath(file.path), mode: .readOnly, options: [],
                                                            permissions: FilePermissions(rawValue: 0o644)) else {
            throw Failure.notABackup
        }
        defer { try? fileStream.close() }
        guard let decompressed = ArchiveByteStream.decompressionStream(readingFrom: fileStream) else { throw Failure.notABackup }
        defer { try? decompressed.close() }
        guard let decoder = ArchiveStream.decodeStream(readingFrom: decompressed) else { throw Failure.notABackup }
        defer { try? decoder.close() }
        guard let extractor = ArchiveStream.extractStream(extractingTo: FilePath(folder.path),
                                                          flags: [.ignoreOperationNotPermitted]) else {
            throw Failure.notABackup
        }
        defer { try? extractor.close() }
        _ = try ArchiveStream.process(readingFrom: decoder, writingTo: extractor)
    }

    /// Replace everything on this iPhone with an opened backup, then bring the app round
    /// to it. What was here is kept aside until the new collection is in place, and put
    /// back if anything goes wrong.
    @MainActor
    static func replace(with folder: URL, library: TapeLibrary, settings: AppSettings, deck: DeckController) throws {
        let fm = FileManager.default
        defer { try? fm.removeItem(at: folder) }
        deck.radio.turnOff()
        deck.removeTape()
        // Nothing of the old collection may land on top of the restored one.
        library.waitForSaves()

        let aside = fm.temporaryDirectory.appendingPathComponent("SpindleBefore-\(UUID().uuidString)", isDirectory: true)
        try? fm.createDirectory(at: aside, withIntermediateDirectories: true)
        let places: [(current: URL, incoming: URL)] = [
            (library.musicDir, folder.appendingPathComponent("Music", isDirectory: true)),
            (library.artworkDir, folder.appendingPathComponent("Artwork", isDirectory: true)),
            (library.dataURL, folder.appendingPathComponent("library.json")),
        ]
        var moved: [(current: URL, kept: URL)] = []
        do {
            for (i, p) in places.enumerated() {
                let kept = aside.appendingPathComponent("\(i)")
                if fm.fileExists(atPath: p.current.path) {
                    try fm.moveItem(at: p.current, to: kept)
                    moved.append((p.current, kept))
                }
                if fm.fileExists(atPath: p.incoming.path) {
                    try fm.moveItem(at: p.incoming, to: p.current)
                } else if p.current.hasDirectoryPath {
                    try fm.createDirectory(at: p.current, withIntermediateDirectories: true)
                }
            }
        } catch {
            // Put the old collection back as it was.
            for p in places { try? fm.removeItem(at: p.current) }
            for m in moved { try? fm.moveItem(at: m.kept, to: m.current) }
            try? fm.removeItem(at: aside)
            library.reload()
            throw isOutOfSpace(error) ? Failure.noSpace : Failure.cantWrite
        }
        try? fm.removeItem(at: aside)

        if let d = try? Data(contentsOf: folder.appendingPathComponent("defaults.plist")),
           let defaults = try? PropertyListSerialization.propertyList(from: d, format: nil) as? [String: Any] {
            UserDefaults.standard.setPersistentDomain(defaults, forName: bundleID)
        }

        library.reload()
        settings.reload()
        deck.radio.reload()
        deck.applySettings()
        deck.restore()
    }

    // MARK: zip backups

    private static func isZip(_ file: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: file) else { return false }
        defer { try? h.close() }
        let head = (try? h.read(upToCount: 4)) ?? Data()
        return head == Data([0x50, 0x4B, 0x03, 0x04])
    }

    /// The same layout as an archive, in a zip. Read whole, so only for small backups.
    private static func unzip(_ file: URL, into folder: URL) throws {
        let data = try Data(contentsOf: file, options: .mappedIfSafe)
        guard let entries = ZipArchive.read(data), !entries.isEmpty else { throw Failure.notABackup }
        let fm = FileManager.default
        for (name, contents) in entries {
            // Only plain relative paths that stay inside the folder.
            let parts = name.split(separator: "/").map(String.init)
            guard !name.hasPrefix("/"), !name.hasSuffix("/"), !parts.isEmpty,
                  !parts.contains(".."), !parts.contains("."), parts.first != "__MACOSX" else { continue }
            var dest = folder
            for p in parts { dest.appendPathComponent(p) }
            try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try contents.write(to: dest)
        }
    }

    // MARK: helpers

    private static var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    private static func isOutOfSpace(_ error: Error) -> Bool {
        let e = error as NSError
        if e.domain == NSCocoaErrorDomain && e.code == NSFileWriteOutOfSpaceError { return true }
        if e.domain == NSPOSIXErrorDomain && e.code == Int(ENOSPC) { return true }
        if let under = e.userInfo[NSUnderlyingErrorKey] as? NSError { return isOutOfSpace(under) }
        return false
    }
}
