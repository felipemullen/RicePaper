import SwiftUI

struct SettingsView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var imageFolder: ImageFolderModel
    @ObservedObject var offlineDictionary: OfflineDictionaryModel
    @ObservedObject var applicationPreferences: ApplicationPreferencesModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Image(nsImage: NSImage(named: NSImage.applicationIconName) ?? NSImage()).resizable().frame(width: 48, height: 48)
                    VStack(alignment: .leading) {
                        Text("Rice Paper").font(.title)
                        Text("by Felipe Mullen").foregroundColor(.secondary)
                    }
                    Spacer()
                }
                if model.loading { ProgressView("Loading vocabulary…") }
                if let error = model.error {
                    Text(error).foregroundColor(.red).fixedSize(horizontal: false, vertical: true)
                    if model.readOnly && !model.loading && !model.lists.isEmpty {
                        Button("Reset Unreadable Settings…") { model.recoverSettings() }
                    }
                }
                GroupBox(label: Text("Application")) {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("Show Rice Paper in the Dock", isOn: Binding(
                            get: { model.applicationPreferences.showDockIcon }, set: applicationPreferences.setDockVisible))
                            .toggleStyle(SwitchToggleStyle())
                            .disabled(!model.ready)
                        if let error = applicationPreferences.dockError { Text(error).font(.caption).foregroundColor(.red) }
                        Toggle("Launch at login", isOn: Binding(get: { applicationPreferences.loginState.systemRequested },
                            set: applicationPreferences.setLaunchAtLogin))
                            .toggleStyle(SwitchToggleStyle())
                            .disabled(!model.ready || !applicationPreferences.supportsAutomaticLogin)
                        Text(applicationPreferences.loginState.message).font(.caption).foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let error = applicationPreferences.loginError { Text(error).font(.caption).foregroundColor(.red) }
                        if applicationPreferences.loginNeedsAttention {
                            HStack {
                                Button("Open Login Items…") { applicationPreferences.openLoginSettings() }
                                if applicationPreferences.supportsAutomaticLogin {
                                    Button("Retry Saved Login Preference") { applicationPreferences.retryLoginRequest() }.disabled(!model.ready)
                                }
                            }
                        }
                    }.padding(8)
                }
                if let custom = model.state.customList {
                    GroupBox(label: Text("Linked Word File")) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(custom.url.path).font(.caption).foregroundColor(.secondary)
                            if let status = model.linkStatus {
                                Text(status).font(.caption).foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Button("Unlink Word File") { model.unlinkCustomList() }
                                .disabled(!model.ready || model.linking)
                        }.padding(8)
                    }
                }
                GroupBox(label: Text("Dictionary")) {
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle("Look up missing definitions online", isOn: Binding(get: { model.onlineLookupEnabled },
                            set: model.setOnlineLookup)).disabled(!model.ready)
                        Text("When enabled, definitions and examples for the current word will be retrieved from jisho.org")
                            .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                        HStack {
                            Button("Retry Lookup") { model.retryLookup() }.disabled(!model.ready || model.currentWord == nil)
                            Button("Clear Cached Definitions") { model.clearDictionaryCache() }
                        }
                        HStack {
                            Link("Jisho", destination: URL(string: "https://jisho.org/about")!)
                            Link("JMdict attribution & license", destination: URL(string: "https://www.edrdg.org/edrdg/newlic.html")!)
                        }.font(.caption)
                        Text("Dictionary data: JMdict, © Electronic Dictionary Research and Development Group, CC BY-SA 4.0. Selection, formatting, and romaji are produced locally. No sentence scraping is used.")
                            .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                        Divider()
                        Text("Offline Dictionary").font(.headline)
                        Text("The offline dictionary will allow definition lookups when not connected to the internet. This is optional and can be removed")
                            .font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true)
                        Text(offlineDictionary.phase).font(.caption)
                        if let info = offlineDictionary.installed {
                            Text("JMdict \(info.version) · \(info.entries) entries · " +
                                ByteCountFormatter.string(fromByteCount: info.bytes, countStyle: .file))
                                .font(.caption).foregroundColor(.secondary)
                        } else {
                            Text("Download: 61.4 MB. Free space required: 512 MB while indexing.")
                                .font(.caption).foregroundColor(.secondary)
                        }
                        if let progress = offlineDictionary.progress {
                            ProgressView(value: progress).accessibilityLabel("Offline dictionary progress")
                        }
                        if let error = offlineDictionary.error {
                            Text(error).font(.caption).foregroundColor(.red).fixedSize(horizontal: false, vertical: true)
                        }
                        HStack {
                            Button(offlineDictionary.installed == nil ? "Download Offline Dictionary" : "Reinstall Dictionary") {
                                offlineDictionary.download()
                            }.disabled(offlineDictionary.busy)
                            if offlineDictionary.busy {
                                Button("Cancel") { offlineDictionary.cancel() }.disabled(!offlineDictionary.canCancel)
                            }
                            Button("Remove Download") { offlineDictionary.remove() }
                                .disabled(offlineDictionary.busy || !offlineDictionary.hasFile)
                        }
                    }.padding(8)
                }
                if let folder = imageFolder.state.folder {
                    GroupBox(label: Text("Linked Wallpaper Folder")) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(folder.url.path).font(.caption).foregroundColor(.secondary)
                            Text(imageFolder.folderStatus).font(.caption).fixedSize(horizontal: false, vertical: true)
                            if let error = imageFolder.error { Text(error).foregroundColor(.red).font(.caption) }
                            Button("Unlink Wallpaper Folder") { imageFolder.unlink() }.disabled(!imageFolder.canChoose)
                        }.padding(8)
                    }
                }
            }.padding(24)
        }.frame(minWidth: 580, minHeight: 520)
    }
}

