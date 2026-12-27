import Foundation

// One entry in feed.json "items". Only `id` is guaranteed; anything else may be null.
struct Offer: Codable, Identifiable, Hashable {
    let id: String
    let title: String?
    let url: String?
    let source: String?
    let type: String?               // always "card_offer" for now
    let subTags: [String]?          // any of "travel", "bank", "card"
    let tags: [String]?             // moved out of the title: "Update", "Targeted", "GA only"
    let states: [String]?           // states it's limited to, e.g. ["GA"]; [] = nationwide
    let valueText: String?          // e.g. "$150" or "115,000 Points"
    let valueNumber: Double?        // e.g. 150 or 115000
    let valueUnit: String?          // "usd", "points" or null
    let requirementsText: String?   // e.g. "after spending $5,000 in 3 months"
    let publishedAt: String?        // UTC, ISO 8601
    let expiresAt: String?          // UTC, ISO 8601, or null if no end date
    let urgencyScore: Int?          // 1-10

    var publishedDate: Date? { FeedDate.parse(publishedAt) }
    var expiresDate: Date? { FeedDate.parse(expiresAt) }

    var isExpired: Bool {
        guard let expiresDate else { return false }
        return expiresDate < .now
    }
}

extension Array where Element == Offer {
    /// Ranking you chose: dollar offers (biggest first), then points offers
    /// (biggest first), then offers with no amount. Points are never converted
    /// to dollars, so we don't have to guess what a point is worth.
    /// Ties are broken by urgency score (higher first).
    func rankedByValue() -> [Offer] {
        func group(_ offer: Offer) -> Int {
            guard offer.valueNumber != nil else { return 2 }
            switch offer.valueUnit {
            case "usd": return 0
            case "points": return 1
            default: return 2
            }
        }
        return sorted { a, b in
            if group(a) != group(b) { return group(a) < group(b) }
            let valueA = a.valueNumber ?? 0, valueB = b.valueNumber ?? 0
            if valueA != valueB { return valueA > valueB }
            return (a.urgencyScore ?? 0) > (b.urgencyScore ?? 0)
        }
    }
}
