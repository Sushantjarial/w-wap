import CoreGraphics
import Testing
@testable import WWapCore

@Suite struct RendererTests {
    let size = CGSize(width: 1920, height: 1080)

    func design(x: Double = 0.5, y: Double = 0.5, width: Double = 0.6, fontSize: Double = 64) -> WallpaperDesign {
        var d = WallpaperDesign()
        d.placement = TextPlacement(x: x, y: y, width: width)
        d.style.fontSize = fontSize
        return d
    }

    @Test func blankTextHasNoLayout() {
        #expect(WallpaperRenderer.layout(text: "  \n ", caption: nil, design: design(), pixelSize: size) == nil)
    }

    @Test func centeredByDefault() throws {
        let layout = try #require(WallpaperRenderer.layout(text: "hello", caption: nil, design: design(), pixelSize: size))
        #expect(abs(layout.block.midX - 960) < 1)
        #expect(abs(layout.block.midY - 540) < 1)
        #expect(layout.fontSize == 64)
        #expect(abs(layout.block.width - 1152) < 1)
    }

    @Test func cornerPlacementStaysInsideMargins() throws {
        let topLeft = try #require(WallpaperRenderer.layout(text: "hello", caption: nil, design: design(x: 0, y: 0), pixelSize: size))
        #expect(abs(topLeft.block.minX - 54) < 1)
        #expect(abs(topLeft.block.minY - 54) < 1)

        let bottomRight = try #require(WallpaperRenderer.layout(text: "hello", caption: nil, design: design(x: 1, y: 1), pixelSize: size))
        #expect(abs(bottomRight.block.maxX - (1920 - 54)) < 1)
        #expect(abs(bottomRight.block.maxY - (1080 - 54)) < 1)
    }

    @Test func captionSitsBelowText() throws {
        let layout = try #require(WallpaperRenderer.layout(text: "hello", caption: "— me", design: design(), pixelSize: size))
        let caption = try #require(layout.caption)
        #expect(caption.minY > layout.text.maxY)
        #expect(abs(layout.block.maxY - caption.maxY) < 1)
    }

    @Test func oversizedTextShrinksToFit() throws {
        let long = Array(repeating: "a fairly long lyric line that goes on", count: 30).joined(separator: "\n")
        let layout = try #require(WallpaperRenderer.layout(text: long, caption: nil, design: design(fontSize: 120), pixelSize: size))
        #expect(layout.fontSize < 120)
        #expect(layout.block.height <= 1080 - 108 + 1)
    }

    @Test func fontSizeScalesWithScreenHeight() throws {
        let retina = try #require(WallpaperRenderer.layout(text: "hi", caption: nil, design: design(), pixelSize: CGSize(width: 3840, height: 2160)))
        #expect(retina.fontSize == 128)
    }

    @Test func rendersImageAtRequestedSize() throws {
        let image = try #require(WallpaperRenderer.render(text: "hi", caption: "cap", design: design(), pixelSize: CGSize(width: 640, height: 400)))
        #expect(image.width == 640)
        #expect(image.height == 400)
    }

    @Test func themeKeepsUserSizeAndAlignment() {
        var mine = WallpaperStyle.default
        mine.fontSize = 140
        mine.align = .left
        let themed = mine.applyingTheme(StylePreset.all[5].style)
        #expect(themed.fontSize == 140)
        #expect(themed.align == .left)
        #expect(themed.textColor == StylePreset.all[5].style.textColor)
        #expect(themed.matchesTheme(StylePreset.all[5].style))
    }
}
