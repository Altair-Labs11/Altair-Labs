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
                    Text("Cloak changes the location websites and apps see from your internet connection. iOS doesn't let any App Store app change the phone's GPS. A Mac connected over USB can do that with a GPX file from Cloak.")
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
    @State private var camera: MapCameraPosition = .automatic
    @State private var pin: CLLocationCoordinate2D?
    @State private var placeName = "Custom location"
    @State private var query = ""
    @State private var results: [MKMapItem] = []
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

            if !results.isEmpty {
                Section("Results") {
                    ForEach(results, id: \.self) { item in
                        Button {
                            setPin(item.placemark.coordinate, name: item.name ?? "Location")
                            results = []
                        } label: {
                            VStack(alignment: .leading) {
                                Text(item.name ?? "Unknown").foregroundStyle(.primary)
                                Text(item.placemark.title ?? "").font(.caption).foregroundStyle(.secondary)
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

                Section("Apply it from a Mac") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("With Xcode").font(.subheadline.bold())
                        Text("Connect this iPhone, turn on Developer Mode, run Cloak from Xcode, then choose Debug ▸ Simulate Location ▸ Add GPX File… and pick this file. Every app on the phone sees the new GPS position until you stop it.")
                        Text("Without Xcode").font(.subheadline.bold()).padding(.top, 4)
                        Text("pip install pymobiledevice3, then:")
                        Text(String(format: "sudo pymobiledevice3 developer dvt simulate-location set -- %.5f %.5f", pin.latitude, pin.longitude))
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                        Text("Run `… simulate-location clear` to go back to your real GPS.")
                    }
                    .font(.footnote)
                    .padding(.vertical, 4)
                }
            }
        }
        .navigationTitle("GPS location")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "Search a city or address")
        .onSubmit(of: .search) { Task { await search() } }
    }

    private func setPin(_ coordinate: CLLocationCoordinate2D, name: String) {
        pin = coordinate
        placeName = name
        gpxURL = try? GPXExporter.file(name: name, coordinate: coordinate)
        withAnimation {
            camera = .camera(MapCamera(centerCoordinate: coordinate, distance: 20_000))
        }
    }

    private func search() async {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        results = (try? await MKLocalSearch(request: request).start().mapItems) ?? []
    }
}
