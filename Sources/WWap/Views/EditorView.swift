import SwiftUI

struct EditorView: View {
    @EnvironmentObject var model: AppModel
    private let previewWidth: CGFloat = 640

    var body: some View {
        HStack(spacing: 0) {
            ContentPanel()
                .frame(width: 330)

            Divider()

            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        PreviewCanvas(width: previewWidth)
                        StylePanel()
                    }
                    .padding(20)
                    .frame(width: previewWidth + 40)
                }

                Divider()

                HStack(spacing: 12) {
                    Button("Restore original wallpaper") { model.restoreOriginalWallpaper() }
                        .disabled(!model.canRestore)
                    if let error = model.errorMessage {
                        Text(error).font(.caption).foregroundStyle(.red).lineLimit(2)
                    } else if let message = model.confirmation {
                        Label(message, systemImage: "checkmark.circle.fill")
                            .font(.callout)
                            .foregroundStyle(.green)
                    }
                    Spacer()
                    Button("Set as wallpaper") { model.setWallpaper() }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(!model.hasText)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
        }
        .frame(height: 760)
        .onAppear {
            // Show in the Dock with a menu bar (so ⌘C/⌘V work) while the editor is open.
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
        }
        .onDisappear {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
