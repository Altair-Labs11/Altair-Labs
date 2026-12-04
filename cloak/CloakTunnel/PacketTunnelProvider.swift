import NetworkExtension
import WireGuardKit
import os

enum TunnelError: LocalizedError {
    case missingConfiguration
    case invalid(String)

    var errorDescription: String? {
        switch self {
        case .missingConfiguration: return "The VPN profile has no Cloak configuration."
        case .invalid(let field): return "The Cloak configuration has an invalid \(field)."
        }
    }
}

final class PacketTunnelProvider: NEPacketTunnelProvider {
    private let log = Logger(subsystem: "com.altairlabs.cloak.tunnel", category: "tunnel")

    private lazy var adapter: WireGuardAdapter = WireGuardAdapter(with: self) { [weak self] _, message in
        self?.log.debug("\(message, privacy: .public)")
    }

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        let configuration: TunnelConfiguration
        do {
            configuration = try makeConfiguration()
        } catch {
            log.error("Bad configuration: \(error.localizedDescription, privacy: .public)")
            completionHandler(error)
            return
        }

        adapter.start(tunnelConfiguration: configuration) { [weak self] adapterError in
            if let adapterError {
                self?.log.error("Tunnel failed to start: \(String(describing: adapterError), privacy: .public)")
                completionHandler(adapterError)
            } else {
                self?.log.info("Tunnel started to \(configuration.name ?? "server", privacy: .public)")
                completionHandler(nil)
            }
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        adapter.stop { [weak self] error in
            if let error {
                self?.log.error("Tunnel stop error: \(String(describing: error), privacy: .public)")
            }
            completionHandler()
        }
    }

    /// The app can ask for live stats (bytes sent/received, last handshake).
    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
        adapter.getRuntimeConfiguration { settings in
            completionHandler?(settings?.data(using: .utf8))
        }
    }

    private func makeConfiguration() throws -> TunnelConfiguration {
        guard let proto = protocolConfiguration as? NETunnelProviderProtocol,
              let data = proto.providerConfiguration?[TunnelSpec.providerKey] as? Data else {
            throw TunnelError.missingConfiguration
        }
        let spec = try JSONDecoder().decode(TunnelSpec.self, from: data)

        guard let privateKey = PrivateKey(base64Key: spec.privateKey) else { throw TunnelError.invalid("private key") }
        var interface = InterfaceConfiguration(privateKey: privateKey)
        interface.addresses = try spec.addresses.map { value in
            guard let range = IPAddressRange(from: value) else { throw TunnelError.invalid("address") }
            return range
        }
        interface.dns = spec.dns.compactMap { DNSServer(from: $0) }

        guard let publicKey = PublicKey(base64Key: spec.peerPublicKey) else { throw TunnelError.invalid("server key") }
        var peer = PeerConfiguration(publicKey: publicKey)
        if let psk = spec.presharedKey {
            guard let key = PreSharedKey(base64Key: psk) else { throw TunnelError.invalid("preshared key") }
            peer.preSharedKey = key
        }
        guard let endpoint = Endpoint(from: spec.endpoint) else { throw TunnelError.invalid("server address") }
        peer.endpoint = endpoint
        peer.allowedIPs = spec.allowedIPs.compactMap { IPAddressRange(from: $0) }
        peer.persistentKeepAlive = spec.persistentKeepalive

        return TunnelConfiguration(name: spec.serverName, interface: interface, peers: [peer])
    }
}
