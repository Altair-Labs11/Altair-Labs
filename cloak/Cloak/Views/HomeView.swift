import SwiftUI
import MapKit
import NetworkExtension

struct HomeView: View {
    @EnvironmentObject private var store: CloakStore
    @EnvironmentObject private var tunnel: TunnelManager
    @AppStorage("killSwitch") private var killSwitch = false
    @AppStorage("connectOnDemand") private var connectOnDemand = false

    @State private var camera: MapCameraPosition = .automatic
    @State private var ipInfo: IPInfo?
    @State private var ipFailed = false
    @State private var showingAddServer = false
    @State private var showingScanner = false

    var body: some View {
        ZStack(alignment: .bottom) {
            map
            card
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
        }
        .sheet(isPresented: $showingAddServer) { AddServerView() }
        .fullScreenCover(isPresented: $showingScanner) { ScanServerView() }
        .task { await refreshIP() }
        .onChange(of: tunnel.status) { _, newStatus in
            if newStatus == .connected || newStatus == .disconnected {
                Task {
                    try? await Task.sleep(for: .seconds(1))
                    await refreshIP()
                }
            }
        }
        .onChange(of: store.selectedServerID) { _, _ in
            focusOnSelection()
            // Hop to the new location straight away if already cloaked.
            if tunnel.isActive, let server = store.selectedServer, server.id != tunnel.activeServerID {
                connect(to: server)
            }
        }
    }

    // MARK: Map

    private var map: some View {
        Map(position: $camera) {
            ForEach(store.servers) { server in
                Annotation(server.city, coordinate: server.coordinate) {
                    ServerPin(
                        flag: server.flag,
                        isSelected: server.id == store.selectedServer?.id,
                        isLive: server.id == tunnel.activeServerID && tunnel.status == .connected
                    )
                    .onTapGesture { store.selectedServerID = server.id }
                }
            }
        }
        .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll))
        .mapControls { MapCompass() }
        .ignoresSafeArea(edges: .top)
    }

    private func focusOnSelection() {
        guard let server = store.selectedServer else { return }
        withAnimation(.easeInOut(duration: 1.2)) {
            camera = .camera(MapCamera(centerCoordinate: server.coordinate, distance: 4_000_000))
        }
    }

    // MARK: Control card

    @ViewBuilder
    private var card: some View {
        VStack(alignment: .leading, spacing: 16) {
            if store.servers.isEmpty {
                emptyState
            } else {
                statusRow
                appearance
                locationMenu
                connectButton
            }
            if let error = tunnel.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(Color.cloakWarn)
            }
        }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(.white.opacity(0.08))
        )
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Appear anywhere")
                .font(.title2.bold())
            Text("Add your first location. Set up a server in any city with the Cloak server script, then scan the QR code it shows.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if ScanServerView.isSupported {
                Button {
                    showingScanner = true
                } label: {
                    Label("Scan server QR code", systemImage: "qrcode.viewfinder")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.cloakMint)
                .foregroundStyle(.black)
                .controlSize(.large)
            }
            Button {
                showingAddServer = true
            } label: {
                Label(ScanServerView.isSupported ? "Other ways to add" : "Add a location", systemImage: "plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
    }

    private var statusRow: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(tunnel.status == .connected ? Color.cloakMint : (tunnel.isBusy ? Color.yellow : Color.cloakWarn))
                .frame(width: 10, height: 10)
            Text(tunnel.status.label)
                .font(.subheadline.weight(.semibold))
            Spacer()
            if let since = tunnel.connectedSince {
                Text(since, style: .timer)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var appearance: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("THE INTERNET SEES YOU IN")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            if let ipInfo {
                Text(ipInfo.place.isEmpty ? "Unknown" : ipInfo.place)
                    .font(.title2.bold())
                Text(ipInfo.ip)
                    .font(.footnote.monospaced())
                    .foregroundStyle(.secondary)
            } else if ipFailed {
                Text("Couldn't check").font(.title2.bold())
            } else {
                ProgressView()
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { Task { await refreshIP() } }
    }

    private var locationMenu: some View {
        Menu {
            ForEach(store.servers) { server in
                Button {
                    store.selectedServerID = server.id
                } label: {
                    Text("\(server.flag)  \(server.displayName)")
                }
            }
        } label: {
            HStack {
                Text(store.selectedServer?.flag ?? "🌐").font(.title2)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Location").font(.caption).foregroundStyle(.secondary)
                    Text(store.selectedServer?.displayName ?? "Choose").font(.headline)
                }
                Spacer()
                Image(systemName: "chevron.up.chevron.down").foregroundStyle(.secondary)
            }
            .padding(12)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .foregroundStyle(.primary)
    }

    private var connectButton: some View {
        Button {
            if tunnel.isActive {
                Task { await tunnel.disconnect() }
            } else if let server = store.selectedServer {
                connect(to: server)
            }
        } label: {
            HStack {
                if tunnel.isBusy { ProgressView().tint(.black) }
                Text(tunnel.isActive ? "Uncloak" : "Cloak me")
                    .font(.headline)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.borderedProminent)
        .tint(tunnel.isActive ? Color.white.opacity(0.18) : Color.cloakMint)
        .foregroundStyle(tunnel.isActive ? Color.white : Color.black)
        .controlSize(.large)
        .disabled(tunnel.status == .disconnecting)
        .sensoryFeedback(.impact, trigger: tunnel.status)
    }

    private func connect(to server: CloakServer) {
        Task {
            await tunnel.connect(to: server, slot: CloakStore.phoneSlot,
                                 killSwitch: killSwitch, onDemand: connectOnDemand)
        }
    }

    private func refreshIP() async {
        ipFailed = false
        do {
            ipInfo = try await IPLocationService.fetch()
        } catch {
            ipInfo = nil
            ipFailed = true
        }
    }
}

struct ServerPin: View {
    let flag: String
    let isSelected: Bool
    let isLive: Bool

    var body: some View {
        ZStack {
            if isLive {
                Circle()
                    .fill(Color.cloakMint.opacity(0.25))
                    .frame(width: 64, height: 64)
            }
            Circle()
                .fill(.black.opacity(0.75))
                .frame(width: isSelected ? 44 : 34, height: isSelected ? 44 : 34)
                .overlay(Circle().strokeBorder(isSelected ? Color.cloakMint : .white.opacity(0.4), lineWidth: 2))
            Text(flag).font(isSelected ? .title2 : .body)
        }
        .animation(.spring(duration: 0.35), value: isSelected)
        .animation(.easeInOut(duration: 0.6), value: isLive)
    }
}
