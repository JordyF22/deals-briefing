import Foundation

// feed.json "company_of_the_day" (from lessons/companies.json), plus the live
// SEC numbers and filings the backend adds for companies with a ticker.
struct Company: Codable {
    let id: String?
    let name: String?
    let ticker: String?                     // null for private companies
    let industry: String?
    let whatItDoes: String?
    let howItMakesMoney: String?
    let biggestCosts: String?
    let debtAndCapitalStructure: String?
    let interestingFact: String?
    let numbersAsOf: String?                // e.g. "FY2025" (from the library)
    let annualReportUrl: String?            // https link
    let sec: SecNumbers?                    // live numbers; nil if SEC had none or failed
    let recentFilings: [Filing]             // up to 3; [] when there are none
    let checkQuestion: String?              // self-check for review cards (optional)
    let checkAnswer: String?
    let related: [String]?                  // ids of lessons to read next (optional)
    let goDeeper: [LessonLink]?             // links for more reading (optional)
    let difficulty: String?                 // beginner, intermediate, advanced (optional)
    let track: String?                      // series name (optional)

    enum CodingKeys: String, CodingKey {
        case id, name, ticker, industry, whatItDoes, howItMakesMoney, biggestCosts,
             debtAndCapitalStructure, interestingFact, numbersAsOf, annualReportUrl,
             sec, recentFilings, checkQuestion, checkAnswer, related, goDeeper,
             difficulty, track
    }

    // Custom decoding: a field with the wrong type becomes nil instead of
    // dropping the whole company.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func text(_ key: CodingKeys) -> String? { try? c.decode(String.self, forKey: key) }
        id = text(.id)
        name = text(.name)
        ticker = text(.ticker)
        industry = text(.industry)
        whatItDoes = text(.whatItDoes)
        howItMakesMoney = text(.howItMakesMoney)
        biggestCosts = text(.biggestCosts)
        debtAndCapitalStructure = text(.debtAndCapitalStructure)
        interestingFact = text(.interestingFact)
        numbersAsOf = text(.numbersAsOf)
        annualReportUrl = text(.annualReportUrl)
        sec = try? c.decode(SecNumbers.self, forKey: .sec)
        recentFilings = c.decodeList(Filing.self, forKey: .recentFilings)
        checkQuestion = text(.checkQuestion)
        checkAnswer = text(.checkAnswer)
        related = try? c.decode([String].self, forKey: .related)
        goDeeper = try? c.decode([LessonLink].self, forKey: .goDeeper)
        difficulty = text(.difficulty)
        track = text(.track)
    }
}
