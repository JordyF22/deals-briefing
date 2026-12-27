import Foundation

// The whole feed.json file. See README.md ("feed.json format") for the schema.
//
// Property names are the camelCase versions of the JSON keys:
// "generated_at" -> generatedAt. FeedManager turns on .convertFromSnakeCase,
// which does that renaming automatically.
//
// Almost everything is optional (?) because the backend is allowed to send
// null, and "never guess values" means we keep the null instead of inventing one.
struct Feed: Codable {
    let generatedAt: String?          // UTC time the backend built the feed
    let items: [Offer]                // card & bank offers (empty if none)
    let dailyBriefing: DailyBriefing?
    let companyOfTheDay: [Company]        // up to 3 a day (per_day in config.yaml)
    let health: FeedHealth?               // which sources worked on the last run

    enum CodingKeys: String, CodingKey {
        case generatedAt, items, dailyBriefing, companyOfTheDay, health
    }

    // Custom decoding so one broken piece never breaks the whole feed:
    // a bad offer or company is skipped, and a bad briefing becomes nil.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        generatedAt = try? c.decode(String.self, forKey: .generatedAt)
        let lossyItems = (try? c.decode([Lossy<Offer>].self, forKey: .items)) ?? []
        items = lossyItems.compactMap { $0.value }
        dailyBriefing = try? c.decode(DailyBriefing.self, forKey: .dailyBriefing)
        companyOfTheDay = c.decodeList(Company.self, forKey: .companyOfTheDay)
        health = try? c.decode(FeedHealth.self, forKey: .health)
    }

    /// True when nothing useful decoded (no offers, no lessons, no companies).
    /// The backend never publishes such a feed, so the app treats one as broken
    /// and keeps showing the last good copy.
    var isEmpty: Bool {
        let lessons = dailyBriefing.map {
            $0.financeAlpha.count + $0.investingConcept.count + $0.funFact.count
                + ($0.marketHistory == nil ? 0 : 1)
        } ?? 0
        return items.isEmpty && lessons == 0 && companyOfTheDay.isEmpty
    }

    var generatedDate: Date? { FeedDate.parse(generatedAt) }
}

// Wraps one array element: if it fails to decode, `value` is nil
// instead of the whole array failing.
struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}

extension KeyedDecodingContainer {
    /// Decode a list where any broken entry is skipped. Also accepts a single
    /// object (feeds made before the 3-a-day change) and null (gives []).
    func decodeList<T: Decodable>(_ type: T.Type, forKey key: Key) -> [T] {
        if let list = try? decode([Lossy<T>].self, forKey: key) {
            return list.compactMap { $0.value }
        }
        if let single = try? decode(T.self, forKey: key) {
            return [single]
        }
        return []
    }
}

// Times in the feed look like "2026-12-27T01:42:33Z" (ISO 8601, UTC).
// We keep them as strings in the models (exactly like the JSON) and convert
// them here, so a badly formatted date just becomes nil.
enum FeedDate {
    static func parse(_ text: String?) -> Date? {
        guard let text else { return nil }
        if let date = try? Date(text, strategy: .iso8601) { return date }
        // Fallback in case the backend ever adds fractional seconds.
        let withFraction = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        return try? Date(text, strategy: withFraction)
    }
}
