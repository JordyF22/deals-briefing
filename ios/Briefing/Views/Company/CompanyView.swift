import SwiftUI

// Tab 2: Company of the Day as one large card.
// (The searchable list of past companies comes in Phase 4.)
struct CompanyView: View {
    @Environment(FeedManager.self) private var feedManager
    @State private var openLink: SafariLink?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    FeedStatusBanner(feedManager: feedManager)

                    if feedManager.feed == nil {
                        NoFeedView(feedManager: feedManager)
                    } else if let company = feedManager.feed?.companyOfTheDay {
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
