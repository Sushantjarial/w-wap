import SwiftUI
import WWapCore

/// Left side of the editor: what the wallpaper says.
struct ContentPanel: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("", selection: $model.tab) {
                ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            switch model.tab {
            case .text: TextPanel()
            case .goals: GoalsPanel()
            case .lyrics: LyricsPanel()
            }
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

private struct FieldLabel: View {
    let text: String
    var body: some View {
        Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
    }
}

private struct TextPanel: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FieldLabel(text: "Text")
            TextEditor(text: $model.settings.text)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .textBackgroundColor)))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                .frame(minHeight: 220)

            FieldLabel(text: "Credit line (optional)").padding(.top, 8)
            TextField("e.g. — Rumi", text: $model.settings.caption)
                .textFieldStyle(.roundedBorder)
        }
    }
}

// MARK: Goals

private struct GoalsPanel: View {
    @EnvironmentObject var model: AppModel
    @State private var newGoal = ""
    @FocusState private var addFieldFocused: Bool

    private var list: Binding<ListContent> { $model.settings.list }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(text: "Title")
                TextField("e.g. Today's goals", text: list.title)
                    .textFieldStyle(.roundedBorder)
                Toggle("Show today's date above the title", isOn: list.showDate)
                    .toggleStyle(.checkbox)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    FieldLabel(text: "Goals")
                    Spacer()
                    Picker("", selection: list.kind) {
                        Image(systemName: "checklist").help("Checklist").tag(ListKind.checklist)
                        Image(systemName: "list.bullet").help("Bullets").tag(ListKind.bullets)
                        Image(systemName: "list.number").help("Numbers").tag(ListKind.numbered)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }

                VStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: 0) {
                            // Bind each row straight to its item so typing edits it in place.
                            ForEach($model.settings.list.items) { $item in
                                GoalRow(item: $item,
                                        number: (model.settings.list.items.firstIndex { $0.id == item.id } ?? 0) + 1,
                                        onSubmit: { addFieldFocused = true })
                                Divider().padding(.leading, 36)
                            }
                        }
                    }
                    .frame(minHeight: 120, maxHeight: 260)

                    // Type a goal and press Return. The box clears and stays ready for the next one.
                    HStack(spacing: 10) {
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(newGoal.isEmpty ? Color.secondary : Color.accentColor)
                            .font(.system(size: 16))
                            .frame(width: 18)
                        TextField("Add a goal…", text: $newGoal)
                            .textFieldStyle(.plain)
                            .focused($addFieldFocused)
                            .onSubmit(addGoal)
                        if !newGoal.isEmpty {
                            Button("Add", action: addGoal)
                                .buttonStyle(.borderless)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(Color.secondary.opacity(0.06))
                }
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .textBackgroundColor)))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.3)))

                if model.settings.list.kind == .checklist, !model.settings.list.items.isEmpty {
                    HStack(spacing: 12) {
                        Text("\(model.doneCount) of \(model.settings.list.items.count) done")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Untick all") { model.uncheckAll() }
                            .disabled(model.doneCount == 0)
                        Button("Clear done") { model.clearDone() }
                            .disabled(model.doneCount == 0)
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                }
            }

            if model.settings.list.kind == .checklist {
                VStack(alignment: .leading, spacing: 6) {
                    FieldLabel(text: "Options")
                    Toggle("Hide done goals on the wallpaper", isOn: list.hideDone)
                    Toggle("Untick everything each morning", isOn: list.resetDaily)
                }
                .toggleStyle(.checkbox)
            }

            VStack(alignment: .leading, spacing: 6) {
                FieldLabel(text: "Note (optional)")
                TextField("e.g. Small steps every day.", text: $model.settings.caption)
                    .textFieldStyle(.roundedBorder)
            }
        }
        .onAppear { model.removeBlankItems() }
        .onDisappear { model.removeBlankItems() }
    }

    private func addGoal() {
        if model.addItem(newGoal) { newGoal = "" }
        addFieldFocused = true
    }
}

private struct GoalRow: View {
    @EnvironmentObject var model: AppModel
    @Binding var item: ListItem
    let number: Int
    let onSubmit: () -> Void
    @State private var hovering = false

    private var kind: ListKind { model.settings.list.kind }
    private var crossedOut: Bool { kind == .checklist && item.done }

    var body: some View {
        HStack(spacing: 10) {
            marker.frame(width: 18)

            TextField("Goal", text: $item.text)
                .textFieldStyle(.plain)
                .strikethrough(crossedOut)
                .foregroundStyle(crossedOut ? .secondary : .primary)
                .onSubmit(onSubmit)

            if hovering {
                HStack(spacing: 6) {
                    Button { model.moveItem(item.id, by: -1) } label: { Image(systemName: "arrow.up") }
                        .help("Move up")
                    Button { model.moveItem(item.id, by: 1) } label: { Image(systemName: "arrow.down") }
                        .help("Move down")
                    Button { model.removeItem(item.id) } label: { Image(systemName: "trash") }
                        .help("Delete")
                }
                .buttonStyle(.borderless)
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Move up") { model.moveItem(item.id, by: -1) }
            Button("Move down") { model.moveItem(item.id, by: 1) }
            Divider()
            Button("Delete", role: .destructive) { model.removeItem(item.id) }
        }
    }

    @ViewBuilder
    private var marker: some View {
        switch kind {
        case .checklist:
            Button { model.toggleItem(item.id) } label: {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundStyle(item.done ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)
            .help(item.done ? "Mark as not done" : "Mark as done")
        case .bullets:
            Text("•").foregroundStyle(.secondary)
        case .numbered:
            Text("\(number).").monospacedDigit().foregroundStyle(.secondary)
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
