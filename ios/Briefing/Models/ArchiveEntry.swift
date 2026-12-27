import Foundation
import SwiftData

// Everything the app has shown you (lessons and companies), saved on the phone
// with SwiftData so it's there after today's briefing moves on.
//  - Archive:        every entry, newest first
//  - Vault:          entries with isSaved (the "Saved" filter)
//  - Past companies: entries of kind "company"
// Nothing here is sent anywhere; it lives only on this phone.

/// The kinds of things that go in the archive.
enum ArchiveKind: String, CaseIterable, Identifiable {
    case finance, investing, funFact, history, company

    var id: String { rawValue }

    /// The briefing section this kind belongs to (companies have none).
    var briefingKind: BriefingKind? { BriefingKind(rawValue: rawValue) }
}

@Model
final class ArchiveEntry {
    @Attribute(.unique) var key: String     // "finance:fa-001", "company:co-001"
    var kind: String                         // an ArchiveKind raw value
    var title: String
    var detail: String?                      // small text under the title: category, industry, year
    var dateShown: String                    // the briefing date it first appeared, "2026-12-27"
    var payload: Data                        // the lesson or company itself (JSON), to reopen it later
    var isSaved = false                      // in the Vault
    var savedAt: Date?
    var isRead = false
    var readAt: Date?                        // when you tapped "Mark read" (for the streak)
    var reviewStage = 0                      // how many reviews in a row you got right (see Review.swift)
    var nextReview: Date?                    // when it comes back as a review card; nil = not scheduled
    var takeaway: String?                    // "My takeaway": your own words, written in the reader

    init(_ shown: ShownItem) {
        key = shown.key
        kind = shown.kind.rawValue
        title = shown.title
        detail = shown.detail
        dateShown = shown.date
        payload = shown.payload
    }

    var archiveKind: ArchiveKind? { ArchiveKind(rawValue: kind) }

    /// The lesson, decoded back from `payload` (nil for companies).
    @MainActor   // the app's models live on the main thread
    var briefingItem: BriefingItem? {
        guard let kind = archiveKind?.briefingKind else { return nil }
        return BriefingItem.decode(kind: kind, from: payload)
    }

    /// The company, decoded back from `payload` (nil for lessons).
    @MainActor   // the app's models live on the main thread
    var company: Company? {
        guard archiveKind == .company else { return nil }
        return try? JSONDecoder().decode(Company.self, from: payload)
    }
}

/// One lesson or company as shown today, ready to be stored.
struct ShownItem {
    let kind: ArchiveKind
    let key: String
    let title: String
    let detail: String?
    let date: String
    let payload: Data

    init?(_ item: BriefingItem, date: String) {
        guard let payload = item.encoded() else { return nil }
        kind = ArchiveKind(rawValue: item.kind.rawValue) ?? .finance
        key = Archive.key(kind, id: item.lessonID, title: item.title)
        title = item.title ?? "Untitled"
        detail = item.detail
        self.date = date
        self.payload = payload
    }

    init?(_ company: Company, date: String) {
        guard let payload = try? JSONEncoder().encode(company) else { return nil }
        kind = .company
        key = Archive.key(.company, id: company.id, title: company.name ?? company.ticker)
        title = company.name ?? company.ticker ?? "Unnamed company"
        detail = [company.ticker, company.industry].compactMap { $0 }.joined(separator: " · ")
        self.date = date
        self.payload = payload
    }
}

enum Archive {
    /// A stable key for one lesson or company. Uses the library id; if an entry
    /// has no id, its title (lowercased) is used instead.
    static func key(_ kind: ArchiveKind, id: String?, title: String?) -> String {
        let name = id ?? title?.lowercased() ?? "untitled"
        return "\(kind.rawValue):\(name)"
    }

    /// Today's date in New York ("2026-12-27"), the same day the backend uses.
    static func today() -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .current
        let parts = calendar.dateComponents([.year, .month, .day], from: .now)
        return String(format: "%04d-%02d-%02d", parts.year ?? 2000, parts.month ?? 1, parts.day ?? 1)
    }

    /// Store everything in a feed's briefing and companies. Already-stored
    /// entries keep their date, Vault and read state (only the text is updated,
    /// so a typo fixed in the library shows up here too).
    static func record(_ feed: Feed, in context: ModelContext) {
        let date = feed.dailyBriefing?.date ?? today()
        var shown: [ShownItem] = []
        if let briefing = feed.dailyBriefing {
            for kind in BriefingKind.allCases {
                shown += briefing.items(for: kind).compactMap { ShownItem($0, date: date) }
            }
        }
        shown += feed.companyOfTheDay.compactMap { ShownItem($0, date: date) }

        for item in shown {
            if let existing = entry(for: item.key, in: context) {
                existing.title = item.title
                existing.detail = item.detail
                existing.payload = item.payload
            } else {
                context.insert(ArchiveEntry(item))
            }
        }
        try? context.save()     // if saving fails, we simply try again next sync
    }

    /// The stored entry for a key, or nil.
    static func entry(for key: String, in context: ModelContext) -> ArchiveEntry? {
        var descriptor = FetchDescriptor<ArchiveEntry>(predicate: #Predicate { $0.key == key })
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }

    /// The entry for something on screen, creating it if it isn't stored yet.
    static func entry(for shown: ShownItem, in context: ModelContext) -> ArchiveEntry {
        if let existing = entry(for: shown.key, in: context) { return existing }
        let new = ArchiveEntry(shown)
        context.insert(new)
        return new
    }
}

// Turning a lesson into JSON and back, so the archive can reopen it later.
extension BriefingItem {
    var lessonID: String? {
        switch self {
        case .finance(let lesson): lesson.id
        case .investing(let lesson): lesson.id
        case .funFact(let fact): fact.id
        case .history(let event): event.id
        }
    }

    var title: String? {
        switch self {
        case .finance(let lesson): lesson.title
        case .investing(let lesson): lesson.title
        case .funFact(let fact): fact.headline
        case .history(let event): event.headline
        }
    }

    /// Small text for lists: the category, or the year for history.
    var detail: String? {
        switch self {
        case .finance: nil
        case .investing(let lesson): lesson.categoryTag
        case .funFact(let fact): fact.category
        case .history(let event): event.year.map { String($0) }
        }
    }

    func encoded() -> Data? {
        let encoder = JSONEncoder()
        return switch self {
        case .finance(let lesson): try? encoder.encode(lesson)
        case .investing(let lesson): try? encoder.encode(lesson)
        case .funFact(let fact): try? encoder.encode(fact)
        case .history(let event): try? encoder.encode(event)
        }
    }

    static func decode(kind: BriefingKind, from data: Data) -> BriefingItem? {
        let decoder = JSONDecoder()
        return switch kind {
        case .finance: (try? decoder.decode(FinanceAlpha.self, from: data)).map { .finance($0) }
        case .investing: (try? decoder.decode(InvestingConcept.self, from: data)).map { .investing($0) }
        case .funFact: (try? decoder.decode(FunFact.self, from: data)).map { .funFact($0) }
        case .history: (try? decoder.decode(MarketHistory.self, from: data)).map { .history($0) }
        }
    }
}
