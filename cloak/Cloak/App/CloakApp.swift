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
    }
}

extension Color {
    static let cloakMint = Color(red: 0.33, green: 0.91, blue: 0.74)
    static let cloakWarn = Color(red: 1.0, green: 0.62, blue: 0.35)
}
