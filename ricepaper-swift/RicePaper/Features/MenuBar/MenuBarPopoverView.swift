import AppKit
import SwiftUI

struct MenuBarPopoverView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var imageFolder: ImageFolderModel
    @ObservedObject var offlineDictionary: OfflineDictionaryModel
    var height: CGFloat
    var openSettings: () -> Void
    var showExclusions: () -> Void
    var showHelp: () -> Void
    var showAbout: () -> Void
    var quit: () -> Void

    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0" }
    private func textBinding<Value>(_ path: WritableKeyPath<TextPreferences, Value>) -> Binding<Value> {
        Binding(get: { model.state.text[keyPath: path] }, set: { value in model.update { $0.text[keyPath: path] = value } })
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 20) {
                Image(nsImage: NSImage(named: NSImage.applicationIconName) ?? NSImage())
                    .resizable().frame(width: 96, height: 96).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Rice Paper").font(.system(size: 30, weight: .regular))
                    Text("Version \(version)").font(.caption).foregroundColor(.secondary)
                    Text("by Felipe Mullen").font(.callout)
                }
                Spacer(minLength: 0)
            }.padding(.horizontal, 40).padding(.vertical, 20)
            Divider().padding(.horizontal, 22)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if model.loading { ProgressView("Loading vocabulary…") }
                    if let error = model.error {
                        Text(error).font(.caption).foregroundColor(.red).fixedSize(horizontal: false, vertical: true)
                        if model.readOnly && !model.loading { Button("Review Settings…", action: openSettings) }
                    }
                    row("Images") {
                        Picker("Images", selection: Binding(get: { imageFolder.enabled }, set: { enabled in
                            if enabled {
                                if imageFolder.state.folder == nil { imageFolder.chooseFolder() }
                                else { imageFolder.enable() }
                            } else { imageFolder.stop() }
                        })) {
                            Text("Keep Current Wallpaper").tag(false)
                            Text("Folder Wallpapers").tag(true)
                        }.labelsHidden().disabled(imageFolder.busy)
                        Button("Choose…") { imageFolder.chooseFolder() }.disabled(!imageFolder.canChoose)
                    }
                    if imageFolder.canEnable || imageFolder.canRestore {
                        detail {
                            HStack {
                                if imageFolder.canEnable { Button("Enable…") { imageFolder.enable() } }
                                if imageFolder.canRestore { Button("Stop & Restore") { imageFolder.stop() } }
                            }.font(.caption)
                        }
                    }
                    row("Word List") {
                        Picker("Word list", selection: Binding(get: { model.state.selectedList }, set: model.selectList)) {
                            if !model.availableLists.contains(where: { $0.id == model.state.selectedList }) {
                                Text(model.loading ? "Loading…" : "Unavailable list").tag(model.state.selectedList)
                            }
                            ForEach(model.availableLists) { Text($0.name).tag($0.id) }
                        }.labelsHidden().disabled(!model.ready)
                        Button("Choose…") { model.chooseCustomList() }.disabled(!model.ready || model.linking)
                    }
                    row("Text Options", alignment: .top) {
                        VStack(alignment: .leading, spacing: 5) {
                            Toggle("Kanji (where applicable)", isOn: textBinding(\.word))
                            Toggle("Furigana / kana reading", isOn: textBinding(\.reading))
                            Toggle("Romaji", isOn: textBinding(\.romaji))
                            Toggle("English definition", isOn: textBinding(\.definition))
                            Toggle("English sentence", isOn: textBinding(\.englishSentence))
                            Toggle("Japanese sentence", isOn: textBinding(\.japaneseSentence))
                        }.toggleStyle(CheckboxToggleStyle()).disabled(!model.ready)
                    }
                    row("Text Position", alignment: .top) {
                        positionPreview.disabled(!model.ready)
                    }
                    row("Primary Text Size") {
                        Slider(value: Binding(get: { model.effectiveText.primaryScale },
                            set: { model.setTextScale(\.primaryScale, value: $0) }), in: 0.5...1)
                            .accessibilityLabel("Primary text size").disabled(!model.ready)
                    }
                    row("Secondary Text Size") {
                        Slider(value: Binding(get: { model.effectiveText.secondaryScale },
                            set: { model.setTextScale(\.secondaryScale, value: $0) }), in: 0.5...1)
                            .accessibilityLabel("Secondary text size").disabled(!model.ready)
                    }
                    row("Text Style") {
                        Picker("Text style", selection: Binding(get: { model.state.text.appearance ?? .light },
                            set: { appearance in model.update { $0.text.appearance = appearance } })) {
                            ForEach(TextAppearance.allCases) { Text($0.title).tag($0) }
                        }.labelsHidden().disabled(!model.ready)
                    }
                    row("Word Selection", alignment: .top) {
                        Picker("Word selection", selection: Binding(get: { model.state.randomOrder },
                            set: { random in model.update { $0.randomOrder = random } })) {
                            Text("In Order").tag(false)
                            Text("Random").tag(true)
                        }.labelsHidden().pickerStyle(RadioGroupPickerStyle()).disabled(!model.ready)
                    }
                    if imageFolder.enabled {
                        compactSchedule("Image Change", schedule: imageFolder.schedule,
                            enabled: imageFolder.canEditSchedule, configure: imageFolder.configureSchedule)
                    }
                    compactSchedule("Word Change", schedule: model.schedule,
                        enabled: model.ready, configure: model.configureSchedule)
                    if model.currentWord == nil && !model.loading {
                        detail { Button("No eligible words — manage exclusions…", action: showExclusions).font(.caption) }
                    }
                    if imageFolder.enabled, let reason = imageFolder.automaticPauseReason {
                        detail { Text(reason).font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true) }
                    }
                }.padding(.horizontal, 22).padding(.vertical, 14)
            }
            Divider().padding(.horizontal, 22)
            HStack(spacing: 10) {
                Button("Next Word") { model.nextWord() }.disabled(!model.ready || model.currentWord == nil)
                if imageFolder.enabled {
                    Button("Next Image") { imageFolder.nextImage() }.disabled(!imageFolder.canAdvance)
                }
                Spacer()
                Menu {
                    Button("Settings…", action: openSettings)
                    Button("Exclude Current Word") { model.excludeCurrent() }.disabled(!model.ready || model.currentWord == nil)
                    Button("Excluded Words…", action: showExclusions)
                    Divider()
                    Button("Rice Paper Help…", action: showHelp)
                    Button("About Rice Paper…", action: showAbout)
                    Divider()
                    Button("Quit Rice Paper", action: quit)
                } label: { Image(systemName: "gearshape") }
                .menuStyle(BorderlessButtonMenuStyle()).fixedSize().accessibilityLabel("More Rice Paper actions")
            }.padding(.horizontal, 22).padding(.vertical, 14)
        }
        .frame(width: 560, height: height)
        .background(PopoverMaterial())
        .environment(\.colorScheme, .dark)
    }

    private func row<Content: View>(_ title: String, alignment: VerticalAlignment = .center,
                                    @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: alignment, spacing: 14) {
            Text(title).font(.callout).frame(width: 132, alignment: .trailing)
            HStack(spacing: 8, content: content).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func detail<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 14) {
            Color.clear.frame(width: 132, height: 1)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private var positionPreview: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                VocabularyPreview(entry: model.entry, preferences: model.effectiveText)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                VStack(spacing: 0) {
                    ForEach(0..<3) { row in
                        HStack(spacing: 0) {
                            ForEach(0..<3) { column in
                                let anchor = TextAnchor.allCases[row * 3 + column]
                                let selected = model.state.text.anchor == anchor
                                Button { model.update { $0.text.anchor = anchor } } label: {
                                    Rectangle()
                                        .fill(selected ? Color.accentColor.opacity(0.08) : Color.clear)
                                        .overlay(Rectangle().stroke(
                                            selected ? Color.accentColor : Color.white.opacity(0.15),
                                            lineWidth: selected ? 2 : 0.5))
                                        .contentShape(Rectangle())
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                }
                                .buttonStyle(PlainButtonStyle())
                                .accessibilityLabel(anchor.name)
                                .accessibilityValue(selected ? "Selected" : "Not selected")
                                .help("Position text: " + anchor.name)
                            }
                        }
                    }
                }
            }
            .frame(height: 210)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Text position and live preview")
            Text("Click a region to position the text.")
                .font(.caption).foregroundColor(.secondary)
        }
    }
    private func compactSchedule(_ title: String, schedule: StreamSchedule, enabled: Bool,
                                 configure: @escaping (Bool, Int, ScheduleUnit) -> Void) -> some View {
        row(title) {
            Toggle("", isOn: Binding(get: { schedule.enabled }, set: { configure($0, schedule.count, schedule.unit) }))
                .labelsHidden().toggleStyle(CheckboxToggleStyle()).accessibilityLabel("\(title) automatically")
            Text("every").font(.callout).foregroundColor(.secondary)
            Stepper(value: Binding(get: { schedule.count }, set: { configure(schedule.enabled, $0, schedule.unit) }), in: 1...999) {
                Text("\(schedule.count)").frame(minWidth: 24, alignment: .trailing)
            }.fixedSize().disabled(!schedule.enabled).accessibilityLabel("\(title) interval")
            Picker("Unit", selection: Binding(get: { schedule.unit }, set: { configure(schedule.enabled, schedule.count, $0) })) {
                ForEach(ScheduleUnit.allCases) { Text($0.title).tag($0) }
            }.labelsHidden().frame(maxWidth: .infinity).disabled(!schedule.enabled).accessibilityLabel("\(title) interval unit")
        }.disabled(!enabled)
    }
}

private struct PopoverMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
