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
    let libraryRunway: [String: LibraryRunway]  // "finance_alpha" -> days of new lessons left
    let library: LessonLibrary?             // every lesson, for the "Next lesson" button

    enum CodingKeys: String, CodingKey {
        case date, financeAlpha, investingConcept, funFact, marketHistory,
             moreFromThisDay, interestingRead, warnings, libraryRunway, library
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
        libraryRunway = (try? c.decode([String: LibraryRunway].self, forKey: .libraryRunway)) ?? [:]
        library = try? c.decode(LessonLibrary.self, forKey: .library)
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
    let checkQuestion: String?      // self-check for review cards (optional)
    let checkAnswer: String?
    let related: [String]?          // ids of lessons to read next (optional)
    let goDeeper: [LessonLink]?     // links for more reading (optional)
    let difficulty: String?         // beginner, intermediate, advanced (optional)
    let track: String?              // series name, e.g. "Credit cards 101" (optional)
}

// lessons/investing_concept.json
struct InvestingConcept: Codable {
    let id: String?
    let title: String?
    let categoryTag: String?
    let plainEnglishSummary: String?
    let realWorldExample: String?
    let keyTakeaway: String?
    let checkQuestion: String?      // self-check for review cards (optional)
    let checkAnswer: String?
    let related: [String]?          // ids of lessons to read next (optional)
    let goDeeper: [LessonLink]?     // links for more reading (optional)
    let difficulty: String?         // beginner, intermediate, advanced (optional)
    let track: String?              // series name, e.g. "Credit cards 101" (optional)
}

// lessons/fun_fact.json
struct FunFact: Codable {
    let id: String?
    let headline: String?
    let theFact: String?
    let whyItsInteresting: String?
    let category: String?
    let checkQuestion: String?      // self-check for review cards (optional)
    let checkAnswer: String?
    let related: [String]?          // ids of lessons to read next (optional)
    let goDeeper: [LessonLink]?     // links for more reading (optional)
    let difficulty: String?         // beginner, intermediate, advanced (optional)
    let track: String?              // series name, e.g. "Credit cards 101" (optional)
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

    let checkQuestion: String?      // self-check for review cards (optional)
    let checkAnswer: String?
    let related: [String]?          // ids of lessons to read next (optional)
    let goDeeper: [LessonLink]?     // links for more reading (optional)
    let difficulty: String?         // beginner, intermediate, advanced (optional)
    let track: String?              // series name, e.g. "Credit cards 101" (optional)

    var isFromWikipedia: Bool { source == "Wikipedia" }
}

// One "go_deeper" link: {"title": ..., "url": "https://..."}.
struct LessonLink: Codable, Hashable {
    let title: String?
    let url: String?
}

// daily_briefing.library_runway: how long a lesson file lasts before repeating.
struct LibraryRunway: Codable {
    let total: Int?         // lessons in the file
    let unused: Int?        // never picked yet
    let daysLeft: Int?      // days of new lessons left

    /// "finance_alpha" -> "Finance", for display.
    static func displayName(_ library: String) -> String {
        switch library {
        case "finance_alpha": "Finance"
        case "investing_concept": "Investing"
        case "fun_fact": "Fun facts"
        case "companies": "Companies"
        case "business_lessons": "Business"
        default: library.replacingOccurrences(of: "_", with: " ").capitalized
        }
    }
}

// daily_briefing.library: every lesson in each file, in pick order.
// A broken lesson is skipped instead of hiding the rest.
struct LessonLibrary: Codable {
    let financeAlpha: [FinanceAlpha]
    let investingConcept: [InvestingConcept]
    let funFact: [FunFact]
    let marketHistory: [MarketHistory]
    let companies: [Company]        // library text only (no live SEC numbers)

    enum CodingKeys: String, CodingKey {
        case financeAlpha, investingConcept, funFact, marketHistory, companies
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        financeAlpha = c.decodeList(FinanceAlpha.self, forKey: .financeAlpha)
        investingConcept = c.decodeList(InvestingConcept.self, forKey: .investingConcept)
        funFact = c.decodeList(FunFact.self, forKey: .funFact)
        marketHistory = c.decodeList(MarketHistory.self, forKey: .marketHistory)
        companies = c.decodeList(Company.self, forKey: .companies)
    }

    /// Every lesson of one section, in library order.
    func items(for kind: BriefingKind) -> [BriefingItem] {
        switch kind {
        case .finance: financeAlpha.map { .finance($0) }
        case .investing: investingConcept.map { .investing($0) }
        case .funFact: funFact.map { .funFact($0) }
        case .history: marketHistory.map { .history($0) }
        }
    }
}
