import SwiftUI

// One offer: value badge, title, requirements, countdown and an Open button.
struct OfferCard: View {
    let offer: Offer
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Chips wrap onto a second line instead of making the card wider
            // than the screen (an HStack can't wrap).
            FlowLayout {
                if let value = offer.valueText {
                    // Green for dollars, blue for points.
                    Chip(text: value, color: offer.valueUnit == "usd" ? Theme.green : Theme.blue, bold: true)
                }
                // Tags the backend moved out of the title ("Update", "GA only").
                ForEach(offer.tags ?? [], id: \.self) { tag in
                    Chip(text: tag, color: Theme.orange)
                }
                ForEach(offer.subTags ?? [], id: \.self) { tag in
                    Chip(text: tag)
                }
                if let expires = offer.expiresDate {
                    CountdownText(expires: expires)
                }
            }

            Text(offer.title ?? "Untitled offer")
                .font(.headline)
                .foregroundStyle(Theme.text)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)   // always wrap, never widen the card

            if let requirements = offer.requirementsText {
                Label(requirements, systemImage: "checklist")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .monospacedDigit()
            }

            HStack(alignment: .center) {
                Text(footerText)
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
                    .monospacedDigit()
                Spacer()
                if offer.url != nil {
                    Button("Open", systemImage: "safari", action: onOpen)
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.bordered)
                        .tint(Theme.blue)
                }
            }
        }
        .cardStyle()
    }

    // e.g. "Doctor of Credit · 3 hr ago"
    private var footerText: String {
        var parts: [String] = []
        if let source = offer.source { parts.append(source) }
        if let published = offer.publishedDate {
            parts.append(published.formatted(.relative(presentation: .named)))
        }
        return parts.joined(separator: " · ")
    }
}
