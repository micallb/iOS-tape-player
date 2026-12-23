import ImageIO
import SwiftUI
import UIKit

/// Crop a photo to the square a cover is: drag to move it, pinch to zoom, then Use. The
/// whole photo is kept with the tape, so the crop can be changed again later.
struct CoverCropper: View {
    let image: UIImage
    let onUse: (UIImage) -> Void
    let onCancel: () -> Void

    @State private var zoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @GestureState private var pinch: CGFloat = 1
    @GestureState private var drag: CGSize = .zero
    /// The square's side on screen, which the offset is measured against.
    @State private var frameSide: CGFloat = 300

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                // The square leaves room under it for the zoom row and the hint, so they
                // are never cut off by the sheet (MB, 1.29.91, on the open Duo).
                let controls: CGFloat = ChromeMetrics.hit + 72
                let side = max(120, min(geo.size.width - 32, geo.size.height - controls - 32))
                VStack(spacing: 16) {
                    Spacer(minLength: 0)
                    cropFrame(side: side)
                        .onAppear { frameSide = side }
                        .onChange(of: side) { _, v in frameSide = v }
                    // Zoom and Reset together, the same controls as the tape designer's canvas.
                    HStack(spacing: ChromeSpace.m) {
                        Image(systemName: "minus.magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                        Slider(value: $zoom, in: 1...4)
                            .accessibilityLabel("Zoom")
                            .accessibilityValue("\(Int((zoom * 100).rounded())) percent")
                        Image(systemName: "plus.magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                        IconButton(symbol: ChromeSymbol.reset, label: "Reset") {
                            zoom = 1
                            offset = .zero
                        }
                        .disabled(zoom == 1 && offset == .zero)
                    }
                    .padding(.horizontal, ChromeSpace.xl)
                    Text("Drag to move the photo and pinch or slide to zoom. The square is the cover.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle("Crop the cover")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { onCancel() } }
                ToolbarItem(placement: .confirmationAction) { Button("Use") { onUse(cropped()) }.fontWeight(.semibold) }
            }
        }
    }

    /// The photo in its square frame, filling it at zoom 1.
    private func cropFrame(side: CGFloat) -> some View {
        let fill = fillScale(side)
        let z = clampZoom(zoom * pinch)
        let shown = CGSize(width: image.size.width * fill * z, height: image.size.height * fill * z)
        let o = clamp(CGSize(width: offset.width + drag.width, height: offset.height + drag.height), shown: shown, side: side)
        return Image(uiImage: image)
            .resizable()
            .frame(width: shown.width, height: shown.height)
            .offset(o)
            .frame(width: side, height: side)
            .clipped()
            .overlay(Rectangle().strokeBorder(.white.opacity(0.85), lineWidth: 1.5))
            .contentShape(Rectangle())
            .gesture(
                DragGesture()
                    .updating($drag) { v, state, _ in state = v.translation }
                    .onEnded { v in
                        offset = clamp(CGSize(width: offset.width + v.translation.width, height: offset.height + v.translation.height),
                                       shown: shown, side: side)
                    }
                    .simultaneously(with:
                        MagnifyGesture()
                            .updating($pinch) { v, state, _ in state = v.magnification }
                            .onEnded { v in zoom = clampZoom(zoom * v.magnification) }
                    )
            )
            .onChange(of: zoom) { _, _ in
                let s = CGSize(width: image.size.width * fill * zoom, height: image.size.height * fill * zoom)
                offset = clamp(offset, shown: s, side: side)
            }
            .accessibilityLabel("Cover crop")
            .accessibilityHint("Drag to move the photo, pinch to zoom.")
    }

    private func fillScale(_ side: CGFloat) -> CGFloat {
        side / max(1, min(image.size.width, image.size.height))
    }

    private func clampZoom(_ z: CGFloat) -> CGFloat { min(4, max(1, z)) }

    /// Keep the square covered: the photo can't be moved past its own edges.
    private func clamp(_ o: CGSize, shown: CGSize, side: CGFloat) -> CGSize {
        let mx = max(0, (shown.width - side) / 2), my = max(0, (shown.height - side) / 2)
        return CGSize(width: min(mx, max(-mx, o.width)), height: min(my, max(-my, o.height)))
    }

    /// A photo at most `maxPixels` on its long side, the right way up, decoded away from
    /// the main thread: a 48-megapixel photo never sits whole in memory.
    static func downsampled(_ data: Data, maxPixels: Int = 2400) async -> UIImage? {
        await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let src = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary) else { return nil }
            return UIImage(cgImage: cg)
        }.value
    }

    /// The square as it is framed, at up to 1200 pixels.
    private func cropped() -> UIImage {
        let img = image
        let short = max(1, min(img.size.width, img.size.height))
        // On screen the photo is drawn at `fill * zoom` points for each of its own, moved
        // by the offset: the square's centre and side, back in the photo's points.
        let scale = max(0.0001, (frameSide / short) * zoom)
        let edge = short / zoom
        let cx = img.size.width / 2 - offset.width / scale
        let cy = img.size.height / 2 - offset.height / scale
        let rect = CGRect(x: cx - edge / 2, y: cy - edge / 2, width: edge, height: edge)
            .intersection(CGRect(origin: .zero, size: img.size))
        guard rect.width > 1, rect.height > 1 else { return img }
        let outSide = min(1200, rect.width * img.scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: outSide, height: outSide), format: format).image { _ in
            let s = outSide / rect.width
            img.draw(in: CGRect(x: -rect.minX * s, y: -rect.minY * s, width: img.size.width * s, height: img.size.height * s))
        }
    }
}
