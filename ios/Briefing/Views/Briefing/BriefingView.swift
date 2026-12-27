import SwiftUI

// Tab 3: the daily briefing. A segmented control switches between the cards;
// tapping a card opens the full reader.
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
            .navigationDestination(for: BriefingKind.self) { kind in
                if let briefing { ReaderView(kind: kind, briefing: briefing) }
            }
        }
    }

    @ViewBuilder
    private func content(_ briefing: DailyBriefing) -> some View {
        let kinds = BriefingKind.available(in: briefing)
        // If the selected card disappeared (e.g. no history today), show the first one.
        let current = kinds.contains(selected) ? selected : kinds[0]

        if let date = Self.displayDate(briefing.date) {
            Text(date)
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .monospacedDigit()
        }

        // The binding shows `current` but saves taps into `selected`.
        Picker("Card", selection: Binding(get: { current }, set: { selected = $0 })) {
            ForEach(kinds) { kind in
                Text(kind.shortName).tag(kind)
            }
        }
        .pickerStyle(.segmented)

        NavigationLink(value: current) {
            BriefingCard(kind: current, briefing: briefing)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: selected)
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
