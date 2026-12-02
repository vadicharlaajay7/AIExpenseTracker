//
//  AppLockManager.swift
//  AIExpenseTracker
//
//  Optional lock for History and Dashboard using Face ID / Touch ID with device-passcode fallback.
//

import Foundation
import LocalAuthentication
import Combine
protocol Authenticating {
    var canAuthenticate: Bool { get }
    func authenticate(reason: String) async -> Bool
}

struct SystemAuthenticator: Authenticating {
    var canAuthenticate: Bool {
        var error: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        } catch {
            return false        // cancelled, failed, or not available
        }
    }
}

@MainActor
final class AppLockManager: ObservableObject {
    static let enabledKey = "appLockEnabled"

    @Published private(set) var isEnabled: Bool
    @Published private(set) var isLocked: Bool
    @Published var errorMessage: String?

    private let authenticator: Authenticating
    private let defaults: UserDefaults

    init(authenticator: Authenticating = SystemAuthenticator(), defaults: UserDefaults = .standard) {
        self.authenticator = authenticator
        self.defaults = defaults
        let enabled = defaults.bool(forKey: Self.enabledKey)
        isEnabled = enabled
        isLocked = enabled              // a cold launch always starts locked
    }

    /// Turning the lock on or off both require authentication, so a borrowed unlocked phone cannot disable it.
    func setEnabled(_ enable: Bool) async {
        errorMessage = nil
        guard enable != isEnabled else { return }

        if enable, !authenticator.canAuthenticate {
            errorMessage = "Set a passcode on this device to use App Lock."
            return
        }
        let ok = await authenticator.authenticate(reason: enable ? "Turn on App Lock" : "Turn off App Lock")
        guard ok else {
            errorMessage = enable ? "App Lock was not turned on." : "App Lock is still on."
            return
        }

        isEnabled = enable
        isLocked = false
        defaults.set(enable, forKey: Self.enabledKey)
    }

    /// Call when the app goes to the background.
    func lockIfNeeded() {
        if isEnabled { isLocked = true }
    }

    func unlock() async {
        guard isEnabled, isLocked else { return }
        if await authenticator.authenticate(reason: "Unlock your expenses") {
            isLocked = false
        }
    }

    /// For sensitive actions (like deleting all history) while the app is already unlocked.
    func reauthenticate(reason: String) async -> Bool {
        guard isEnabled else { return true }
        return await authenticator.authenticate(reason: reason)
    }
}
