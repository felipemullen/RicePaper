import SwiftUI

private enum LegalDocument: String, Identifiable {
    case privacy = "PrivacyPolicy", thirdParty = "ThirdPartyNotices", dictionaryLicense = "CC-BY-SA-4.0"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .privacy: return "Privacy Policy"
        case .thirdParty: return "Third-party Notices"
        case .dictionaryLicense: return "Dictionary License"
        }
    }
}

struct HelpView: View {
    @State private var legalDocument: LegalDocument?
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Rice Paper Help").font(.largeTitle)
                section("Getting started", "Click the Rice Paper menu bar icon to open the control panel. Choose lists, text options, positions, sizes, and schedules directly. The footer gear opens additional Settings, exclusions, Help, About, and Quit actions. Text stays at desktop level. Closing Settings leaves Rice Paper running; use Quit Rice Paper to exit.")
                section("Words and text", "Choose a bundled list or link a UTF-8 file with one word per line. Authorize its containing folder so edits and editor replacements remain linked. Invalid or missing edits keep the last valid list. Six text fields, nine positions, two sizes, light/dark/backed text styles, and the compact preview update immediately. Excluding every word clears the text until you restore a word or choose another list.")
                section("Schedules", "Word and image schedules are independent. Manual Next resets only its own schedule. After sleep, each overdue eligible stream advances once. Folder wallpapers must be explicitly enabled before image schedules can change wallpaper.")
                section("Dictionary and privacy", "Bundled definitions are used first. An installed offline dictionary resolves other words locally without provider calls, including unmatched words. Otherwise cached results and, when enabled, Jisho supply definitions. Online lookup sends the current word to Jisho, including custom words. Settings provides an online switch, cache clear, and explicit offline download/removal. Downloads do not start on launch or lookup.")
                section("Optional wallpapers", "Link a folder of static JPEG, PNG, or TIFF images, then explicitly enable it. Stop & Restore restores only wallpapers Rice Paper still owns. Manual wallpaper changes pause that display and are preserved. After an interrupted session, use Restore / Recover Wallpaper. Dynamic/video wallpapers and inactive-Space restoration remain unsupported in this development build.")
                section("Dock and login", "Show Rice Paper in the Dock is a saved option; clicking its Dock icon opens Settings. Automatic login registration is available on macOS 13 and later and may require system approval. A system disable is respected. On macOS 11–12, add the installed app manually in System Preferences → Users & Groups → Login Items. Open Login Items in Settings to review macOS status.")
                section("Recovery and errors", "Settings save immediately. Failed writes retain the previous visible state. If saved settings are unreadable, Settings offers Back Up & Reset while keeping wallpaper recovery, offline downloads, and system login items. Relink files/folders if their access expires. Offline download failures retain the existing installed dictionary. Remove/reinstall an invalid offline database; it will not silently send your words online. The development build's minimum supported OS and signed distribution behavior remain under validation.")
                HStack {
                    Button("Privacy Policy…") { legalDocument = .privacy }
                    Button("Third-party Notices…") { legalDocument = .thirdParty }
                    Button("Dictionary License…") { legalDocument = .dictionaryLicense }
                }
                Text("Dictionary sources").font(.headline)
                Text("Original Rice Paper artwork/content: Felipe Mullen. JMdict: Electronic Dictionary Research and Development Group, CC BY-SA 4.0. Rice Paper selects/indexes English glosses and converts readings to romaji locally.")
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Link("Jisho", destination: URL(string: "https://jisho.org/about")!)
                    Link("JMdict source", destination: URL(string: "https://www.edrdg.org/dokuwiki/doku.php?id=start")!)
                    Link("Dictionary license", destination: URL(string: "https://www.edrdg.org/edrdg/newlic.html")!)
                }
            }.padding(24)
        }.frame(minWidth: 600, minHeight: 560)
        .sheet(item: $legalDocument) { LegalNoticeView(document: $0) }
    }

    private func section(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Text(body).fixedSize(horizontal: false, vertical: true)
        }
    }
}


private struct LegalNoticeView: View {
    var document: LegalDocument
    @Environment(\.presentationMode) private var presentation
    private var contents: String {
        guard let url = Bundle.main.url(forResource: document.rawValue, withExtension: "txt", subdirectory: "Legal"),
              let contents = try? String(contentsOf: url, encoding: .utf8) else {
            return "The bundled notice could not be opened. Please reinstall the app."
        }
        return contents
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(document.title).font(.title2)
            ScrollView {
                if #available(macOS 12, *) {
                    Text(contents).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(contents).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            HStack {
                Spacer()
                Button("Done") { presentation.wrappedValue.dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width: 620, height: 560)
    }
}
