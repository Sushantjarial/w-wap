import SwiftUI
import UniformTypeIdentifiers
import WWapCore

/// Live preview of the wallpaper at the main screen's shape. Drag the text to move it;
/// drop an image on it to use as the background.
struct PreviewCanvas: View {
    @EnvironmentObject var model: AppModel
    let width: CGFloat

    @State private var dragOffset: CGSize?
    @State private var hovering = false
    @State private var dropTargeted = false
    @State private var rendered = Rendered()
    @State private var lastKey: Key?

    /// Everything the preview image depends on.
    private struct Key: Equatable {
        var content: WallpaperContent
        var caption: String?
        var design: WallpaperDesign
        var pixels: CGSize
    }

    private struct Rendered {
        var image: CGImage?
        var block: CGRect?   // in view points, top-left origin
    }

    private var screenSize: CGSize { NSScreen.main?.frame.size ?? CGSize(width: 1512, height: 982) }

    private func render(_ key: Key) {
        let (image, layout) = WallpaperRenderer.renderWithLayout(content: key.content, caption: key.caption,
                                                                 design: key.design, pixelSize: key.pixels)
        rendered = Rendered(image: image, block: layout.map {
            CGRect(x: $0.block.minX / 2, y: $0.block.minY / 2, width: $0.block.width / 2, height: $0.block.height / 2)
        })
        lastKey = key
    }

    var body: some View {
        let height = (width * screenSize.height / screenSize.width).rounded()
        let size = CGSize(width: width, height: height)
        let settings = model.settings
        let caption = settings.caption.isEmpty ? nil : settings.caption
        // Render at 2x. Fonts scale with height, so this matches the real wallpaper's layout.
        let pixels = CGSize(width: width * 2, height: height * 2)
        let key = Key(content: model.content, caption: caption, design: settings.design, pixels: pixels)
        let image = rendered.image
        let block = rendered.block

        ZStack(alignment: .topLeading) {
            if let image {
                Image(decorative: image, scale: 2).resizable()
            } else {
                Color.black
            }

            if let block, hovering || dragOffset != nil {
                Rectangle()
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    .foregroundColor(.accentColor)
                    .frame(width: block.width + 8, height: block.height + 8)
                    .offset(x: block.minX - 4, y: block.minY - 4)
                    .allowsHitTesting(false)
            }

            if dropTargeted {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color.accentColor, lineWidth: 3)
                    .overlay(Text("Drop to use as background").font(.headline).padding(8)
                        .background(.regularMaterial, in: Capsule()))
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.3)))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .task(id: key) {
            // Typing waits for a short pause before redrawing so keystrokes stay snappy;
            // style and position changes (like dragging the text) redraw right away.
            if let lastKey, lastKey.content != key.content || lastKey.caption != key.caption {
                try? await Task.sleep(nanoseconds: 150_000_000)
                if Task.isCancelled { return }
            }
            render(key)
        }
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { value in
                    // Keep the grab point under the cursor instead of snapping the center to it.
                    if dragOffset == nil {
                        if let block, block.insetBy(dx: -12, dy: -12).contains(value.startLocation) {
                            dragOffset = CGSize(width: value.startLocation.x - block.midX, height: value.startLocation.y - block.midY)
                        } else {
                            dragOffset = .zero
                        }
                    }
                    let offset = dragOffset ?? .zero
                    let x = (value.location.x - offset.width) / size.width
                    let y = (value.location.y - offset.height) / size.height
                    model.settings.design.placement.x = min(max(x, 0), 1)
                    model.settings.design.placement.y = min(max(y, 0), 1)
                }
                .onEnded { _ in dragOffset = nil }
        )
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in model.importBackground(from: url) }
            }
            return true
        }
    }
}
