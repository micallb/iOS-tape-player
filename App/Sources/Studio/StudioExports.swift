import AVFoundation
import SwiftUI
import UIKit

/// Spindle Studio exports, from a tape's menu: a print-ready J-card PDF at real size,
/// high-resolution artwork as PNG, and a short silent loop of the reels turning. Files are
/// made in a temporary folder, handed to the share sheet and removed once it closes.
enum StudioExportKind: String, Identifiable {
    case jcardPDF, artwork, loopVideo
    var id: String { rawValue }

    var item: StudioItem {
        switch self {
        case .jcardPDF: .jcardPrint
        case .artwork: .artworkExport
        case .loopVideo: .loopVideo
        }
    }

    var title: String {
        switch self {
        case .jcardPDF: "Print-ready J-card"
        case .artwork: "Artwork"
        case .loopVideo: "Reel loop video"
        }
    }

    var symbol: String {
        switch self {
        case .jcardPDF: "printer"
        case .artwork: "photo"
        case .loopVideo: "film"
        }
    }
}

/// Which picture of the tape to export.
enum ArtworkPart: String, CaseIterable, Identifiable {
    case cassette, spine, jcard
    var id: String { rawValue }
    var title: String {
        switch self {
        case .cassette: "Cassette"
        case .spine: "Spine"
        case .jcard: "J-card front"
        }
    }
}

@MainActor
enum StudioExports {
    /// Open the export sheet for `kind`, once Studio allows it (offering Studio first if not).
    static func open(_ kind: StudioExportKind, tape: Tape, library: TapeLibrary, deck: DeckController) {
        Studio.shared.gate(kind.item) {
            Self.present(kind, tape: tape, library: library, deck: deck)
        }
    }

    private static func present(_ kind: StudioExportKind, tape: Tape, library: TapeLibrary, deck: DeckController) {
        guard let top = topController() else { return }
        let host = UIHostingController(rootView: AnyView(EmptyView()))
        host.rootView = AnyView(
            StudioExportSheet(kind: kind, tape: tape, close: { [weak host] in host?.dismiss(animated: true) })
                .environment(library)
                .environment(deck)
                .preferredColorScheme(.dark)
        )
        if let sheet = host.sheetPresentationController {
            sheet.detents = [.medium(), .large()]
            sheet.prefersGrabberVisible = true
        }
        top.present(host, animated: true)
    }

