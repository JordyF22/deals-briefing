import SwiftUI

// Tab 1: card & bank offers, ranked by value.
struct OffersView: View {
    @Environment(FeedManager.self) private var feedManager
    @State private var openLink: SafariLink?    // set this to show a page in Safari

    // Offers whose end date already passed are hidden. The backend removes them
    // too, but the phone may be showing a feed that's up to 30 min old.
    private var offers: [Offer] {
        (feedManager.feed?.items ?? [])
            .filter { !$0.isExpired }
            .rankedByValue()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    FeedStatusBanner(feedManager: feedManager)

                    if feedManager.feed == nil {
                        NoFeedView(feedManager: feedManager)
                    } else if offers.isEmpty {
                        ContentUnavailableView("No offers right now",
                                               systemImage: "creditcard",
                                               description: Text("Pull down to check again."))
                            .foregroundStyle(Theme.text)
                            .padding(.top, 40)
                    } else {
                        ForEach(offers) { offer in
                            OfferCard(offer: offer) { openLink = SafariLink(offer.url) }
                        }
                    }
                }
                .screenPadding()      // same margins on every tab (Theme.swift)
            }
            .refreshesFeed(feedManager)
            .screenBackground()
            .navigationTitle("Offers")
            .safariSheet($openLink)
        }
    }
}
