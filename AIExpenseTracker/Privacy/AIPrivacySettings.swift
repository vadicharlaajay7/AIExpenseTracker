//
//  AIPrivacySettings.swift
//  AIExpenseTracker
//
//  By default only masked receipt TEXT leaves the device. A photo cannot be masked, so it is sent only
//  when the user allows it: always (Settings) or once (button shown after an unreadable scan).
//

import Foundation

enum AIPrivacySettings {
    static let allowPhotoUploadKey = "allowPhotoUpload"
    private static let photoUploadOnceKey = "photoUploadOnce"

    static func setAlwaysAllowPhotoUpload(_ allowed: Bool, defaults: UserDefaults = .standard) {
        defaults.set(allowed, forKey: allowPhotoUploadKey)
    }

    static func allowPhotoUploadOnce(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: photoUploadOnceKey)
    }

    /// Called by the service right before it would upload a photo. A "once" permission is used up here.
    static func photoUploadPermitted(defaults: UserDefaults = .standard) -> Bool {
        if defaults.bool(forKey: allowPhotoUploadKey) { return true }
        if defaults.bool(forKey: photoUploadOnceKey) {
            defaults.set(false, forKey: photoUploadOnceKey)
            return true
        }
        return false
    }
}