    static func topController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let next = top?.presentedViewController, !next.isBeingDismissed { top = next }
        return top
    }

    // MARK: Files

    /// The folder exports are made in. Emptied before each export and after sharing.
    static var folder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("SpindleExports", isDirectory: true)
    }

    static func clearFolder() {
        try? FileManager.default.removeItem(at: folder)
    }

    private static func freshFile(_ name: String) -> URL {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: url)
        return url
    }

    /// A file name from the tape's title, without characters a file system dislikes.
    static func baseName(_ tape: Tape) -> String {
        let bad = CharacterSet(charactersIn: "/\\?%*|\"<>:").union(.newlines).union(.controlCharacters)
        let cleaned = tape.title.components(separatedBy: bad).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "Spindle tape" : String(cleaned.prefix(60))
    }

    /// The share sheet for finished files; the files are removed when it closes.
    static func share(_ urls: [URL], from host: UIViewController?) {
        guard let presenter = host ?? topController() else { clearFolder(); return }
        let sheet = UIActivityViewController(activityItems: urls, applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, _, _, _ in
            Task { @MainActor in StudioExports.clearFolder() }
        }
        sheet.popoverPresentationController?.sourceView = presenter.view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: presenter.view.bounds.midX, y: presenter.view.bounds.midY, width: 1, height: 1)
        presenter.present(sheet, animated: true)
    }

    // MARK: J-card PDF

    /// The J-card at real size on one A4 or US Letter page: back flap, spine and front panel,
    /// 101.6 mm tall, with corner cut marks, fold marks and a 50 mm check bar. A standard
    /// cassette insert: front 63.5 mm, spine 12.7 mm, flap 25.4 mm.
    static let flapMM: CGFloat = 25.4
    static let spineMM: CGFloat = 12.7
    static let frontMM: CGFloat = 63.5
    static let cardHeightMM: CGFloat = 101.6

    static func jcardPDF(_ tape: Tape, library: TapeLibrary) -> URL? {
        let pt: CGFloat = 72 / 25.4
        let letter = ["US", "CA", "MX", "PH"].contains(Locale.current.region?.identifier ?? "")
        let page = letter ? CGRect(x: 0, y: 0, width: 612, height: 792) : CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
        let cardW = (flapMM + spineMM + frontMM) * pt, cardH = cardHeightMM * pt
        let card = CGRect(x: (page.width - cardW) / 2, y: 40 * pt, width: cardW, height: cardH)
        let flapRect = CGRect(x: card.minX, y: card.minY, width: flapMM * pt, height: cardH)
        let spineRect = CGRect(x: flapRect.maxX, y: card.minY, width: spineMM * pt, height: cardH)
        let frontRect = CGRect(x: spineRect.maxX, y: card.minY, width: frontMM * pt, height: cardH)

        // Each panel drawn at 600 dpi.
        let dpiScale: CGFloat = 600 / 72
        func render<V: View>(_ view: V, _ size: CGSize, printSize: CGSize) -> UIImage? {
            let r = ImageRenderer(content: view.frame(width: size.width, height: size.height).environment(library))
            r.scale = printSize.width * dpiScale / size.width
            r.isOpaque = true
            return r.uiImage
        }
        let front = render(JCardFrontPrint(tape: tape), CGSize(width: 635, height: 1016), printSize: frontRect.size)
        // The spine is laid out lengthways, then turned to read from the foot up.
        let spine = render(SpineCard(tape: tape, width: 1016, height: 127), CGSize(width: 1016, height: 127),
                           printSize: CGSize(width: spineRect.height, height: spineRect.width))
        let flap = render(JCardFlapPrint(tape: tape), CGSize(width: 254, height: 1016), printSize: flapRect.size)

        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: "\(tape.title) J-card",
            kCGPDFContextCreator as String: "Spindle",
        ]
        let data = UIGraphicsPDFRenderer(bounds: page, format: format).pdfData { ctx in
            ctx.beginPage()
            let cg = ctx.cgContext
            UIColor.white.setFill()
            cg.fill(page)

            func say(_ s: String, at p: CGPoint, size: CGFloat, weight: UIFont.Weight = .regular, color: UIColor = .darkGray, width: CGFloat = 480) {
                let para = NSMutableParagraphStyle()
                para.lineBreakMode = .byWordWrapping
                let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: size, weight: weight),
                                                            .foregroundColor: color, .paragraphStyle: para]
                NSString(string: s).draw(with: CGRect(x: p.x, y: p.y, width: width, height: 200),
                                         options: [.usesLineFragmentOrigin], attributes: attrs, context: nil)
            }
            say("\(tape.title): J-card", at: CGPoint(x: card.minX, y: 14 * pt), size: 13, weight: .semibold, color: .black)

            front?.draw(in: frontRect)
            flap?.draw(in: flapRect)
            if let spine {
                cg.saveGState()
                cg.translateBy(x: spineRect.minX, y: spineRect.maxY)
                cg.rotate(by: -CGFloat.pi / 2)
                spine.draw(in: CGRect(x: 0, y: 0, width: spineRect.height, height: spineRect.width))
                cg.restoreGState()
            }

            // Cut marks at the corners, set off from the card so they don't print on it.
            cg.setStrokeColor(UIColor.black.cgColor)
            cg.setLineWidth(0.4)
            let gap = 2 * pt, len = 6 * pt
            for x in [card.minX, card.maxX] {
                for y in [card.minY, card.maxY] {
                    let dx: CGFloat = x == card.minX ? -1 : 1, dy: CGFloat = y == card.minY ? -1 : 1
                    cg.move(to: CGPoint(x: x + dx * gap, y: y)); cg.addLine(to: CGPoint(x: x + dx * (gap + len), y: y))
                    cg.move(to: CGPoint(x: x, y: y + dy * gap)); cg.addLine(to: CGPoint(x: x, y: y + dy * (gap + len)))
                }
            }
            cg.strokePath()
            // Fold marks, dashed, above and below each fold.
            cg.setLineDash(phase: 0, lengths: [2, 2])
            for x in [spineRect.minX, spineRect.maxX] {
                cg.move(to: CGPoint(x: x, y: card.minY - gap)); cg.addLine(to: CGPoint(x: x, y: card.minY - gap - len))
                cg.move(to: CGPoint(x: x, y: card.maxY + gap)); cg.addLine(to: CGPoint(x: x, y: card.maxY + gap + len))
            }
            cg.strokePath()
            cg.setLineDash(phase: 0, lengths: [])

            // Instructions and a bar to check the scale with a ruler.
            let below = card.maxY + 16 * pt
            say("Print at 100% (Actual size), not Fit to Page or Scale to fit.", at: CGPoint(x: card.minX, y: below),
                size: 11, weight: .semibold, color: .black, width: cardW + 60)
            say("Cut on the solid corner marks. Fold on the dashed marks: back flap 25.4 mm, spine 12.7 mm, front 63.5 mm, 101.6 mm tall. Measure the bar below first: at the right size it is exactly 50 mm.",
                at: CGPoint(x: card.minX, y: below + 16), size: 9, width: cardW + 60)
            let bar = CGRect(x: card.minX, y: below + 58, width: 50 * pt, height: 2.5 * pt)
            UIColor.black.setFill()
            cg.fill(bar)
            for i in 0...5 {
                let x = bar.minX + CGFloat(i) * 10 * pt
                cg.move(to: CGPoint(x: x, y: bar.maxY)); cg.addLine(to: CGPoint(x: x, y: bar.maxY + 2 * pt))
            }
            cg.strokePath()
            say("50 mm", at: CGPoint(x: bar.maxX + 6, y: bar.minY - 3), size: 9)
        }
        let url = freshFile("\(baseName(tape)) J-card.pdf")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    // MARK: PNG artwork

    /// A high-resolution PNG of the cassette (side up, reels where the tape left them, glass
    /// with no tilt), its spine, or its J-card front. Transparent around the cassette.
    static func artworkPNG(_ tape: Tape, part: ArtworkPart, library: TapeLibrary, deck: DeckController) -> URL? {
        let image: UIImage?
        switch part {
        case .cassette:
            let r = ImageRenderer(content: CassetteView(tape: tape, side: tape.faceUp)
                .frame(width: 1004, height: 638)
                .environment(library).environment(deck).environment(MotionLight()))
            r.scale = 3
            r.isOpaque = false
            image = r.uiImage
        case .spine:
            let r = ImageRenderer(content: SpineCard(tape: tape, width: 1016, height: 127)
                .frame(width: 1016, height: 127).environment(library))
            r.scale = 3
            r.isOpaque = true
            image = r.uiImage
        case .jcard:
            let r = ImageRenderer(content: JCardFrontPrint(tape: tape)
                .frame(width: 635, height: 1016).environment(library))
            r.scale = 3
            r.isOpaque = true
            image = r.uiImage
        }
        guard let data = image?.pngData() else { return nil }
        let url = freshFile("\(baseName(tape)) \(part.title).png")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    // MARK: Reel loop video

    /// A silent H.264 MP4 of the cassette playing: the reels turn at playback speed for
    /// `seconds`, by whole sixths of a turn, so the clip loops without a jump. Frames are
    /// drawn off-screen one at a time, between which the app stays responsive; `progress`
    /// is reported as 0...1 and `cancelled` is asked before every frame.
    static func loopVideo(_ tape: Tape, seconds: Int, library: TapeLibrary, deck: DeckController,
                          progress: @escaping (Double) -> Void, cancelled: @escaping () -> Bool) async throws -> URL {
        let w = 1280, h = 816, fps: Int32 = 30
        let frames = max(1, seconds) * Int(fps)
        let url = freshFile("\(baseName(tape)) loop.mp4")

        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: w,
            AVVideoHeightKey: h,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 8_000_000],
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32ARGB,
            kCVPixelBufferWidthKey as String: w,
            kCVPixelBufferHeightKey as String: h,
        ])
        guard writer.canAdd(input) else { throw ExportError.writer }
        writer.add(input)
        guard writer.startWriting() else { throw ExportError.writer }
        writer.startSession(atSourceTime: .zero)

        // Playback speed: 4.76 cm/s of tape off the supply pack, onto the take-up pack. Each
        // reel's turn over the clip is rounded to whole sixths (the hub has six teeth).
        let L = tape.sideLength
        let x = min(max(0, tape.wound), L)
        let right = tape.faceUp == .a ? x : L - x
        let rL = CassetteGeometry.packRadius(fraction: (L - right) / L, minutesPerSide: tape.minutesPerSide)
        let rR = CassetteGeometry.packRadius(fraction: right / L, minutesPerSide: tape.minutesPerSide)
        let v = 47.6 // mm/s
        let sixth = Double.pi / 3
        func turn(_ radius: CGFloat) -> Double {
            let total = v / max(1, Double(radius)) * Double(seconds)
            return max(1, (total / sixth).rounded()) * sixth
        }
        let turnL = turn(rL), turnR = turn(rR)
        let motion = DeckMotion()
        motion.x = x

        func fail() {
            writer.cancelWriting()
            try? FileManager.default.removeItem(at: url)
        }

        for i in 0..<frames {
            if cancelled() { fail(); throw CancellationError() }
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(4))
                if cancelled() { fail(); throw CancellationError() }
            }
            let t = Double(i) / Double(frames)
            // Anticlockwise as the deck plays (DeckController.updateReels): both reels turn the same way.
            motion.leftAngle = 0.4 - turnL * t
            motion.rightAngle = 1.3 - turnR * t

            let frame = ZStack {
                Color(red: 0.07, green: 0.07, blue: 0.08)
                CassetteView(tape: tape, side: tape.faceUp, motion: motion)
                    .padding(48)
            }
            .frame(width: CGFloat(w) / 2, height: CGFloat(h) / 2)
            .environment(library).environment(deck).environment(MotionLight())
            let r = ImageRenderer(content: frame)
            r.scale = 2
            r.isOpaque = true
            guard let cg = r.cgImage, let pool = adaptor.pixelBufferPool else { fail(); throw ExportError.frame }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let pb = buffer else { fail(); throw ExportError.frame }
            CVPixelBufferLockBaseAddress(pb, [])
            if let ctx = CGContext(data: CVPixelBufferGetBaseAddress(pb), width: w, height: h, bitsPerComponent: 8,
                                   bytesPerRow: CVPixelBufferGetBytesPerRow(pb), space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue) {
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
            CVPixelBufferUnlockBaseAddress(pb, [])
            guard adaptor.append(pb, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: fps)) else {
                fail(); throw ExportError.writer
            }
            progress(Double(i + 1) / Double(frames))
            await Task.yield()
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else {
            try? FileManager.default.removeItem(at: url)
            throw ExportError.writer
        }
        return url
    }

    enum ExportError: Error {
        case writer, frame
    }
}

