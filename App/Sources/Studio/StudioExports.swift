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
    case cassette, labelA, labelB, spine, jcard, inside, back
    var id: String { rawValue }
    var title: String {
        switch self {
        case .cassette: "Cassette"
        case .labelA: "Side A label"
        case .labelB: "Side B label"
        case .spine: "Spine"
        case .jcard: "J-card front"
        case .inside: "J-card inside"
        case .back: "Back panel"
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
            StudioExportSheet(kind: kind, tape: tape.forExport, coverLeftOut: tape.hasSuppliedCover, close: { [weak host] in host?.dismiss(animated: true) })
                .environment(library)
                .environment(deck)
                .preferredColorScheme(.dark)
        )
        // The whole screen, with no room showing round its edges (MB).
        host.modalPresentationStyle = .fullScreen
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

    /// The print template (docs/PRINT_TEMPLATE.md): a standard cassette J-card, 101.6 mm
    /// tall, folded into a back flap of 25.4 mm, a spine of 12.7 mm and a front of 63.5 mm;
    /// the fold-out format adds a fourth panel of 63.5 mm that folds back behind the front
    /// and carries the inside. Cassette labels are Spindle's label area, 82.4 x 41.4 mm.
    static let flapMM: CGFloat = 25.4
    static let spineMM: CGFloat = 12.7
    static let frontMM: CGFloat = 63.5
    static let cardHeightMM: CGFloat = 101.6
    static let labelWidthMM: CGFloat = 82.4
    static let labelHeightMM: CGFloat = 41.4

    /// What goes in the printed PDF besides the card itself.
    struct PrintOptions {
        /// A second page with the inside of the front, for printing double-sided (standard card).
        var inside = true
        /// A page with the side A and side B labels.
        var labels = true
        /// Pages of liner-note inserts, the size of the front panel.
        var notes = true
    }

    static func jcardPDF(_ tape: Tape, library: TapeLibrary, options: PrintOptions = PrintOptions()) -> URL? {
        let pt: CGFloat = 72 / 25.4
        let letter = ["US", "CA", "MX", "PH"].contains(Locale.current.region?.identifier ?? "")
        let page = letter ? CGRect(x: 0, y: 0, width: 612, height: 792) : CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
        let format = tape.look?.jcardFormat ?? .standard
        let extended = format == .extended
        let cardW = (flapMM + spineMM + frontMM + (extended ? frontMM : 0)) * pt, cardH = cardHeightMM * pt
        let card = CGRect(x: (page.width - cardW) / 2, y: 40 * pt, width: cardW, height: cardH)
        let flapRect = CGRect(x: card.minX, y: card.minY, width: flapMM * pt, height: cardH)
        let spineRect = CGRect(x: flapRect.maxX, y: card.minY, width: spineMM * pt, height: cardH)
        let frontRect = CGRect(x: spineRect.maxX, y: card.minY, width: frontMM * pt, height: cardH)
        let foldRect = CGRect(x: frontRect.maxX, y: card.minY, width: frontMM * pt, height: cardH)

        // Each panel drawn at 600 dpi.
        let dpiScale: CGFloat = 600 / 72
        func render<V: View>(_ view: V, _ size: CGSize, printSize: CGSize, opaque: Bool = true) -> UIImage? {
            let r = ImageRenderer(content: view.frame(width: size.width, height: size.height).environment(library))
            r.scale = printSize.width * dpiScale / size.width
            r.isOpaque = opaque
            return r.uiImage
        }
        let front = render(JCardFrontPrint(tape: tape), CGSize(width: 635, height: 1016), printSize: frontRect.size)
        // The spine is laid out lengthways, then turned to read from the foot up.
        let spine = render(SpineCard(tape: tape, width: 1016, height: 127), CGSize(width: 1016, height: 127),
                           printSize: CGSize(width: spineRect.height, height: spineRect.width))
        let flap = render(JCardFlapPrint(tape: tape), CGSize(width: 254, height: 1016), printSize: flapRect.size)
        let inside = (extended || options.inside)
            ? render(JCardInsidePrint(tape: tape), CGSize(width: 635, height: 1016), printSize: frontRect.size) : nil
        let labelSize = CGSize(width: labelWidthMM * pt, height: labelHeightMM * pt)
        let labels: [UIImage?] = options.labels
            ? [Side.a, .b].map { render(SideLabelPrint(tape: tape, side: $0), CGSize(width: 824, height: 414), printSize: labelSize, opaque: false) }
            : []

        // Liner notes, set in type straight into the PDF, over as many panels as they need.
        let noteFont = UIFont(name: "Georgia", size: 9) ?? UIFont.systemFont(ofSize: 9)
        let notePara = NSMutableParagraphStyle()
        notePara.lineSpacing = 2.5
        let noteAttrs: [NSAttributedString.Key: Any] = [.font: noteFont, .foregroundColor: UIColor(white: 0.12, alpha: 1),
                                                        .paragraphStyle: notePara]
        let notePanel = CGSize(width: frontMM * pt, height: cardHeightMM * pt)
        let noteBox = CGSize(width: notePanel.width - 12 * pt, height: notePanel.height - 26 * pt)
        let notes: [String] = {
            guard options.notes, let n = tape.linerNotes?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty else { return [] }
            return paginate(n, attributes: noteAttrs, in: noteBox)
        }()

        let info = UIGraphicsPDFRendererFormat()
        info.documentInfo = [
            kCGPDFContextTitle as String: "\(tape.title) J-card",
            kCGPDFContextCreator as String: "Spindle",
        ]
        let data = UIGraphicsPDFRenderer(bounds: page, format: info).pdfData { ctx in
            let cg = ctx.cgContext
            func say(_ s: String, at p: CGPoint, size: CGFloat, weight: UIFont.Weight = .regular, color: UIColor = .darkGray, width: CGFloat = 480) {
                let para = NSMutableParagraphStyle()
                para.lineBreakMode = .byWordWrapping
                let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: size, weight: weight),
                                                            .foregroundColor: color, .paragraphStyle: para]
                NSString(string: s).draw(with: CGRect(x: p.x, y: p.y, width: width, height: 200),
                                         options: [.usesLineFragmentOrigin], attributes: attrs, context: nil)
            }
            func newPage() {
                ctx.beginPage()
                UIColor.white.setFill()
                cg.fill(page)
            }
            // Cut marks at a rectangle's corners, set off from it so they don't print on it.
            func cutMarks(_ r: CGRect) {
                cg.setStrokeColor(UIColor.black.cgColor)
                cg.setLineWidth(0.4)
                cg.setLineDash(phase: 0, lengths: [])
                let gap = 2 * pt, len = 5 * pt
                for x in [r.minX, r.maxX] {
                    for y in [r.minY, r.maxY] {
                        let dx: CGFloat = x == r.minX ? -1 : 1, dy: CGFloat = y == r.minY ? -1 : 1
                        cg.move(to: CGPoint(x: x + dx * gap, y: y)); cg.addLine(to: CGPoint(x: x + dx * (gap + len), y: y))
                        cg.move(to: CGPoint(x: x, y: y + dy * gap)); cg.addLine(to: CGPoint(x: x, y: y + dy * (gap + len)))
                    }
                }
                cg.strokePath()
            }
            // Fold marks, dashed, above and below the card at each fold.
            func foldMarks(_ xs: [CGFloat], _ r: CGRect) {
                let gap = 2 * pt, len = 6 * pt
                cg.setStrokeColor(UIColor.black.cgColor)
                cg.setLineWidth(0.4)
                cg.setLineDash(phase: 0, lengths: [2, 2])
                for x in xs {
                    cg.move(to: CGPoint(x: x, y: r.minY - gap)); cg.addLine(to: CGPoint(x: x, y: r.minY - gap - len))
                    cg.move(to: CGPoint(x: x, y: r.maxY + gap)); cg.addLine(to: CGPoint(x: x, y: r.maxY + gap + len))
                }
                cg.strokePath()
                cg.setLineDash(phase: 0, lengths: [])
            }
            func checkBar(at y: CGFloat) {
                let bar = CGRect(x: card.minX, y: y, width: 50 * pt, height: 2.5 * pt)
                UIColor.black.setFill()
                cg.fill(bar)
                cg.setLineDash(phase: 0, lengths: [])
                for i in 0...5 {
                    let x = bar.minX + CGFloat(i) * 10 * pt
                    cg.move(to: CGPoint(x: x, y: bar.maxY)); cg.addLine(to: CGPoint(x: x, y: bar.maxY + 2 * pt))
                }
                cg.strokePath()
                say("50 mm", at: CGPoint(x: bar.maxX + 6, y: bar.minY - 3), size: 9)
            }

            // Page 1: the card, outside up.
            newPage()
            say("\(tape.title): J-card (\(format.name.lowercased()))", at: CGPoint(x: card.minX, y: 14 * pt),
                size: 13, weight: .semibold, color: .black, width: cardW + 60)
            front?.draw(in: frontRect)
            flap?.draw(in: flapRect)
            if extended { inside?.draw(in: foldRect) }
            if let spine {
                cg.saveGState()
                cg.translateBy(x: spineRect.minX, y: spineRect.maxY)
                cg.rotate(by: -CGFloat.pi / 2)
                spine.draw(in: CGRect(x: 0, y: 0, width: spineRect.height, height: spineRect.width))
                cg.restoreGState()
            }
            cutMarks(card)
            foldMarks(extended ? [spineRect.minX, spineRect.maxX, frontRect.maxX] : [spineRect.minX, spineRect.maxX], card)

            let below = card.maxY + 16 * pt
            let panels = extended
                ? "back flap 25.4 mm, spine 12.7 mm, front 63.5 mm and the fold-out 63.5 mm, which folds back behind the front"
                : "back flap 25.4 mm, spine 12.7 mm, front 63.5 mm"
            say("Print at 100% (Actual size), not Fit to Page or Scale to fit.", at: CGPoint(x: card.minX, y: below),
                size: 11, weight: .semibold, color: .black, width: cardW + 60)
            say("Cut on the solid corner marks. Fold on the dashed marks: \(panels), 101.6 mm tall. Measure the bar below first: at the right size it is exactly 50 mm. Cases vary a little, so check the fit before you trim.",
                at: CGPoint(x: card.minX, y: below + 16), size: 9, width: max(cardW, 300) + 60)
            checkBar(at: below + 70)

            // Page 2: the inside of the front, to print on the back of page 1.
            if !extended, options.inside, let inside {
                newPage()
                // Turned over on its long edge, the page's left and right swap.
                let mirrored = CGRect(x: page.width - frontRect.maxX, y: frontRect.minY, width: frontRect.width, height: frontRect.height)
                inside.draw(in: mirrored)
                cg.setStrokeColor(UIColor(white: 0.75, alpha: 1).cgColor)
                cg.setLineWidth(0.3)
                cg.setLineDash(phase: 0, lengths: [1.5, 2])
                cg.stroke(CGRect(x: page.width - card.maxX, y: card.minY, width: card.width, height: card.height))
                cg.setLineDash(phase: 0, lengths: [])
                say("The inside: print this page on the back of page 1 (double-sided, flip on the long edge). Hold the sheet to the light to check the panels line up before you cut. The dotted line is the card's outline from the other side.",
                    at: CGPoint(x: page.width - card.maxX, y: card.maxY + 16 * pt), size: 9, width: max(cardW, 300) + 60)
            }

            // The cassette labels.
            if options.labels {
                newPage()
                say("\(tape.title): cassette labels", at: CGPoint(x: card.minX, y: 14 * pt), size: 13, weight: .semibold, color: .black,
                    width: cardW + 60)
                let x = (page.width - labelSize.width) / 2
                for (i, img) in labels.enumerated() {
                    let r = CGRect(x: x, y: (34 + CGFloat(i) * (labelHeightMM + 22)) * pt, width: labelSize.width, height: labelSize.height)
                    img?.draw(in: r)
                    say("Side \(i == 0 ? "A" : "B")", at: CGPoint(x: r.minX, y: r.maxY + 3 * pt), size: 9)
                    // The label's outline to cut on, and the window to cut out (or leave).
                    let k = pt
                    let lr = CassettePaths.labelRect()
                    cg.saveGState()
                    cg.translateBy(x: r.minX - lr.minX * k, y: r.minY - lr.minY * k)
                    cg.scaleBy(x: k, y: k)
                    cg.setStrokeColor(UIColor(white: 0.35, alpha: 1).cgColor)
                    cg.setLineWidth(0.15)
                    cg.addPath(Path(roundedRect: lr, cornerRadius: 2.2).cgPath)
                    cg.strokePath()
                    cg.setLineDash(phase: 0, lengths: [0.8, 0.8])
                    cg.addPath(CassettePaths.window().cgPath)
                    cg.strokePath()
                    cg.restoreGState()
                }
                let after = (34 + 2 * (labelHeightMM + 22)) * pt
                say("Each label is 82.4 x 41.4 mm, the printed area on the face of a standard cassette. Print at 100% (Actual size) on label paper, cut on the outline, and cut out the window on the dotted line or leave it. Cassette labels vary, so measure yours and check the fit before you trim.",
                    at: CGPoint(x: x, y: after), size: 9, width: labelSize.width)
            }

            // Liner-note inserts, four to a page, the size of the front panel.
            if !notes.isEmpty {
                let gapX = 10 * pt, gapY = 10 * pt
                let gridW = notePanel.width * 2 + gapX
                for (i, text) in notes.enumerated() {
                    let slot = i % 4
                    if slot == 0 {
                        newPage()
                        say("\(tape.title): liner notes", at: CGPoint(x: (page.width - gridW) / 2, y: 14 * pt), size: 13,
                            weight: .semibold, color: .black, width: gridW)
                    }
                    let col = CGFloat(slot % 2), row = CGFloat(slot / 2)
                    let r = CGRect(x: (page.width - gridW) / 2 + col * (notePanel.width + gapX),
                                   y: 30 * pt + row * (notePanel.height + gapY),
                                   width: notePanel.width, height: notePanel.height)
                    say(notes.count > 1 ? "LINER NOTES \u{00B7} \(i + 1) OF \(notes.count)" : "LINER NOTES",
                        at: CGPoint(x: r.minX + 6 * pt, y: r.minY + 6 * pt), size: 7, weight: .heavy, color: UIColor(white: 0.35, alpha: 1),
                        width: noteBox.width)
                    NSString(string: text).draw(with: CGRect(x: r.minX + 6 * pt, y: r.minY + 14 * pt, width: noteBox.width, height: noteBox.height),
                                                options: [.usesLineFragmentOrigin], attributes: noteAttrs, context: nil)
                    cutMarks(r)
                }
            }
        }
        let url = freshFile("\(baseName(tape)) J-card.pdf")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    /// Text split into as many boxes of `size` as it needs in these attributes, whole words
    /// to a box, measured rather than guessed.
    static func paginate(_ text: String, attributes: [NSAttributedString.Key: Any], in size: CGSize) -> [String] {
        let words = text.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        guard !words.isEmpty else { return [] }
        func fits(_ from: Int, _ count: Int) -> Bool {
            let s = words[from..<(from + count)].joined(separator: " ")
            let h = NSString(string: s).boundingRect(with: CGSize(width: size.width, height: .greatestFiniteMagnitude),
                                                     options: [.usesLineFragmentOrigin], attributes: attributes, context: nil).height
            return h <= size.height
        }
        var pages: [String] = []
        var start = 0
        while start < words.count {
            let left = words.count - start
            let take: Int
            if fits(start, left) {
                take = left
            } else {
                var lo = 1, hi = left
                while lo < hi {
                    let mid = (lo + hi + 1) / 2
                    if fits(start, mid) { lo = mid } else { hi = mid - 1 }
                }
                take = lo
            }
            let page = words[start..<(start + take)].joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            if !page.isEmpty { pages.append(page) }
            start += take
        }
        return pages
    }

    // MARK: PNG artwork

    /// A high-resolution PNG of the cassette (side up, reels where the tape left them, glass
    /// with no tilt), a side's label, its spine, or a panel of its J-card. Transparent
    /// around the cassette and the labels.
    /// What a picture export draws, at its full size: the same view the export sheet
    /// previews, so the preview is the file.
    static func artwork(_ part: ArtworkPart, tape: Tape) -> (view: AnyView, size: CGSize, opaque: Bool) {
        switch part {
        case .cassette: return (AnyView(CassetteView(tape: tape, side: tape.faceUp)), CGSize(width: 1004, height: 638), false)
        case .labelA: return (AnyView(SideLabelPrint(tape: tape, side: .a)), CGSize(width: 824, height: 414), false)
        case .labelB: return (AnyView(SideLabelPrint(tape: tape, side: .b)), CGSize(width: 824, height: 414), false)
        case .spine: return (AnyView(SpineCard(tape: tape, width: 1016, height: 127)), CGSize(width: 1016, height: 127), true)
        case .jcard: return (AnyView(JCardFrontPrint(tape: tape)), CGSize(width: 635, height: 1016), true)
        case .inside: return (AnyView(JCardInsidePrint(tape: tape)), CGSize(width: 635, height: 1016), true)
        case .back: return (AnyView(JCardFlapPrint(tape: tape)), CGSize(width: 254, height: 1016), true)
        }
    }

    static func artworkPNG(_ tape: Tape, part: ArtworkPart, library: TapeLibrary, deck: DeckController) -> URL? {
        func picture<V: View>(_ view: V, _ size: CGSize, opaque: Bool) -> UIImage? {
            let r = ImageRenderer(content: view.frame(width: size.width, height: size.height)
                .environment(library).environment(deck).environment(MotionLight()))
            r.scale = 3
            r.isOpaque = opaque
            return r.uiImage
        }
        let art = artwork(part, tape: tape)
        let image = picture(art.view, art.size, opaque: art.opaque)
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

/// One side's label as printed to stick on a real cassette: the label alone, the size of
/// the label area, the window left clear.
struct SideLabelPrint: View {
    let tape: Tape
    let side: Side
    @Environment(TapeLibrary.self) var library

    var body: some View {
        let lr = CassettePaths.labelRect()
        let shown = tape.dressed(for: side).label
        GeometryReader { geo in
            let k = geo.size.width / lr.width
            CassetteShell(tape: tape, side: side, artwork: library.artwork(for: tape),
                          photo: shown == .photo ? library.originalImage(for: tape, "Medium") : nil,
                          labelArt: shown == .original ? library.originalImage(for: tape, "Label") : nil,
                          palette: library.palette(for: tape), labelOnly: true)
                .frame(width: CassetteGeometry.width * k, height: CassetteGeometry.height * k)
                .offset(x: -lr.minX * k, y: -lr.minY * k)
        }
        .clipped()
    }
}

/// The printed J-card's paper, ink and accent: a Studio family's, a shop-bought tape's
/// album colours, or blank card stock, with the tape's own lettering and accent colours
/// (Studio) in their place where it has them.
struct PrintColours {
    let paper: Color
    let ink: Color
    let accent: Color

    init(_ tape: Tape, palette: TapePalette? = nil) {
        let family = tape.jcard ?? tape.label.studioFamily
        let base: (Color, Color, Color)
        if let family {
            base = (family.paper, family.ink, family.accent)
        } else if tape.label.isPrinted, let palette {
            base = (palette.background, palette.ink, palette.accent)
        } else {
            let accent = tape.shell.isLight || tape.shell == .black || tape.shell == .smoke
                ? Color(hex: 0xC8452B) : tape.shell.color
            base = (Color(hex: 0xF4F1EA), Color(hex: 0x23262D), accent)
        }
        paper = base.0
        ink = Color(hexString: tape.look?.lettering) ?? base.1
        accent = Color(hexString: tape.look?.jcardAccent) ?? base.2
    }
}

/// The J-card's back panel: the flap behind the tape. Both sides' songs with each side's
/// total, or the details first, or just the totals, then whatever details are filled in
/// (recorded, year and label name, catalogue number). Empty details print nothing.
struct JCardFlapPrint: View {
    let tape: Tape

    var body: some View {
        let c = PrintColours(tape)
        let layout = tape.look?.backLayout ?? .songs
        let details = tape.look?.backDetails ?? []
        let listed = layout == .simple ? 0 : tape.allTracks.count
        // Lines to fit: each side's heading, name and songs, the details and the length.
        let names: Int = [Side.a, .b].filter { tape.look?.sideTitle($0) != nil }.count
        let headed: Int = layout == .detailsFirst ? 3 : 0
        let lineCount: Int = listed + 4 + names + details.count + headed
        let lines = CGFloat(max(1, lineCount))
        let size: CGFloat = max(8, min(15, 900 / lines))
        // What fits at that size; past it, the last line says how many more.
        let fixedLines = CGFloat(6 + names + details.count)
        let free: CGFloat = 960 - fixedLines * size * 1.4
        let room = Int(free / (size * 1.35))
        VStack(alignment: .leading, spacing: size * 0.3) {
            if layout == .detailsFirst {
                Text(tape.title)
                    .font(JCardType.title(size * 1.3))
                    .tracking(JCardType.titleTracking(size * 1.3))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if !tape.artist.isEmpty {
                    Text(tape.artist.uppercased())
                        .font(JCardType.artist(size * 0.72))
                        .tracking(JCardType.artistTracking(size * 0.72))
                        .lineLimit(1)
                        .opacity(0.7)
                }
                detailLines(details, size: size, accent: c.accent)
                    .padding(.bottom, size * 0.5)
            }
            ForEach([Side.a, .b], id: \.self) { side in
                if side == .b { JCardRule(ink: c.ink).padding(.vertical, size * 0.35) }
                sideBlock(side, size: size, accent: c.accent, room: max(1, room / 2), layout: layout)
            }
            Spacer(minLength: 0)
            if layout != .detailsFirst {
                detailLines(details, size: size, accent: c.accent)
            }
            JCardRule(ink: c.ink)
            Text(tape.lengthName)
                .font(JCardType.figure(size * 0.9))
                .opacity(0.6)
        }
        .foregroundStyle(c.ink)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(c.paper)
    }

    @ViewBuilder private func sideBlock(_ side: Side, size: CGFloat, accent: Color, room: Int, layout: BackPanelLayout) -> some View {
        let tracks = tape.tracks(side)
        VStack(alignment: .leading, spacing: size * 0.3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("SIDE \(side.letter)")
                    .font(JCardType.label(size * 0.85))
                    .tracking(JCardType.labelTracking(size * 0.85))
                    .foregroundStyle(accent)
                Spacer(minLength: 2)
                Text(tape.musicLength(side).mmss)
                    .font(JCardType.figure(size * 0.8))
                    .opacity(0.55)
            }
            if let name = tape.look?.sideTitle(side) {
                Text(name).font(JCardType.title(size)).lineLimit(1)
            }
            if layout == .simple {
                Text(tracks.count == 1 ? "1 song" : "\(tracks.count) songs")
                    .font(JCardType.song(size))
                    .opacity(0.75)
            } else {
                let shown = tracks.count > room ? max(0, room - 1) : tracks.count
                ForEach(Array(tracks.prefix(shown).enumerated()), id: \.element.id) { i, t in
                    HStack(alignment: .firstTextBaseline, spacing: size * 0.35) {
                        Text(String(format: "%02d", i + 1))
                            .font(JCardType.figure(size * 0.72))
                            .opacity(0.45)
                        Text(t.title)
                            .font(JCardType.song(size))
                            .lineLimit(1)
                    }
                }
                if shown < tracks.count {
                    Text("and \(tracks.count - shown) more")
                        .font(JCardType.note(size * 0.9))
                        .opacity(0.65)
                }
            }
        }
    }

    @ViewBuilder private func detailLines(_ details: [String], size: CGFloat, accent: Color) -> some View {
        if !details.isEmpty {
            VStack(alignment: .leading, spacing: size * 0.2) {
                JCardAccentRule(accent: accent.opacity(0.8), width: size * 2.2)
                ForEach(details, id: \.self) { d in
                    Text(d)
                        .font(JCardType.song(size * 0.85))
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .opacity(0.8)
                }
            }
        }
    }
}

