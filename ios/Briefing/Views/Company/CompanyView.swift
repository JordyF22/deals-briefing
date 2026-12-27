import SwiftData
import SwiftUI

// Tab 2: today's company as a large card, then a searchable list of past
// companies (saved on the phone in the archive), filterable by industry.
struct CompanyView: View {
    @Environment(FeedManager.self) private var feedManager
    @State private var openLink: SafariLink?
    @State private var search = ""
    @State private var industry: String?        // nil = all industries

    // Every company the app has ever shown, newest first.
    @Query(filter: #Predicate<ArchiveEntry> { $0.kind == "company" },
           sort: \ArchiveEntry.dateShown, order: .reverse)
    private var storedCompanies: [ArchiveEntry]

    /// Today's company: the first one in the feed (one a day).
    private var today: Company? { feedManager.feed?.companyOfTheDay.first }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    FeedStatusBanner(feedManager: feedManager)

                    if feedManager.feed == nil {
                        NoFeedView(feedManager: feedManager)
                    } else if let today {
                        CompanyCard(company: today, date: feedManager.feed?.dailyBriefing?.date) { link in
                            openLink = SafariLink(link)
                        }
                    } else {
                        ContentUnavailableView("No company today",
                                               systemImage: "building.2",
                                               description: Text("A new company is picked every morning at 7 AM New York time."))
                            .foregroundStyle(Theme.text)
                            .padding(.top, 40)
                    }

                    PastCompanies(entries: pastEntries, allIndustries: industries,
                                  search: $search, industry: $industry)
                        .padding(.top, 16)
                }
                .screenPadding()      // same margins on every tab (Theme.swift)
            }
            .refreshesFeed(feedManager)
            .screenBackground()
            .navigationTitle("Company of the Day")
            .navigationBarTitleDisplayMode(.inline)
            .safariSheet($openLink)
            .navigationDestination(for: String.self) { key in
                // A past company was tapped: show its full card.
                if let company = storedCompanies.first(where: { $0.key == key })?.company {
                    PastCompanyView(company: company, date: storedCompanies.first { $0.key == key }?.dateShown)
                }
            }
        }
    }

    /// Past companies: everything stored except today's, matching the search and industry.
    private var pastEntries: [ArchiveEntry] {
        let todayKey = today.flatMap { ShownItem($0, date: "")?.key }
        let text = search.trimmingCharacters(in: .whitespaces).lowercased()
        return storedCompanies.filter { entry in
            entry.key != todayKey
                && (industry == nil || entry.company?.industry == industry)
                && (text.isEmpty || entry.title.lowercased().contains(text)
                    || (entry.detail ?? "").lowercased().contains(text))
        }
    }

    /// Every industry among past companies, for the filter menu.
    private var industries: [String] {
        Set(storedCompanies.compactMap { $0.company?.industry }).sorted()
    }
}

/// The "Past companies" list under today's card.
private struct PastCompanies: View {
    let entries: [ArchiveEntry]
    let allIndustries: [String]
    @Binding var search: String
    @Binding var industry: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Past companies")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Theme.text)
                Spacer()
                // Industry filter
                Menu {
                    Picker("Industry", selection: $industry) {
                        Text("All industries").tag(String?.none)
                        ForEach(allIndustries, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                } label: {
                    Label(industry ?? "All industries", systemImage: "line.3.horizontal.decrease.circle")
                        .font(.subheadline.weight(.semibold))
                }
                .tint(Theme.blue)
            }

            // Search box
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.secondary)
                TextField("Search past companies", text: $search)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundStyle(Theme.text)
                if !search.isEmpty {
                    Button("Clear", systemImage: "xmark.circle.fill") { search = "" }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(Theme.secondary)
                }
            }
            .padding(12)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))

            if entries.isEmpty {
                Text(search.isEmpty && industry == nil
                     ? "Companies from earlier days will show up here."
                     : "No past companies match.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                    .padding(.vertical, 8)
            } else {
                ForEach(entries) { entry in
                    NavigationLink(value: entry.key) {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.title)
                                    .font(.headline)
                                    .foregroundStyle(Theme.text)
                                if let detail = entry.detail, !detail.isEmpty {
                                    Text(detail)
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.secondary)
                                }
                            }
                            Spacer()
                            if entry.isSaved {
                                Image(systemName: "bookmark.fill").foregroundStyle(Theme.orange)
                                    .accessibilityLabel("In Vault")
                            }
                            Text(ArchiveDate.short(entry.dateShown))
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(Theme.secondary)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.secondary)
                        }
                        .cardStyle()
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// A past company's full card, opened from the list.
struct PastCompanyView: View {
    let company: Company
    let date: String?
    @State private var openLink: SafariLink?

    var body: some View {
        ScrollView {
            CompanyCard(company: company, date: date) { openLink = SafariLink($0) }
                .screenPadding()
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .readerTopBar()
        .safariSheet($openLink)
    }
}

struct CompanyCard: View {
    let company: Company
    let date: String?                   // the day it was Company of the Day
    let onOpen: (String?) -> Void       // open a link in the in-app browser

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Header: name, ticker, industry, and which year the numbers are from.
            VStack(alignment: .leading, spacing: 8) {
                Text(company.name ?? "Unnamed company")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(Theme.text)
                HStack {
                    Chip(text: company.ticker ?? "Private", color: Theme.blue, bold: true)
                    if let industry = company.industry {
                        Chip(text: industry)
                    }
                }
                LevelChips(difficulty: company.difficulty, track: company.track)
            }

