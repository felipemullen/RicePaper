import AppKit
import CoreGraphics
import SwiftUI

// Text presentation is independent of the optional wallpaper feasibility service.
final class DesktopWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var windows: [NSWindow] = []
    private var statusItem: NSStatusItem!
    private let statusPopover = NSPopover()
    private var missionControlTimer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private let model = AppModel()
    private let offlineDictionary = OfflineDictionaryModel()
    private lazy var applicationPreferences = ApplicationPreferencesModel(model: model)
    private var helpWindow: NSWindow?
    private var settingsWindow: NSWindow?
    private var exclusionsWindow: NSWindow?
    private let wallpaper = WallpaperService()
    private lazy var imageFolder = ImageFolderModel(wallpaper: wallpaper)
    private lazy var scheduler = ScheduleCoordinator(words: model, images: imageFolder)

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        buildMainMenu()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let icon = NSImage(named: "TrayIcon") {
            icon.size = NSSize(width: 18, height: 18)
            icon.isTemplate = true
            statusItem.button?.image = icon
        } else {
            statusItem.button?.title = "RP"
        }
        statusItem.button?.toolTip = "Rice Paper"
        statusItem.button?.setAccessibilityLabel("Rice Paper")
        statusItem.button?.target = self
        statusItem.button?.action = #selector(statusItemClicked)
        statusItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusPopover.behavior = .transient
        statusPopover.appearance = NSAppearance(named: .vibrantDark)
        statusPopover.delegate = self
        wallpaper.didChange = { [weak self] in self?.imageFolder.synchronize() }
        offlineDictionary.didChange = { [weak self] in self?.model.offlineDictionaryChanged() }
        _ = scheduler
        model.didChange = { [weak self] in
            self?.updateVocabulary()
            self?.applicationPreferences.synchronize()
            self?.scheduler.tick()
        }
        updateVocabulary()
        applicationPreferences.synchronize()
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.applicationPreferences.refreshStatus() }
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.rebuildWindows() }
        })
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification] {
            workspaceObservers.append(NSWorkspace.shared.notificationCenter.addObserver(
                forName: name, object: nil, queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.rebuildWindows()
                    self?.scheduler.tick()
                }
            })
        }
        rebuildWindows()
    }

    func applicationDidResignActive(_ notification: Notification) {
        statusPopover.performClose(nil)
    }

    private func buildMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        let applicationMenu = NSMenu(title: "Rice Paper")
        addItem("About Rice Paper…", action: #selector(about), to: applicationMenu)
        applicationMenu.addItem(.separator())
        addItem("Settings…", action: #selector(showSettings), to: applicationMenu, key: ",")
        applicationMenu.addItem(.separator())
        applicationMenu.addItem(withTitle: "Hide Rice Paper", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        applicationMenu.addItem(.separator())
        addItem("Quit Rice Paper", action: #selector(quit), to: applicationMenu, key: "q")
        appItem.submenu = applicationMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        let windowItem = NSMenuItem()
        let window = NSMenu(title: "Window")
        window.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        window.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowItem.submenu = window
        main.addItem(windowItem)
        NSApp.windowsMenu = window

        let helpItem = NSMenuItem()
        let help = NSMenu(title: "Help")
        addItem("Rice Paper Help…", action: #selector(showHelp), to: help)
        helpItem.submenu = help
        main.addItem(helpItem)
        NSApp.helpMenu = help
        NSApp.mainMenu = main
    }

    @objc private func showHelp() {
        statusPopover.performClose(nil)
        if helpWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 640),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "Rice Paper Help"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: HelpView())
            window.center()
            helpWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        helpWindow?.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        return false
    }

    private func addItem(_ title: String, action: Selector, to menu: NSMenu, key: String = "") {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
    }

    @objc private func statusItemClicked() {
        guard let event = NSApp.currentEvent else { return }
        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showStatusContextMenu(event)
        } else {
            togglePopover()
        }
    }

    private func showStatusContextMenu(_ event: NSEvent) {
        guard let button = statusItem.button else { return }
        statusPopover.performClose(nil)
        let menu = NSMenu()
        menu.autoenablesItems = false
        addItem("Next word", action: #selector(nextWordFromMenu), to: menu)
        addItem("Exclude current word", action: #selector(excludeCurrentWordFromMenu), to: menu)
        let canChangeWord = model.ready && model.currentWord != nil
        menu.items.forEach { $0.isEnabled = canChangeWord }
        addItem("Excluded words…", action: #selector(showExclusions), to: menu)
        menu.addItem(.separator())
        addItem("Quick settings", action: #selector(showQuickSettings), to: menu)
        addItem("Quit", action: #selector(quit), to: menu)
        NSMenu.popUpContextMenu(menu, with: event, for: button)
    }

    @objc private func nextWordFromMenu() { model.nextWord() }

    @objc private func excludeCurrentWordFromMenu() { model.excludeCurrent() }

    @objc private func showQuickSettings() {
        // Open after the context menu has finished tracking and released focus.
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !self.statusPopover.isShown else { return }
            self.togglePopover()
        }
    }

    @objc private func togglePopover() {
        guard let button = statusItem.button else { return }
        if statusPopover.isShown { statusPopover.performClose(nil); return }
        applicationPreferences.refreshStatus()
        let availableHeight = button.window?.screen?.visibleFrame.height ?? NSScreen.main?.visibleFrame.height ?? 900
        let height = max(360, min(1040, availableHeight - 60))
        let view = MenuBarPopoverView(model: model, imageFolder: imageFolder, offlineDictionary: offlineDictionary,
            height: height, openSettings: { [weak self] in self?.showSettings() },
            showExclusions: { [weak self] in self?.showExclusions() },
            showHelp: { [weak self] in self?.showHelp() }, showAbout: { [weak self] in self?.about() },
            quit: { [weak self] in self?.quit() })
        statusPopover.contentViewController = NSHostingController(rootView: view)
        statusPopover.contentSize = NSSize(width: 560, height: height)
        NSApp.activate(ignoringOtherApps: true)
        statusPopover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        button.state = .on
        if let window = statusPopover.contentViewController?.view.window {
            // NSPopover.behavior controls outside clicks; its window needs a separate
            // collection behavior to disappear during Mission Control.
            window.collectionBehavior = [.transient, .ignoresCycle]
            window.hidesOnDeactivate = true
            window.makeKey()
        }
    }

    func popoverDidShow(_ notification: Notification) {
        missionControlTimer?.invalidate()
        // Focus notifications can arrive only after Mission Control exits. Watch
        // its visible Dock surfaces instead, and only while this popover is open.
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.dismissPopoverForMissionControl() }
        }
        timer.tolerance = 0.02
        missionControlTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        dismissPopoverForMissionControl()
    }

    private func dismissPopoverForMissionControl() {
        guard statusPopover.isShown,
              let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first,
              let windowInfo = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] else { return }
        let displayBounds = NSScreen.screens.compactMap { screen -> CGRect? in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            return CGDisplayBounds(number.uint32Value)
        }
        let missionControlVisible = windowInfo.contains { info in
            guard (info[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value == dock.processIdentifier,
                  let layer = (info[kCGWindowLayer as String] as? NSNumber)?.intValue else { return false }
            // Exposé uses layer 18. Newer macOS versions also use a display-sized
            // layer-20 surface; the ordinary Dock occupies only part of a display.
            if layer == 18 { return true }
            guard layer == 20,
                  let rawBounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: rawBounds as CFDictionary) else { return false }
            return displayBounds.contains { display in
                abs(bounds.minX - display.minX) <= 2 && abs(bounds.minY - display.minY) <= 2 &&
                abs(bounds.width - display.width) <= 2 && abs(bounds.height - display.height) <= 2
            }
        }
        guard missionControlVisible else { return }
        // Remove the window immediately rather than animating over Mission Control.
        let animated = statusPopover.animates
        statusPopover.animates = false
        statusPopover.close()
        statusPopover.animates = animated
    }

    func popoverWillClose(_ notification: Notification) {
        missionControlTimer?.invalidate()
        missionControlTimer = nil
    }

    func popoverDidClose(_ notification: Notification) { statusItem.button?.state = .off }

    @objc private func rebuildWindows() {
        windows.forEach { $0.close() }
        windows.removeAll()
        for screen in NSScreen.screens {
            let window = DesktopWindow(contentRect: screen.frame, styleMask: .borderless,
                                       backing: .buffered, defer: false, screen: screen)
            window.isReleasedWhenClosed = false
            window.setFrame(screen.frame, display: false)
            window.backgroundColor = .clear
            window.isOpaque = false
            window.hasShadow = false
            window.ignoresMouseEvents = true
            window.hidesOnDeactivate = false
            window.isExcludedFromWindowsMenu = true
            // Candidate ordering: above desktop wallpaper, below Finder icons.
            // Acceptance testing must establish behavior on each supported macOS.
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            let content = OverlayContentView(frame: NSRect(origin: .zero, size: screen.frame.size))
            content.setAccessibilityElement(false)
            content.entry = model.entry
            content.preferences = model.effectiveText
            content.safeBounds = NSRect(x: screen.visibleFrame.minX - screen.frame.minX,
                y: screen.frame.maxY - screen.visibleFrame.maxY,
                width: screen.visibleFrame.width, height: screen.visibleFrame.height)
            window.contentView = content
            window.orderFrontRegardless()
            windows.append(window)
        }
    }

    private func updateVocabulary() {
        for window in windows {
            guard let view = window.contentView as? OverlayContentView else { continue }
            view.entry = model.entry
            view.preferences = model.effectiveText
            view.needsDisplay = true
        }
    }

    @objc private func showSettings() {
        statusPopover.performClose(nil)
        applicationPreferences.refreshStatus()
        if settingsWindow == nil {
            let view = SettingsView(model: model, imageFolder: imageFolder, offlineDictionary: offlineDictionary, applicationPreferences: applicationPreferences)
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 620, height: 640),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "Rice Paper Settings"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: view)
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func showExclusions() {
        statusPopover.performClose(nil)
        if exclusionsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 380),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "Excluded Words"
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: ExcludedWordsView(model: model))
            window.center()
            exclusionsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        exclusionsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func about() {
        statusPopover.performClose(nil)
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "Rice Paper",
            .applicationVersion: (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0") +
                " (" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1") + ")",
            .credits: NSAttributedString(string: "Native Swift development build\nOriginal artwork and content by Felipe Mullen\nJMdict: Electronic Dictionary Research and Development Group · CC BY-SA 4.0\nDictionary attribution and license links are available in Rice Paper Help.")
        ])
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !imageFolder.busy, model.prepareToTerminate() else { return .terminateCancel }
        guard wallpaper.hasRecovery else { return .terminateNow }
        if wallpaper.restore() { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Wallpaper recovery is incomplete"
        alert.informativeText = "The recovery journal will remain available on next launch. Reconnect missing displays or restore before quitting if possible."
        alert.addButton(withTitle: "Keep Running")
        alert.addButton(withTitle: "Quit with Recovery Saved")
        return alert.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
    }

    @objc private func quit() { statusPopover.performClose(nil); NSApp.terminate(nil) }

    func applicationWillTerminate(_ notification: Notification) {
        missionControlTimer?.invalidate()
        windows.forEach { $0.close() }
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        workspaceObservers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
    }
}

@main
struct RicePaperApplication {
    @MainActor static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
