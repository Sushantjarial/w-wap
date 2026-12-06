import AppKit
import CoreImage
import ImageIO

/// Draws a wallpaper: a background (colors or a photo) with a block of text or a list on it.
public enum WallpaperRenderer {
    /// Where things land, in pixels with a top-left origin.
    public struct Layout: Equatable {
        public var fontSize: CGFloat
        public var block: CGRect
        public var text: CGRect
        public var caption: CGRect?
    }

    public static func render(text: String, caption: String? = nil, design: WallpaperDesign, pixelSize: CGSize) -> CGImage? {
        render(content: .text(text), caption: caption, design: design, pixelSize: pixelSize)
    }

    public static func render(content: WallpaperContent, caption: String? = nil, design: WallpaperDesign, pixelSize: CGSize) -> CGImage? {
        renderWithLayout(content: content, caption: caption, design: design, pixelSize: pixelSize).image
    }

    /// Renders and also returns where the text landed, in one pass (used by the live preview).
    public static func renderWithLayout(content: WallpaperContent, caption: String? = nil, design: WallpaperDesign,
                                        pixelSize: CGSize) -> (image: CGImage?, layout: Layout?) {
        let w = Int(pixelSize.width.rounded()), h = Int(pixelSize.height.rounded())
        guard w > 0, h > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(
                  data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return (nil, nil) }
        let size = CGSize(width: w, height: h)

        drawBackground(design, in: ctx, size: size, space: space)

        guard let layout = layout(content: content, caption: caption, design: design, pixelSize: size) else {
            return (ctx.makeImage(), nil)
        }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        defer { NSGraphicsContext.restoreGraphicsState() }

        let style = design.style
        let unit = size.height / 1080
        body(content, style: style, size: layout.fontSize, unit: unit)
            .draw(with: flip(layout.text, height: size.height), options: [.usesLineFragmentOrigin, .usesFontLeading])

        if let captionRect = layout.caption, let caption = trimmedCaption(caption) {
            captionString(caption, content: content, style: style, fontSize: layout.fontSize, unit: unit)
                .draw(with: flip(captionRect, height: size.height), options: [.usesLineFragmentOrigin, .usesFontLeading])
        }
        return (ctx.makeImage(), layout)
    }

    public static func pngData(text: String, caption: String? = nil, design: WallpaperDesign, pixelSize: CGSize) -> Data? {
        pngData(content: .text(text), caption: caption, design: design, pixelSize: pixelSize)
    }

    public static func pngData(content: WallpaperContent, caption: String? = nil, design: WallpaperDesign, pixelSize: CGSize) -> Data? {
        guard let image = render(content: content, caption: caption, design: design, pixelSize: pixelSize) else { return nil }
        return NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    }

    public static func layout(text: String, caption: String?, design: WallpaperDesign, pixelSize size: CGSize) -> Layout? {
        layout(content: .text(text), caption: caption, design: design, pixelSize: size)
    }

    /// Works out the font size and where the block goes. Returns nil when there's nothing to draw.
    public static func layout(content: WallpaperContent, caption: String?, design: WallpaperDesign, pixelSize size: CGSize) -> Layout? {
        guard !content.isEmpty, size.width > 0, size.height > 0 else { return nil }

        let style = design.style
        let placement = design.placement
        let unit = size.height / 1080
        let margin = min(size.width, size.height) * 0.05

        var blockWidth = min(max(CGFloat(placement.width) * size.width, size.width * 0.15), size.width - 2 * margin)
        let caption = trimmedCaption(caption)

        // Use the requested size, shrinking only if it wouldn't fit on screen.
        let maxHeight = size.height - 2 * margin
        let requested = max(8, CGFloat(style.fontSize) * unit)
        let fontSize = largestFittingSize(content: content, caption: caption, style: style, width: blockWidth,
                                          maxHeight: maxHeight, unit: unit, max: requested)

        let bodyString = body(content, style: style, size: fontSize, unit: unit)
        let bodySize = measure(bodyString, width: blockWidth)
        let textHeight = ceil(bodySize.height)
        var captionHeight: CGFloat = 0
        let gap = fontSize * 0.5
        if let caption {
            let cap = captionString(caption, content: content, style: style, fontSize: fontSize, unit: unit)
            captionHeight = ceil(measure(cap, width: blockWidth).height)
        }
        if case .list = content {
            // Lists are left-aligned, so hug their content; otherwise "center" looks off.
            var used = ceil(bodySize.width)
            if let caption {
                let cap = captionString(caption, content: content, style: style, fontSize: fontSize, unit: unit)
                used = max(used, ceil(measure(cap, width: blockWidth).width))
            }
            blockWidth = min(blockWidth, used + 2)
        }
        let blockHeight = textHeight + (caption == nil ? 0 : gap + captionHeight)

        // Center the block on the placement point, then keep it inside the margins.
        let cx = clamp(CGFloat(placement.x) * size.width, margin + blockWidth / 2, size.width - margin - blockWidth / 2)
        let cy = clamp(CGFloat(placement.y) * size.height, margin + blockHeight / 2, size.height - margin - blockHeight / 2)
        let block = CGRect(x: cx - blockWidth / 2, y: cy - blockHeight / 2, width: blockWidth, height: blockHeight)
        let textRect = CGRect(x: block.minX, y: block.minY, width: blockWidth, height: textHeight)
        let captionRect = caption == nil ? nil : CGRect(x: block.minX, y: textRect.maxY + gap, width: blockWidth, height: captionHeight)
        return Layout(fontSize: fontSize, block: block, text: textRect, caption: captionRect)
    }

