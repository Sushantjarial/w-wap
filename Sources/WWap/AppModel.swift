import AppKit
import ServiceManagement
import UniformTypeIdentifiers
import WWapCore

enum WriteMode: String, Codable, CaseIterable, Identifiable {
    case text = "Text"
    case list = "List"
    var id: String { rawValue }
}

struct Settings: Codable, Equatable {
    var text = "Write something here.\nIt becomes your wallpaper."
    /// Small credit line under the text, e.g. "Yellow — Coldplay". Empty means none.
    var caption = ""
    var design = WallpaperDesign()
    var writeMode = WriteMode.text
    var list = ListContent.example
    /// Whether the wallpaper on screen is the list, so ticking items updates it.
    var wallpaperShowsList = false
    /// Day (yyyy-MM-dd) the wallpaper was last drawn and the checklist last reset.
    var lastAppliedDay = ""
    var lastResetDay = ""

    init() {}

    // Decode field by field so settings saved by older versions still load.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Settings()
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? d.text
        caption = try c.decodeIfPresent(String.self, forKey: .caption) ?? d.caption
        design = try c.decodeIfPresent(WallpaperDesign.self, forKey: .design) ?? d.design
        writeMode = try c.decodeIfPresent(WriteMode.self, forKey: .writeMode) ?? d.writeMode
        list = try c.decodeIfPresent(ListContent.self, forKey: .list) ?? d.list
        wallpaperShowsList = try c.decodeIfPresent(Bool.self, forKey: .wallpaperShowsList) ?? d.wallpaperShowsList
        lastAppliedDay = try c.decodeIfPresent(String.self, forKey: .lastAppliedDay) ?? d.lastAppliedDay
        lastResetDay = try c.decodeIfPresent(String.self, forKey: .lastResetDay) ?? d.lastResetDay
    }
}

enum Tab: String, CaseIterable, Identifiable {
    case text = "Text"
    case goals = "Goals"
    case lyrics = "Song lyrics"
    var id: String { rawValue }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var settings: Settings { didSet { save() } }
    /// Switching to Text or Goals also switches what the wallpaper shows.
    @Published var tab: Tab = .text {
        didSet {
            switch tab {
            case .text: settings.writeMode = .text
            case .goals: settings.writeMode = .list
            case .lyrics: break   // lyrics switch to text once you pick lines
            }
        }
    }
    @Published var errorMessage: String?
    @Published var confirmation: String?
    @Published private(set) var canRestore = false