            // Live numbers from SEC when we have them; otherwise the year your
            // library's text is from.
            if let sec = company.sec {
                KeyNumbers(sec: sec) { onOpen(sec.sourceUrl) }
                WorkedMath(sec: sec)
            } else if let asOf = company.numbersAsOf {
                Label("As of \(asOf)", systemImage: "calendar")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.orange)
            }

            TextSection(heading: "What it does", text: company.whatItDoes)
            TextSection(heading: "How it makes money", text: company.howItMakesMoney, accent: Theme.green)
            TextSection(heading: "Biggest costs", text: company.biggestCosts, accent: Theme.orange)
            TextSection(heading: "Debt & capital structure", text: company.debtAndCapitalStructure)
            TextSection(heading: "Interesting fact", text: company.interestingFact, accent: Theme.green)

            if !company.recentFilings.isEmpty {
                RecentFilings(filings: company.recentFilings, onOpen: onOpen)
            }

            if company.annualReportUrl != nil {
                Button { onOpen(company.annualReportUrl) } label: {
                    Label("Open annual report", systemImage: "doc.text")
                        .font(.headline)
                        .foregroundStyle(Theme.background)   // dark text reads better on light blue
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.blue)
                .controlSize(.large)
            }

            // Related lessons and "Go deeper" links (if the company has any).
            MoreToLearn(related: company.related ?? [], links: company.goDeeper ?? [])

            // Save to Vault / Mark read
            if let shown = ShownItem(company, date: date ?? Archive.today()) {
                TakeawayBox(shown: shown)
                ArchiveActions(shown: shown)
            }
        }
        .padding(4)
        .cardStyle()
    }
}

/// "As of FY2025 (SEC filing)" with revenue, operating income, debt and cash
/// from the latest annual report. A number SEC didn't report is left out.
private struct KeyNumbers: View {
    let sec: SecNumbers
    let onOpenFiling: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(asOfText, systemImage: "calendar")
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.orange)

            // Two columns of numbers.
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .topLeading),
                                GridItem(.flexible(), alignment: .topLeading)],
                      alignment: .leading, spacing: 14) {
                number("Revenue", sec.revenue)
                number("Operating income", sec.operatingIncome)
                if let total = sec.totalDebt {
                    number("Total debt", total, detail: debtParts)
                } else {
                    // Only one part reported: show what we have, never a guessed total.
                    number("Long-term debt", sec.longTermDebt)
                    number("Current debt", sec.currentDebt)
                }
                number("Cash", sec.cash)
            }

            if sec.sourceUrl != nil {
                Button("View SEC filing", systemImage: "doc.text.magnifyingglass", action: onOpenFiling)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.bordered)
                    .tint(Theme.blue)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
    }

    private var asOfText: String {
        if let year = sec.fiscalYear {
            return "As of FY\(String(year)) (SEC filing)"      // String() so there's no "2,025"
        }
        return "Latest annual report (SEC filing)"
    }

    // "long-term $5.8B + current $103M"
    private var debtParts: String? {
        guard let longTerm = sec.longTermDebt, let current = sec.currentDebt else { return nil }
        return "long-term \(Money.short(longTerm)) + current \(Money.short(current))"
    }

    @ViewBuilder
    private func number(_ title: String, _ value: Double?, detail: String? = nil) -> some View {
        if let value {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
                Text(Money.short(value))
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.text)
                if let detail {
                    Text(detail)
                        .font(.caption2)
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondary)
                }
            }
        }
    }
}

/// "Do the math": operating margin and debt vs. cash, worked out step by step
/// from the SEC numbers above. Hidden when SEC didn't report what's needed.
private struct WorkedMath: View {
    let sec: SecNumbers

    var body: some View {
        let examples = sec.workedExamples
        if !examples.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeading("Do the math", color: Theme.green)
                ForEach(examples) { example in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(example.title)
                            .font(.headline)
                            .foregroundStyle(Theme.text)
                        Text(example.formula)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.secondary)
                        Text(example.working)
                            .font(.body.weight(.bold).monospacedDigit())
                            .foregroundStyle(Theme.green)
                        Text(example.meaning)
                            .font(.subheadline)
                            .foregroundStyle(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text("Calculated from the SEC filing above.")
                    .font(.caption2)
                    .foregroundStyle(Theme.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
        }
    }
}

/// The company's 3 newest SEC filings. Tapping one opens it.
private struct RecentFilings: View {
    let filings: [Filing]
    let onOpen: (String?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading("Recent SEC filings")
            ForEach(Array(filings.enumerated()), id: \.offset) { _, filing in
                Button { onOpen(filing.url) } label: {
                    HStack(spacing: 10) {
                        Chip(text: filing.form ?? "Filing", color: Theme.blue, bold: true)
                        VStack(alignment: .leading, spacing: 2) {
                            if let description = filing.description, description != filing.form {
                                Text(description)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.text)
                                    .lineLimit(1)
                            }
                            if let filed = Self.displayDate(filing.filed) {
                                Text("Filed \(filed)")
                                    .font(.caption)
                                    .monospacedDigit()
                                    .foregroundStyle(Theme.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                        if filing.url != nil {
                            Image(systemName: "arrow.up.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.blue)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .allowsHitTesting(filing.url != nil)   // no link: not tappable, but not dimmed
            }
        }
    }

    // "2026-12-18" -> "Dec 18, 2026"
    private static func displayDate(_ text: String?) -> String? {
        guard let text,
              let date = try? Date(text, strategy: .iso8601.year().month().day()) else { return text }
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day().year()
        style.timeZone = .gmt
        return date.formatted(style)
    }
}
