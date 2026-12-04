import Foundation

/// Turns a server + slot into either a tunnel spec (for this iPhone)
/// or a standard wg-quick config (for every other device).
enum ConfigBuilder {
    /// Route all IPv4 and IPv6 traffic through the server so nothing leaks your real location.
    static let fullTunnel = ["0.0.0.0/0", "::/0"]
    static let keepalive: UInt16 = 25

    static func spec(server: CloakServer, slot: Int) -> TunnelSpec? {
        guard server.peers.indices.contains(slot) else { return nil }
        let peer = server.peers[slot]
        return TunnelSpec(
            serverName: server.displayName,
            privateKey: peer.privateKey,
            addresses: [peer.address],
            dns: server.dns,
            peerPublicKey: server.serverPublicKey,
            presharedKey: peer.presharedKey,
            endpoint: server.endpoint,
            allowedIPs: fullTunnel,
            persistentKeepalive: keepalive
        )
    }

    static func wgQuick(server: CloakServer, slot: Int) -> String? {
        guard server.peers.indices.contains(slot) else { return nil }
        let peer = server.peers[slot]
        var lines = [
            "# Cloak – \(server.displayName)",
            "[Interface]",
            "PrivateKey = \(peer.privateKey)",
            "Address = \(peer.address)",
        ]
        if !server.dns.isEmpty { lines.append("DNS = \(server.dns.joined(separator: ", "))") }
        lines += [
            "",
            "[Peer]",
            "PublicKey = \(server.serverPublicKey)",
        ]
        if let psk = peer.presharedKey { lines.append("PresharedKey = \(psk)") }
        lines += [
            "Endpoint = \(server.endpoint)",
            "AllowedIPs = \(fullTunnel.joined(separator: ", "))",
            "PersistentKeepalive = \(keepalive)",
        ]
        return lines.joined(separator: "\n") + "\n"
    }

    /// Writes a config to a temporary .conf file so it can be AirDropped or shared.
    static func configFile(server: CloakServer, slot: Int, deviceName: String) throws -> URL? {
        guard let text = wgQuick(server: server, slot: slot) else { return nil }
        // WireGuard tunnel names: ≤15 chars, letters/digits/_=+.-
        let raw = "cloak-\(server.city)"
        let allowed = raw.filter { $0.isLetter || $0.isNumber || "_=+.-".contains($0) }
        let name = String(allowed.prefix(15))
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("configs", isDirectory: true)
            .appendingPathComponent(deviceName.filter { $0.isLetter || $0.isNumber }, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(name).conf")
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}
