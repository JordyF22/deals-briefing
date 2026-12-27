import SwiftData
import SwiftUI

// The four tabs at the bottom of the screen.
struct ContentView: View {
    @Environment(FeedManager.self) private var feedManager
    @Environment(\.modelContext) private var context

    var body: some View {
        TabView {
            Tab("Offers", systemImage: "creditcard") { OffersView() }
            Tab("Company", systemImage: "building.2") { CompanyView() }
            Tab("Briefing", systemImage: "newspaper") { BriefingView() }
            Tab("Settings", systemImage: "gearshape") { SettingsView() }
        }
        // Each time a new feed arrives, store its lessons and companies in the
        // archive (so they're still there after today).
        .task(id: feedManager.feed?.generatedAt) {
            if let feed = feedManager.feed {
                Archive.record(feed, in: context)
            }
        }
    }
}

#Preview {
    ContentView()
        .environment(FeedManager())
        .modelContainer(for: ArchiveEntry.self, inMemory: true)
        .preferredColorScheme(.dark)
}
