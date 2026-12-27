import Foundation

// feed.json "daily_briefing". Each lesson comes from a file in lessons/.
struct DailyBriefing: Codable {
    let date: String?                       // New York date, "2026-12-27"
    let financeAlpha: FinanceAlpha?
    let investingConcept: InvestingConcept?
    let funFact: FunFact?
    let marketHistory: MarketHistory?       // null when nothing is within 3 days
    let warnings: [String]?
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

// lessons/market_history.json, plus the "label" the backend adds.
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
}
