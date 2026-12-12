import Foundation
import XCTest
@testable import RicePaperCore

final class ApplicationPreferencesTests: XCTestCase {
    func testDefaultsHideDockAndRequestLoginOnce() {
        let preferences = ApplicationPreferences()
        XCTAssertFalse(preferences.showDockIcon)
        XCTAssertTrue(preferences.wantsLaunchAtLogin)
        XCTAssertTrue(LoginItemPolicy.shouldRegisterInitially(preferences, state: .notRegistered))
        for state in [LoginItemState.enabled, .requiresApproval, .notFound, .unavailable] {
            XCTAssertFalse(LoginItemPolicy.shouldRegisterInitially(preferences, state: state))
        }
    }

    func testSystemDisableOrRejectionNeverTriggersAutomaticReregistration() {
        var preferences = ApplicationPreferences()
        preferences.loginRegistrationAttempted = true
        XCTAssertFalse(LoginItemPolicy.shouldRegisterInitially(preferences, state: .notRegistered))
        XCTAssertFalse(LoginItemPolicy.shouldRegisterInitially(preferences, state: .requiresApproval))
        preferences.loginRegistrationAttempted = false
        preferences.wantsLaunchAtLogin = false
        XCTAssertFalse(LoginItemPolicy.shouldRegisterInitially(preferences, state: .notRegistered))
        XCTAssertFalse(LoginItemState.notRegistered.systemRequested)
        XCTAssertFalse(LoginItemState.notFound.systemRequested)
    }

    func testPreferencesPersistAndOlderStateWithoutFieldStillDecodes() throws {
        var state = AppState()
        XCTAssertNil(state.applicationPreferences)
        var preferences = ApplicationPreferences()
        preferences.showDockIcon = true
        preferences.loginRegistrationAttempted = true
        state.applicationPreferences = preferences
        let encoder = JSONEncoder()
        let reloaded = try JSONDecoder().decode(AppState.self, from: encoder.encode(state))
        XCTAssertEqual(reloaded, state)
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: encoder.encode(state)) as? [String: Any])
        old.removeValue(forKey: "applicationPreferences")
        XCTAssertNil(try JSONDecoder().decode(AppState.self, from: JSONSerialization.data(withJSONObject: old)).applicationPreferences)
    }
}
