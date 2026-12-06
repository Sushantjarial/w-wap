import SwiftUI

@main
struct WWapApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        Window("w-wap", id: "editor") {
            EditorView()
                .environmentObject(model)
        }
        .windowResizability(.contentSize)

        MenuBarExtra("w-wap", systemImage: "text.quote") {
            MenuBarMenu()
                .environmentObject(model)
        }
    }
}

private struct MenuBarMenu: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if model.settings.writeMode == .list, !model.checklistItems.isEmpty {
            let title = model.settings.list.title.trimmingCharacters(in: .whitespaces)
            Section(title.isEmpty ? "Goals" : title) {
                ForEach(model.checklistItems) { item in
                    Toggle(item.text, isOn: Binding(get: { item.done }, set: { _ in model.toggleItem(item.id) }))
                }
            }
            Divider()
        }
        Button("Open w-wap…") {
            openWindow(id: "editor")
            NSApp.activate(ignoringOtherApps: true)
        }
        Button("Set wallpaper again") { model.setWallpaper() }
            .disabled(!model.hasText)
        Button("Restore original wallpaper") { model.restoreOriginalWallpaper() }
            .disabled(!model.canRestore)
        Divider()
        Toggle("Open at login", isOn: Binding(get: { model.launchAtLogin }, set: { model.launchAtLogin = $0 }))
        Divider()
        Button("Quit w-wap") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    // Closing the editor leaves the app in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
