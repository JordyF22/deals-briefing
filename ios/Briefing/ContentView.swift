import SwiftUI

// The four tabs at the bottom of the screen.
struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Offers", systemImage: "creditcard") { OffersView() }
            Tab("Company", systemImage: "building.2") { CompanyView() }
            Tab("Briefing", systemImage: "newspaper") { BriefingView() }
            Tab("Settings", systemImage: "gearshape") { SettingsView() }
        }
    }
}

#Preview {
    ContentView()
        .environment(FeedManager())
        .preferredColorScheme(.dark)
}
