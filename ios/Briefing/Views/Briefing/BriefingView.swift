import SwiftData
import SwiftUI

// Tab 3: the daily briefing. A segmented control switches between sections;
// each section shows today's lesson, and tapping it opens the reader.
// The Archive button (top right) has every earlier lesson and your Vault.
struct BriefingView: View {
    @Environment(FeedManager.self) private var feedManager

    // Lessons you've marked read, to show a "Read" check on their cards.
    @Query(filter: #Predicate<ArchiveEntry> { $0.isRead }) private var readEntries: [ArchiveEntry]
    private var readKeys: Set<String> { Set(readEntries.map(\.key)) }
    @State private var selected: BriefingKind = .finance
    @State private var openLink: SafariLink?    // set this to show a page in Safari

    private var briefing: DailyBriefing? { feedManager.feed?.dailyBriefing }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    FeedStatusBanner(feedManager: feedManager)

                    if feedManager.feed == nil {
                        NoFeedView(feedManager: feedManager)
                    } else if let briefing, briefing.date != nil || !BriefingKind.available(in: briefing).isEmpty {
                        content(briefing)
                    } else {
                        ContentUnavailableView("No briefing yet",
                                               systemImage: "newspaper",
                                               description: Text("A new briefing is picked every morning at 7 AM New York time. Pull down to check again."))
                            .foregroundStyle(Theme.text)
                            .padding(.top, 40)
                    }
                }
                .screenPadding()      // same margins on every tab (Theme.swift)
            }
            .refreshesFeed(feedManager)
            .screenBackground()
            .navigationTitle("Briefing")
            .safariSheet($openLink)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { ArchiveView() } label: {
                        Label("Archive", systemImage: "archivebox")
                    }
                }
            }
            .navigationDestination(for: BriefingPage.self) { page in
                // Find the lesson that was tapped (it may be gone if the feed changed).
                let items = briefing?.items(for: page.kind) ?? []
                if items.indices.contains(page.index) {
                    ReaderView(item: items[page.index], date: briefing?.date)
                } else {
                    ContentUnavailableView("This card is gone",
                                           systemImage: "newspaper",
                                           description: Text("Today's briefing changed. Go back to see the new cards."))
                        .foregroundStyle(Theme.text)
                        .screenBackground()
                }
            }
        }
    }

    @ViewBuilder
    private func content(_ briefing: DailyBriefing) -> some View {
        // Only TODAY's lesson in each section; earlier ones are in the Archive.
        let item = briefing.items(for: selected).first

        if let date = Self.displayDate(briefing.date) {
            Text(date)
                .font(.subheadline)
                .foregroundStyle(Theme.secondary)
                .monospacedDigit()
        }

        // Wikipedia's featured article, above the section switcher.
        if let read = briefing.interestingRead {
            InterestingReadCard(read: read) { openLink = SafariLink(read.url) }
        }

        // All four sections are always there; an empty one says so.
        Picker("Section", selection: $selected) {
            ForEach(BriefingKind.allCases) { kind in
                Text(kind.shortName).tag(kind)
            }
        }
        .pickerStyle(.segmented)
        .sensoryFeedback(.selection, trigger: selected)

        if let item {
            NavigationLink(value: BriefingPage(kind: selected, index: 0)) {
                BriefingCard(item: item, number: 1, total: 1,
                             isRead: readKeys.contains(ShownItem(item, date: "")?.key ?? ""))
            }
            .buttonStyle(.plain)
        } else if selected != .history || briefing.moreFromThisDay.isEmpty {
            EmptySectionCard(kind: selected)
        }

        // Under the Market History card: other finance events from today's date.
        if selected == .history, !briefing.moreFromThisDay.isEmpty {
            MoreFromThisDayCard(events: briefing.moreFromThisDay) { openLink = SafariLink($0) }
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
