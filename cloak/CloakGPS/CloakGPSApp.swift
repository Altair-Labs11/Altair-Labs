import SwiftUI
import MapKit
import AppKit

@main
struct CloakGPSApp: App {
    var body: some Scene {
        WindowGroup("Cloak GPS") {
            ContentView()
                .frame(minWidth: 820, minHeight: 540)
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .help) {
                DeveloperModeMenuItem()
                Divider()
                Link("Get Xcode 27 from the Mac App Store", destination: Requirements.xcodeAppStoreURL)
                Link("Open Software Update", destination: Requirements.softwareUpdateURL)
                Divider()
                Text("Needs macOS 27, Xcode 27, and an iPhone on iOS 27")
            }
        }

        Window("Turn on Developer Mode", id: DeveloperModeGuide.windowID) {
            DeveloperModeGuide()
        }
        .windowResizability(.contentSize)
    }
}

private struct DeveloperModeMenuItem: View {
    @Environment(\.openWindow) private var openWindow
    var body: some View {
        Button("How to Turn On Developer Mode") { openWindow(id: DeveloperModeGuide.windowID) }
    }
}

/// A place you saved, like Home.
struct SavedPlace: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var latitude: Double
    var longitude: Double
    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
}

@MainActor
final class GPSModel: ObservableObject {
    @Published var phones: [Phone] = []
    /// Your phone, remembered between launches. The app never switches to another
    /// paired iPhone on its own; if yours isn't reachable it says so instead.
    @Published var phoneID: String? {
        didSet {
            UserDefaults.standard.set(phoneID, forKey: "phoneID")
            if let name = phones.first(where: { $0.id == phoneID })?.name {
                UserDefaults.standard.set(name, forKey: "phoneName")
            }
        }
    }
    var rememberedName: String? { UserDefaults.standard.string(forKey: "phoneName") }
    @Published var pin: CLLocationCoordinate2D?
    @Published var pinName = ""
    @Published var busy = false
    @Published var message: String?
    @Published var isError = false
    /// What we last told the phone, so the window can say where it is.
    @Published var activePlace: (name: String, since: Date)?
    @Published var places: [SavedPlace] = [] { didSet { savePlaces() } }

    var phone: Phone? { phones.first { $0.id == phoneID } }

    init() {
        phoneID = UserDefaults.standard.string(forKey: "phoneID")
        if let data = UserDefaults.standard.data(forKey: "places"),
           let saved = try? JSONDecoder().decode([SavedPlace].self, from: data) {
            places = saved
        }
    }

    func refreshPhones() async {
        do {
            phones = try await PhoneControl.phones()
            // Only choose automatically the very first time, and only when it's unambiguous.
            if phoneID == nil, phones.count == 1 { phoneID = phones[0].id }
        } catch {
            phones = []
            show(error.localizedDescription, error: true)
        }
    }

    func choose(_ coordinate: CLLocationCoordinate2D, name: String) {
        pin = coordinate
        pinName = name
        message = nil
    }

    func moveHere() async {
        guard let pin, let phone else { return }
        busy = true
        defer { busy = false }
        do {
            try await PhoneControl.setLocation(pin, on: phone)
            activePlace = (pinName.isEmpty ? "the pin" : pinName, Date())
            show("\(phone.name) now shows \(activePlace!.name) to every app.", error: false)
        } catch {
            show(error.localizedDescription, error: true)
        }
    }

    func backToReal() async {
        guard let phone else { return }
        busy = true
        defer { busy = false }
        do {
            try await PhoneControl.clearLocation(on: phone)
            activePlace = nil
            show("\(phone.name) is back on its real GPS.", error: false)
        } catch {
            show(error.localizedDescription, error: true)
        }
    }

    func savePin(as name: String) {
        guard let pin else { return }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        places.append(SavedPlace(name: trimmed.isEmpty ? "Place" : trimmed,
                                 latitude: pin.latitude, longitude: pin.longitude))
        pinName = trimmed
    }

    func show(_ text: String, error: Bool) {
        message = text
        isError = error
    }

    private func savePlaces() {
        if let data = try? JSONEncoder().encode(places) {
            UserDefaults.standard.set(data, forKey: "places")
        }
    }
}

