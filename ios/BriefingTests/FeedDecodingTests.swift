import Foundation
import Testing
@testable import Briefing

// Decoding tests with three sample feeds in BriefingTests/Samples:
//   normal.json          a real feed (with SEC and Wikipedia data)
//   missing_fields.json  missing, wrong-type and unknown fields
//   broken.json          a download that was cut off (not valid JSON)
// Run them in Xcode with Product > Test (Cmd-U).

/// Reads a sample file from the test bundle.
private func sample(_ name: String) throws -> Data {
    let bundle = Bundle(for: BundleToken.self)
    let url = try #require(bundle.url(forResource: name, withExtension: "json"),
                           "\(name).json is missing from the test bundle")
    return try Data(contentsOf: url)
}
private final class BundleToken {}

/// A FeedManager that saves to a throwaway file instead of the app's real copy.
private func testManager() -> FeedManager {
    let file = URL.temporaryDirectory.appending(path: "feed-test-\(UUID().uuidString).json")
    return FeedManager(savedFileURL: file)
}

struct NormalFeedTests {
    @Test func decodesEverySection() throws {
        let feed = try FeedManager.decode(try sample("normal"))
        #expect(feed.items.count == 2)
        #expect(feed.generatedDate != nil)

        let briefing = try #require(feed.dailyBriefing)
        #expect(!briefing.financeAlpha.isEmpty)
        #expect(!briefing.investingConcept.isEmpty)
        #expect(!briefing.funFact.isEmpty)
        #expect(briefing.warnings.count >= 0)
    }

    @Test func decodesWikipediaCards() throws {
        let briefing = try #require(try FeedManager.decode(try sample("normal")).dailyBriefing)
        let history = try #require(briefing.marketHistory)
        #expect(history.isFromWikipedia)
        #expect(history.year == 1987)
        #expect(history.whyItMattered == nil)          // Wikipedia doesn't say; never guessed
        #expect(history.url?.hasPrefix("https://") == true)
        #expect(briefing.moreFromThisDay.count == 2)
        #expect(briefing.moreFromThisDay[1].url == nil)
        #expect(briefing.interestingRead?.title != nil)
        #expect(BriefingKind.available(in: briefing).contains(.history))
    }

    @Test func decodesSecNumbersAndFilings() throws {
        let companies = try FeedManager.decode(try sample("normal")).companyOfTheDay
        let cost = try #require(companies.first)
        let sec = try #require(cost.sec)
        #expect(sec.fiscalYear == 2025)
        #expect(sec.revenue == 275_235_000_000)
        #expect(sec.totalDebt == 5_816_000_000)
        #expect(sec.longTermDebt == 5_713_000_000)
        #expect(cost.recentFilings.map(\.form) == ["8-K", "10-Q", "10-K"])
        // The second company has no SEC data in this sample: the library label is used.
        #expect(companies[1].sec == nil)
        #expect(companies[1].recentFilings.isEmpty)
    }

    @Test func decodesHealth() throws {
        let health = try #require(try FeedManager.decode(try sample("normal")).health)
        #expect(health.sources["Doctor of Credit"]?.ok == true)
        #expect(health.sources["SEC EDGAR"] != nil)
    }
}

struct MissingFieldsTests {
    @Test func unknownFieldsAreIgnoredAndBrokenEntriesSkipped() throws {
        let feed = try FeedManager.decode(try sample("missing_fields"))
        // The offer without an id and the one with a wrong-type field are skipped.
        #expect(feed.items.map(\.id) == ["only-an-id", "full"])
        #expect(feed.items[0].title == nil)
        #expect(feed.items[1].valueNumber == 60000)
    }

    @Test func missingBriefingFieldsBecomeEmpty() throws {
        let briefing = try #require(try FeedManager.decode(try sample("missing_fields")).dailyBriefing)
        #expect(briefing.date == nil)
        #expect(briefing.financeAlpha.count == 1)         // a single object still works
        #expect(briefing.investingConcept.isEmpty)        // missing -> []
        #expect(briefing.funFact.map(\.headline) == ["Only a headline"])
        #expect(briefing.marketHistory?.isFromWikipedia == false)
        #expect(briefing.interestingRead == nil)          // wrong type -> nil
        #expect(briefing.moreFromThisDay.count == 1)
        #expect(briefing.warnings.isEmpty)
    }

