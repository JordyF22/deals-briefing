import SwiftData
import SwiftUI

// Every lesson and company the app has shown you, newest first.
// Opened from the Archive button at the top right of the Briefing tab.
// Filters: All, Finance, Investing, Fun facts, History, Saved (your Vault).
struct ArchiveView: View {
    @Query(sort: \ArchiveEntry.dateShown, order: .reverse) private var entries: [ArchiveEntry]
    @State private var filter: ArchiveFilter = .all

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                // Filter chips. Six don't fit in a segmented control, so they scroll sideways.
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ArchiveFilter.allCases) { option in
                            Button { filter = option } label: {
                                Text(option.title)
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .foregroundStyle(filter == option ? Theme.background : Theme.text)
                                    .background(filter == option ? Theme.blue : Theme.card, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(filter == option ? .isSelected : [])
                        }
                    }
                }
                .sensoryFeedback(.selection, trigger: filter)

                let shown = entries.filter(filter.includes)
                if shown.isEmpty {
                    ContentUnavailableView(filter.emptyTitle, systemImage: filter.icon,
                                           description: Text(filter.emptyMessage))
                        .foregroundStyle(Theme.text)
                        .padding(.top, 40)
                } else {
                    ForEach(shown) { entry in
                        NavigationLink { destination(entry) } label: { ArchiveRow(entry: entry) }
                            .buttonStyle(.plain)
                    }
                }
            }
            .screenPadding()
        }
        .screenBackground()
        .navigationTitle("Archive")
        .navigationBarTitleDisplayMode(.inline)
        .readerTopBar()
    }

    /// The full reader for a lesson, or the full card for a company.
    @ViewBuilder
    private func destination(_ entry: ArchiveEntry) -> some View {
        if let item = entry.briefingItem {
            ReaderView(item: item, date: entry.dateShown)
        } else if let company = entry.company {
            PastCompanyView(company: company, date: entry.dateShown)
        } else {
            ContentUnavailableView("Can't open this one", systemImage: "exclamationmark.triangle",
                                   description: Text("It was saved by an older version of the app."))
                .foregroundStyle(Theme.text)
                .screenBackground()
        }
    }
}

enum ArchiveFilter: String, CaseIterable, Identifiable {
    case all, finance, investing, funFact, history, saved

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: "All"
        case .finance: "Finance"
        case .investing: "Investing"
        case .funFact: "Fun facts"
        case .history: "History"
        case .saved: "Saved"
        }
    }

    var icon: String {
        switch self {
        case .saved: "bookmark"
        case .all: "archivebox"
        default: BriefingKind(rawValue: rawValue)?.icon ?? "archivebox"
        }
    }

    func includes(_ entry: ArchiveEntry) -> Bool {
        switch self {
        case .all: true
        case .saved: entry.isSaved
        default: entry.kind == rawValue
        }
    }

    var emptyTitle: String { self == .saved ? "Your Vault is empty" : "Nothing here yet" }

    var emptyMessage: String {
        switch self {
        case .saved: "Tap Save to Vault at the bottom of any lesson or company to keep it here."
        default: "Lessons show up here once they've been in your daily briefing."
        }
    }
}

/// One line in the archive: icon, title, small detail, date, Vault and read marks.
private struct ArchiveRow: View {
    let entry: ArchiveEntry

    private var kind: BriefingKind? { entry.archiveKind?.briefingKind }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: kind?.icon ?? "building.2")
                .font(.title3)
                .foregroundStyle(kind?.color ?? Theme.blue)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.title)
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.leading)
                    .monospacedDigit()
                HStack(spacing: 6) {
                    Text(kind?.shortName ?? "Company")
                    if let detail = entry.detail, !detail.isEmpty {
                        Text("·")
                        Text(detail)
                    }
                    Text("·")
                    Text(ArchiveDate.short(entry.dateShown))
                }
                .font(.caption)
                .monospacedDigit()
                .foregroundStyle(Theme.secondary)
                // Your own words, if you wrote any: the Archive is your notebook.
                if let takeaway = entry.takeaway {
                    Text("“\(takeaway)”")
                        .font(.subheadline.italic())
                        .foregroundStyle(Theme.green)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 0)
            VStack(spacing: 6) {
                if entry.isSaved {
                    Image(systemName: "bookmark.fill").foregroundStyle(Theme.orange)
                        .accessibilityLabel("In Vault")
                }
                if entry.isRead {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
                        .accessibilityLabel("Read")
                }
            }
            .font(.subheadline)
        }
        .cardStyle()
    }
}
