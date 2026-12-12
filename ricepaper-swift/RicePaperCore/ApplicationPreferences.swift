import Foundation

struct ApplicationPreferences: Codable, Equatable {
    var showDockIcon = false
    var wantsLaunchAtLogin = true
    var loginRegistrationAttempted = false
}

enum LoginItemState: Equatable {
    case notRegistered, enabled, requiresApproval, notFound, unavailable
    var systemRequested: Bool { self == .enabled || self == .requiresApproval }
    var message: String {
        switch self {
        case .enabled: return "Enabled in macOS"
        case .requiresApproval: return "Approval or re-enabling is required in System Settings."
        case .notRegistered: return "Disabled in macOS. It will not be re-enabled automatically."
        case .notFound: return "macOS could not locate the login service."
        case .unavailable: return "On macOS 11–12, add Rice Paper manually in System Preferences → Users & Groups → Login Items."
        }
    }
}

enum LoginItemPolicy {
    static func shouldRegisterInitially(_ preferences: ApplicationPreferences, state: LoginItemState) -> Bool {
        preferences.wantsLaunchAtLogin && !preferences.loginRegistrationAttempted && state == .notRegistered
    }
}
