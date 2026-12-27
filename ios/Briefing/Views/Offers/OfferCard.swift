import SwiftUI

// One offer: value badge, title, requirements, countdown and an Open button.
struct OfferCard: View {
    let offer: Offer
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                if let value = offer.valueText {
                    // Green for dollars, blue for points.
                    Chip(text: value, color: offer.valueUnit == "usd" ? Theme.green : Theme.blue, bold: true)
                }
                ForEach(offer.subTags ?? [], id: \.self) { tag in
                    Chip(text: tag)
                }
                Spacer()
                if let expires = offer.expiresDate {
                    CountdownText(expires: expires)
                }
            }

            Text(offer.title ?? "Untitled offer")
                .font(.headline)
                .foregroundStyle(Theme.text)
                .monospacedDigit()

            if let requirements = offer.requirementsText {
                Label(requirements, systemImage: "checklist")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .monospacedDigit()
            }

            HStack {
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
