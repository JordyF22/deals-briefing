import SwiftUI

// Tab 4: feed URL and Sync now. (Saved offers and notifications come in Phase 4.)
struct SettingsView: View {
    @Environment(FeedManager.self) private var feedManager

    // Saved in UserDefaults; FeedManager reads the same key.
    @AppStorage(FeedManager.urlKey) private var feedURL = FeedManager.defaultURL
    @State private var syncTaps = 0

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Feed URL", text: $feedURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .foregroundStyle(Theme.text)
                    if feedURL != FeedManager.defaultURL {
                        Button("Reset to default") { feedURL = FeedManager.defaultURL }
                            .foregroundStyle(Theme.orange)
                    }
                } header: {
                    Text("Feed URL")
                } footer: {
                    Text("The feed.json your GitHub Action publishes every 30 minutes.")
                }
                .listRowBackground(Theme.card)

                Section("Sync") {
                    Button {
                        syncTaps += 1
                        Task { await feedManager.refresh() }
                    } label: {
                        HStack {
                            Label("Sync now", systemImage: "arrow.clockwise")
                            Spacer()
                            if feedManager.isLoading { ProgressView() }
                        }
                    }
                    .disabled(feedManager.isLoading)
                    .foregroundStyle(Theme.blue)
                    .sensoryFeedback(.impact(weight: .light), trigger: syncTaps)

                    if let error = feedManager.errorMessage {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(Theme.orange)
                    }
                    row("Last synced", feedManager.lastSynced)
                    row("Feed built", feedManager.feed?.generatedDate)
                    LabeledContent("Offers in feed") {
                        Text("\(feedManager.feed?.items.count ?? 0)").monospacedDigit()
                    }
                }
                .listRowBackground(Theme.card)

                // Problems the backend reported with the lesson library, if any.
                if let warnings = feedManager.feed?.dailyBriefing?.warnings, !warnings.isEmpty {
                    Section("Feed warnings") {
                        ForEach(warnings, id: \.self) { Text($0).foregroundStyle(Theme.orange) }
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .scrollContentBackground(.hidden)     // let our dark background show through
            .screenBackground()
            .foregroundStyle(Theme.text)
            .navigationTitle("Settings")
        }
    }

    // A "label ... 12 min ago" row, or "Never" when there's no date.
    private func row(_ title: String, _ date: Date?) -> some View {
        LabeledContent(title) {
            if let date {
                Text(date, format: .relative(presentation: .named)).monospacedDigit()
            } else {
                Text("Never")
            }
        }
    }
}
