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
                        Text("Each location is a WireGuard server in the city you want to appear in. Run the Cloak server script on any cloud server (around $5 a month) and scan the QR code it shows.")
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
                            .contextMenu {
                                Button {
                                    UIPasteboard.general.string = String(format: "cloak-gps %.5f %.5f", server.latitude, server.longitude)
                                } label: {
                                    Label("Copy Mac command to move GPS here", systemImage: "location.viewfinder")
                                }
                            }
                        }
                        .onDelete(perform: store.deleteServers)
                    } footer: {
                        Text("Tap a location to use it. Touch and hold to copy a Mac command that moves your GPS there too. Swipe left to remove it. To get more device slots, run `sudo cloak add-peers 5` on the server and import its file again.")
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
    @State private var scanning = false
    @State private var showingPasteBox = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if ScanServerView.isSupported {
                        Button {
                            scanning = true
                        } label: {
                            Label("Scan QR code", systemImage: "qrcode.viewfinder")
                                .font(.headline)
                        }
                    }
                    Button {
                        importing = true
                    } label: {
                        Label("Open server file", systemImage: "doc.badge.plus")
                    }
                    Button {
                        paste()
                    } label: {
                        Label("Paste from clipboard", systemImage: "doc.on.clipboard")
                    }
                } footer: {
                    Text("Your server shows a QR code when setup finishes (or run `sudo cloak qr`). You can also AirDrop cloak-server.json to this iPhone and choose Cloak, which also sets up your other devices.")
                }

                if showingPasteBox {
                    Section("Server file") {
                        TextEditor(text: $text)
                            .font(.caption.monospaced())
                            .frame(minHeight: 180)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                        Button("Add location") { add(text) }
                            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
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
                            Text("3. Scan the QR code it shows at the end.")
                        }
                        .font(.footnote)
                        .padding(.vertical, 4)
                    }
                    Button {
                        showingPasteBox.toggle()
                    } label: {
                        Label(showingPasteBox ? "Hide text box" : "Type or edit the server file", systemImage: "keyboard")
                    }
                }
            }
            .navigationTitle("Add location")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .fullScreenCover(isPresented: $scanning) {
                ScanServerView { dismiss() }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText, .data]) { result in
                switch result {
                case .success(let url):
                    do {
                        try store.importServer(fileURL: url)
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

    /// Adds straight away when the clipboard holds a valid server file;
    /// otherwise shows it in the text box so it can be fixed.
    private func paste() {
        guard let pasted = UIPasteboard.general.string, !pasted.isEmpty else {
            error = "The clipboard is empty. Copy the contents of cloak-server.json first."
            return
        }
        text = pasted
        do {
            try store.importServer(text: pasted)
            dismiss()
        } catch {
            showingPasteBox = true
            self.error = error.localizedDescription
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
