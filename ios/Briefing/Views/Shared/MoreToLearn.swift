import SwiftData
import SwiftUI

// "Related" and "Go deeper" at the bottom of every reader and company card.
//  - Related: other lessons or companies the lesson file points to ("related" ids).
//    Tapping one opens it right here, so one idea leads to the next.
//  - Go deeper: outside links ("go_deeper") that open in the in-app Safari view.
// Shows nothing when a lesson has neither.
struct MoreToLearn: View {
    let related: [String]
    let links: [LessonLink]

    @Environment(FeedManager.self) private var feedManager
    @Environment(\.modelContext) private var context
    @State private var openLink: SafariLink?

    var body: some View {
        // Look each id up; ids we can't find (a lesson that was removed) are skipped.
        let found = related.compactMap(find)
        let goodLinks = links.filter { SafariLink($0.url) != nil }

        if !found.isEmpty || !goodLinks.isEmpty {
            VStack(alignment: .leading, spacing: 18) {
                if !found.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeading("Related", color: Theme.blue)
                        ForEach(found) { target in
                            NavigationLink { target.destination } label: { RelatedRow(target: target) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                if !goodLinks.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeading("Go deeper", color: Theme.secondary)
                        ForEach(goodLinks, id: \.self) { link in
                            Button {
                                openLink = SafariLink(link.url)
                            } label: {
                                Label(link.title ?? link.url ?? "Link", systemImage: "safari")
                                    .font(.subheadline.weight(.semibold))
                                    .multilineTextAlignment(.leading)
                            }
                            .tint(Theme.blue)
                        }
                    }
                }
            }
            .safariSheet($openLink)
        }
    }

    /// Find a lesson or company by its library id: first in the feed's full
    /// library, then in the Archive on this phone (works with an older feed).
    private func find(_ id: String) -> RelatedTarget? {
        if let library = feedManager.feed?.dailyBriefing?.library {
            for kind in BriefingKind.allCases {
                if let item = library.items(for: kind).first(where: { $0.lessonID == id }) {
                    return RelatedTarget(id: id, item: .lesson(item))
                }
            }
            if let company = library.companies.first(where: { $0.id == id }) {
                return RelatedTarget(id: id, item: .company(company))
            }
        }
        for kind in ArchiveKind.allCases {
            guard let entry = Archive.entry(for: Archive.key(kind, id: id, title: nil), in: context) else { continue }
            if let item = entry.briefingItem { return RelatedTarget(id: id, item: .lesson(item)) }
            if let company = entry.company { return RelatedTarget(id: id, item: .company(company)) }
        }
        return nil
    }
}

/// A lesson or company a "related" id points to.
struct RelatedTarget: Identifiable {
    enum Item {
        case lesson(BriefingItem)
        case company(Company)
    }
    let id: String
    let item: Item

    var title: String {
        switch item {
        case .lesson(let lesson): lesson.title ?? "Lesson"
        case .company(let company): company.name ?? "Company"
        }
    }
    var section: String {
        switch item {
        case .lesson(let lesson): lesson.kind.shortName
        case .company: "Company"
        }
    }
    var icon: String {
        switch item {
        case .lesson(let lesson): lesson.kind.icon
        case .company: "building.2"
        }
    }
    var color: Color {
        switch item {
        case .lesson(let lesson): lesson.kind.color
        case .company: Theme.blue
        }
    }

    /// The full reader (or company card) to open.
    @ViewBuilder var destination: some View {
        switch item {
        case .lesson(let lesson): ReaderView(item: lesson, date: nil)
        case .company(let company): PastCompanyView(company: company, date: nil)
        }
    }
}

/// One tappable row: icon, section name and title.
private struct RelatedRow: View {
    let target: RelatedTarget

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: target.icon)
                .font(.title3)
                .foregroundStyle(target.color)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(target.section.uppercased())
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.secondary)
                Text(target.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.secondary)
        }
        .padding(12)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
        .contentShape(Rectangle())
    }
}
