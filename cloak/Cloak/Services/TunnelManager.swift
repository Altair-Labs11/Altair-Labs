import Foundation
import NetworkExtension

/// Owns the system VPN profile that runs Cloak's WireGuard tunnel extension.
@MainActor
final class TunnelManager: ObservableObject {
    @Published private(set) var status: NEVPNStatus = .invalid
    @Published private(set) var connectedSince: Date?
    @Published private(set) var activeServerID: UUID?
    @Published var lastError: String?

    private var manager: NETunnelProviderManager?
    private var observer: NSObjectProtocol?

    static var providerBundleID: String {
        (Bundle.main.bundleIdentifier ?? "com.altairlabs.cloak") + ".tunnel"
    }

    private static let serverIDKey = "cloakServerID"

    var isActive: Bool { [.connected, .connecting, .reasserting].contains(status) }
    var isBusy: Bool { [.connecting, .disconnecting, .reasserting].contains(status) }

    init() {
        observer = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        Task { await load() }
    }

    func load() async {
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            manager = managers.first {
                ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == Self.providerBundleID
            }
            refresh()
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Connects this iPhone to `server`. If already connected elsewhere, it hops over.
    func connect(to server: CloakServer, slot: Int, killSwitch: Bool, onDemand: Bool) async {
        lastError = nil
        guard let spec = ConfigBuilder.spec(server: server, slot: slot) else {
            lastError = "This location has no slot for this iPhone."
            return
        }
        do {
            let manager = self.manager ?? NETunnelProviderManager()

            if [.connected, .connecting, .reasserting].contains(manager.connection.status) {
                manager.connection.stopVPNTunnel()
                await waitFor(.disconnected, on: manager)
            }

            let proto = NETunnelProviderProtocol()
            proto.providerBundleIdentifier = Self.providerBundleID
            proto.serverAddress = server.endpoint
            proto.providerConfiguration = [
                TunnelSpec.providerKey: try JSONEncoder().encode(spec),
                Self.serverIDKey: server.id.uuidString,
            ]
            proto.includeAllNetworks = killSwitch
            proto.excludeLocalNetworks = true

            manager.protocolConfiguration = proto
            manager.localizedDescription = "Cloak"
            manager.isEnabled = true
            manager.onDemandRules = onDemand ? [NEOnDemandRuleConnect()] : []
            manager.isOnDemandEnabled = onDemand

            try await manager.saveToPreferences()
            // Reload so the connection object reflects the saved profile.
            try await manager.loadFromPreferences()
            self.manager = manager

            try manager.connection.startVPNTunnel()
            refresh()
        } catch {
            lastError = Self.describe(error)
        }
    }

    func disconnect() async {
        guard let manager else { return }
        if manager.isOnDemandEnabled {
            // Otherwise iOS would immediately reconnect.
            manager.isOnDemandEnabled = false
            try? await manager.saveToPreferences()
        }
        manager.connection.stopVPNTunnel()
        refresh()
    }

    private func refresh() {
        let connection = manager?.connection
        status = connection?.status ?? .invalid
        connectedSince = status == .connected ? connection?.connectedDate : nil
        let proto = manager?.protocolConfiguration as? NETunnelProviderProtocol
        activeServerID = (proto?.providerConfiguration?[Self.serverIDKey] as? String).flatMap(UUID.init(uuidString:))
    }

    private func waitFor(_ target: NEVPNStatus, on manager: NETunnelProviderManager, timeout: Double = 6) async {
        let deadline = Date().addingTimeInterval(timeout)
        while manager.connection.status != target, Date() < deadline {
            try? await Task.sleep(for: .milliseconds(150))
        }
    }

    private static func describe(_ error: Error) -> String {
        let ns = error as NSError
        if ns.domain == NEVPNErrorDomain, ns.code == NEVPNError.configurationReadWriteFailed.rawValue {
            return "iOS didn't allow Cloak to add its VPN profile. Tap Connect again and choose Allow."
        }
        return error.localizedDescription
    }
}

extension NEVPNStatus {
    var label: String {
        switch self {
        case .invalid: return "Not set up"
        case .disconnected: return "Unprotected"
        case .connecting: return "Connecting…"
        case .connected: return "Cloaked"
        case .reasserting: return "Reconnecting…"
        case .disconnecting: return "Disconnecting…"
        @unknown default: return "Unknown"
        }
    }
}
