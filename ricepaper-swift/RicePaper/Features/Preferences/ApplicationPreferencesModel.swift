import AppKit
import Combine
import ServiceManagement

@MainActor
final class ApplicationPreferencesModel: ObservableObject {
    @Published private(set) var loginState = LoginItemState.unavailable
    @Published private(set) var loginError: String?
    @Published private(set) var dockError: String?
    private let model: AppModel
    private var initialHandled = false
    private var synchronizing = false
    private var timer: Timer?

    init(model: AppModel) {
        self.model = model
        refreshStatus()
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshStatus() }
        }
    }

    var supportsAutomaticLogin: Bool {
        if #available(macOS 13, *) { return true }
        return false
    }

    func refreshStatus() {
        let state: LoginItemState
        if #available(macOS 13, *) {
            switch SMAppService.mainApp.status {
            case .enabled: state = .enabled
            case .notRegistered: state = .notRegistered
            case .requiresApproval: state = .requiresApproval
            case .notFound: state = .notFound
            @unknown default: state = .notFound
            }
        } else { state = .unavailable }
        if state != loginState { loginState = state }
    }

    // Called after validated state loads and on state changes. Reading status never re-registers.
    func synchronize() {
        guard model.ready, !synchronizing else { return }
        synchronizing = true
        defer { synchronizing = false }
        let preferences = model.applicationPreferences
        applyDockVisibility(preferences.showDockIcon, reportError: false)
        guard !initialHandled else { return }
        initialHandled = true
        refreshStatus()
        guard supportsAutomaticLogin, !preferences.loginRegistrationAttempted else { return }
        let shouldRegister = LoginItemPolicy.shouldRegisterInitially(preferences, state: loginState)
        // Persist BEFORE the system call: rejection or interruption cannot cause a launch-time retry loop.
        guard model.update({ state in
            var preferences = state.applicationPreferences ?? ApplicationPreferences()
            preferences.loginRegistrationAttempted = true
            state.applicationPreferences = preferences
        }) else { return }
        if shouldRegister { applyLoginRequest(true) }
    }

    func setDockVisible(_ visible: Bool) {
        guard model.ready else { return }
        guard model.update({
            var preferences = $0.applicationPreferences ?? ApplicationPreferences()
            preferences.showDockIcon = visible
            $0.applicationPreferences = preferences
        }) else { return }
        applyDockVisibility(visible, reportError: true)
    }

    private func applyDockVisibility(_ visible: Bool, reportError: Bool) {
        let policy: NSApplication.ActivationPolicy = visible ? .regular : .accessory
        if NSApp.activationPolicy() == policy || NSApp.setActivationPolicy(policy) {
            dockError = nil
        } else if reportError {
            dockError = "macOS could not change Dock visibility. Try the setting again."
        }
    }

    var loginNeedsAttention: Bool {
        loginError != nil || loginState == .requiresApproval
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard model.ready, supportsAutomaticLogin else { return }
        guard model.update({
            var preferences = $0.applicationPreferences ?? ApplicationPreferences()
            preferences.wantsLaunchAtLogin = enabled
            preferences.loginRegistrationAttempted = true
            $0.applicationPreferences = preferences
        }) else { return }
        applyLoginRequest(enabled)
    }

    func retryLoginRequest() { setLaunchAtLogin(model.applicationPreferences.wantsLaunchAtLogin) }

    private func applyLoginRequest(_ enabled: Bool) {
        guard #available(macOS 13, *) else { return }
        do {
            refreshStatus()
            if enabled {
                if loginState == .notRegistered || loginState == .notFound { try SMAppService.mainApp.register() }
            } else if loginState == .enabled || loginState == .requiresApproval {
                try SMAppService.mainApp.unregister()
            }
            loginError = nil
        } catch { loginError = error.localizedDescription }
        refreshStatus()
    }

    func openLoginSettings() {
        if #available(macOS 13, *) {
            SMAppService.openSystemSettingsLoginItems()
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration()) { _, _ in }
        }
    }
}