    // Lyrics search
    @Published var query = ""
    @Published private(set) var results: [SongResult] = []
    @Published private(set) var searching = false
    @Published private(set) var searchMessage: String?
    @Published private(set) var song: SongResult?
    @Published private(set) var selectionStart = 0
    @Published var selectionCount = 4 { didSet { if selectionCount != oldValue { useSelectedLines() } } }
    @Published var addSongCredit = true { didSet { if addSongCredit != oldValue { useSelectedLines() } } }
    /// Show Punjabi/Hindi lyrics in Hinglish (Latin letters) instead of the original script.
    @Published var showHinglish = UserDefaults.standard.object(forKey: "showHinglish") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(showHinglish, forKey: "showHinglish")
            refreshDisplayedSong()
        }
    }
    /// The song as LRCLIB returned it; `song` is what's shown (possibly romanized).
    private var sourceSong: SongResult?

    private let wallpaper = WallpaperManager()
    private let lrclib = LRCLibClient()
    private var searchTask: Task<Void, Never>?
    private var confirmationTask: Task<Void, Never>?
    private var dayObservers: [Task<Void, Never>] = []

    private static let settingsKey = "settings.v2"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.settingsKey),
           let saved = try? JSONDecoder().decode(Settings.self, from: data) {
            settings = saved
        } else {
            settings = Settings()
        }
        canRestore = wallpaper.hasOriginals
        tab = settings.writeMode == .list ? .goals : .text

        // Roll the list over to a new day at midnight, after waking, and on launch.
        dayObservers.append(Task { @MainActor [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .NSCalendarDayChanged) {
                self?.checkNewDay()
            }
        })
        dayObservers.append(Task { @MainActor [weak self] in
            for await _ in NSWorkspace.shared.notificationCenter.notifications(named: NSWorkspace.didWakeNotification) {
                self?.checkNewDay()
            }
        })
        checkNewDay()
    }

    /// What the editor is showing right now.
    var content: WallpaperContent {
        // Date is day-precision so the content only "changes" when the day does.
        settings.writeMode == .list ? .list(settings.list, date: Calendar.current.startOfDay(for: Date())) : .text(settings.text)
    }

    var hasText: Bool { !content.isEmpty }

    // MARK: Wallpaper

    func setWallpaper() {
        do {
            try wallpaper.apply(WallpaperManager.Request(
                content: content,
                caption: settings.caption.isEmpty ? nil : settings.caption,
                design: settings.design
            ))
            settings.wallpaperShowsList = settings.writeMode == .list
            settings.lastAppliedDay = Self.today()
            errorMessage = nil
            canRestore = wallpaper.hasOriginals
            flash("Wallpaper set")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func restoreOriginalWallpaper() {
        wallpaper.restoreOriginals()
        settings.wallpaperShowsList = false
        canRestore = false
        flash("Original wallpaper restored")
    }

    private func flash(_ message: String) {
        confirmation = message
        confirmationTask?.cancel()
        confirmationTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            self?.confirmation = nil
        }
    }

    // MARK: Lyrics search

    func search() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        searchTask?.cancel()
        song = nil
        searching = true
        searchMessage = nil
        searchTask = Task { [lrclib] in
            do {
                let found = try await lrclib.search(q)
                guard !Task.isCancelled else { return }
                self.results = found
                self.searchMessage = found.isEmpty ? "No lyrics found for “\(q)”. Try the song title and artist." : nil
            } catch {
                guard !Task.isCancelled else { return }
                self.results = []
                self.searchMessage = "Search failed: \(error.localizedDescription)"
            }
            self.searching = false
        }
    }

    func open(_ result: SongResult) {
        sourceSong = result
        song = displayVersion(of: result)
        selectionStart = result.lines.firstIndex(where: { !$0.isEmpty }) ?? 0
        selectionCount = min(4, result.linesRemaining(from: selectionStart))
        useSelectedLines()
    }

    func closeSong() {
        song = nil
        sourceSong = nil
    }

    /// Whether the open song is in Gurmukhi/Devanagari, so the Hinglish toggle applies.
    var songHasIndicScript: Bool { sourceSong?.isIndicScript ?? false }

    private func displayVersion(of song: SongResult) -> SongResult {
        showHinglish && song.isIndicScript ? song.romanized() : song
    }

    private func refreshDisplayedSong() {
        guard let sourceSong else { return }
        song = displayVersion(of: sourceSong)
        useSelectedLines()
    }

    /// Click picks the first line; shift-click extends the selection to that line.
    func selectLine(_ index: Int, extend: Bool) {
        guard let song, song.lines.indices.contains(index), !song.lines[index].isEmpty else { return }
        if extend, index >= selectionStart {
            let count = song.lines[selectionStart...index].filter { !$0.isEmpty }.count
            selectionCount = count
        } else {
            selectionStart = index
            selectionCount = min(max(selectionCount, 1), song.linesRemaining(from: index))
        }
        useSelectedLines()
    }

    func isSelected(_ index: Int) -> Bool {
        guard let song else { return false }
        return index >= selectionStart && index <= song.excerptEnd(from: selectionStart, count: selectionCount)
    }

    var maxSelectable: Int { song?.linesRemaining(from: selectionStart) ?? 1 }

    /// Puts the chosen lyric lines into the wallpaper text so the preview updates right away.
    private func useSelectedLines() {
        guard let song else { return }
        let lines = song.excerpt(from: selectionStart, count: selectionCount)
        guard !lines.isEmpty else { return }
        settings.writeMode = .text
        settings.text = lines.joined(separator: "\n")
        settings.caption = addSongCredit ? "\(song.title) — \(song.artist)" : ""
    }

    // MARK: List

    func toggleItem(_ id: UUID) {
        guard let i = settings.list.items.firstIndex(where: { $0.id == id }) else { return }
        settings.list.items[i].done.toggle()
        refreshListWallpaper()
    }

    /// Appends a goal. Returns false for blank text.
    @discardableResult
    func addItem(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        settings.list.items.append(ListItem(text: trimmed))
        return true
    }

    func removeItem(_ id: UUID) {
        settings.list.items.removeAll { $0.id == id }
        refreshListWallpaper()
    }

    func moveItem(_ id: UUID, by offset: Int) {
        guard let i = settings.list.items.firstIndex(where: { $0.id == id }) else { return }
        let j = i + offset
        guard settings.list.items.indices.contains(j) else { return }
        settings.list.items.swapAt(i, j)
    }

    /// Drops goals whose text was erased, e.g. after editing one down to nothing.
    func removeBlankItems() {
        settings.list.items.removeAll { $0.text.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    var doneCount: Int { settings.list.items.filter(\.done).count }

    func clearDone() {
        settings.list.items.removeAll(where: \.done)
        refreshListWallpaper()
    }

    func uncheckAll() {
        for i in settings.list.items.indices { settings.list.items[i].done = false }
        refreshListWallpaper()
    }

    var checklistItems: [ListItem] {
        settings.list.kind == .checklist ? settings.list.items.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty } : []
    }

    /// Ticking a goal off updates the wallpaper right away when it's showing the list.
    private func refreshListWallpaper() {
        guard settings.wallpaperShowsList, settings.writeMode == .list else { return }
        setWallpaper()
    }

    private func checkNewDay() {
        let today = Self.today()
        var changed = false
        if settings.list.resetDaily, settings.lastResetDay != today {
            if settings.list.items.contains(where: \.done) {
                for i in settings.list.items.indices { settings.list.items[i].done = false }
                changed = true
            }
            settings.lastResetDay = today
        }
        // Redraw so the date (and any reset ticks) are current.
        if settings.wallpaperShowsList, settings.writeMode == .list,
           settings.lastAppliedDay != today || changed {
            setWallpaper()
        }
    }

    private static func today() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    // MARK: Background image

    func chooseBackgroundImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.message = "Choose a background image"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        importBackground(from: url)
    }

    /// Copies the picked image into the app's folder so it keeps working if the original moves.
    func importBackground(from url: URL) {
        let folder = wallpaper.directory.appendingPathComponent("backgrounds", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            guard NSImage(contentsOf: url) != nil else {
                errorMessage = "That file isn't an image macOS can open."
                return
            }
            let ext = url.pathExtension.isEmpty ? "img" : url.pathExtension.lowercased()
            let destination = folder.appendingPathComponent("\(UUID().uuidString).\(ext)")
            try FileManager.default.copyItem(at: url, to: destination)

            let old = settings.design.image?.path
            var image = settings.design.image ?? BackgroundImage(path: destination.path)
            image.path = destination.path
            settings.design.image = image
            settings.design.useImage = true
            if settings.design.style.textColor.isDark {
                settings.design.style.textColor = RGBA(hex: 0xFFFFFF)
            }
            settings.design.style.shadow = true
            if let old, old.hasPrefix(folder.path) { try? FileManager.default.removeItem(atPath: old) }
            errorMessage = nil
        } catch {
            errorMessage = "Couldn't use that image: \(error.localizedDescription)"
        }
    }

    func removeBackgroundImage() {
        if let path = settings.design.image?.path { try? FileManager.default.removeItem(atPath: path) }
        settings.design.image = nil
        settings.design.useImage = false
    }

    func applyTheme(_ preset: StylePreset) {
        settings.design.style = settings.design.style.applyingTheme(preset.style)
        // Picking a theme means you want its background, not the photo.
        settings.design.useImage = false
    }

    func place(x: Double, y: Double) {
        settings.design.placement.x = x
        settings.design.placement.y = y
        settings.design.style.align = x < 0.34 ? .left : (x > 0.66 ? .right : .center)
    }

    // MARK: Misc

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            do {
                if newValue { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                errorMessage = nil
            } catch {
                errorMessage = "Open at login: \(error.localizedDescription)"
            }
            objectWillChange.send()
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.settingsKey)
        }
    }
}

extension RGBA {
    var isDark: Bool { 0.2126 * r + 0.7152 * g + 0.0722 * b < 0.5 }
}
