import SwiftUI
import WWapCore

/// Placement, theme, font and background controls under the preview.
struct StylePanel: View {
    @EnvironmentObject var model: AppModel

    private var design: Binding<WallpaperDesign> { $model.settings.design }
    private var style: Binding<WallpaperStyle> { $model.settings.design.style }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PlacementSection()

            Section2(title: "Theme") { ThemeGrid() }

            Section2(title: "Text") {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                    GridRow {
                        Text("Font")
                        Picker("", selection: style.design) {
                            ForEach(FontDesign.allCases) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented).labelsHidden()
                    }
                    GridRow {
                        Text("Weight")
                        HStack {
                            Picker("", selection: style.weight) {
                                ForEach(FontWeightChoice.allCases) { Text($0.rawValue).tag($0) }
                            }
                            .labelsHidden().frame(width: 120)
                            Toggle("Italic", isOn: style.italic).toggleStyle(.checkbox)
                            Toggle("Shadow", isOn: style.shadow).toggleStyle(.checkbox)
                        }
                    }
                    GridRow {
                        Text("Align")
                        Picker("", selection: style.align) {
                            Image(systemName: "text.alignleft").tag(TextAlign.left)
                            Image(systemName: "text.aligncenter").tag(TextAlign.center)
                            Image(systemName: "text.alignright").tag(TextAlign.right)
                        }
                        .pickerStyle(.segmented).labelsHidden().frame(width: 140)
                    }
                    GridRow {
                        Text("Color")
                        ColorPicker("", selection: colorBinding(\.style.textColor), supportsOpacity: false).labelsHidden()
                    }
                }
            }

            Section2(title: "Background") { BackgroundSection() }
        }
    }

    private func colorBinding(_ keyPath: WritableKeyPath<WallpaperDesign, RGBA>) -> Binding<Color> {
        Binding(
            get: { Color(nsColor: model.settings.design[keyPath: keyPath].nsColor) },
            set: { model.settings.design[keyPath: keyPath] = RGBA(nsColor: NSColor($0)) }
        )
    }
}

private struct Section2<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            content
        }
    }
}

private struct PlacementSection: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Position").font(.headline)
                PositionGrid()
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Size").font(.headline)
                LabeledSlider(label: "Text size", value: $model.settings.design.style.fontSize, range: 16...200, step: 1) {
                    "\(Int($0))"
                }
                LabeledSlider(label: "Text width", value: $model.settings.design.placement.width, range: 0.2...0.9, step: 0.01) {
                    "\(Int(($0 * 100).rounded()))%"
                }
                Text("Drag the text on the preview to move it anywhere.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// 3×3 grid of buttons that snap the text to a corner, an edge or the center.
private struct PositionGrid: View {
    @EnvironmentObject var model: AppModel
    private let stops: [Double] = [0, 0.5, 1]

    var body: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(stops, id: \.self) { y in
                GridRow {
                    ForEach(stops, id: \.self) { x in
                        let active = isActive(x: x, y: y)
                        Button { model.place(x: x, y: y) } label: {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(active ? Color.accentColor : Color.secondary.opacity(0.25))
                                .frame(width: 22, height: 16)
                        }
                        .buttonStyle(.plain)
                        .help(label(x: x, y: y))
                    }
                }
            }
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
    }

    private func isActive(x: Double, y: Double) -> Bool {
        let p = model.settings.design.placement
        return abs(p.x - x) < 0.01 && abs(p.y - y) < 0.01
    }

    private func label(x: Double, y: Double) -> String {
        let v = ["Top", "Middle", "Bottom"][Int(y * 2)]
        let h = ["left", "center", "right"][Int(x * 2)]
        return v == "Middle" && h == "center" ? "Center" : "\(v) \(h)"
    }
}

private struct LabeledSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String

    var body: some View {
        HStack {
            Text(label).frame(width: 74, alignment: .leading)
            Slider(value: $value, in: range, step: step)
            Text(format(value)).monospacedDigit().frame(width: 40, alignment: .trailing)
        }
    }
}

private struct ThemeGrid: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 10)], alignment: .leading, spacing: 10) {
            ForEach(StylePreset.all) { preset in
                let selected = !model.settings.design.useImage && model.settings.design.style.matchesTheme(preset.style)
                Button { model.applyTheme(preset) } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6)
                                .fill(LinearGradient(
                                    colors: [Color(nsColor: preset.style.backgroundTop.nsColor),
                                             Color(nsColor: (preset.style.useGradient ? preset.style.backgroundBottom : preset.style.backgroundTop).nsColor)],
                                    startPoint: .top, endPoint: .bottom))
                            Text("Aa")
                                .font(Font(preset.style.font(size: 17) as CTFont))
                                .foregroundColor(Color(nsColor: preset.style.textColor.nsColor))
                        }
                        .frame(height: 42)
                        .overlay(RoundedRectangle(cornerRadius: 6)
                            .stroke(selected ? Color.accentColor : Color.secondary.opacity(0.35), lineWidth: selected ? 2.5 : 1))
                        Text(preset.name).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct BackgroundSection: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let design = model.settings.design
        VStack(alignment: .leading, spacing: 10) {
            Picker("", selection: $model.settings.design.useImage) {
                Text("Colors").tag(false)
                Text("Photo").tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 200)
            .disabled(design.image == nil && !design.useImage)

            if design.useImage, let image = design.image {
                HStack(alignment: .top, spacing: 14) {
                    Thumbnail(path: image.path)
                    VStack(alignment: .leading, spacing: 8) {
                        LabeledSlider(label: "Darken", value: imageBinding(\.dim), range: 0...0.85, step: 0.01) {
                            "\(Int(($0 * 100).rounded()))%"
                        }
                        LabeledSlider(label: "Blur", value: imageBinding(\.blur), range: 0...40, step: 1) {
                            "\(Int($0))"
                        }
                        HStack {
                            Button("Change photo…") { model.chooseBackgroundImage() }
                            Button("Remove", role: .destructive) { model.removeBackgroundImage() }
                        }
                    }
                }
            } else {
                HStack(spacing: 14) {
                    Toggle("Gradient", isOn: $model.settings.design.style.useGradient).toggleStyle(.checkbox)
                    ColorPicker(design.style.useGradient ? "Top" : "Color",
                                selection: colorBinding(\.backgroundTop), supportsOpacity: false)
                    if design.style.useGradient {
                        ColorPicker("Bottom", selection: colorBinding(\.backgroundBottom), supportsOpacity: false)
                    }
                    Spacer()
                    Button(design.image == nil ? "Use a photo…" : "Change photo…") { model.chooseBackgroundImage() }
                }
                Text("You can also drop an image onto the preview.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func imageBinding(_ keyPath: WritableKeyPath<BackgroundImage, Double>) -> Binding<Double> {
        Binding(
            get: { model.settings.design.image?[keyPath: keyPath] ?? 0 },
            set: { model.settings.design.image?[keyPath: keyPath] = $0 }
        )
    }

    private func colorBinding(_ keyPath: WritableKeyPath<WallpaperStyle, RGBA>) -> Binding<Color> {
        Binding(
            get: { Color(nsColor: model.settings.design.style[keyPath: keyPath].nsColor) },
            set: { model.settings.design.style[keyPath: keyPath] = RGBA(nsColor: NSColor($0)) }
        )
    }
}

private struct Thumbnail: View {
    let path: String

    var body: some View {
        Group {
            if let image = NSImage(contentsOfFile: path) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                Color.secondary.opacity(0.2).overlay(Image(systemName: "photo"))
            }
        }
        .frame(width: 96, height: 62)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}
