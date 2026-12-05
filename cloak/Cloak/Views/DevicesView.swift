import SwiftUI

struct DevicesView: View {
    @EnvironmentObject private var store: CloakStore
    @State private var showingAdd = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        DeviceIcon(kind: .iphone)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("This iPhone").font(.headline)
                            Text("Uses the Cloak button on the main screen")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    if store.devices.isEmpty {
                        Text("Add your Mac, PC, iPad, Android phone, Linux machine or router. Each gets its own key on every location, so they can all appear somewhere else too.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    ForEach(store.devices) { device in
                        NavigationLink(value: device) {
                            HStack(spacing: 14) {
                                DeviceIcon(kind: device.kind)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(device.name).font(.headline)
                                    Text("\(device.kind.title) · \(store.servers.count) location\(store.servers.count == 1 ? "" : "s")")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .onDelete(perform: store.deleteDevices)
                } header: {
                    Text("Your other devices")
                } footer: {
                    if let qrOnly = store.servers.first(where: { $0.peers.count < 2 }) {
                        Text("\(qrOnly.city) was added from its QR code, which only has this iPhone's key. Open its full server file (/root/cloak-server.json) in Cloak to add other devices.")
                    } else if !store.servers.isEmpty {
                        Text("\(store.devices.count) of \(store.slotCapacity) device slots used. Tip: add your router to cloak every device on your Wi-Fi at once.")
                    }
                }
            }
            .navigationTitle("Devices")
            .navigationDestination(for: CloakDevice.self) { DeviceDetailView(device: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showingAdd = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showingAdd) { AddDeviceView() }
        }
    }
}

struct DeviceIcon: View {
    let kind: DeviceKind
    var body: some View {
        Image(systemName: kind.symbol)
            .font(.title3)
            .frame(width: 40, height: 40)
            .background(Color.cloakMint.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .foregroundStyle(Color.cloakMint)
    }
}

struct AddDeviceView: View {
    @EnvironmentObject private var store: CloakStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kind: DeviceKind = .mac
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name (e.g. Work laptop)", text: $name)
                    Picker("Type", selection: $kind) {
                        ForEach(DeviceKind.allCases) { kind in
                            Label(kind.title, systemImage: kind.symbol).tag(kind)
                        }
                    }
                }
                if let error {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(Color.cloakWarn)
                    }
                }
            }
            .navigationTitle("Add device")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        do {
                            _ = try store.addDevice(name: name, kind: kind)
                            dismiss()
                        } catch {
                            self.error = error.localizedDescription
                        }
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct DeviceDetailView: View {
    @EnvironmentObject private var store: CloakStore
    let device: CloakDevice

    @State private var serverID: UUID?
    @State private var copied = false

    private var server: CloakServer? {
        store.servers.first { $0.id == serverID } ?? store.selectedServer
    }

    var body: some View {
        List {
            if store.servers.isEmpty {
                Text("Add a location first.").foregroundStyle(.secondary)
            } else if let server {
                Section {
                    Picker("Location", selection: Binding(get: { server.id }, set: { serverID = $0 })) {
                        ForEach(store.servers) { s in
                            Text("\(s.flag)  \(s.displayName)").tag(s.id)
                        }
                    }
                } footer: {
                    Text("Load each location you want onto \(device.name). You switch between them in WireGuard on that device.")
                }

                if let config = ConfigBuilder.wgQuick(server: server, slot: device.slot) {
                    Section {
                        if let image = QRCode.image(for: config) {
                            Image(uiImage: image)
                                .interpolation(.none)
                                .resizable()
                                .scaledToFit()
                                .padding(12)
                                .background(.white, in: RoundedRectangle(cornerRadius: 16))
                                .frame(maxWidth: 280)
                                .frame(maxWidth: .infinity)
                                .listRowBackground(Color.clear)
                        }
                    } footer: {
                        Text("This code holds a private key. Only scan it on \(device.name).")
                            .frame(maxWidth: .infinity, alignment: .center)
                    }

                    Section {
                        if let url = try? ConfigFileCache.url(server: server, device: device) {
                            ShareLink(item: url) {
                                Label("Share .conf file", systemImage: "square.and.arrow.up")
                            }
                        }
                        Button {
                            UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: config]],
                                                          options: [.expirationDate: Date().addingTimeInterval(120)])
                            copied = true
                        } label: {
                            Label(copied ? "Copied (clears in 2 min)" : "Copy config", systemImage: "doc.on.doc")
                        }
                    }
                } else {
                    Section {
                        Text(server.peers.count < 2
                             ? "\(server.displayName) was added from its QR code, which only has this iPhone's key. Open its full server file (/root/cloak-server.json) in Cloak."
                             : "\(server.displayName) has no slot \(device.slot). Run `sudo cloak add-peers 5` on that server and import it again.")
                            .foregroundStyle(Color.cloakWarn)
                    }
                }
            }

            Section("Set up \(device.kind.title)") {
                ForEach(Array(device.kind.setupSteps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(index + 1)").font(.caption.bold())
                            .frame(width: 22, height: 22)
                            .background(Color.cloakMint.opacity(0.2), in: Circle())
                        Text(step).font(.subheadline)
                    }
                }
            }
        }
        .navigationTitle(device.name)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: serverID) { _, _ in copied = false }
    }
}

private enum ConfigFileCache {
    static func url(server: CloakServer, device: CloakDevice) throws -> URL? {
        try ConfigBuilder.configFile(server: server, slot: device.slot, deviceName: device.name)
    }
}
