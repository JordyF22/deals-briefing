import SwiftUI

// Tab 2: today's companies (up to 3). A segmented control picks which one
// shows as a large card. (The searchable list of past companies comes in Phase 4.)
struct CompanyView: View {
    @Environment(FeedManager.self) private var feedManager
    @State private var openLink: SafariLink?
    @State private var selectedIndex = 0     // which company is showing

    private var companies: [Company] { feedManager.feed?.companyOfTheDay ?? [] }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    FeedStatusBanner(feedManager: feedManager)

                    if feedManager.feed == nil {
                        NoFeedView(feedManager: feedManager)
                    } else if !companies.isEmpty {
                        // If the feed now has fewer companies, fall back to the first.
                        let index = companies.indices.contains(selectedIndex) ? selectedIndex : 0

                        if companies.count > 1 {
                            Picker("Company", selection: Binding(get: { index }, set: { selectedIndex = $0 })) {
                                // Loop over (position, company) pairs instead of looking up
                                // companies[i]: when a new feed has fewer companies, SwiftUI can
                                // briefly redraw an old segment, and companies[i] would crash.
                                ForEach(Array(companies.enumerated()), id: \.offset) { i, company in
                                    Text(Self.shortName(company, number: i + 1)).tag(i)
                                }
                            }
                            .pickerStyle(.segmented)
                            .sensoryFeedback(.selection, trigger: selectedIndex)
                        }

                        let company = companies[index]
                        CompanyCard(company: company) {
                            openLink = SafariLink(company.annualReportUrl)
                        }
                    } else {
                        ContentUnavailableView("No company today",
                                               systemImage: "building.2",
                                               description: Text("Pull down to check again."))
                            .foregroundStyle(Theme.text)
                            .padding(.top, 40)
                    }
                }
                .padding()
            }
            .refreshesFeed(feedManager)
            .screenBackground()
            .navigationTitle("Company of the Day")
            .navigationBarTitleDisplayMode(.inline)
            .safariSheet($openLink)
        }
    }

    // Segment label: the ticker ("COST"), or the name for a private company.
    private static func shortName(_ company: Company, number: Int) -> String {
        company.ticker ?? company.name ?? "Company \(number)"
    }
}

private struct CompanyCard: View {
    let company: Company
    let onOpenReport: () -> Void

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
            }

            if let asOf = company.numbersAsOf {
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

            if company.annualReportUrl != nil {
                Button(action: onOpenReport) {
                    Label("Open annual report", systemImage: "doc.text")
                        .font(.headline)
                        .foregroundStyle(Theme.background)   // dark text reads better on light blue
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.blue)
                .controlSize(.large)
            }
        }
        .padding(4)
        .cardStyle()
    }
}
