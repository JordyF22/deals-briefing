import SwiftUI

// The preview card under the segmented control. Tap it to open the reader.
struct BriefingCard: View {
    let kind: BriefingKind
    let briefing: DailyBriefing

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(cardTitle, systemImage: kind.icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(kind.color)
                Spacer()
                if let tag {
                    Chip(text: tag)
                }
            }

            Text(headline ?? "Untitled")
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.text)
                .monospacedDigit()
                .multilineTextAlignment(.leading)

            if let preview {
                Text(preview)
                    .font(.body)
                    .foregroundStyle(Theme.secondary)
                    .monospacedDigit()
                    .lineLimit(5)
                    .multilineTextAlignment(.leading)
            }

            HStack(spacing: 4) {
                Text("Read more")
                Image(systemName: "chevron.right")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.blue)
        }
        .cardStyle()
        .contentShape(Rectangle())   // the whole card is tappable
    }

    // The history card's title is its own label from the feed.
    private var cardTitle: String {
        switch kind {
        case .finance: "Finance"
        case .investing: "Investing"
        case .funFact: "Fun Fact"
        case .history: briefing.marketHistory?.label ?? "Market history"
        }
    }

    private var tag: String? {
        switch kind {
        case .finance: nil
        case .investing: briefing.investingConcept?.categoryTag
        case .funFact: briefing.funFact?.category
        case .history: briefing.marketHistory?.year.map { String($0) }   // no comma: "1987"
        }
    }

    private var headline: String? {
        switch kind {
        case .finance: briefing.financeAlpha?.title
        case .investing: briefing.investingConcept?.title
        case .funFact: briefing.funFact?.headline
        case .history: briefing.marketHistory?.headline
        }
    }

    private var preview: String? {
        switch kind {
        case .finance: briefing.financeAlpha?.hook
        case .investing: briefing.investingConcept?.plainEnglishSummary
        case .funFact: briefing.funFact?.theFact
        case .history: briefing.marketHistory?.story
        }
    }
}
