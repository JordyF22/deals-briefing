import Foundation

// The fresh daily information the backend adds from free live sources
// (SEC EDGAR and Wikipedia), plus the feed's health report.
// Like every model here, everything is optional: a missing number stays nil
// and the screen simply leaves it out ("never guess values").

// company_of_the_day[i].sec: key numbers from the latest annual report (10-K).
struct SecNumbers: Codable, Hashable {
    let fiscalYear: Int?            // e.g. 2025 -> "As of FY2025 (SEC filing)"
    let periodEnd: String?          // "2025-08-31"
    let form: String?               // "10-K"
    let revenue: Double?            // all money values are in US dollars
    let operatingIncome: Double?
    let longTermDebt: Double?
    let currentDebt: Double?
    let totalDebt: Double?          // long-term + current, only when both were reported
    let cash: Double?
    let source: String?             // "SEC EDGAR"
    let sourceUrl: String?          // the filing on sec.gov
}

// company_of_the_day[i].recent_filings: the 3 newest filings.
struct Filing: Codable, Hashable {
    let form: String?               // "10-Q", "8-K", ...
    let filed: String?              // "2026-12-18"
    let description: String?
    let url: String?
}

// daily_briefing.more_from_this_day: other finance events on today's date.
struct WikiEvent: Codable, Hashable {
    let id: String?
    let year: Int?
    let text: String?
    let url: String?
    let source: String?             // "Wikipedia"
}

// daily_briefing.interesting_read: Wikipedia's featured article of the day.
struct InterestingRead: Codable, Hashable {
    let id: String?
    let title: String?
    let summary: String?
    let url: String?
    let thumbnailUrl: String?
    let source: String?             // "Wikipedia"
}

// feed.json "health": did each source work on the last run?
struct FeedHealth: Codable {
    let checkedAt: String?
    let sources: [String: SourceHealth]     // "Doctor of Credit" -> its status
    let warnings: [String]

    enum CodingKeys: String, CodingKey {
        case checkedAt, sources, warnings
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        checkedAt = try? c.decode(String.self, forKey: .checkedAt)
        // One broken entry is skipped instead of hiding all the others.
        let lossy = (try? c.decode([String: Lossy<SourceHealth>].self, forKey: .sources)) ?? [:]
        sources = lossy.compactMapValues { $0.value }
        warnings = (try? c.decode([String].self, forKey: .warnings)) ?? []
    }
}

struct SourceHealth: Codable {
    let ok: Bool?
    let itemCount: Int?
    let error: String?              // why it failed, when ok is false
    let lastSuccess: String?        // UTC time it last worked

    var lastSuccessDate: Date? { FeedDate.parse(lastSuccess) }
}

// Turns big dollar amounts into short text: 275235000000 -> "$275.2B".
// decimals: the most digits after the point (1 normally; 2 in "Do the math",
// so the worked example visibly adds up). Trailing zeros are dropped: "$103M".
enum Money {
    static func short(_ value: Double, decimals maxDecimals: Int = 1) -> String {
        let sign = value < 0 ? "-" : ""
        let amount = abs(value)
        let (number, suffix): (Double, String) = switch amount {
        case 1e12...: (amount / 1e12, "T")
        case 1e9...: (amount / 1e9, "B")
        case 1e6...: (amount / 1e6, "M")
        case 1e3...: (amount / 1e3, "K")
        default: (amount, "")
        }
        // Fewest decimals that show the same rounded value: "$5.8B", "$103M" (not "$103.0M").
        func round(_ places: Int) -> Double {
            let factor = pow(10, Double(places))
            return (number * factor).rounded() / factor
        }
        let decimals = suffix.isEmpty ? 0 : (0...maxDecimals).first { round($0) == round(maxDecimals) } ?? maxDecimals
        let text = number.formatted(.number.precision(.fractionLength(decimals)))
        return "\(sign)$\(text)\(suffix)"
    }
}
