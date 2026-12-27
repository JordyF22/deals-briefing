import SwiftUI

// Cards for the fresh daily information from Wikipedia.

/// "Interesting read": Wikipedia's featured article of the day.
/// Shown above the Briefing switcher. Tapping it opens the article.
struct InterestingReadCard: View {
    let read: InterestingRead
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Interesting read", systemImage: "book")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.green)
                    Spacer()
                    if let source = read.source { Chip(text: source) }
                }
                Text(read.title ?? "Today's featured article")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.text)
                    .multilineTextAlignment(.leading)
                if let summary = read.summary {
                    Text(summary)
                        .font(.body)
                        .foregroundStyle(Theme.secondary)
                        .monospacedDigit()
                        .lineLimit(4)
                        .multilineTextAlignment(.leading)
                }
                if read.url != nil {
                    HStack(spacing: 4) {
                        Text("Read on Wikipedia")
                        Image(systemName: "arrow.up.right")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.blue)
                }
            }
            .cardStyle()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(read.url == nil)
    }
}

/// "More from this day": up to 3 other finance events on today's date.
/// Each row opens its Wikipedia page.
struct MoreFromThisDayCard: View {
    let events: [WikiEvent]
    let onOpen: (String?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("More from this day", systemImage: "calendar")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.secondary)

            ForEach(Array(events.enumerated()), id: \.offset) { _, event in
                Button { onOpen(event.url) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        if let year = event.year {
                            Chip(text: String(year), color: Theme.blue, bold: true)   // "1929", no comma
                        }
                        Text(event.text ?? "")
                            .font(.subheadline)
                            .foregroundStyle(Theme.text)
                            .monospacedDigit()
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if event.url != nil {
                            Image(systemName: "arrow.up.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.blue)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .allowsHitTesting(event.url != nil)   // no link: not tappable, but not dimmed
            }

            Text("Source: Wikipedia")
                .font(.caption)
                .foregroundStyle(Theme.secondary)
        }
        .cardStyle()
    }
}
