import XCTest
@testable import AIExpenseTracker

private final class MockAuthenticator: Authenticating {
    var canAuthenticate = true
    var succeeds = true
    private(set) var reasons: [String] = []

    func authenticate(reason: String) async -> Bool {
        reasons.append(reason)
        return succeeds
    }
}

@MainActor
final class AppLockManagerTests: XCTestCase {
    private var auth: MockAuthenticator!
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() async throws {
        auth = MockAuthenticator()
        suiteName = "AppLockManagerTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        auth = nil
    }

    private func makeManager() -> AppLockManager {
        AppLockManager(authenticator: auth, defaults: defaults)
    }

    func testStartsUnlockedWhenLockIsOff() {
        let manager = makeManager()
        XCTAssertFalse(manager.isEnabled)
        XCTAssertFalse(manager.isLocked)
    }

    func testColdLaunchWithLockEnabledStartsLocked() {
        defaults.set(true, forKey: AppLockManager.enabledKey)
        XCTAssertTrue(makeManager().isLocked)
    }

    func testEnablingRequiresSuccessfulAuthentication() async {
        let manager = makeManager()

        auth.succeeds = false
        await manager.setEnabled(true)
        XCTAssertFalse(manager.isEnabled)
        XCTAssertNotNil(manager.errorMessage)
        XCTAssertFalse(defaults.bool(forKey: AppLockManager.enabledKey))

        auth.succeeds = true
        await manager.setEnabled(true)
        XCTAssertTrue(manager.isEnabled)
        XCTAssertFalse(manager.isLocked)                       // just authenticated, so open
        XCTAssertTrue(defaults.bool(forKey: AppLockManager.enabledKey))
    }

    func testCannotEnableWithoutADevicePasscode() async {
        auth.canAuthenticate = false
        let manager = makeManager()
        await manager.setEnabled(true)
        XCTAssertFalse(manager.isEnabled)
        XCTAssertNotNil(manager.errorMessage)
        XCTAssertTrue(auth.reasons.isEmpty)                    // never even prompted
    }

    func testBackgroundingLocksOnlyWhenEnabled() async {
        let manager = makeManager()
        manager.lockIfNeeded()
        XCTAssertFalse(manager.isLocked)

        await manager.setEnabled(true)
        manager.lockIfNeeded()
        XCTAssertTrue(manager.isLocked)
    }

    func testUnlockNeedsSuccessfulAuthentication() async {
        defaults.set(true, forKey: AppLockManager.enabledKey)
        let manager = makeManager()

        auth.succeeds = false
        await manager.unlock()
        XCTAssertTrue(manager.isLocked)

        auth.succeeds = true
        await manager.unlock()
        XCTAssertFalse(manager.isLocked)
    }

    func testDisablingRequiresAuthentication() async {
        let manager = makeManager()
        await manager.setEnabled(true)

        auth.succeeds = false
        await manager.setEnabled(false)
        XCTAssertTrue(manager.isEnabled)                        // a borrowed phone cannot switch the lock off

        auth.succeeds = true
        await manager.setEnabled(false)
        XCTAssertFalse(manager.isEnabled)
        XCTAssertFalse(defaults.bool(forKey: AppLockManager.enabledKey))
    }

    func testReauthenticateSkipsThePromptWhenLockIsOff() async {
        let manager = makeManager()
        let allowed = await manager.reauthenticate(reason: "Delete all history")
        XCTAssertTrue(allowed)
        XCTAssertTrue(auth.reasons.isEmpty)
    }

    func testReauthenticateFailsWhenAuthenticationFails() async {
        let manager = makeManager()
        await manager.setEnabled(true)
        auth.succeeds = false
        let allowed = await manager.reauthenticate(reason: "Delete all history")
        XCTAssertFalse(allowed)
    }
}

final class AIPrivacySettingsTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        suiteName = "AIPrivacySettingsTests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
    }

    func testPhotoUploadIsOffByDefault() {
        XCTAssertFalse(AIPrivacySettings.photoUploadPermitted(defaults: defaults))
    }

    func testOncePermissionIsUsedUpAfterOneUpload() {
        AIPrivacySettings.allowPhotoUploadOnce(defaults: defaults)
        XCTAssertTrue(AIPrivacySettings.photoUploadPermitted(defaults: defaults))
        XCTAssertFalse(AIPrivacySettings.photoUploadPermitted(defaults: defaults))
    }

    func testAlwaysAllowPersistsUntilTurnedOff() {
        AIPrivacySettings.setAlwaysAllowPhotoUpload(true, defaults: defaults)
        XCTAssertTrue(AIPrivacySettings.photoUploadPermitted(defaults: defaults))
        XCTAssertTrue(AIPrivacySettings.photoUploadPermitted(defaults: defaults))

        AIPrivacySettings.setAlwaysAllowPhotoUpload(false, defaults: defaults)
        XCTAssertFalse(AIPrivacySettings.photoUploadPermitted(defaults: defaults))
    }
}
