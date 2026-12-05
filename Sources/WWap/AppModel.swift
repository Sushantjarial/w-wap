import AppKit
import ServiceManagement
import UniformTypeIdentifiers
import WWapCore

struct Settings: Codable, Equatable {
    var text = "Write something here.\nIt becomes your wallpaper."
    /// Small credit line under the text, e.g. "Yellow — Coldplay". Empty means none.
    var caption = ""
    var design = WallpaperDesign()
}

enum Tab: String, CaseIterable, Identifiable {
    case write = "Write"
    case lyrics = "Song lyrics"
    var id: String { rawValue }
}

@MainActor
final class AppModel: ObservableObject {
    @Published var settings: Settings { didSet { save() } }
    @Published var tab: Tab = .write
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

    private static let settingsKey = "settings.v2"

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.settingsKey),
           let saved = try? JSONDecoder().decode(Settings.self, from: data) {
            settings = saved
        } else {
            settings = Settings()
        }
        canRestore = wallpaper.hasOriginals
    }

    var hasText: Bool { !settings.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    // MARK: Wallpaper

    func setWallpaper() {
        do {
            try wallpaper.apply(WallpaperManager.Request(
                text: settings.text,
                caption: settings.caption.isEmpty ? nil : settings.caption,
                design: settings.design
            ))
            errorMessage = nil
            canRestore = wallpaper.hasOriginals
            flash("Wallpaper set")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func restoreOriginalWallpaper() {
        wallpaper.restoreOriginals()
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
        settings.text = lines.joined(separator: "\n")
        settings.caption = addSongCredit ? "\(song.title) — \(song.artist)" : ""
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