    @Test func brokenCompanyFieldsBecomeNil() throws {
        let companies = try FeedManager.decode(try sample("missing_fields")).companyOfTheDay
        #expect(companies.count == 2)
        #expect(companies[0].sec == nil)
        #expect(companies[0].recentFilings.map(\.form) == ["8-K"])
        #expect(companies[1].numbersAsOf == nil)          // a number instead of text -> nil
        #expect(companies[1].name == "Numbers as text")
    }

    @Test func brokenHealthEntryIsSkipped() throws {
        let health = try #require(try FeedManager.decode(try sample("missing_fields")).health)
        #expect(Array(health.sources.keys) == ["Doctor of Credit"])
        #expect(health.sources["Doctor of Credit"]?.itemCount == 4)
    }
}

struct BrokenFeedTests {
    @Test func brokenJSONThrows() throws {
        #expect(throws: (any Error).self) { try FeedManager.decode(try sample("broken")) }
    }

    @Test func emptyOrWrongShapedFeedsThrow() {
        for text in ["{}", "[]", "null", "\"feed\"", #"{"items": [], "company_of_the_day": []}"#] {
            #expect(throws: (any Error).self, "\(text)") {
                try FeedManager.decode(Data(text.utf8))
            }
        }
    }

    @Test func brokenDownloadKeepsTheSavedFeed() throws {
        let manager = testManager()
        manager.apply(try sample("normal"))
        #expect(manager.feed?.items.count == 2)
        #expect(manager.errorMessage == nil)

        manager.apply(try sample("broken"))
        #expect(manager.feed?.items.count == 2)            // the good feed stays on screen
        #expect(manager.errorMessage != nil)               // and the banner says why

        manager.apply(Data("{}".utf8))
        #expect(manager.feed?.items.count == 2)
        #expect(manager.errorMessage == "The new feed was empty.")
    }

    @Test func savedCopyIsLoadedOnLaunch() throws {
        let file = URL.temporaryDirectory.appending(path: "feed-test-\(UUID().uuidString).json")
        FeedManager(savedFileURL: file).apply(try sample("normal"))
        let relaunched = FeedManager(savedFileURL: file)
        #expect(relaunched.feed?.items.count == 2)
    }
}

struct MoneyTests {
    @Test func shortAmounts() {
        #expect(Money.short(275_235_000_000) == "$275.2B")
        #expect(Money.short(103_000_000) == "$103M")
        #expect(Money.short(5_816_000_000) == "$5.8B")
        #expect(Money.short(-1_500_000_000) == "-$1.5B")
        #expect(Money.short(950) == "$950")
    }
}

struct ArchiveTests {
    // Lessons and companies are stored as JSON in the archive; they must come back intact.
    @Test func lessonsAndCompaniesRoundTrip() throws {
        let feed = try FeedManager.decode(try sample("normal"))
        let briefing = try #require(feed.dailyBriefing)
        for kind in BriefingKind.allCases {
            for item in briefing.items(for: kind) {
                let shown = try #require(ShownItem(item, date: "2026-12-27"))
                let back = try #require(BriefingItem.decode(kind: kind, from: shown.payload))
                #expect(back.title == item.title)
                #expect(shown.key == "\(kind.rawValue):\(item.lessonID ?? "")")
            }
        }
        let company = try #require(feed.companyOfTheDay.first)
        let shown = try #require(ShownItem(company, date: "2026-12-27"))
        let back = try JSONDecoder().decode(Company.self, from: shown.payload)
        #expect(back.name == company.name)
        #expect(back.sec?.revenue == company.sec?.revenue)
        #expect(back.recentFilings.count == company.recentFilings.count)
    }

    @Test func keysFallBackToTitle() {
        #expect(Archive.key(.finance, id: nil, title: "Bank Bonuses") == "finance:bank bonuses")
        #expect(Archive.key(.company, id: "co-001", title: "Costco") == "company:co-001")
    }

    @Test func shortDates() {
        #expect(ArchiveDate.short("2026-12-27") == "Dec 27")
        #expect(ArchiveDate.short("not a date") == "not a date")
    }
}
