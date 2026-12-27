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
    let companyOfTheDay: Company?

    enum CodingKeys: String, CodingKey {
        case generatedAt, items, dailyBriefing, companyOfTheDay
    }

    // Custom decoding so one broken piece never breaks the whole feed:
    // a bad offer is skipped, and a bad briefing/company becomes nil.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        generatedAt = try? c.decode(String.self, forKey: .generatedAt)
        let lossyItems = (try? c.decode([Lossy<Offer>].self, forKey: .items)) ?? []
        items = lossyItems.compactMap { $0.value }
        dailyBriefing = try? c.decode(DailyBriefing.self, forKey: .dailyBriefing)
        companyOfTheDay = try? c.decode(Company.self, forKey: .companyOfTheDay)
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