/// The inside of the J-card as printed (on the back of the front panel, or on the
/// fold-out panel): the title, each side's name, line and songs, and the dedication.
/// Sized to fit the panel: long lists keep a readable size and end with how many more.
struct JCardInsidePrint: View {
    let tape: Tape
    @Environment(TapeLibrary.self) var library

    var body: some View {
        let c = PrintColours(tape, palette: library.palette(for: tape))
        let dedication = tape.look?.dedication?.trimmingCharacters(in: .whitespacesAndNewlines)
        let hasDedication = !(dedication ?? "").isEmpty
        let named = [Side.a, .b].filter { tape.look?.sideTitle($0) != nil }.count
        let noted = [Side.a, .b].filter { tape.look?.sideNote($0) != nil }.count
        let extra = named + noted * 2
        let message: Int = hasDedication ? 4 : 0
        let lineCount: Int = tape.allTracks.count + 8 + extra + message
        let lines = CGFloat(max(1, lineCount))
        let size: CGFloat = max(13, min(24, 860 / lines))
        let fixedLines = CGFloat(8 + extra + message)
        let free: CGFloat = 880 - fixedLines * size * 1.3
        let room = Int(free / (size * 1.45))
        VStack(alignment: .leading, spacing: size * 0.35) {
            Text(tape.title)
                .font(JCardType.title(44))
                .tracking(JCardType.titleTracking(44))
                .lineLimit(2)
                .minimumScaleFactor(0.6)
            if !tape.artist.isEmpty {
                Text(tape.artist.uppercased())
                    .font(JCardType.artist(18))
                    .tracking(JCardType.artistTracking(18))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .opacity(0.7)
            }
            JCardAccentRule(accent: c.accent, width: 56).padding(.vertical, 8)
            ForEach([Side.a, .b], id: \.self) { side in
                sideBlock(side, size: size, c: c, room: max(1, room / 2))
                    .padding(.bottom, size * 0.4)
            }
            Spacer(minLength: 0)
            if let dedication, hasDedication {
                JCardRule(ink: c.ink)
                Text(dedication)
                    .font(JCardType.note(max(16, size)))
                    .lineLimit(4)
                    .minimumScaleFactor(0.8)
                    .opacity(0.85)
            }
        }
        .foregroundStyle(c.ink)
        .padding(.horizontal, 40)
        .padding(.vertical, 44)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(c.paper)
    }

