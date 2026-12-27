import SwiftUI

// Tab 3: the daily briefing. A segmented control switches between sections;
// each section shows up to 3 numbered cards, and tapping one opens the reader.
struct BriefingView: View {
    @Environment(FeedManager.self) private var feedManager
    @State private var selected: BriefingKind = .finance

    private var briefing: DailyBriefing? { feedManager.feed?.dailyBriefing }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    FeedStatusBanner(feedManager: feedManager)

                    if feedManager.feed == nil {
                        NoFeedView(feedManager: feedManager)
                    } else if let briefing, !BriefingKind.available(in: briefing).isEmpty {
                        content(briefing)
                    } else {
                        ContentUnavailableView("No briefing yet",
                                               systemImage: "newspaper",
                                               description: Text("Pull down to check again."))
                            .foregroundStyle(Theme.text)
                            .padding(.top, 40)
                    }
                }
                .padding()
            }
            .refreshesFeed(feedManager)
            .screenBackground()
            .navigationTitle("Briefing")
            .navigationDestination(for: BriefingPage.self) { page in
                // Find the lesson that was tapped (it may be gone if the feed changed).
                let items = briefing?.items(for: page.kind) ?? []
                if items.indices.contains(page.index) {
                    ReaderView(item: items[page.index])
                }
            }
        }
    }

    @ViewBuilder
    private func content(_ briefing: DailyBriefing) -> some View {
        let kinds = BriefingKind.available(in: briefing)
        // If the selected section disappeared (e.g. no history today), show the first one.
        let current = kinds.contains(selected) ? selected : kinds[0]
        let items = briefing.items(for: current)

        if let date = Self.displayDate(briefing.date) {
            Text(date)
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .monospacedDigit()
        }

        // The binding shows `current` but saves taps into `selected`.
        Picker("Section", selection: Binding(get: { current }, set: { selected = $0 })) {
            ForEach(kinds) { kind in
                Text(kind.shortName).tag(kind)
            }
        }
        .pickerStyle(.segmented)
        .sensoryFeedback(.selection, trigger: selected)

        // Up to 3 stacked cards, numbered "1 of 3", "2 of 3", ...
        ForEach(Array(items.enumerated()), id: \.offset) { index, item in
            NavigationLink(value: BriefingPage(kind: current, index: index)) {
                BriefingCard(item: item, number: index + 1, total: items.count)
            }
            .buttonStyle(.plain)
        }
    }

    // "2026-12-27" -> "Sunday, December 27"
    private static func displayDate(_ text: String?) -> String? {
        guard let text,
              let date = try? Date(text, strategy: .iso8601.year().month().day()) else { return nil }
        // The date has no time, so format it in UTC; using the phone's time zone
        // could show the day before.
        var style = Date.FormatStyle.dateTime.weekday(.wide).month(.wide).day()
        style.timeZone = .gmt
        return date.formatted(style)
    }
}
