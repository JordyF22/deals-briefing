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

                // Did each source (offers, Wikipedia, SEC) work on the last backend run?
                if let health = feedManager.feed?.health, !health.sources.isEmpty {
                    Section {
                        ForEach(health.sources.keys.sorted(), id: \.self) { name in
                            if let source = health.sources[name] {
                                SourceRow(name: name, source: source)
                            }
                        }
                    } header: {
                        Text("Sources")
                    } footer: {
                        Text("From the last backend run. A source that fails is skipped; the others still update.")
                    }
                    .listRowBackground(Theme.card)
                }

                // How many days of new lessons each file has left (from the backend).
                if let runway = feedManager.feed?.dailyBriefing?.libraryRunway, !runway.isEmpty {
                    Section {
                        ForEach(runway.keys.sorted(), id: \.self) { library in
                            if let info = runway[library] {
                                LabeledContent(LibraryRunway.displayName(library)) {
                                    let days = info.daysLeft ?? 0
                                    Text(days == 0 ? "Repeating" : "\(days) day\(days == 1 ? "" : "s") left")
                                        .monospacedDigit()
                                        .foregroundStyle(days < 7 ? Theme.orange : Theme.secondary)
                                }
                            }
                        }
                    } header: {
                        Text("Lesson library")
                    } footer: {
                        Text("Days of new lessons before each file starts repeating. Add lessons to the files in lessons/ and run validate_lessons.py.")
                    }
                    .listRowBackground(Theme.card)
                }

                // Problems the backend reported (lesson library, sources), if any.
                if !feedWarnings.isEmpty {
                    Section("Feed warnings") {
                        ForEach(feedWarnings, id: \.self) { Text($0).foregroundStyle(Theme.orange) }
                    }
                    .listRowBackground(Theme.card)
                }
            }
            .scrollContentBackground(.hidden)     // let our dark background show through
            .contentMargins(.bottom, Theme.bottomRoom, for: .scrollContent)   // last row clears the tab bar
            .screenBackground()
            .foregroundStyle(Theme.text)
            .navigationTitle("Settings")
        }
    }

    // Lesson-library warnings plus health warnings, without repeats.
    private var feedWarnings: [String] {
        let all = (feedManager.feed?.dailyBriefing?.warnings ?? []) + (feedManager.feed?.health?.warnings ?? [])
        var seen = Set<String>()
        return all.filter { seen.insert($0).inserted }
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

/// One source in Settings: a green check or orange warning, how many items it
/// returned, when it last worked, and the error when it failed.
private struct SourceRow: View {
    let name: String
    let source: SourceHealth

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: source.ok == true ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(source.ok == true ? Theme.green : Theme.orange)
                    .accessibilityLabel(source.ok == true ? "Working" : "Failed")   // VoiceOver
                Text(name)
                Spacer()
                if let count = source.itemCount {
                    Text("\(count) item\(count == 1 ? "" : "s")")
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondary)
                }
            }
            if source.ok != true, let error = source.error {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Theme.orange)
            }
            Group {
                if let last = source.lastSuccessDate {
                    Text("Last worked \(last, format: .relative(presentation: .named))")
                } else if source.ok != true {
                    Text("Hasn't worked yet")
                }
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(Theme.secondary)
        }
    }
}
