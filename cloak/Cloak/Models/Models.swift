import Foundation
import CoreLocation

/// One pre-provisioned WireGuard client identity on a server.
/// Slot 0 is always this iPhone; slots 1+ go to your other devices.
struct PeerSlot: Codable, Hashable {
    var privateKey: String
    var address: String
    var presharedKey: String?
}

/// A location you can appear in: one WireGuard server.
struct CloakServer: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var city: String
    var country: String
    var latitude: Double
    var longitude: Double
    var endpoint: String
    var serverPublicKey: String
    var dns: [String]
    var peers: [PeerSlot]
    var importedAt: Date

    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
    var flag: String { Flag.emoji(for: country) }
    var displayName: String { "\(city), \(country.uppercased())" }
}

/// The JSON file printed by `server/setup-cloak-server.sh`.
struct ServerBundle: Codable {
    var version: Int
    var name: String?
    var city: String
    var country: String
    var latitude: Double
    var longitude: Double
    var endpoint: String
    var serverPublicKey: String
    var dns: [String]?
    var peers: [PeerSlot]
}

enum DeviceKind: String, Codable, CaseIterable, Identifiable {
    case iphone, ipad, mac, windows, android, linux, router, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .iphone: return "iPhone"
        case .ipad: return "iPad"
        case .mac: return "Mac"
        case .windows: return "Windows PC"
        case .android: return "Android"
        case .linux: return "Linux"
        case .router: return "Router"
        case .other: return "Other"
        }
    }

    var symbol: String {
        switch self {
        case .iphone: return "iphone"
        case .ipad: return "ipad"
        case .mac: return "laptopcomputer"
        case .windows: return "pc"
        case .android: return "candybarphone"
        case .linux: return "terminal"
        case .router: return "wifi.router"
        case .other: return "desktopcomputer"
        }
    }

    /// How to load a Cloak location on this kind of device.
    var setupSteps: [String] {
        switch self {
        case .iphone, .ipad:
            return ["Install the free WireGuard app from the App Store.",
                    "Tap + ▸ Create from QR code, and scan the code on this screen.",
                    "Repeat for each location you want on that device."]
        case .mac:
            return ["Install WireGuard from the Mac App Store.",
                    "Share the .conf file to the Mac (AirDrop works).",
                    "In WireGuard choose Import Tunnel(s) from File and pick it."]
        case .windows:
            return ["Download WireGuard for Windows from wireguard.com/install.",
                    "Send the .conf file to the PC.",
                    "Click Import tunnel(s) from file, then Activate."]
        case .android:
            return ["Install WireGuard from Google Play.",
                    "Tap + ▸ Scan from QR code, and scan the code on this screen."]
        case .linux:
            return ["Install wireguard-tools (e.g. sudo apt install wireguard).",
                    "Copy the .conf file to /etc/wireguard/cloak.conf.",
                    "Run: sudo wg-quick up cloak"]
        case .router:
            return ["Open your router's VPN client page (OpenWrt, GL.iNet, ASUS-Merlin, pfSense, etc.).",
                    "Add a WireGuard client and upload the .conf file.",
                    "Every device on that Wi-Fi now appears in this location — TVs and consoles included."]
        case .other:
            return ["Install a WireGuard client for the device.",
                    "Import the .conf file or scan the QR code."]
        }
    }
}

struct CloakDevice: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var kind: DeviceKind
    var slot: Int
    var createdAt: Date
}

enum Flag {
    static func emoji(for code: String) -> String {
        let upper = code.uppercased()
        guard upper.count == 2, upper.unicodeScalars.allSatisfy({ $0.value >= 65 && $0.value <= 90 }) else { return "🌐" }
        return upper.unicodeScalars
            .compactMap { UnicodeScalar(127_397 + $0.value) }
            .map { String($0) }
            .joined()
    }
}
