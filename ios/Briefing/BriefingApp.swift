import SwiftData
import SwiftUI

@main
struct BriefingApp: App {
    // One FeedManager for the whole app, shared with every tab through .environment.
    @State private var feedManager = FeedManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(feedManager)
                .preferredColorScheme(.dark)    // dark mode only
                .tint(Theme.blue)
                // The archive, Vault and past companies, saved on this phone.
                .modelContainer(for: ArchiveEntry.self)
                // Sync when the app opens and every time you come back to it.
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active {
                        Task { await feedManager.refresh() }
                    }
                }
        }
    }
}
