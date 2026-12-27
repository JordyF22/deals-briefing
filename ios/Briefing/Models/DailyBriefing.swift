import Foundation

// feed.json "daily_briefing". Each lesson comes from a file in lessons/.
struct DailyBriefing: Codable {
    let date: String?                       // New York date, "2026-12-27"
    let financeAlpha: [FinanceAlpha]        // up to 3 a day
    let investingConcept: [InvestingConcept]
    let funFact: [FunFact]
    let marketHistory: MarketHistory?       // one entry; null when nothing is within 3 days
    let moreFromThisDay: [WikiEvent]        // up to 3 other events from Wikipedia
    let interestingRead: InterestingRead?   // Wikipedia's featured article
    let warnings: [String]

    enum CodingKeys: String, CodingKey {
        case date, financeAlpha, investingConcept, funFact, marketHistory,
             moreFromThisDay, interestingRead, warnings
    }

    // Custom decoding: the three lesson lists skip broken entries
    // (see decodeList in Feed.swift) instead of failing the whole briefing.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = try? c.decode(String.self, forKey: .date)
        financeAlpha = c.decodeList(FinanceAlpha.self, forKey: .financeAlpha)
        investingConcept = c.decodeList(InvestingConcept.self, forKey: .investingConcept)
        funFact = c.decodeList(FunFact.self, forKey: .funFact)
        marketHistory = try? c.decode(MarketHistory.self, forKey: .marketHistory)
        moreFromThisDay = c.decodeList(WikiEvent.self, forKey: .moreFromThisDay)
        interestingRead = try? c.decode(InterestingRead.self, forKey: .interestingRead)
        warnings = (try? c.decode([String].self, forKey: .warnings)) ?? []
    }
}

// lessons/finance_alpha.json
struct FinanceAlpha: Codable {
    let id: String?
    let title: String?
    let hook: String?
    let howItWorks: String?
    let realNumbersExample: [String]?
    let actionSteps: [String]?
    let risksAndCatches: [String]?
}

// lessons/investing_concept.json
struct InvestingConcept: Codable {
    let id: String?
    let title: String?
    let categoryTag: String?
    let plainEnglishSummary: String?
    let realWorldExample: String?
    let keyTakeaway: String?
}

// lessons/fun_fact.json
struct FunFact: Codable {
    let id: String?
    let headline: String?
    let theFact: String?
    let whyItsInteresting: String?
    let category: String?
}

// lessons/market_history.json, plus the "label", "source" and "url" the backend
// adds. When your library has nothing for today's exact date, this can be a
// Wikipedia event instead (source "Wikipedia"); then why_it_mattered and
// lesson_for_today are null, because Wikipedia doesn't say.
struct MarketHistory: Codable {
    let id: String?
    let monthDay: String?           // "MM-DD"
    let year: Int?
    let headline: String?
    let story: String?
    let whyItMattered: String?
    let lessonForToday: String?
    let category: String?           // crash, deal, bankruptcy, bubble, regulation, other
    let label: String?              // "This day in market history" / "This week in market history"
    let source: String?             // "Library" or "Wikipedia"
    let url: String?                // Wikipedia link (null for library entries)

    var isFromWikipedia: Bool { source == "Wikipedia" }
}
