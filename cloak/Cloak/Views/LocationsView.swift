import SwiftUI
import UniformTypeIdentifiers

struct LocationsView: View {
    @EnvironmentObject private var store: CloakStore
    @EnvironmentObject private var tunnel: TunnelManager
    @State private var showingAdd = false

    var body: some View {
        NavigationStack {
            List {
                if store.servers.isEmpty {
                    ContentUnavailableView {
                        Label("No locations yet", systemImage: "globe")
                    } description: {
                        Text("Each location is a WireGuard server in the city you want to appear in. Run the Cloak server script on any cloud server (around $5 a month) and import the file it prints.")
                    } actions: {
                        Button("Add a location") { showingAdd = true }
                            .buttonStyle(.borderedProminent)
                    }
                    .listRowBackground(Color.clear)
                } else {
                    Section {
                        ForEach(store.servers) { server in
                            Button {
                                store.selectedServerID = server.id
                            } label: {
                                row(for: server)
                            }
                            .foregroundStyle(.primary)
                        }
                        .onDelete(perform: store.deleteServers)
                    } footer: {
                        Text("Tap a location to use it. Swipe left to remove it. To get more device slots, run `sudo cloak add-peers 5` on the server and import its file again.")
                    }
                }
            }
            .navigationTitle("Locations")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showingAdd = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showingAdd) { AddServerView() }
        }
    }

    private func row(for server: CloakServer) -> some View {
        HStack(spacing: 14) {
            Text(server.flag).font(.largeTitle)
            VStack(alignment: .leading, spacing: 2) {
                Text(server.displayName).font(.headline)
                Text("\(server.endpoint) · \(server.peers.count - 1) device slots")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if server.id == tunnel.activeServerID, tunnel.status == .connected {
                Text("LIVE")
                    .font(.caption2.bold())
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Color.cloakMint, in: Capsule())
                    .foregroundStyle(.black)
            } else if server.id == store.selectedServer?.id {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.cloakMint)
            }
        }
        .padding(.vertical, 4)
    }
}

struct AddServerView: View {
    @EnvironmentObject private var store: CloakStore
    @Environment(\.dismiss) private var dismiss

    @State private var text = ""
    @State private var error: String?
    @State private var importing = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        importing = true
                    } label: {
                        Label("Import server file", systemImage: "doc.badge.plus")
                    }
                    Button {
                        if let pasted = UIPasteboard.general.string { text = pasted }
                    } label: {
                        Label("Paste from clipboard", systemImage: "doc.on.clipboard")
                    }
                } footer: {
                    Text("Use the cloak-server.json file that setup-cloak-server.sh printed, or copy its contents.")
                }

                Section("Server file") {
                    TextEditor(text: $text)
                        .font(.caption.monospaced())
                        .frame(minHeight: 180)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }

                if let error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Color.cloakWarn)
                    }
                }

                Section {
                    DisclosureGroup("How do I get a server?") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("1. Rent a small Ubuntu server in the city you want (DigitalOcean, Vultr, Hetzner, Linode, AWS Lightsail…).")
                            Text("2. SSH in and run the Cloak server script from the repo's cloak/server folder:")
                            Text("sudo bash setup-cloak-server.sh --city \"Tokyo\" --country JP --lat 35.68 --lon 139.69")
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                            Text("3. Copy /root/cloak-server.json to this phone and import it here.")
                        }
                        .font(.footnote)
                        .padding(.vertical, 4)
                    }
                }
            }
            .navigationTitle("Add location")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { add(text) }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText, .data]) { result in
                switch result {
                case .success(let url):
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    do {
                        try store.importServer(from: Data(contentsOf: url))
                        dismiss()
                    } catch {
                        self.error = error.localizedDescription
                    }
                case .failure(let failure):
                    error = failure.localizedDescription
                }
            }
        }
    }

    private func add(_ value: String) {
        do {
            try store.importServer(text: value)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