struct ContentView: View {
    @StateObject private var model = GPSModel()
    @StateObject private var search = AddressCompleter()
    @State private var camera: MapCameraPosition = .automatic
    @State private var saveName = "Home"
    @State private var showingSave = false
    @Environment(\.openWindow) private var openWindow
    @State private var macOSOK = Requirements.macOSOK
    @State private var xcodeVersion = Requirements.xcodeVersion
    private var xcodeOK: Bool { xcodeVersion.map { Requirements.major(of: $0) >= Requirements.minimumMajor } ?? false }
    private var phoneOK: Bool { model.phone.map(Requirements.phoneOK) ?? true }
    private var readyToMove: Bool { macOSOK && xcodeOK && phoneOK }

    var body: some View {
        HSplitView {
            sidebar
                .frame(minWidth: 300, idealWidth: 320, maxWidth: 380)
            map
                .frame(minWidth: 420)
        }
        .task {
            // Keep the phone list fresh, so plugging in or joining Wi-Fi shows up by itself.
            while !Task.isCancelled {
                await model.refreshPhones()
                try? await Task.sleep(for: .seconds(5))
            }
        }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !macOSOK {
                macOSBanner
            } else if !xcodeOK {
                xcodeBanner
            }
            VStack(alignment: .leading, spacing: 4) {
                phoneCard
                Label("Your iPhone needs iOS 27 or later, with Developer Mode on.", systemImage: "info.circle")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("How do I turn on Developer Mode?") { openWindow(id: DeveloperModeGuide.windowID) }
                    .buttonStyle(.link)
                    .font(.caption)
                    .padding(.leading, 20)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Where should your iPhone be?").font(.headline)
                TextField("Start typing an address or place", text: $search.query)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await pickTyped() } }
                    .onExitCommand { search.dismiss() }
                Text("Or click anywhere on the map.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !search.suggestions.isEmpty {
                List(search.suggestions, id: \.self) { suggestion in
                    Button {
                        Task { await pick(suggestion) }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(suggestion.title)
                            if !suggestion.subtitle.isEmpty {
                                Text(suggestion.subtitle).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxHeight: 240)
            }

            if !model.places.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Saved places").font(.headline)
                    ForEach(model.places) { place in
                        HStack {
                            Button {
                                model.choose(place.coordinate, name: place.name)
                                fly(to: place.coordinate)
                            } label: {
                                Label(place.name, systemImage: place.name.lowercased() == "home" ? "house.fill" : "mappin")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.bordered)
                            Button(role: .destructive) {
                                model.places.removeAll { $0.id == place.id }
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                            .help("Remove \(place.name)")
                        }
                    }
                }
            }

            Spacer()

            if let pin = model.pin {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.pinName.isEmpty ? "Pin" : model.pinName).font(.headline)
                    Text(String(format: "%.5f, %.5f", pin.latitude, pin.longitude))
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                    Button("Save this place…") { showingSave = true }
                        .buttonStyle(.link)
                }
            }

            Button {
                Task { await model.moveHere() }
            } label: {
                Text("Move iPhone here")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(model.pin == nil || model.phone == nil || model.busy || !readyToMove)

            Button {
                Task { await model.backToReal() }
            } label: {
                Text("Back to real GPS")
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .disabled(model.phone == nil || model.busy)

            if let message = model.message {
                Label(message, systemImage: model.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(model.isError ? .orange : .green)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .alert("Save this place", isPresented: $showingSave) {
            TextField("Name", text: $saveName)
            Button("Save") { model.savePin(as: saveName) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Saved places stay on this Mac, one click away.")
        }
    }

    private var macOSBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("This Mac needs macOS 27", systemImage: "desktopcomputer")
                .font(.headline)
            Text("You have macOS \(Requirements.macOSVersion). The update is free in Software Update. macOS 27 needs a Mac with Apple silicon (M1 or newer).")
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Link(destination: Requirements.softwareUpdateURL) {
                Label("Open Software Update", systemImage: "arrow.down.circle.fill")
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
    }

    private var xcodeBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(xcodeVersion == nil ? "Cloak GPS needs Xcode 27" : "Update Xcode to 27",
                  systemImage: "hammer.fill")
                .font(.headline)
            Text(xcodeVersion.map { "You have Xcode \($0). Cloak GPS needs Xcode 27 or later. It's a free update in the App Store." }
                 ?? "It's free from Apple. Install it, open it once to finish setup, then you never need to open it again.")
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Link(destination: Requirements.xcodeAppStoreURL) {
                    Label("Get Xcode 27", systemImage: "arrow.down.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                Button("I installed it") { xcodeVersion = Requirements.xcodeVersion }
                    .buttonStyle(.bordered)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 12))
    }

    private var phoneCard: some View {
        HStack(spacing: 10) {
            Image(systemName: model.phone == nil ? "iphone.slash" : "iphone")
                .font(.title)
                .foregroundStyle(model.phone == nil ? .secondary : .primary)
            VStack(alignment: .leading, spacing: 2) {
                if let phone = model.phone {
                    if model.phones.count > 1 {
                        Picker("Phone", selection: $model.phoneID) {
                            ForEach(model.phones) { Text($0.name).tag(Optional($0.id)) }
                        }
                        .labelsHidden()
                    } else {
                        Text(phone.name).font(.headline)
                    }
                    if !Requirements.phoneOK(phone) {
                        Text("This iPhone has iOS \(phone.osVersion) and needs iOS 27. On the iPhone: Settings ▸ General ▸ Software Update.")
                            .font(.caption).foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if let active = model.activePlace {
                        Text("Showing \(active.name) since \(active.since.formatted(date: .omitted, time: .shortened))")
                            .font(.caption).foregroundStyle(.green)
                    } else {
                        Text((phone.viaWiFi ? "Connected over Wi-Fi" : "Connected by cable")
                             + (phone.osVersion.isEmpty ? "" : " · iOS \(phone.osVersion)"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } else if let name = model.rememberedName, model.phoneID != nil {
                    Text("\(name) isn't reachable").font(.headline)
                    Text("Turn its Wi-Fi on (same network as this Mac) or plug it in, and unlock it.")
                        .font(.caption).foregroundStyle(.secondary)
                    if !model.phones.isEmpty {
                        Picker("Use a different phone", selection: $model.phoneID) {
                            ForEach(model.phones) { Text($0.name).tag(Optional($0.id)) }
                        }
                        .font(.caption)
                    }
                } else if !model.phones.isEmpty {
                    Text("Which iPhone is yours?").font(.headline)
                    Picker("Phone", selection: $model.phoneID) {
                        Text("Choose…").tag(String?.none)
                        ForEach(model.phones) { Text($0.name).tag(Optional($0.id)) }
                    }
                    .labelsHidden()
                } else {
                    Text("No iPhone found").font(.headline)
                    Text("Plug it in or join the same Wi-Fi, and unlock it.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: Map

    private var map: some View {
        MapReader { proxy in
            Map(position: $camera) {
                if let pin = model.pin {
                    Marker(model.pinName.isEmpty ? "Pin" : model.pinName, coordinate: pin)
                        .tint(.green)
                }
            }
            .onTapGesture { point in
                if let coordinate = proxy.convert(point, from: .local) {
                    model.choose(coordinate, name: "Dropped pin")
                }
            }
        }
    }

    private func pick(_ suggestion: MKLocalSearchCompletion) async {
        search.dismiss()
        guard let place = await search.resolve(suggestion) else {
            model.show("Couldn't find that place on the map. Try another suggestion.", error: true)
            return
        }
        model.choose(place.coordinate, name: place.name)
        fly(to: place.coordinate)
    }

    /// Return picks the top suggestion (or searches the text if there are none yet).
    private func pickTyped() async {
        let typed = search.query
        guard let place = await search.resolveTyped() else {
            model.show("Nothing found for \"\(typed)\". Try a full address.", error: true)
            return
        }
        search.dismiss()
        model.choose(place.coordinate, name: place.name)
        fly(to: place.coordinate)
    }

    private func fly(to coordinate: CLLocationCoordinate2D) {
        withAnimation {
            camera = .camera(MapCamera(centerCoordinate: coordinate, distance: 3_000))
        }
    }
}
