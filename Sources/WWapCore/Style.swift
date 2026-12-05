import AppKit

public struct RGBA: Codable, Equatable, Hashable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var a: Double

    public init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    public init(hex: UInt32, alpha: Double = 1) {
        self.init(
            Double((hex >> 16) & 0xFF) / 255,
            Double((hex >> 8) & 0xFF) / 255,
            Double(hex & 0xFF) / 255,
            alpha
        )
    }

    public init(nsColor: NSColor) {
        let c = nsColor.usingColorSpace(.sRGB) ?? .black
        self.init(Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent), Double(c.alphaComponent))
    }

    public var nsColor: NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: a) }
    public var cgColor: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }

    public func withAlpha(_ alpha: Double) -> RGBA { RGBA(r, g, b, alpha) }
}

public enum FontDesign: String, Codable, CaseIterable, Identifiable {
    case system = "Sans"
    case serif = "Serif"
    case rounded = "Rounded"
    case mono = "Mono"

    public var id: String { rawValue }

    var systemDesign: NSFontDescriptor.SystemDesign {
        switch self {
        case .system: return .default
        case .serif: return .serif
        case .rounded: return .rounded
        case .mono: return .monospaced
        }
    }
}

public enum FontWeightChoice: String, Codable, CaseIterable, Identifiable {
    case light = "Light"
    case regular = "Regular"
    case medium = "Medium"
    case semibold = "Semibold"
    case bold = "Bold"
    case heavy = "Heavy"

    public var id: String { rawValue }

    var nsWeight: NSFont.Weight {
        switch self {
        case .light: return .light
        case .regular: return .regular
        case .medium: return .medium
        case .semibold: return .semibold
        case .bold: return .bold
        case .heavy: return .heavy
        }
    }
}

public enum TextAlign: String, Codable, CaseIterable, Identifiable {
    case left = "Left"
    case center = "Center"
    case right = "Right"

    public var id: String { rawValue }

    public var nsAlignment: NSTextAlignment {
        switch self {
        case .left: return .left
        case .center: return .center
        case .right: return .right
        }
    }
}

/// How the text looks: font, colors, and the plain-color background.
public struct WallpaperStyle: Codable, Equatable {
    public var design: FontDesign
    public var weight: FontWeightChoice
    public var italic: Bool
    public var align: TextAlign
    public var textColor: RGBA
    public var backgroundTop: RGBA
    public var backgroundBottom: RGBA
    public var useGradient: Bool
    /// Font size in points on a 1080px-tall screen. Shrinks automatically if the text wouldn't fit.
    public var fontSize: Double
    public var shadow: Bool

    public init(
        design: FontDesign = .system,
        weight: FontWeightChoice = .semibold,
        italic: Bool = false,
        align: TextAlign = .center,
        textColor: RGBA,
        backgroundTop: RGBA,
        backgroundBottom: RGBA,
        useGradient: Bool = true,
        fontSize: Double = 64,
        shadow: Bool = false
    ) {
        self.design = design
        self.weight = weight
        self.italic = italic
        self.align = align
        self.textColor = textColor
        self.backgroundTop = backgroundTop
        self.backgroundBottom = backgroundBottom
        self.useGradient = useGradient
        self.fontSize = fontSize
        self.shadow = shadow
    }

    public func font(size: CGFloat) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight.nsWeight)
        var descriptor = base.fontDescriptor.withDesign(design.systemDesign) ?? base.fontDescriptor
        if italic {
            descriptor = descriptor.withSymbolicTraits(.italic)
        }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    /// Applies a theme's look but keeps the user's size, alignment and shadow choice.
    public func applyingTheme(_ theme: WallpaperStyle) -> WallpaperStyle {
        var s = theme
        s.fontSize = fontSize
        s.align = align
        s.shadow = shadow
        return s
    }

    public func matchesTheme(_ theme: WallpaperStyle) -> Bool {
        applyingTheme(theme) == self
    }

    public static let `default` = StylePreset.all[0].style
}

/// Where the text block sits. x/y are the block's center as a fraction of the screen
/// (0,0 is top-left). The renderer keeps the block inside the screen's margins.
public struct TextPlacement: Codable, Equatable {
    public var x: Double
    public var y: Double
    /// Width of the text block as a fraction of the screen width.
    public var width: Double

    public init(x: Double = 0.5, y: Double = 0.5, width: Double = 0.7) {
        self.x = x
        self.y = y
        self.width = width
    }
}

