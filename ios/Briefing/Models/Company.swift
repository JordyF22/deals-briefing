import Foundation

// feed.json "company_of_the_day" (from lessons/companies.json).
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
    let numbersAsOf: String?                // e.g. "FY2025"
    let annualReportUrl: String?            // https link
}
