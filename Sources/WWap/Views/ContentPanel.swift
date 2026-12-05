import SwiftUI
import WWapCore

/// Left side of the editor: what the wallpaper says. Either typed text or lines from a song.
struct ContentPanel: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("", selection: $model.tab) {
                ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch model.tab {
            case .write: WritePanel()
            case .lyrics: LyricsPanel()
            }
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct WritePanel: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Text").font(.headline)
            TextEditor(text: $model.settings.text)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                .frame(minHeight: 200)

            Text("Credit line (optional)").font(.headline).padding(.top, 6)
            TextField("e.g. — Rumi", text: $model.settings.caption)
                .textFieldStyle(.roundedBorder)
            Text("Shown smaller, under the text.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct LyricsPanel: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                TextField("Search a song or artist", text: $model.query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { model.search() }
                Button("Search") { model.search() }
                    .disabled(model.query.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            if let song = model.song {
                SongLinesView(song: song)
            } else if model.searching {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
            } else if let message = model.searchMessage {
                Text(message).font(.callout).foregroundStyle(.secondary).padding(.top, 8)
            } else if model.results.isEmpty {
                Text("Search for a song, pick it, then choose which lines go on your wallpaper.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
            } else {
                ResultsList()
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct ResultsList: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        List(model.results) { original in
            let result = model.showHinglish && Hinglish.containsIndic(original.title + original.artist)
                ? SongResult(id: original.id, title: Hinglish.romanize(original.title), artist: Hinglish.romanize(original.artist),
                             album: Hinglish.romanize(original.album), duration: original.duration, lines: [])
                : original
            Button { model.open(original) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(result.title).font(.body.weight(.medium)).lineLimit(1)
                    Text([result.artist, result.album, result.durationLabel].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.vertical, 3)
        }
        .listStyle(.inset)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

private struct SongLinesView: View {
    @EnvironmentObject var model: AppModel
    let song: SongResult

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Button { model.closeSong() } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.borderless)
                    .help("Back to results")
                VStack(alignment: .leading, spacing: 1) {
                    Text(song.title).font(.headline).lineLimit(1)
                    Text(song.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }

            if model.songHasIndicScript {
                Picker("", selection: $model.showHinglish) {
                    Text("Hinglish").tag(true)
                    Text("Original script").tag(false)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            Text("Click a line to start there. Shift-click to end the selection.")
                .font(.caption)
                .foregroundStyle(.secondary)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(song.lines.enumerated()), id: \.offset) { index, line in
                            if line.isEmpty {
                                Color.clear.frame(height: 10)
                            } else {
                                LineRow(text: line, selected: model.isSelected(index))
                                    .id(index)
                                    .onTapGesture {
                                        model.selectLine(index, extend: NSEvent.modifierFlags.contains(.shift))
                                    }
                            }
                        }
                    }
                    .padding(4)
                }
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                .onAppear { proxy.scrollTo(model.selectionStart, anchor: .top) }
            }

            HStack {
                Stepper(value: $model.selectionCount, in: 1...max(1, model.maxSelectable)) {
                    Text("\(model.selectionCount) line\(model.selectionCount == 1 ? "" : "s")")
                        .monospacedDigit()
                }
                Spacer()
                Toggle("Add song credit", isOn: $model.addSongCredit)
                    .toggleStyle(.checkbox)
            }
        }
    }
}

private struct LineRow: View {
    let text: String
    let selected: Bool

    var body: some View {
        Text(text)
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 4).fill(selected ? Color.accentColor.opacity(0.25) : .clear))
            .contentShape(Rectangle())
    }
}