public struct BackgroundImage: Codable, Equatable {
    public var path: String
    /// 0...1, how much to darken the photo so text stays readable.
    public var dim: Double
    /// Blur radius in points on a 1080px-tall screen.
    public var blur: Double

    public init(path: String, dim: Double = 0.3, blur: Double = 0) {
        self.path = path
        self.dim = dim
        self.blur = blur
    }
}

/// Everything needed to draw a wallpaper apart from the text itself.
public struct WallpaperDesign: Codable, Equatable {
    public var style: WallpaperStyle
    public var placement: TextPlacement
    public var image: BackgroundImage?
    public var useImage: Bool

    public init(style: WallpaperStyle = .default, placement: TextPlacement = TextPlacement(), image: BackgroundImage? = nil, useImage: Bool = false) {
        self.style = style
        self.placement = placement
        self.image = image
        self.useImage = useImage
    }

    /// The image to draw behind the text, if the user picked one and has it switched on.
    public var activeImage: BackgroundImage? { useImage ? image : nil }
}

public struct StylePreset: Identifiable, Equatable {
    public let name: String
    public let style: WallpaperStyle
    public var id: String { name }

    private static func dark(_ name: String, text: UInt32, top: UInt32, bottom: UInt32? = nil,
                             design: FontDesign = .system, weight: FontWeightChoice = .semibold, italic: Bool = false) -> StylePreset {
        StylePreset(name: name, style: WallpaperStyle(
            design: design, weight: weight, italic: italic,
            textColor: RGBA(hex: text),
            backgroundTop: RGBA(hex: top),
            backgroundBottom: RGBA(hex: bottom ?? top),
            useGradient: bottom != nil
        ))
    }

    public static let all: [StylePreset] = [
        // Black and near-black themes.
        dark("Pitch Black", text: 0xFFFFFF, top: 0x000000),
        dark("Onyx", text: 0xF2F2F2, top: 0x000000, bottom: 0x1C1C1E),
        dark("Graphite", text: 0xB8B8BD, top: 0x0E0E10, bottom: 0x1F1F23, weight: .medium),
        dark("Ink", text: 0xE8E8E8, top: 0x050505, weight: .light),
        dark("Noir", text: 0xF5F1E8, top: 0x000000, design: .serif, weight: .regular, italic: true),
        dark("Black Gold", text: 0xD4AF37, top: 0x000000, bottom: 0x15110A, design: .serif, weight: .medium),
        dark("Blood Moon", text: 0xFF4D4D, top: 0x000000, bottom: 0x1F0303, weight: .bold),
        dark("Violet Night", text: 0xD9C9FF, top: 0x000000, bottom: 0x170530),
        dark("Deep Sea", text: 0x8FD3FF, top: 0x000000, bottom: 0x021526, design: .rounded, weight: .medium),
        dark("Forest", text: 0xB8E6C1, top: 0x000000, bottom: 0x06190D, design: .serif, weight: .regular),
        dark("AMOLED Cyan", text: 0x00E5FF, top: 0x000000, design: .mono, weight: .regular),
        dark("Terminal", text: 0x3DFF8F, top: 0x0A0F0B, design: .mono, weight: .regular),
        dark("Midnight", text: 0xECE9F5, top: 0x141529, bottom: 0x2A2350),
        // Color and light themes.
        StylePreset(name: "Sunset", style: WallpaperStyle(
            weight: .bold,
            textColor: RGBA(hex: 0xFFFFFF),
            backgroundTop: RGBA(hex: 0xFF6E7F),
            backgroundBottom: RGBA(hex: 0xF7B267)
        )),
        StylePreset(name: "Ocean", style: WallpaperStyle(
            design: .rounded, weight: .medium,
            textColor: RGBA(hex: 0xDFF6FF),
            backgroundTop: RGBA(hex: 0x0F2027),
            backgroundBottom: RGBA(hex: 0x2C5364)
        )),
        StylePreset(name: "Paper", style: WallpaperStyle(
            design: .serif, weight: .regular,
            textColor: RGBA(hex: 0x2B2620),
            backgroundTop: RGBA(hex: 0xF4EFE6),
            backgroundBottom: RGBA(hex: 0xE9E1D3)
        )),
        StylePreset(name: "White", style: WallpaperStyle(
            weight: .heavy,
            textColor: RGBA(hex: 0x111111),
            backgroundTop: RGBA(hex: 0xFAFAFA),
            backgroundBottom: RGBA(hex: 0xFAFAFA),
            useGradient: false
        )),
    ]
}