    private func sideBlock(_ side: Side, size: CGFloat, c: PrintColours, room: Int) -> some View {
        let tracks = tape.tracks(side)
        let shown = tracks.count > room ? max(0, room - 1) : tracks.count
        return VStack(alignment: .leading, spacing: size * 0.25) {
            HStack(alignment: .firstTextBaseline) {
                Text("SIDE \(side.letter)")
                    .font(JCardType.label(size * 0.72))
                    .tracking(JCardType.labelTracking(size * 0.72))
                    .foregroundStyle(c.accent)
                Spacer()
                Text(tape.musicLength(side).mmss)
                    .font(JCardType.figure(size * 0.7))
                    .opacity(0.55)
            }
            if let name = tape.look?.sideTitle(side) {
                Text(name).font(JCardType.title(size * 1.1)).lineLimit(1).minimumScaleFactor(0.8)
            }
            if let note = tape.look?.sideNote(side) {
                Text(note).font(JCardType.note(size * 0.8)).lineLimit(2).opacity(0.65)
            }
            if tracks.isEmpty {
                Text("Blank").font(JCardType.song(size)).opacity(0.45)
            }
            ForEach(Array(tracks.prefix(shown).enumerated()), id: \.element.id) { i, t in
                HStack(alignment: .firstTextBaseline, spacing: size * 0.4) {
                    Text(String(format: "%02d", i + 1))
                        .font(JCardType.figure(size * 0.7))
                        .opacity(0.45)
                    Text(t.title)
                        .font(JCardType.song(size))
                        .lineLimit(1)
                    Spacer(minLength: size * 0.5)
                    Text(t.duration.mmss)
                        .fixedSize()
                        .font(JCardType.figure(size * 0.7))
                        .opacity(0.55)
                }
            }
            if shown < tracks.count {
                Text("and \(tracks.count - shown) more")
                    .font(JCardType.note(size * 0.85))
                    .opacity(0.65)
            }
        }
    }
}