/// The back flap of a printed J-card: both sides' songs, in the card's own colours.
struct JCardFlapPrint: View {
    let tape: Tape

    var body: some View {
        let family = tape.jcard ?? tape.label.studioFamily
        let paper = family?.paper ?? Color(white: 0.97)
        let ink = family?.ink ?? Color(white: 0.1)
        let count = tape.allTracks.count + 4
        let size = min(15, 880 / CGFloat(max(1, count)))
        VStack(alignment: .leading, spacing: size * 0.35) {
            ForEach([Side.a, Side.b], id: \.self) { side in
                Text("SIDE \(side.letter)")
                    .font(.system(size: size * 1.1, weight: .black))
                    .tracking(size * 0.1)
                    .foregroundStyle(family?.accent ?? ink)
                    .padding(.top, side == .b ? size * 0.6 : 0)
                ForEach(Array(tape.tracks(side).enumerated()), id: \.element.id) { i, t in
                    Text("\(i + 1). \(t.title)")
                        .font(.system(size: size, weight: .medium))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Text(tape.lengthName)
                .font(.system(size: size, weight: .heavy))
                .opacity(0.6)
        }
        .foregroundStyle(ink)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(paper)
    }
}

/// The sheet behind each export: what it makes, the choices it has, a button that makes
/// it, and progress (with Cancel) for the video.
struct StudioExportSheet: View {
    let kind: StudioExportKind
    let tape: Tape
    let close: () -> Void
    @Environment(TapeLibrary.self) private var library
    @Environment(DeckController.self) private var deck
    @State private var part: ArtworkPart = .cassette
    @State private var seconds = 6
    @State private var working = false
    @State private var progress: Double = 0
    @State private var cancelRequested = false
    @State private var message: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label(kind.title, systemImage: kind.symbol).font(.headline)
                    Text(detail).font(.footnote).foregroundStyle(.secondary)
                }
                switch kind {
                case .jcardPDF:
                    EmptyView()
                case .artwork:
                    Picker("Picture", selection: $part) {
                        ForEach(ArtworkPart.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                case .loopVideo:
                    Stepper("Length: \(seconds) seconds", value: $seconds, in: 5...10)
                        .disabled(working)
                }
                Section {
                    if working, kind == .loopVideo {
                        ProgressView(value: progress) { Text("Making the video…") }
                        Button("Cancel", role: .destructive) { cancelRequested = true }
                    } else {
                        Button {
                            Task { @MainActor in await make() }
                        } label: {
                            HStack {
                                Text("Export and share")
                                if working { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(working)
                    }
                } footer: {
                    if let message { Text(message) }
                }
            }
            .navigationTitle(tape.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        cancelRequested = true
                        close()
                    }
                }
            }
        }
    }

    private var detail: String {
        switch kind {
        case .jcardPDF:
            "A PDF at real size, ready to print on A4 or US Letter at 100%: front, spine and back flap, with cut and fold marks."
        case .artwork:
            "A high-resolution PNG of the cassette, its spine or its J-card front, exactly as Spindle draws them."
        case .loopVideo:
            "A short, silent MP4 of the cassette with its reels turning, made to loop smoothly."
        }
    }

    private func make() async {
        guard !working else { return }
        working = true
        cancelRequested = false
        message = nil
        progress = 0
        defer { working = false }
        StudioExports.clearFolder()
        // Let the button's spinner show before the rendering starts.
        await Task.yield()
        let host = StudioExports.topController()
        switch kind {
        case .jcardPDF:
            guard let url = StudioExports.jcardPDF(tape, library: library) else {
                message = "The J-card couldn't be made. Try again."
                return
            }
            StudioExports.share([url], from: host)
        case .artwork:
            guard let url = StudioExports.artworkPNG(tape, part: part, library: library, deck: deck) else {
                message = "The picture couldn't be made. Try again."
                return
            }
            StudioExports.share([url], from: host)
        case .loopVideo:
            do {
                let url = try await StudioExports.loopVideo(tape, seconds: seconds, library: library, deck: deck,
                                                            progress: { progress = $0 }, cancelled: { cancelRequested })
                StudioExports.share([url], from: host)
            } catch is CancellationError {
                message = "Cancelled."
                StudioExports.clearFolder()
            } catch {
                message = "The video couldn't be made on this iPhone just now."
                StudioExports.clearFolder()
            }
        }
    }
}
