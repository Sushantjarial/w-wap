import AppKit
import Foundation
import Testing
@testable import WWapCore

@Suite struct ListTests {
    let size = CGSize(width: 1920, height: 1080)

    func list(_ texts: [String], done: Set<Int> = [], kind: ListKind = .checklist, hideDone: Bool = false) -> ListContent {
        ListContent(title: "Goals", showDate: false, kind: kind,
                    items: texts.enumerated().map { ListItem(text: $1, done: done.contains($0)) },
                    hideDone: hideDone)
    }

    @Test func visibleItemsSkipBlanksAndHiddenDone() {
        let l = list(["a", "  ", "b", "c"], done: [2], hideDone: true)
        #expect(l.visibleItems.map(\.text) == ["a", "c"])
        #expect(list(["a", "b"], done: [1]).visibleItems.count == 2)
    }

    @Test func emptyListHasNothingToDraw() {
        let empty = ListContent(title: "", showDate: false, items: [ListItem(text: " ")])
        #expect(WallpaperContent.list(empty, date: Date()).isEmpty)
        #expect(WallpaperRenderer.layout(content: .list(empty, date: Date()), caption: nil, design: WallpaperDesign(), pixelSize: size) == nil)
        // A date alone is still something to show.
        var dateOnly = empty
        dateOnly.showDate = true
        #expect(!WallpaperContent.list(dateOnly, date: Date()).isEmpty)
    }

    @Test func listBlockHugsItsContent() throws {
        var design = WallpaperDesign()
        design.placement = TextPlacement(x: 0.5, y: 0.5, width: 0.8)
        let layout = try #require(WallpaperRenderer.layout(content: .list(list(["Read", "Run"]), date: Date()), caption: nil, design: design, pixelSize: size))
        #expect(layout.block.width < 1920 * 0.8 / 2)
        #expect(abs(layout.block.midX - 960) < 1)
    }

    @Test func bodyHasOneParagraphPerItemWithMarkers() {
        let style = WallpaperStyle.default
        let numbered = WallpaperRenderer.listString(list(["one", "two", "three"], kind: .numbered), date: Date(), style: style, size: 40, unit: 1)
        #expect(numbered.string == "Goals\n1.\tone\n2.\ttwo\n3.\tthree")
        let bullets = WallpaperRenderer.listString(list(["one"], kind: .bullets), date: Date(), style: style, size: 40, unit: 1)
        #expect(bullets.string == "Goals\n•\tone")
    }

    @Test func doneItemsAreStruckThrough() {
        let s = WallpaperRenderer.listString(list(["one", "two"], done: [1]), date: Date(), style: .default, size: 40, unit: 1)
        let range = (s.string as NSString).range(of: "two")
        let strike = s.attribute(.strikethroughStyle, at: range.location, effectiveRange: nil) as? Int
        #expect(strike == NSUnderlineStyle.single.rawValue)
        let first = (s.string as NSString).range(of: "one")
        #expect(s.attribute(.strikethroughStyle, at: first.location, effectiveRange: nil) == nil)
    }

    @Test func listKeepsOldSettingsDecodable() throws {
        // ListContent added fields over time; make sure today's encoding round-trips.
        let data = try JSONEncoder().encode(ListContent.example)
        #expect(try JSONDecoder().decode(ListContent.self, from: data) == ListContent.example)
    }
}
