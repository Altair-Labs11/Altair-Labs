import SwiftUI
import MapKit

struct SettingsView: View {
    @AppStorage("killSwitch") private var killSwitch = false
    @AppStorage("connectOnDemand") private var connectOnDemand = false
    @EnvironmentObject private var tunnel: TunnelManager

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Kill switch", isOn: $killSwitch)
                    Toggle("Always stay cloaked", isOn: $connectOnDemand)
                } header: {
                    Text("Protection")
                } footer: {
                    Text("Kill switch blocks all traffic if the tunnel drops, so your real location never leaks. Always stay cloaked reconnects on its own after restarts and network changes. Changes apply the next time you connect.")
                }

                Section {
                    NavigationLink {
                        GPSSimulatorView()
                    } label: {
                        Label("GPS location (with a Mac)", systemImage: "location.viewfinder")
                    }
                } header: {
                    Text("GPS")
                } footer: {
                    Text("Cloak changes the location websites and apps see from your internet connection. iOS doesn't let any App Store app change the phone's GPS. A Mac with Xcode can do it in one command while the phone is connected.")
                }

                Section("About") {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                    LabeledContent("Protocol", value: "WireGuard")
                    LabeledContent("Status", value: tunnel.status.label)
                }
            }
            .navigationTitle("Settings")
        }
    }
}

/// Picks any point on Earth and exports it as a GPX file, for moving the
/// iPhone's GPS from a Mac (Xcode or pymobiledevice3).
struct GPSSimulatorView: View {
    @EnvironmentObject private var store: CloakStore
    @State private var copied = false
    @State private var camera: MapCameraPosition = .automatic
    @State private var pin: CLLocationCoordinate2D?
    @State private var placeName = "Custom location"
    @StateObject private var search = AddressCompleter()
    @State private var gpxURL: URL?

    var body: some View {
        List {
            Section {
                MapReader { proxy in
                    Map(position: $camera) {
                        if let pin {
                            Marker(placeName, coordinate: pin).tint(Color.cloakMint)
                        }
                    }
                    .onTapGesture { point in
                        if let coordinate = proxy.convert(point, from: .local) {
                            setPin(coordinate, name: "Custom location")
                        }
                    }
                }
                .frame(height: 280)
                .listRowInsets(EdgeInsets())
            } footer: {
                Text("Search for a place or tap the map to drop a pin.")
            }

            if !store.servers.isEmpty && search.suggestions.isEmpty {
                Section {
                    ForEach(store.servers) { server in
                        Button {
                            setPin(server.coordinate, name: server.city)
                        } label: {
                            Label {
                                Text(server.displayName).foregroundStyle(.primary)
                            } icon: {
                                Text(server.flag)
                            }
                        }
                    }
                } header: {
                    Text("Match a location")
                } footer: {
                    Text("Put your GPS in the same city as your internet location, so apps see one consistent place.")
                }
            }

            if !search.suggestions.isEmpty {
                Section("Suggestions") {
                    ForEach(search.suggestions, id: \.self) { suggestion in
                        Button {
                            Task { await pick(suggestion) }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(suggestion.title).foregroundStyle(.primary)
                                if !suggestion.subtitle.isEmpty {
                                    Text(suggestion.subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }

            if let pin {
                Section {
                    LabeledContent("Place", value: placeName)
                    LabeledContent("Coordinates", value: String(format: "%.5f, %.5f", pin.latitude, pin.longitude))
                    if let gpxURL {
                        ShareLink(item: gpxURL) {
                            Label("Export GPX file", systemImage: "square.and.arrow.up")
                        }
                    }
                }

                Section {
                    Text(gpsCommand(for: pin))
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                    Button {
                        UIPasteboard.general.string = gpsCommand(for: pin)
                        copied = true
                    } label: {
                        Label(copied ? "Copied. Paste it in Terminal on your Mac" : "Copy command for your Mac",
                              systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                } header: {
                    Text("Apply it from your Mac")
                } footer: {
                    Text("With this iPhone connected to the Mac (cable or same Wi-Fi) and Developer Mode on, paste this in Terminal. Your clipboard reaches the Mac through Universal Clipboard. Every app on the phone sees the new position until you run `cloak-gps clear` or restart the phone. cloak-gps is in the Cloak repo's scripts folder.")
                }

                Section {
                    DisclosureGroup("Other ways") {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Without cloak-gps:").font(.subheadline.bold())
                            Text(String(format: "xcrun devicectl device simulate location coordinate --device \"%@\" --latitude %.5f --longitude %.5f", UIDevice.current.name, pin.latitude, pin.longitude))
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                            Text("With Xcode:").font(.subheadline.bold()).padding(.top, 4)
                            Text("Run Cloak from Xcode, then choose Debug ▸ Simulate Location ▸ Add GPX File… and pick the exported GPX file.")
                        }
                        .font(.footnote)
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle("GPS location")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search.query, prompt: "Start typing an address or place")
        .onSubmit(of: .search) {
            Task {
                if let place = await search.resolveTyped() {
                    search.dismiss()
                    setPin(place.coordinate, name: place.name)
                }
            }
        }
    }

    private func gpsCommand(for coordinate: CLLocationCoordinate2D) -> String {
        String(format: "cloak-gps %.5f %.5f", coordinate.latitude, coordinate.longitude)
    }

    private func setPin(_ coordinate: CLLocationCoordinate2D, name: String) {
        copied = false
        pin = coordinate
        placeName = name
        gpxURL = try? GPXExporter.file(name: name, coordinate: coordinate)
        withAnimation {
            camera = .camera(MapCamera(centerCoordinate: coordinate, distance: 20_000))
        }
    }

    private func pick(_ suggestion: MKLocalSearchCompletion) async {
        search.dismiss()
        if let place = await search.resolve(suggestion) {
            setPin(place.coordinate, name: place.name)
        }
    }
}