struct ExcludedWordsView: View {
    @ObservedObject var model: AppModel
    @State private var selection: String?
    @State private var addingWord = false
    @State private var newWord = ""

    private var trimmedWord: String { newWord.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canAdd: Bool {
        model.ready && !trimmedWord.isEmpty && !model.state.excluded.contains(trimmedWord)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Excluded Words").font(.title2)
            Text("Exclusions apply across all word lists.")
                .foregroundColor(.secondary)
            if let error = model.error { Text(error).foregroundColor(.red) }
            VStack(spacing: 0) {
                HStack {
                    Text("Word")
                    Spacer()
                }.padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Color(NSColor.controlBackgroundColor))
                Divider()
                ExcludedWordsTable(words: model.state.excluded, selection: $selection)
                Divider()
                HStack(spacing: 0) {
                    Button {
                        newWord = ""
                        addingWord = true
                    } label: {
                        Image(systemName: "plus").frame(width: 30, height: 28)
                    }.accessibilityLabel("Add excluded word").disabled(!model.ready)
                    Divider().frame(height: 20)
                    Button {
                        guard let word = selection else { return }
                        model.restore(word)
                        if !model.state.excluded.contains(word) { selection = nil }
                    } label: {
                        Image(systemName: "minus").frame(width: 30, height: 28)
                    }.accessibilityLabel("Remove selected exclusion")
                        .disabled(!model.ready || selection == nil)
                    Spacer()
                }.buttonStyle(BorderlessButtonStyle())
                    .background(Color(NSColor.controlBackgroundColor))
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(NSColor.separatorColor)))
        }.padding(20).frame(minWidth: 420, minHeight: 320)
        .sheet(isPresented: $addingWord) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Add Excluded Word").font(.headline)
                TextField("Japanese word", text: $newWord, onCommit: addWord)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                if !trimmedWord.isEmpty && model.state.excluded.contains(trimmedWord) {
                    Text("This word is already excluded.").font(.caption).foregroundColor(.secondary)
                }
                if let error = model.error { Text(error).font(.caption).foregroundColor(.red) }
                HStack {
                    Spacer()
                    Button("Cancel") { addingWord = false }.keyboardShortcut(.cancelAction)
                    Button("Add", action: addWord).keyboardShortcut(.defaultAction).disabled(!canAdd)
                }
            }.padding(20).frame(width: 340)
        }
    }

    private func addWord() {
        guard canAdd else { return }
        let word = trimmedWord
        if model.excludeWord(word) {
            selection = word
            addingWord = false
        }
    }
}

private struct ExcludedWordsTable: NSViewRepresentable {
    var words: [String]
    @Binding var selection: String?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let table = NSTableView()
        table.style = .fullWidth
        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("word"))
        table.addTableColumn(column)
        table.headerView = nil
        table.usesAlternatingRowBackgroundColors = true
        table.allowsMultipleSelection = false
        table.allowsEmptySelection = true
        table.selectionHighlightStyle = .regular
        table.rowHeight = 28
        table.intercellSpacing = NSSize(width: 0, height: 0)
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.dataSource = context.coordinator
        table.delegate = context.coordinator
        table.setAccessibilityLabel("Excluded words")
        let scroll = NSScrollView()
        scroll.borderType = .noBorder
        scroll.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
        scroll.automaticallyAdjustsContentInsets = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = table
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let table = scroll.documentView as? NSTableView else { return }
        let coordinator = context.coordinator
        coordinator.parent = self
        coordinator.updating = true
        defer { coordinator.updating = false }
        if coordinator.words != words {
            coordinator.words = words
            table.deselectAll(nil)
            table.reloadData()
            table.noteHeightOfRows(withIndexesChanged: IndexSet(integersIn: 0..<words.count))
            table.needsDisplay = true
            scroll.contentView.needsDisplay = true
        }
        let row = selection.flatMap { words.firstIndex(of: $0) }
        if let row = row {
            if table.selectedRow != row { table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false) }
        } else if table.selectedRow != -1 {
            table.deselectAll(nil)
        }
    }

    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        var parent: ExcludedWordsTable
        var words: [String] = []
        var updating = false
        init(_ parent: ExcludedWordsTable) { self.parent = parent }

        func numberOfRows(in tableView: NSTableView) -> Int { words.count }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            let cell = NSTableCellView()
            let text = NSTextField(labelWithString: words[row])
            text.font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
            text.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(text)
            cell.textField = text
            NSLayoutConstraint.activate([
                text.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 10),
                text.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -10),
                text.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
            ])
            return cell
        }

        func tableViewSelectionDidChange(_ notification: Notification) {
            guard !updating, let table = notification.object as? NSTableView else { return }
            parent.selection = words.indices.contains(table.selectedRow) ? words[table.selectedRow] : nil
        }
    }
}
