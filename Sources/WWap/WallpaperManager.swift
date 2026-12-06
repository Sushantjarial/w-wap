import AppKit
import WWapCore

/// Renders images per screen and sets them as the desktop picture.
@MainActor
final class WallpaperManager {
    struct Request: Equatable {
        var content: WallpaperContent
        var caption: String?
        var design: WallpaperDesign
    }

    let directory: URL
    private var currentFiles: [CGDirectDisplayID: URL] = [:]
    private(set) var lastRequest: Request?
    private var observers: [Task<Void, Never>] = []

    private let originalsKey = "originalWallpapers"

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        directory = support.appendingPathComponent("w-wap", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        // setDesktopImageURL only affects the active Space, so reapply when the user switches.
        observers.append(Task { @MainActor [weak self] in
            for await _ in NSWorkspace.shared.notificationCenter.notifications(named: NSWorkspace.activeSpaceDidChangeNotification) {
                self?.reapply()
            }
        })
        observers.append(Task { @MainActor [weak self] in
            for await _ in NotificationCenter.default.notifications(named: NSApplication.didChangeScreenParametersNotification) {
                guard let self, let request = self.lastRequest else { continue }
                try? self.apply(request)
            }
        })
    }

    func apply(_ request: Request) throws {
        rememberOriginals()
        var files: [CGDirectDisplayID: URL] = [:]
        let stamp = Int(Date().timeIntervalSince1970 * 1000)

        for screen in NSScreen.screens {
            let id = screen.displayID
            let pixels = CGSize(
                width: screen.frame.width * screen.backingScaleFactor,
                height: screen.frame.height * screen.backingScaleFactor
            )
            guard let data = WallpaperRenderer.pngData(content: request.content, caption: request.caption, design: request.design, pixelSize: pixels) else {
                throw WallpaperError.renderFailed
            }
            // A fresh file name each time; macOS caches the image by path.
            let url = directory.appendingPathComponent("wallpaper-\(id)-\(stamp).png")
            try data.write(to: url, options: .atomic)
            try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [
                .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
                .allowClipping: true,
                .fillColor: request.design.style.backgroundBottom.nsColor,
            ])
            files[id] = url
        }

        currentFiles = files
        lastRequest = request
        cleanUp()
    }

    /// Puts our current image back on the active Space if it's showing something else.
    func reapply() {
        for screen in NSScreen.screens {
            guard let url = currentFiles[screen.displayID],
                  NSWorkspace.shared.desktopImageURL(for: screen) != url else { continue }
            try? NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:])
        }
    }

    var hasOriginals: Bool { !(UserDefaults.standard.dictionary(forKey: originalsKey) ?? [:]).isEmpty }

    func restoreOriginals() {
        let originals = UserDefaults.standard.dictionary(forKey: originalsKey) as? [String: String] ?? [:]
        let fallback = originals.values.first
        for screen in NSScreen.screens {
            guard let path = originals[String(screen.displayID)] ?? fallback else { continue }
            try? NSWorkspace.shared.setDesktopImageURL(URL(fileURLWithPath: path), for: screen, options: [:])
        }
        currentFiles = [:]
        lastRequest = nil
        UserDefaults.standard.removeObject(forKey: originalsKey)
        cleanUp()
    }

    /// Saves the wallpaper that was there before we touched it, once per screen.
    private func rememberOriginals() {
        var originals = UserDefaults.standard.dictionary(forKey: originalsKey) as? [String: String] ?? [:]
        for screen in NSScreen.screens {
            let key = String(screen.displayID)
            guard originals[key] == nil,
                  let url = NSWorkspace.shared.desktopImageURL(for: screen),
                  !url.path.hasPrefix(directory.path) else { continue }
            originals[key] = url.path
        }
        UserDefaults.standard.set(originals, forKey: originalsKey)
    }

    private func cleanUp() {
        let keep = Set(currentFiles.values.map(\.lastPathComponent))
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "png" && !keep.contains(file.lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
        }
    }
}

enum WallpaperError: LocalizedError {
    case renderFailed
    var errorDescription: String? { "Couldn't render the wallpaper image." }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}