    // MARK: Body text

    /// The attributed text for the content at a given font size.
    static func body(_ content: WallpaperContent, style: WallpaperStyle, size: CGFloat, unit: CGFloat) -> NSAttributedString {
        switch content {
        case .text(let text):
            return NSAttributedString(string: trimmed(text), attributes: attributes(style: style, size: size, color: style.textColor, unit: unit))
        case .list(let list, let date):
            return listString(list, date: date, style: style, size: size, unit: unit)
        }
    }

    static func listString(_ list: ListContent, date: Date, style: WallpaperStyle, size: CGFloat, unit: CGFloat) -> NSAttributedString {
        let out = NSMutableAttributedString()
        func paragraph(_ configure: (NSMutableParagraphStyle) -> Void) -> NSMutableParagraphStyle {
            let p = NSMutableParagraphStyle()
            p.alignment = .left
            p.lineHeightMultiple = 1.08
            p.lineBreakMode = .byWordWrapping
            configure(p)
            return p
        }
        func append(_ string: String, _ attrs: [NSAttributedString.Key: Any]) {
            out.append(NSAttributedString(string: string, attributes: attrs))
        }

        let title = list.title.trimmingCharacters(in: .whitespaces)
        let items = list.visibleItems

        if list.showDate {
            var attrs = attributes(style: style, size: size * 0.42, color: style.textColor.withAlpha(0.6), unit: unit)
            attrs[.kern] = size * 0.42 * 0.08
            attrs[.paragraphStyle] = paragraph { $0.paragraphSpacing = size * 0.12 }
            append(dateLabel(date).uppercased() + "\n", attrs)
        }
        if !title.isEmpty {
            var attrs = attributes(style: style, size: size * 1.3, color: style.textColor, unit: unit)
            attrs[.paragraphStyle] = paragraph { $0.paragraphSpacing = size * 0.45 }
            append(title + "\n", attrs)
        }

        let markerFont = style.font(size: size)
        let markerWidth: CGFloat
        switch list.kind {
        case .checklist: markerWidth = size * 0.82
        case .bullets: markerWidth = ("•" as NSString).size(withAttributes: [.font: markerFont]).width
        case .numbered:
            markerWidth = (1...max(items.count, 1)).map { ("\($0)." as NSString).size(withAttributes: [.font: markerFont]).width }.max() ?? size
        }
        let indent = ceil(markerWidth + size * 0.5)

        for (i, item) in items.enumerated() {
            let color = item.done ? style.textColor.withAlpha(0.45) : style.textColor
            var attrs = attributes(style: style, size: size, color: color, unit: unit)
            attrs[.paragraphStyle] = paragraph {
                $0.tabStops = [NSTextTab(textAlignment: .left, location: indent)]
                $0.headIndent = indent
                $0.paragraphSpacing = size * 0.32
            }
            var markerAttrs = attrs
            markerAttrs.removeValue(forKey: .strikethroughStyle)

            switch list.kind {
            case .checklist:
                markerAttrs[.foregroundColor] = style.textColor.withAlpha(item.done ? 0.7 : 0.85).nsColor
                out.append(checkbox(done: item.done, size: size, color: style.textColor.withAlpha(item.done ? 0.7 : 0.85), font: markerFont, attrs: markerAttrs))
            case .bullets:
                append("•", markerAttrs)
            case .numbered:
                append("\(i + 1).", markerAttrs)
            }
            append("\t", markerAttrs)

            if item.done {
                attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                attrs[.strikethroughColor] = color.nsColor
            }
            let text = item.text.trimmingCharacters(in: .whitespaces)
            append(text + (i == items.count - 1 ? "" : "\n"), attrs)
        }

        // Drop a trailing newline when there are no items under the title/date.
        if items.isEmpty, out.string.hasSuffix("\n") {
            out.deleteCharacters(in: NSRange(location: out.length - 1, length: 1))
        }
        return out
    }

