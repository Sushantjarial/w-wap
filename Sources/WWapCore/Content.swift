import Foundation

public enum ListKind: String, Codable, CaseIterable, Identifiable {
    case checklist = "Checklist"
    case bullets = "Bullets"
    case numbered = "Numbers"
    public var id: String { rawValue }
}

public struct ListItem: Codable, Equatable, Identifiable {
    public var id: UUID
    public var text: String
    public var done: Bool

    public init(id: UUID = UUID(), text: String = "", done: Bool = false) {
        self.id = id
        self.text = text
        self.done = done
    }
}

/// A to-do or goals list: optional title and date, then the items.
public struct ListContent: Codable, Equatable {
    public var title: String
    public var showDate: Bool
    public var kind: ListKind
    public var items: [ListItem]
    /// Leave finished items off the wallpaper instead of crossing them out.
    public var hideDone: Bool
    /// Untick everything when a new day starts.
    public var resetDaily: Bool

    public init(title: String = "Today's goals", showDate: Bool = true, kind: ListKind = .checklist,
                items: [ListItem] = [], hideDone: Bool = false, resetDaily: Bool = false) {
        self.title = title
        self.showDate = showDate
        self.kind = kind
        self.items = items
        self.hideDone = hideDone
        self.resetDaily = resetDaily
    }

    public static let example = ListContent(items: [
        ListItem(text: "Workout for 30 minutes"),
        ListItem(text: "Read 20 pages"),
        ListItem(text: "Ship one thing"),
        ListItem(text: "Drink 3L of water"),
    ])

    /// Items that go on the wallpaper (non-blank, and not hidden for being done).
    public var visibleItems: [ListItem] {
        items.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty && !(hideDone && $0.done) }
    }

    public var isEmpty: Bool {
        visibleItems.isEmpty && title.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

/// What goes on the wallpaper.
public enum WallpaperContent: Equatable {
    case text(String)
    case list(ListContent, date: Date)

    public var isEmpty: Bool {
        switch self {
        case .text(let text): return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .list(let list, _): return list.isEmpty && !list.showDate
        }
    }
}
