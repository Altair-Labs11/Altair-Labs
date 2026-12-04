import Foundation

/// Everything the packet tunnel needs to bring up one WireGuard connection.
/// The app encodes it into the VPN profile; the tunnel extension decodes it.
struct TunnelSpec: Codable, Equatable {
    static let providerKey = "cloakTunnelSpec"

    var serverName: String
    var privateKey: String
    var addresses: [String]
    var dns: [String]
    var peerPublicKey: String
    var presharedKey: String?
    var endpoint: String
    var allowedIPs: [String]
    var persistentKeepalive: UInt16?
}