    /// A circle or a ticked circle, drawn from SF Symbols in the text color.
    private static let symbolCache = NSCache<NSString, NSImage>()

    static func checkbox(done: Bool, size: CGFloat, color: RGBA, font: NSFont, attrs: [NSAttributedString.Key: Any]) -> NSAttributedString {
        let name = done ? "checkmark.circle.fill" : "circle"
        let key = "\(name)|\(Int(size * 10))|\(color.r),\(color.g),\(color.b),\(color.a)" as NSString
        var image = symbolCache.object(forKey: key)
        if image == nil {
            let config = NSImage.SymbolConfiguration(pointSize: size * 0.8, weight: .medium)
                .applying(NSImage.SymbolConfiguration(paletteColors: [color.nsColor]))
            image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(config)
            if let image { symbolCache.setObject(image, forKey: key) }
        }
        guard let image else {
            return NSAttributedString(string: done ? "✓" : "○", attributes: attrs)
        }
        let attachment = NSTextAttachment()
        attachment.image = image
        let side = size * 0.82
        // Center the circle on the text's x-height.
        attachment.bounds = CGRect(x: 0, y: (font.xHeight - side) / 2, width: side, height: side)
        let result = NSMutableAttributedString(attachment: attachment)
        result.addAttributes(attrs.filter { $0.key != .font }, range: NSRange(location: 0, length: result.length))
        return result
    }

    static func dateLabel(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return formatter.string(from: date)
    }

    static func captionString(_ caption: String, content: WallpaperContent, style: WallpaperStyle, fontSize: CGFloat, unit: CGFloat) -> NSAttributedString {
        var attrs = attributes(style: style, size: captionSize(unit: unit, fontSize: fontSize), color: style.textColor.withAlpha(0.65), unit: unit)
        if case .list = content, let p = (attrs[.paragraphStyle] as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle {
            p.alignment = .left
            attrs[.paragraphStyle] = p
        }
        return NSAttributedString(string: caption, attributes: attrs)
    }

    static func largestFittingSize(content: WallpaperContent, caption: String?, style: WallpaperStyle, width: CGFloat,
                                   maxHeight: CGFloat, unit: CGFloat, max: CGFloat) -> CGFloat {
        let words: Set<String>
        let wordWidth: CGFloat
        switch content {
        case .text(let text):
            words = Set(text.split(whereSeparator: { $0.isWhitespace }).map(String.init))
            wordWidth = width
        case .list(let list, _):
            words = Set((list.visibleItems.map(\.text) + [list.title]).flatMap { $0.split(whereSeparator: { $0.isWhitespace }) }.map(String.init))
            wordWidth = width * 0.8   // leave room for the marker column and the bigger title
        }

        func fits(_ size: CGFloat) -> Bool {
            let attrs = attributes(style: style, size: size, color: style.textColor, unit: unit)
            // Don't let a single word get broken mid-word.
            for word in words where (word as NSString).size(withAttributes: attrs).width > wordWidth {
                return false
            }
            var height = measure(body(content, style: style, size: size, unit: unit), width: width).height
            if let caption {
                height += size * 0.5 + measure(captionString(caption, content: content, style: style, fontSize: size, unit: unit), width: width).height
            }
            return height <= maxHeight
        }

        if fits(max) { return max }
        var lo: CGFloat = 6, hi = max
        for _ in 0..<14 {
            let mid = (lo + hi) / 2
            if fits(mid) { lo = mid } else { hi = mid }
        }
        return lo
    }

    static func captionSize(unit: CGFloat, fontSize: CGFloat) -> CGFloat {
        max(12 * unit, min(fontSize * 0.42, 30 * unit))
    }

    static func measure(_ string: NSAttributedString, width: CGFloat) -> CGSize {
        string.boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        ).size
    }

