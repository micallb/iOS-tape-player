import SwiftUI

/// The strip under the cassette: the function switch, and beside it whichever the
/// switch selects — the tape's index strip or the radio's tuning dial, in the player's
/// own kind of display (a printed dial behind glass, a glowing VFD or a grey LCD).
struct SourceStrip: View {
    var style: DisplayKind = .maskingTape
    /// Standing on its own under a photographed machine: give it a plate of the machine's
    /// own metal to sit in, so it reads as part of the player, not a label on the table.
    var plate = false
    @Environment(DeckController.self) var deck
    @Environment(AppSettings.self) var settings

    var body: some View {
        Group {
            if plate {
                GeometryReader { geo in
                    row(counter: geo.size.width > 380)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .background(StripPlate())
                }
            } else {
                row(counter: false)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: deck.radio.isOn)
    }

    private func row(counter: Bool) -> some View {
        HStack(spacing: 8) {
            FunctionSwitch(style: style)
            // The tape counter, where there's room for it beside the window.
            if counter && !deck.radio.isOn {
                TapeCounter().scaleEffect(0.78).frame(width: 62)
                    .transition(.opacity)
            }
            if deck.radio.isOn {
                TunerDial(style: style)
                    .transition(.asymmetric(insertion: .opacity.combined(with: .move(edge: .bottom)), removal: .opacity))
            } else {
                TrackStrip(style: style)
                    .transition(.opacity)
            }
        }
    }
}

/// A small plate of the player's own metal, darkened like its anodised trim, with a
/// bevelled edge.
private struct StripPlate: View {
    @Environment(AppSettings.self) var settings

    var body: some View {
        let m = settings.player
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        BodySurface(material: m.material, color: m.body, skin: m.bodySkinName)
            .overlay(Color.black.opacity(m.isDark ? 0.25 : 0.55))
            .clipShape(shape)
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.05), .black.opacity(0.5)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
            .shadow(color: .black.opacity(0.55), radius: 6, y: 4)
    }
}

/// A two-position slide switch, TAPE over RADIO, with a ridged metal thumb.
struct FunctionSwitch: View {
    var style: DisplayKind = .maskingTape
    @Environment(DeckController.self) var deck

