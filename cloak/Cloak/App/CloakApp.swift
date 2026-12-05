import SwiftUI

@main
struct CloakApp: App {
    @StateObject private var store = CloakStore()
    @StateObject private var tunnel = TunnelManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(tunnel)
                .preferredColorScheme(.dark)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var store: CloakStore
    @State private var openResult: OpenResult?

    private struct OpenResult: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("Cloak", systemImage: "eye.slash.fill") }
            LocationsView()
                .tabItem { Label("Locations", systemImage: "globe.europe.africa.fill") }
            DevicesView()
                .tabItem { Label("Devices", systemImage: "laptopcomputer.and.iphone") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
        }
        // cloak-server.json opened from AirDrop, Files, Mail or the share sheet.
        .onOpenURL { url in
            guard url.isFileURL else { return }
            do {
                let server = try store.importServer(fileURL: url)
                openResult = OpenResult(title: "\(server.flag) \(server.city) added",
                                        message: "It's now your selected location. Tap Cloak me on the Cloak tab to connect.")
            } catch {
                openResult = OpenResult(title: "Couldn't add that file", message: error.localizedDescription)
            }
            // Opened files are copied into the app's Inbox; they hold private keys, so don't keep them.
            if url.path.contains("/Inbox/") { try? FileManager.default.removeItem(at: url) }
        }
        .alert(item: $openResult) { result in
            Alert(title: Text(result.title), message: Text(result.message))
        }
    }
}

extension Color {
    static let cloakMint = Color(red: 0.33, green: 0.91, blue: 0.74)
    static let cloakWarn = Color(red: 1.0, green: 0.62, blue: 0.35)
}