    static func attributes(style: WallpaperStyle, size: CGFloat, color: RGBA, unit: CGFloat) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = style.align.nsAlignment
        paragraph.lineHeightMultiple = 1.12
        paragraph.lineBreakMode = .byWordWrapping
        var attrs: [NSAttributedString.Key: Any] = [
            .font: style.font(size: size),
            .foregroundColor: color.nsColor,
            .paragraphStyle: paragraph,
        ]
        if style.shadow {
            let shadow = NSShadow()
            shadow.shadowColor = NSColor.black.withAlphaComponent(0.6)
            shadow.shadowBlurRadius = max(2, size * 0.12)
            shadow.shadowOffset = NSSize(width: 0, height: -max(1, 2 * unit))
            attrs[.shadow] = shadow
        }
        return attrs
    }

    static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func trimmedCaption(_ caption: String?) -> String? {
        guard let c = caption?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty else { return nil }
        return c
    }

    /// Converts a top-left-origin rect to the bottom-left origin Core Graphics draws in.
    static func flip(_ rect: CGRect, height: CGFloat) -> CGRect {
        CGRect(x: rect.minX, y: height - rect.maxY, width: rect.width, height: rect.height)
    }

    static func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat {
        lo > hi ? (lo + hi) / 2 : min(max(v, lo), hi)
    }

    // MARK: Background

    static func drawBackground(_ design: WallpaperDesign, in ctx: CGContext, size: CGSize, space: CGColorSpace) {
        let style = design.style
        if let image = design.activeImage,
           let photo = BackgroundImageCache.shared.image(path: image.path, size: size, blur: image.blur * size.height / 1080) {
            ctx.draw(photo, in: CGRect(origin: .zero, size: size))
            if image.dim > 0 {
                ctx.setFillColor(CGColor(gray: 0, alpha: min(max(image.dim, 0), 1)))
                ctx.fill(CGRect(origin: .zero, size: size))
            }
            return
        }
        if style.useGradient,
           let gradient = CGGradient(
               colorsSpace: space,
               colors: [style.backgroundTop.cgColor, style.backgroundBottom.cgColor] as CFArray,
               locations: [0, 1]
           ) {
            ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: size.height), end: .zero, options: [])
        } else {
            ctx.setFillColor(style.backgroundTop.cgColor)
            ctx.fill(CGRect(origin: .zero, size: size))
        }
    }
}

/// Loads photos scaled to fill a given size (cropping the overflow), optionally blurred.
/// Keeps recent results so dragging text around the preview stays fast.
final class BackgroundImageCache {
    static let shared = BackgroundImageCache()

    private let cache = NSCache<NSString, CGImage>()
    private lazy var ciContext = CIContext(options: [.cacheIntermediates: false])

    init() {
        cache.countLimit = 8
    }

    func image(path: String, size: CGSize, blur: Double) -> CGImage? {
        let key = "\(path)|\(Int(size.width))x\(Int(size.height))|\(Int(blur.rounded()))" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let source = load(path: path, maxPixel: max(size.width, size.height)),
              var result = cover(source, size: size) else { return nil }
        if blur >= 1, let blurred = self.blur(result, radius: blur) {
            result = blurred
        }
        cache.setObject(result, forKey: key)
        return result
    }

    private func load(path: String, maxPixel: CGFloat) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
        // Downsample on load and honor EXIF rotation.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Int(maxPixel * 1.5),
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary)
    }

    private func cover(_ image: CGImage, size: CGSize) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let iw = CGFloat(image.width), ih = CGFloat(image.height)
        let scale = max(size.width / iw, size.height / ih)
        let dw = iw * scale, dh = ih * scale
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: (size.width - dw) / 2, y: (size.height - dh) / 2, width: dw, height: dh))
        return ctx.makeImage()
    }

    private func blur(_ image: CGImage, radius: Double) -> CGImage? {
        let input = CIImage(cgImage: image)
        guard let filter = CIFilter(name: "CIGaussianBlur") else { return nil }
        // Clamp so the edges don't fade to transparent, then crop back.
        filter.setValue(input.clampedToExtent(), forKey: kCIInputImageKey)
        filter.setValue(radius, forKey: kCIInputRadiusKey)
        guard let output = filter.outputImage?.cropped(to: input.extent) else { return nil }
        return ciContext.createCGImage(output, from: input.extent)
    }
}