/// The sheet behind each export: what it makes, the choices it has, a button that makes
/// it, and progress (with Cancel) for the video.
struct StudioExportSheet: View {
    let kind: StudioExportKind
    /// The tape as it may be exported (`Tape.forExport`).
    let tape: Tape
    /// Its cover came with the music and has been left off.
    var coverLeftOut = false
    let close: () -> Void
    @Environment(TapeLibrary.self) private var library
    @Environment(DeckController.self) private var deck
    @State private var part: ArtworkPart = .cassette
    @State private var seconds = 6
    @State private var printInside = true
    @State private var printLabels = true
    @State private var printNotes = true
    @State private var working = false
    @State private var progress: Double = 0
    @State private var cancelRequested = false
    /// How the export went, in place: done, cancelled, or what went wrong and what to do.
    @State private var outcome: StatusRow.Status?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label(kind.title, systemImage: kind.symbol).font(ChromeType.section)
                    Text(detail).font(ChromeType.secondary).foregroundStyle(.secondary)
                } footer: {
                    if coverLeftOut {
                        Text("Covers from Apple Music, your library and podcasts stay in Spindle, so this uses the tape's own design. To print a cover, choose your own photo or a Spindle cover in the tape editor.")
                    }
                }
                if kind == .artwork {
                    Section {
                        preview
                    } header: {
                        Text("What you'll get")
                    }
                }
                switch kind {
                case .jcardPDF:
                    Section {
                        LabeledContent("Card", value: (tape.look?.jcardFormat ?? .standard) == .extended ? "Fold-out, 4 panels" : "Standard, 3 panels")
                        if (tape.look?.jcardFormat ?? .standard) == .standard {
                            Toggle("The inside, for double-sided printing", isOn: $printInside)
                        }
                        Toggle("Side A and side B labels", isOn: $printLabels)
                        if !(tape.linerNotes ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Toggle("Liner notes inserts", isOn: $printNotes)
                        }
                    } footer: {
                        Text("Choose a standard or fold-out card in the tape editor, under Cover and packaging.")
                    }
                case .artwork:
                    Picker("Picture", selection: $part) {
                        ForEach(ArtworkPart.allCases) { Text($0.title).tag($0) }
                    }
                case .loopVideo:
                    Stepper("Length: \(seconds) seconds", value: $seconds, in: 5...10)
                        .disabled(working)
                }
                Section {
                    if working, kind == .loopVideo {
                        StatusRow(state: .working("Making the video…", progress: progress),
                                  cancel: { cancelRequested = true })
                    } else {
                        ActionButton(title: "Export and share", symbol: ChromeSymbol.share, kind: .primary, busy: working) {
                            Task { @MainActor in await make() }
                        }
                        .listRowInsets(EdgeInsets(top: ChromeSpace.s, leading: ChromeSpace.l, bottom: ChromeSpace.s, trailing: ChromeSpace.l))
                        if let outcome {
                            StatusRow(state: outcome, retry: outcomeCanRetry ? retryExport : nil)
                        }
                    }
                }
            }
            .navigationTitle(tape.title)
            .navigationBarTitleDisplayMode(.inline)
            .sheetBottom {
                cancelRequested = true
                close()
            }
        }
    }

    /// The picture as it will be exported, scaled down to fit the sheet.
    private var preview: some View {
        let art = StudioExports.artwork(part, tape: tape)
        return GeometryReader { geo in
            let scale = min(geo.size.width / art.size.width, geo.size.height / art.size.height)
            art.view
                .frame(width: art.size.width, height: art.size.height)
                .scaleEffect(scale)
                .frame(width: geo.size.width, height: geo.size.height)
                .environment(library).environment(deck).environment(MotionLight())
                .allowsHitTesting(false)
        }
        .frame(height: 180)
        .accessibilityLabel("Preview of the \(part.title.lowercased())")
    }

    private func retryExport() {
        Task { @MainActor in await make() }
    }

    private var outcomeCanRetry: Bool {
        if case .problem = outcome { return true }
        return false
    }

    private var detail: String {
        switch kind {
        case .jcardPDF:
            "A PDF at real size, ready to print on A4 or US Letter at 100%: the J-card's front, spine and back panel with cut and fold marks, and as you choose below, its inside, the two cassette labels and liner-note inserts."
        case .artwork:
            "A high-resolution PNG of the cassette, a side's label, its spine or a panel of its J-card, as Spindle draws them."
        case .loopVideo:
            "A short, silent MP4 of the cassette with its reels turning, made to loop smoothly."
        }
    }

    private func make() async {
        guard !working else { return }
        working = true
        cancelRequested = false
        outcome = nil
        progress = 0
        defer { working = false }
        StudioExports.clearFolder()
        // Let the button's spinner show before the rendering starts.
        await Task.yield()
        let host = StudioExports.topController()
        switch kind {
        case .jcardPDF:
            let options = StudioExports.PrintOptions(inside: printInside, labels: printLabels, notes: printNotes)
            guard let url = StudioExports.jcardPDF(tape, library: library, options: options) else {
                outcome = .problem("The J-card couldn't be made", remedy: "Nothing was saved. Try again.")
                return
            }
            StudioExports.share([url], from: host)
        case .artwork:
            guard let url = StudioExports.artworkPNG(tape, part: part, library: library, deck: deck) else {
                outcome = .problem("The picture couldn't be made", remedy: "Nothing was saved. Try again.")
                return
            }
            StudioExports.share([url], from: host)
        case .loopVideo:
            do {
                let url = try await StudioExports.loopVideo(tape, seconds: seconds, library: library, deck: deck,
                                                            progress: { progress = $0 }, cancelled: { cancelRequested })
                StudioExports.share([url], from: host)
            } catch is CancellationError {
                outcome = .info("Cancelled. Nothing was saved.")
                StudioExports.clearFolder()
            } catch {
                outcome = .problem("The video couldn't be made on this iPhone just now", remedy: "Close other apps, or try a shorter length.")
                StudioExports.clearFolder()
            }
        }
    }
}
