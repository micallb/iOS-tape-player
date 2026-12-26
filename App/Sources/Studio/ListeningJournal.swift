import SwiftUI
import Observation

/// Listening journal (Spindle Studio to view): seconds of confirmed playback per day and
/// per tape, observed by Spindle's own deck only. Kept in UserDefaults (so backups carry
/// it), never sent anywhere, capped at 400 days. Counted only while the deck is actually
/// playing (not paused, cueing, winding or on the radio), in whole frames of the deck's clock.
@Observable
final class ListeningJournal {
    static let shared = ListeningJournal()

    struct Store: Codable {
        /// "yyyy-MM-dd" → tape ID → seconds.
        var days: [String: [String: Double]] = [:]
        /// "yyyy-MM-dd" → sessions started.
        var sessions: [String: Int] = [:]
        var titles: [String: String] = [:]
    }

    private(set) var store = Store()
    @ObservationIgnored private var pending: Double = 0
    @ObservationIgnored private var pendingTape: UUID?
    @ObservationIgnored private var lastNote: Date = .distantPast
    @ObservationIgnored private var lastTape: UUID?
    private static let key = "studio.journal"
    private static let keepDays = 400

    init() {
        if let d = UserDefaults.standard.data(forKey: Self.key), let s = try? JSONDecoder().decode(Store.self, from: d) { store = s }
    }

    static func day(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    /// From the deck's frame loop: `dt` seconds of real playback of `tape`.
    func note(_ dt: Double, tape: Tape) {
        guard dt > 0, dt < 0.5 else { return }
        let now = Date()
        // A new session after a 10-minute gap or a different tape.
        if now.timeIntervalSince(lastNote) > 600 || lastTape != tape.id {
            flush()
            store.sessions[Self.day(now), default: 0] += 1
            store.titles[tape.id.uuidString] = tape.title
        }
        lastNote = now
        lastTape = tape.id
        if pendingTape != tape.id { flush(); pendingTape = tape.id }
        pending += dt
        if pending >= 30 { flush() }
    }

    /// Write what's been counted (every 30 s of play, at a pause or stop, in the background).
    func flush() {
        guard pending > 0, let id = pendingTape else { return }
        store.days[Self.day(Date()), default: [:]][id.uuidString, default: 0] += pending
        pending = 0
        if store.days.count > Self.keepDays {
            for k in store.days.keys.sorted().prefix(store.days.count - Self.keepDays) {
                store.days[k] = nil
                store.sessions[k] = nil
            }
        }
        if let d = try? JSONEncoder().encode(store) { UserDefaults.standard.set(d, forKey: Self.key) }
    }

    func clear() {
        pending = 0
        store = Store()
        UserDefaults.standard.removeObject(forKey: Self.key)
    }

    func total(since: Date) -> (seconds: Double, sessions: Int, tapes: [(String, Double)]) {
        let from = Self.day(since)
        var secs = 0.0, per: [String: Double] = [:], n = 0
        for (day, tapes) in store.days where day >= from {
            for (id, s) in tapes { secs += s; per[id, default: 0] += s }
        }
        for (day, c) in store.sessions where day >= from { n += c }
        let top = per.sorted { $0.value > $1.value }.prefix(5).map { (store.titles[$0.key] ?? "A tape", $0.value) }
        return (secs, n, top)
    }
}

struct ListeningJournalView: View {
    @State private var journal = ListeningJournal.shared
    @State private var confirmClear = false

    var body: some View {
        Group {
            if Studio.shared.allows(.journal) {
                List {
                    period("This week", days: 7)
                    period("This month", days: 30)
                    period("This year", days: 365)
                    Section {
                        Button(role: .destructive) { confirmClear = true } label: {
                            Label("Clear the journal", systemImage: ChromeSymbol.delete)
                                .frame(minHeight: ChromeMetrics.hit)
                        }
                        .disabled(journal.store.days.isEmpty)
                    } footer: {
                        Text("Counted only while a tape actually plays in Spindle: not while paused, winding or on the radio, and nothing from other apps. It stays on this iPhone (and in your backups) and is never sent anywhere.")
                    }
                }
                .overlay {
                    if journal.store.days.isEmpty {
                        EmptyStateView(symbol: "book.closed", title: "Nothing listened yet",
                                       message: "Play a tape and the time you spend with it shows up here.")
                    }
                }
            } else {
                VStack(spacing: ChromeSpace.l) {
                    Image(systemName: "book.closed").font(.largeTitle).accessibilityHidden(true)
                    Text("The listening journal is part of Spindle Studio.").multilineTextAlignment(.center)
                    ActionButton(title: "See Spindle Studio", kind: .primary) { StudioUpsell.present(for: .journal) }
                        .frame(maxWidth: 320)
                    // Kept for everyone, so anyone can clear it, with Studio or without.
                    Text("Spindle keeps the time you spend with each tape on this iPhone only, ready if you get Studio.")
                        .font(ChromeType.secondary).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button(role: .destructive) { confirmClear = true } label: {
                        Label("Clear the journal", systemImage: ChromeSymbol.delete)
                            .frame(minHeight: ChromeMetrics.hit)
                    }
                    .disabled(journal.store.days.isEmpty)
                }
                .padding(ChromeSpace.xl)
            }
        }
        .navigationTitle("Listening journal")
        .onAppear { journal.flush() }
        .confirmationDialog("Clear the listening journal?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear the journal", role: .destructive) { journal.clear() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Every day and every tape it has counted goes, and that can't be undone.")
        }
    }

    private func period(_ title: String, days: Int) -> some View {
        let t = journal.total(since: Date().addingTimeInterval(-Double(days - 1) * 86400))
        return Section(title) {
            LabeledContent("Time listened", value: Duration.seconds(t.seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
                .monospacedDigit()
            LabeledContent("Sessions", value: "\(t.sessions)").monospacedDigit()
            ForEach(Array(t.tapes.enumerated()), id: \.offset) { _, row in
                LabeledContent(row.0, value: Duration.seconds(row.1).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
            }
        }
    }
}