    var body: some View {
        let on = deck.radio.isOn
        VStack(spacing: 2) {
            Text("TAPE")
                .font(.system(size: 6.5, weight: .heavy)).tracking(0.8)
                .foregroundStyle(.white.opacity(on ? 0.35 : 0.85))
            ZStack(alignment: on ? .bottom : .top) {
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(Color.black.opacity(0.75))
                    .overlay(RoundedRectangle(cornerRadius: 2.5).strokeBorder(LinearGradient(colors: [.black, .white.opacity(0.35)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8))
                    .frame(width: 13, height: 19)
                RoundedRectangle(cornerRadius: 1.8)
                    .fill(LinearGradient(colors: [Color(white: 0.92), Color(white: 0.55), Color(white: 0.78)], startPoint: .top, endPoint: .bottom))
                    .overlay(VStack(spacing: 1.2) {
                        ForEach(0..<3, id: \.self) { _ in Rectangle().fill(.black.opacity(0.35)).frame(height: 0.7) }
                    }.padding(.horizontal, 2))
                    .frame(width: 11, height: 9)
                    .padding(1)
                    .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
            }
            Text("RADIO")
                .font(.system(size: 6.5, weight: .heavy)).tracking(0.8)
                .foregroundStyle(.white.opacity(on ? 0.85 : 0.35))
        }
        .frame(width: 34, height: 34)
        .contentShape(Rectangle())
        .onTapGesture { deck.setFunction(radio: !on) }
        .gesture(DragGesture(minimumDistance: 6).onEnded { g in
            if abs(g.translation.height) > 6 { deck.setFunction(radio: g.translation.height > 0) }
        })
        .animation(.spring(response: 0.18, dampingFraction: 0.65), value: on)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Function")
        .accessibilityValue(on ? "Radio" : "Tape")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { deck.setFunction(radio: !on) }
    }
}

/// The tuner. Drag across it to turn the dial (static between stations, the station
/// coming in as you reach it); tap it for your stations.
struct TunerDial: View {
    var style: DisplayKind = .maskingTape
    @Environment(DeckController.self) var deck
    @State private var dragFrom: Double?
    @State private var showStations = false

    var body: some View {
        let radio = deck.radio
        GeometryReader { geo in
            Group {
                switch style {
                case .maskingTape: analogue(radio, size: geo.size)
                case .vfd, .lcd: digital(radio)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { showStations = true }
            .gesture(DragGesture(minimumDistance: 3)
                .onChanged { g in
                    if dragFrom == nil { dragFrom = radio.frequency }
                    let span = RadioTuner.band.upperBound - RadioTuner.band.lowerBound
                    // Half speed against the printed scale, for fine tuning.
                    let perPoint = span / max(geo.size.width, 1) * 0.5
                    radio.tune(to: (dragFrom ?? radio.frequency) + Double(g.translation.width) * perPoint)
                }
                .onEnded { _ in
                    dragFrom = nil
                    withAnimation(.easeOut(duration: 0.25)) { radio.settle() }
                })
        }
        .frame(height: 34)
        .sensoryFeedback(.selection, trigger: Int((radio.frequency * 5).rounded()))
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.8), trigger: radio.tuned?.id)
        .sheet(isPresented: $showStations) { RadioStationsView() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tuning dial")
        .accessibilityValue(String(format: "%.1f megahertz", radio.frequency) + (radio.tuned.map { ", \($0.name)" } ?? ", static"))
        .accessibilityAdjustableAction { dir in
            let next = radio.stations.first { $0.frequency > radio.frequency + 0.05 }
            let prev = radio.stations.last { $0.frequency < radio.frequency - 0.05 }
            switch dir {
            case .increment: if let next { radio.jump(to: next) }
            case .decrement: if let prev { radio.jump(to: prev) }
            @unknown default: break
            }
        }
        .accessibilityAction(named: "Stations") { showStations = true }
    }

    private static func x(_ f: Double, _ w: CGFloat) -> CGFloat {
        let b = RadioTuner.band
        return w * (0.05 + 0.9 * CGFloat((f - b.lowerBound) / (b.upperBound - b.lowerBound)))
    }

    /// A printed scale behind smoked glass, lit warm from behind, with the red pointer.
    private func analogue(_ radio: RadioTuner, size: CGSize) -> some View {
        let lit = Color(red: 1, green: 0.78, blue: 0.45)
        return Canvas { ctx, size in
            let w = size.width, h = size.height
            let rect = CGRect(origin: .zero, size: size)
            ctx.fill(Path(roundedRect: rect, cornerRadius: 4), with: .color(Color(red: 0.07, green: 0.05, blue: 0.04)))
            // Backlight glowing through the scale.
            ctx.fill(Path(roundedRect: rect, cornerRadius: 4), with: .radialGradient(
                Gradient(colors: [lit.opacity(0.22), lit.opacity(0.04)]),
                center: CGPoint(x: w / 2, y: h * 0.55), startRadius: 0, endRadius: w * 0.6))
            var f = 88.0
            while f <= 108.0 + 0.01 {
                let x = Self.x(f, w)
                let major = Int(f.rounded()) % 2 == 0 && abs(f - f.rounded()) < 0.01
                ctx.fill(Path(CGRect(x: x - 0.4, y: h * 0.36, width: 0.8, height: major ? h * 0.16 : h * 0.09)),
                         with: .color(Color(red: 0.98, green: 0.92, blue: 0.8).opacity(0.75)))
                f += 0.5
            }
            for n in stride(from: 88, through: 108, by: 4) {
                ctx.draw(Text("\(n)").font(.system(size: 8, weight: .semibold)).foregroundColor(Color(red: 0.98, green: 0.92, blue: 0.8)),
                         at: CGPoint(x: Self.x(Double(n), w), y: h * 0.2))
            }
            ctx.draw(Text("FM").font(.system(size: 7, weight: .black)).foregroundColor(.white.opacity(0.6)),
                     at: CGPoint(x: w * 0.022, y: h * 0.2))
            ctx.draw(Text("MHz").font(.system(size: 6, weight: .bold)).foregroundColor(.white.opacity(0.5)),
                     at: CGPoint(x: w * 0.975, y: h * 0.2))
            // Your stations, printed under the scale like the cities on an old dial.
            for s in radio.stations {
                let on = radio.tuned?.id == s.id
                ctx.draw(Text(s.callSign).font(.system(size: 7, weight: .heavy)).foregroundColor(on ? lit : Color(white: 0.85).opacity(0.7)),
                         at: CGPoint(x: Self.x(s.frequency, w), y: h * 0.74))
            }
            if radio.stations.isEmpty {
                ctx.draw(Text("TAP TO ADD STATIONS").font(.system(size: 7, weight: .heavy)).foregroundColor(.white.opacity(0.5)),
                         at: CGPoint(x: w / 2, y: h * 0.74))
            }
            // The pointer.
            let px = Self.x(radio.frequency, w)
            ctx.fill(Path(CGRect(x: px - 3, y: 1, width: 6, height: h - 2)), with: .color(Color.red.opacity(0.18)))
            ctx.fill(Path(CGRect(x: px - 0.9, y: 2, width: 1.8, height: h - 4)), with: .color(Color(red: 1, green: 0.18, blue: 0.1)))
            // TUNED lamp.
            let lamp = CGRect(x: w - 9, y: h - 9, width: 5, height: 5)
            ctx.fill(Path(ellipseIn: lamp), with: .color(Color(white: 0.15)))
            ctx.fill(Path(ellipseIn: lamp), with: .color(Color(red: 0.3, green: 1, blue: 0.35).opacity(radio.signal)))
            // The glass.
            ctx.fill(Path(roundedRect: CGRect(x: 0, y: 0, width: w, height: h * 0.45), cornerRadius: 4),
                     with: .linearGradient(Gradient(colors: [.white.opacity(0.12), .white.opacity(0)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.45)))
        }
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(LinearGradient(colors: [.black.opacity(0.7), .white.opacity(0.35)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .overlay(alignment: .bottomLeading) {
            if let line = caption(radio) {
                RunningText(text: line, font: .system(size: 7, weight: .semibold), color: lit.opacity(0.9))
                    .padding(.leading, 6).padding(.bottom, 1)
                    .frame(maxWidth: size.width * 0.62, alignment: .leading)
                    .allowsHitTesting(false)
            }
        }
    }

    /// A glowing vacuum-fluorescent readout, or a grey LCD: frequency, station, signal.
    private func digital(_ radio: RadioTuner) -> some View {
        let vfd = style == .vfd
        let ink = vfd ? Color(red: 0.4, green: 1, blue: 0.88) : Color.black.opacity(0.78)
        let ghost = vfd ? Color(red: 0.4, green: 1, blue: 0.88).opacity(0.08) : Color.black.opacity(0.07)
        return HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                Text("FM").font(.system(size: 7, weight: .heavy))
                Text("ST").font(.system(size: 7, weight: .heavy)).opacity(radio.signal > 0.6 ? 1 : 0.12)
                Text("RDS").font(.system(size: 6, weight: .heavy)).opacity(radio.onAir != nil ? 1 : 0.12)
            }
            ZStack(alignment: .trailing) {
                Text("888.8").foregroundStyle(ghost)
                Text(String(format: "%.1f", radio.frequency))
            }
            .font(.system(size: 20, weight: .medium, design: .monospaced))
            Text("MHz").font(.system(size: 7, weight: .bold))
            VStack(alignment: .leading, spacing: 1) {
                Text((radio.tuned?.name ?? (radio.stations.isEmpty ? "No stations · tap" : "· · · · ·")).uppercased())
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                if let line = caption(radio) {
                    RunningText(text: line.uppercased(), font: .system(size: 8, design: .monospaced), color: ink.opacity(0.85))
                }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 1.5) {
                ForEach(0..<5, id: \.self) { i in
                    Rectangle().frame(width: 2.5, height: CGFloat(4 + i * 2))
                        .opacity(radio.signal > Double(i) / 5 + 0.05 ? 1 : 0.12)
                }
            }
        }
        .foregroundStyle(ink)
        .shadow(color: vfd ? ink.opacity(0.8) : .clear, radius: 4)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if vfd {
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(red: 0.02, green: 0.05, blue: 0.05))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(LinearGradient(colors: [.black, .white.opacity(0.3)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            } else {
                RoundedRectangle(cornerRadius: 4)
                    .fill(LinearGradient(colors: [Color(red: 0.66, green: 0.71, blue: 0.6), Color(red: 0.56, green: 0.62, blue: 0.5)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(LinearGradient(colors: [.black.opacity(0.6), .white.opacity(0.4)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
            }
        }
    }

    private func caption(_ radio: RadioTuner) -> String? {
        if let p = radio.problem { return p }
        if radio.buffering && radio.tuned != nil { return "Tuning in…" }
        if let on = radio.onAir { return "♪ " + on.line }
        return radio.tuned?.slogan.nilIfEmpty
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// Your stations, and where to find more.
struct RadioStationsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(DeckController.self) private var deck
    @State private var ids: [String: String] = [:]
    @State private var resolving = true
    @State private var pasted = ""
    @State private var addingStream = false

    var body: some View {
        let radio = deck.radio
        NavigationStack {
            List {
                if radio.isOn, let tuned = radio.tuned {
                    Section {
                        OnAirCard(on: radio.onAir, station: tuned, problem: radio.problem)
                        if tuned.kind == .appleMusic && radio.problem != nil {
                            Button { radio.openInMusic() } label: {
                                Label("Listen to \(tuned.name) in Music", systemImage: "arrow.up.forward.app")
                            }
                        }
                        ForEach(radio.earlier) { song in EarlierRow(song: song) }
                    } header: {
                        Text(String(format: "On the air · %.1f", tuned.frequency))
                    } footer: {
                        if radio.onAir == nil && tuned.kind == .stream && radio.problem == nil {
                            Text("This station isn't saying what's on. Many do; when it does, the song shows here and runs along the dial.")
                        }
                    }
                }
                if !radio.stations.isEmpty {
                    Section {
                        ForEach(radio.stations) { s in StationRow(station: s) }
                            .onDelete { idx in
                                let gone = idx.map { radio.stations[$0].id }
                                for id in gone { radio.remove(id) }
                            }
                    } header: {
                        Text("On your dial")
                    } footer: {
                        Text("Tap a station to tune straight to it; the arrows move it along the dial.")
                    }
                }
                Section {
                    ForEach(AppleMusicRadio.live) { live in
                        let id = ids[live.id] ?? live.knownID
                        let added = radio.stations.contains { $0.kind == .appleMusic && ($0.name == live.name || $0.address == id) }
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(live.name)
                                Text(live.slogan).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if added {
                                Image(systemName: "checkmark").foregroundStyle(.secondary)
                            } else if let id {
                                Button("Add") { add(RadioStation(name: live.name, kind: .appleMusic, address: id, frequency: radio.freeFrequency(), slogan: live.slogan)) }
                                    .buttonStyle(.bordered)
                            } else if resolving {
                                ProgressView()
                            } else {
                                Text("Paste its link").font(.caption2).foregroundStyle(.secondary)
                            }
                        }
                    }
                    HStack {
                        TextField("Or paste an Apple Music station link", text: $pasted)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Add") {
                            guard let id = AppleMusicRadio.stationID(in: pasted) else { return }
                            let name = Self.name(fromLink: pasted, id: id, known: ids)
                            add(RadioStation(name: name, kind: .appleMusic, address: id, frequency: radio.freeFrequency()))
                            pasted = ""
                        }
                        .disabled(AppleMusicRadio.stationID(in: pasted) == nil)
                    }
                } header: {
                    Text("Apple Music radio")
                } footer: {
                    Text("Apple Music's live, hosted stations, played from Apple's own live streams (or, failing that, Apple's music player with your Apple Account). For any other Apple Music station, use Share › Copy Link in the Music app and paste it here.")
                }
                Section {
                    Button { addingStream = true } label: {
                        Label("Add a station by its stream address", systemImage: "antenna.radiowaves.left.and.right")
                    }
                } header: {
                    Text("Internet radio")
                } footer: {
                    Text("Any Icecast or Shoutcast stream, an HLS address (.m3u8) or a playlist file (.pls, .m3u). A station's website usually gives it under \"Listen\" or \"Stream URL\".")
                }
            }
            .navigationTitle("Stations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task {
                ids = await AppleMusicRadio.resolveIDs()
                resolving = false
            }
            .sheet(isPresented: $addingStream) {
                AddStreamView { add($0) }
            }
        }
    }

    private func add(_ station: RadioStation) {
        let radio = deck.radio
        let s = radio.add(station)
        if radio.isOn { radio.jump(to: s) }
    }

    /// "…/station/apple-music-chill/ra.123" → "Apple Music Chill".
    static func name(fromLink link: String, id: String, known: [String: String]) -> String {
        if let slug = known.first(where: { $0.value == id })?.key,
           let live = AppleMusicRadio.live.first(where: { $0.id == slug }) { return live.name }
        if let live = AppleMusicRadio.live.first(where: { $0.knownID == id }) { return live.name }
        let parts = link.components(separatedBy: "/")
        if let i = parts.firstIndex(of: "station"), i + 2 < parts.count {
            let slug = parts[i + 1].removingPercentEncoding ?? parts[i + 1]
            let words = slug.split(separator: "-").map { $0.prefix(1).uppercased() + $0.dropFirst() }
            if !words.isEmpty { return words.joined(separator: " ") }
        }
        return "Apple Music station"
    }
}

private struct StationRow: View {
    let station: RadioStation
    @Environment(DeckController.self) private var deck

    var body: some View {
        let radio = deck.radio
        HStack(spacing: 12) {
            Button {
                radio.jump(to: station)
            } label: {
                HStack(spacing: 10) {
                    Text(String(format: "%.1f", station.frequency))
                        .font(.system(.body, design: .monospaced).weight(.semibold))
                        .frame(width: 54, alignment: .trailing)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(station.name).foregroundStyle(.primary)
                        Text(station.kind == .appleMusic ? "Apple Music" : (URL(string: station.address)?.host ?? station.address))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if radio.isOn && radio.tuned?.id == station.id {
                        Image(systemName: "dot.radiowaves.left.and.right").foregroundStyle(.tint)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            Stepper("Move along the dial", value: Binding(
                get: { station.frequency },
                set: { f in
                    var s = station
                    s.frequency = (min(RadioTuner.band.upperBound, max(RadioTuner.band.lowerBound, f)) * 10).rounded() / 10
                    radio.update(s)
                }), in: RadioTuner.band, step: 0.2)
                .labelsHidden()
        }
    }
}

/// Name a stream and give its address; it's checked before it goes on the dial.
private struct AddStreamView: View {
    let add: (RadioStation) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(DeckController.self) private var deck
    @State private var name = ""
    @State private var address = ""
    @State private var checking = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Station name", text: $name)
                    TextField("Stream address", text: $address)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } footer: {
                    if let error { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Internet radio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if checking {
                        ProgressView()
                    } else {
                        Button("Add") { check() }
                            .disabled(address.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
        }
    }

    private func check() {
        checking = true
        error = nil
        Task { @MainActor in
            let url = await RadioTuner.resolveStream(address)
            checking = false
            guard let url else {
                error = "That doesn't look like a stream address."
                return
            }
            let title = name.trimmingCharacters(in: .whitespaces)
            add(RadioStation(name: title.isEmpty ? (url.host ?? "Radio") : title, kind: .stream,
                             address: address.trimmingCharacters(in: .whitespacesAndNewlines),
                             frequency: deck.radio.freeFrequency()))
            dismiss()
        }
    }
}

/// A line of text that runs along when it's too long for its window, the way a car
/// radio's RDS text does.
struct RunningText: View {
    let text: String
    let font: Font
    let color: Color
    @State private var width: CGFloat = 0

    var body: some View {
        label
            .hidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(alignment: .leading) {
                label.hidden().background(GeometryReader { g in
                    Color.clear.preference(key: RunningTextWidth.self, value: g.size.width)
                })
            }
            .onPreferenceChange(RunningTextWidth.self) { width = $0 }
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    let room = geo.size.width
                    let runs = width > room + 1
                    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !runs)) { tl in
                        let gap: CGFloat = 36
                        let cycle = Double(width + gap)
                        // Rest at the start for a moment each time round.
                        let speed = 20.0, rest = 1.6
                        let period = cycle / speed + rest
                        let t = tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period)
                        let x = runs ? -CGFloat(max(0, t - rest) * speed) : 0
                        HStack(spacing: gap) {
                            label
                            if runs { label }
                        }
                        .offset(x: x)
                        .frame(width: room, alignment: .leading)
                    }
                }
                .clipped()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
    }

    private var label: some View {
        Text(text).font(font).foregroundStyle(color).lineLimit(1).fixedSize()
    }
}

private struct RunningTextWidth: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

/// What's on now: the record's sleeve, the song and who it's by.
private struct OnAirCard: View {
    let on: OnAir?
    let station: RadioStation
    let problem: String?

    var body: some View {
        HStack(spacing: 14) {
            Sleeve(image: on?.artwork, size: 64)
            VStack(alignment: .leading, spacing: 3) {
                if let on {
                    Text(on.title).font(.headline).lineLimit(2)
                    if let a = on.artist { Text(a).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                } else {
                    Text(station.name).font(.headline)
                    Text(problem ?? (station.slogan.isEmpty ? "Live" : station.slogan))
                        .font(.subheadline).foregroundStyle(problem == nil ? Color.secondary : Color.orange).lineLimit(2)
                }
                if on != nil {
                    Text(station.name).font(.caption).foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 0)
            if let link = on?.link {
                Link(destination: link) {
                    Image(systemName: "music.note").font(.title3)
                }
                .accessibilityLabel("Find it in Apple Music")
            }
        }
        .padding(.vertical, 4)
    }
}

/// Something the station played before.
private struct EarlierRow: View {
    let song: OnAir

    var body: some View {
        HStack(spacing: 10) {
            Sleeve(image: song.artwork, size: 36)
            VStack(alignment: .leading, spacing: 1) {
                Text(song.title).font(.subheadline).lineLimit(1)
                if let a = song.artist { Text(a).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
            }
            Spacer(minLength: 4)
            Text(song.at.formatted(date: .omitted, time: .shortened)).font(.caption2).foregroundStyle(.tertiary)
            if let link = song.link {
                Link(destination: link) { Image(systemName: "music.note") }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Find it in Apple Music")
            }
        }
    }
}

private struct Sleeve: View {
    let image: UIImage?
    let size: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    Color(white: 0.12)
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: size * 0.36))
                        .foregroundStyle(.white.opacity(0.4))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.08))
    }
}
