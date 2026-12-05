import Foundation
import SwiftUI

enum ImportError: LocalizedError {
    case notJSON
    case unsupportedVersion(Int)
    case noPeers
    case invalidKey(String)
    case invalidEndpoint

    var errorDescription: String? {
        switch self {
        case .notJSON: return "That isn't a Cloak server file. Paste the JSON printed by setup-cloak-server.sh."
        case .unsupportedVersion(let v): return "This server file is version \(v), which this version of Cloak can't read."
        case .noPeers: return "The server file has no device slots."
        case .invalidKey(let which): return "The server file has an invalid \(which)."
        case .invalidEndpoint: return "The server address must look like host:port."
        }
    }
}

enum DeviceError: LocalizedError {
    case noServers
    case full(Int)
    case needsFullFile([String])

    var errorDescription: String? {
        switch self {
        case .noServers: return "Add a location first. Each device gets its own key on every location."
        case .full(let n): return "All \(n) device slots are in use. Run `sudo cloak add-peers 5` on your servers and re-import them."
        case .needsFullFile(let cities):
            return "\(cities.joined(separator: ", ")) was added from its QR code, which only has this iPhone's key. To add other devices, open its full server file (/root/cloak-server.json) in Cloak."
        }
    }
}

/// Saves your locations and devices on the phone. Server files hold private keys,
/// so the store is written with iOS data protection.
@MainActor
final class CloakStore: ObservableObject {
    static let phoneSlot = 0

    @Published private(set) var servers: [CloakServer] = []
    @Published private(set) var devices: [CloakDevice] = []
    @Published var selectedServerID: UUID? { didSet { save() } }

    private struct State: Codable {
        var servers: [CloakServer]
        var devices: [CloakDevice]
        var selectedServerID: UUID?
    }

    private let fileURL: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Cloak", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        fileURL = base.appendingPathComponent("state.json")
        load()
    }

    var selectedServer: CloakServer? {
        servers.first { $0.id == selectedServerID } ?? servers.first
    }

    /// Every device needs a slot on every server, so capacity is the smallest server.
    var slotCapacity: Int { max((servers.map(\.peers.count).min() ?? 0) - 1, 0) }

    // MARK: Servers

    @discardableResult
    func importServer(from data: Data) throws -> CloakServer {
        let bundle: ServerBundle
        do {
            bundle = try JSONDecoder().decode(ServerBundle.self, from: data)
        } catch {
            throw ImportError.notJSON
        }
        guard bundle.version == 1 else { throw ImportError.unsupportedVersion(bundle.version) }
        guard !bundle.peers.isEmpty else { throw ImportError.noPeers }
        guard Self.isKey(bundle.serverPublicKey) else { throw ImportError.invalidKey("server public key") }
        guard bundle.peers.allSatisfy({ Self.isKey($0.privateKey) && ($0.presharedKey.map(Self.isKey) ?? true) }) else {
            throw ImportError.invalidKey("device key")
        }
        guard let colon = bundle.endpoint.lastIndex(of: ":"),
              let port = Int(bundle.endpoint[bundle.endpoint.index(after: colon)...]),
              (1...65535).contains(port) else {
            throw ImportError.invalidEndpoint
        }

        // Re-importing the same server (e.g. after adding peers) updates it in place.
        let existing = servers.firstIndex { $0.serverPublicKey == bundle.serverPublicKey }
        // Scanning the iPhone-only QR code after importing the full file must not drop
        // the other device slots, so keep the longer list when one extends the other.
        var peers = bundle.peers
        if let existing, servers[existing].peers.count > peers.count,
           Array(servers[existing].peers.prefix(peers.count)) == peers {
            peers = servers[existing].peers
        }
        let server = CloakServer(
            id: existing.map { servers[$0].id } ?? UUID(),
            name: bundle.name ?? bundle.city,
            city: bundle.city,
            country: bundle.country,
            latitude: bundle.latitude,
            longitude: bundle.longitude,
            endpoint: bundle.endpoint,
            serverPublicKey: bundle.serverPublicKey,
            dns: bundle.dns ?? ["1.1.1.1", "1.0.0.1"],
            peers: peers,
            importedAt: Date()
        )
        if let existing {
            servers[existing] = server
        } else {
            servers.append(server)
        }
        // A location you just added is almost always the one you want next.
        selectedServerID = server.id
        save()
        return server
    }

    @discardableResult
    func importServer(text: String) throws -> CloakServer {
        try importServer(from: Data(text.trimmingCharacters(in: .whitespacesAndNewlines).utf8))
    }

    /// Imports a server file opened from AirDrop, Files or the share sheet.
    @discardableResult
    func importServer(fileURL url: URL) throws -> CloakServer {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try importServer(from: Data(contentsOf: url))
    }

    func deleteServers(at offsets: IndexSet) {
        servers.remove(atOffsets: offsets)
        if let id = selectedServerID, !servers.contains(where: { $0.id == id }) {
            selectedServerID = servers.first?.id
        }
        save()
    }

    // MARK: Devices

    func addDevice(name: String, kind: DeviceKind) throws -> CloakDevice {
        guard !servers.isEmpty else { throw DeviceError.noServers }
        let qrOnly = servers.filter { $0.peers.count < 2 }.map(\.city)
        guard qrOnly.isEmpty else { throw DeviceError.needsFullFile(qrOnly) }
        let used = Set(devices.map(\.slot))
        guard let slot = (1...max(slotCapacity, 1)).first(where: { !used.contains($0) }), slot <= slotCapacity else {
            throw DeviceError.full(slotCapacity)
        }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let device = CloakDevice(id: UUID(), name: trimmed.isEmpty ? kind.title : trimmed,
                                 kind: kind, slot: slot, createdAt: Date())
        devices.append(device)
        save()
        return device
    }

    func deleteDevices(at offsets: IndexSet) {
        devices.remove(atOffsets: offsets)
        save()
    }

    // MARK: Persistence

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let state = try? JSONDecoder().decode(State.self, from: data) else { return }
        servers = state.servers
        devices = state.devices
        selectedServerID = state.selectedServerID
    }

    private func save() {
        let state = State(servers: servers, devices: devices, selectedServerID: selectedServerID)
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    private static func isKey(_ base64: String) -> Bool {
        Data(base64Encoded: base64)?.count == 32
    }
}
