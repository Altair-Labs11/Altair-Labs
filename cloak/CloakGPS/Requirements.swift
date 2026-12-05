import Foundation
import AppKit

/// What Cloak GPS needs: `devicectl device simulate location` arrived with
/// Xcode 27, which goes with macOS 27 on the Mac and iOS 27 on the iPhone.
enum Requirements {
    static let minimumMajor = 27

    // MARK: macOS

    static var macOSVersion: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return "\(v.majorVersion).\(v.minorVersion)"
    }

    static var macOSOK: Bool {
        ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= minimumMajor
    }

    /// Opens System Settings ▸ General ▸ Software Update.
    static let softwareUpdateURL = URL(string: "x-apple.systempreferences:com.apple.Software-Update-Settings.extension")!

    // MARK: Xcode

    /// Xcode 27 on the Mac App Store (the store always offers the newest Xcode).
    static let xcodeAppStoreURL = URL(string: "macappstore://apps.apple.com/app/xcode/id497799835")!

    /// The installed Xcode's version, like "27.2", or nil if Xcode isn't installed.
    static var xcodeVersion: String? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.dt.Xcode"),
              let info = Bundle(url: url)?.infoDictionary else { return nil }
        return info["CFBundleShortVersionString"] as? String ?? "?"
    }

    static var xcodeOK: Bool {
        guard let version = xcodeVersion else { return false }
        return major(of: version) >= minimumMajor
    }

    // MARK: iPhone

    static func phoneOK(_ phone: Phone) -> Bool {
        // Unknown version: don't block, devicectl will say if it can't.
        phone.osVersion.isEmpty || major(of: phone.osVersion) >= minimumMajor
    }

    static func major(of version: String) -> Int {
        Int(version.split(separator: ".").first ?? "") ?? 0
    }
}
