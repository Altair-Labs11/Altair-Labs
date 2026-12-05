import Foundation
import CoreLocation

/// A paired iPhone or iPad this Mac can reach right now.
struct Phone: Identifiable, Hashable {
    let id: String      // UDID
    let name: String
    let viaWiFi: Bool
    /// iOS version, like "27.3" (empty if Xcode didn't say).
    let osVersion: String
}

enum PhoneError: LocalizedError {
    case noXcode
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .noXcode: return "Xcode 27 isn't installed on this Mac. Choose Help ▸ Get Xcode 27 from the Mac App Store."
        case .failed(let message): return message
        }
    }
}

/// Talks to the phone through Xcode's `devicectl`, the same thing
/// `scripts/cloak-gps` uses.
enum PhoneControl {
    static func phones() async throws -> [Phone] {
        let output = try await xcrun(["devicectl", "list", "devices", "--quiet", "--json-output", "-"])
        guard let json = try? JSONSerialization.jsonObject(with: output) as? [String: Any],
              let devices = (json["result"] as? [String: Any])?["devices"] as? [[String: Any]] else {
            throw PhoneError.failed("Couldn't read the list of phones from Xcode.")
        }
        return devices.compactMap { device in
            let hardware = device["hardwareProperties"] as? [String: Any] ?? [:]
            let connection = device["connectionProperties"] as? [String: Any] ?? [:]
            let properties = device["deviceProperties"] as? [String: Any] ?? [:]
            guard hardware["reality"] as? String == "physical",
                  hardware["platform"] as? String == "iOS",
                  connection["pairingState"] as? String == "paired",
                  connection["tunnelState"] as? String != "unavailable",
                  let udid = hardware["udid"] as? String else { return nil }
            return Phone(id: udid, name: properties["name"] as? String ?? "iPhone",
                         viaWiFi: connection["transportType"] as? String == "localNetwork",
                         osVersion: properties["osVersionNumber"] as? String ?? "")
        }
    }

    static func setLocation(_ coordinate: CLLocationCoordinate2D, on phone: Phone) async throws {
        _ = try await xcrun(["devicectl", "device", "simulate", "location", "coordinate",
                             "--device", phone.id,
                             // `=` form: a negative value like -73.98 would otherwise be read as an option.
                             "--latitude=\(coordinate.latitude)",
                             "--longitude=\(coordinate.longitude)", "--quiet"])
    }

    static func clearLocation(on phone: Phone) async throws {
        _ = try await xcrun(["devicectl", "device", "simulate", "location", "clear",
                             "--device", phone.id, "--quiet"])
    }

    private static func xcrun(_ arguments: [String]) async throws -> Data {
        try await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
            process.arguments = arguments
            let out = Pipe(), err = Pipe()
            process.standardOutput = out
            process.standardError = err
            guard Requirements.xcodeVersion != nil else { throw PhoneError.noXcode }
            do { try process.run() } catch { throw PhoneError.noXcode }
            let data = out.fileHandleForReading.readDataToEndOfFile()
            let errorText = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw PhoneError.failed(friendly(errorText))
            }
            return data
        }.value
    }

    private static func friendly(_ text: String) -> String {
        let lower = text.lowercased()
        if lower.contains("developer mode") {
            return "Your iPhone needs Developer Mode turned on. See Help ▸ How to Turn On Developer Mode for easy steps."
        }
        if lower.contains("locked") || lower.contains("passcode") {
            return "Unlock the iPhone and try again."
        }
        if lower.contains("unable to locate") || lower.contains("not found") || lower.contains("unavailable") {
            return "Can't reach the iPhone. Plug it in or put it on the same Wi-Fi as this Mac, and unlock it."
        }
        let firstLine = text.split(separator: "\n").first.map(String.init) ?? "Something went wrong."
        return firstLine
    }
}
