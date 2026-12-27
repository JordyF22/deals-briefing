import SwiftUI

// One preview card in the Briefing tab. Tap it to open the reader.
struct BriefingCard: View {
    let item: BriefingItem
    let number: Int     // 1, 2 or 3
    let total: Int      // how many cards this section has today
    var isRead = false  // you tapped "Mark read" in the reader

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(cardTitle, systemImage: item.kind.icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(item.kind.color)
                    .monospacedDigit()
                Spacer()
                if isRead {
                    Label("Read", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.green)
                }
                if let tag {
                    Chip(text: tag)
                }
            }

            Text(headline ?? "Untitled")
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.text)
                .monospacedDigit()
                .multilineTextAlignment(.leading)

            if let preview {
                Text(preview)
                    .font(.body)
                    .foregroundStyle(Theme.secondary)
                    .monospacedDigit()
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }

            HStack(spacing: 4) {
                Text("Read more")
                Image(systemName: "chevron.right")
                Spacer()
                // Where a Market History card came from: your library or Wikipedia.
                if case .history(let event) = item, event.isFromWikipedia {
                    Text("Source: Wikipedia")
                        .font(.caption)
                        .foregroundStyle(Theme.secondary)
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.blue)
        }
        .cardStyle()
        .contentShape(Rectangle())   // the whole card is tappable
    }

    // e.g. "Finance · 2 of 3". The history card's title is its own label from the feed.
    private var cardTitle: String {
        if case .history(let event) = item {
            return event.label ?? "Market history"
        }
        let name = item.kind.shortName
        return total > 1 ? "\(name) · \(number) of \(total)" : name
    }

    private var tag: String? {
        switch item {
        case .finance: nil
        case .investing(let lesson): lesson.categoryTag
        case .funFact(let fact): fact.category
        case .history(let event): event.year.map { String($0) }   // no comma: "1987"
        }
    }

    private var headline: String? {
        switch item {
        case .finance(let lesson): lesson.title
        case .investing(let lesson): lesson.title
        case .funFact(let fact): fact.headline
        case .history(let event): event.headline
        }
    }

    private var preview: String? {
        switch item {
        case .finance(let lesson): lesson.hook
        case .investing(let lesson): lesson.plainEnglishSummary
        case .funFact(let fact): fact.theFact
        case .history(let event): event.story
        }
    }
}

/// Shown when a section has nothing today, e.g. no market history event
/// within 3 days of today's date.
struct EmptySectionCard: View {
    let kind: BriefingKind

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(kind.shortName, systemImage: kind.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(kind.color)
            Text(message)
                .font(.body)
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Earlier ones are in the Archive (top right).")
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
        }
        .cardStyle()
    }

    private var message: String {
        switch kind {
        case .history: "Nothing in market history on or near today's date. A new one shows up on days that have one."
        default: "No \(kind.shortName.lowercased()) lesson today. A new one is picked every morning at 7 AM New York time."
        }
    }
}
