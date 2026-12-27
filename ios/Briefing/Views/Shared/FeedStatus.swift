import SwiftUI

extension View {
    /// Pull-to-refresh that re-downloads the feed, with a light haptic tap
    /// the moment the refresh starts. Used on every scrolling screen.
    func refreshesFeed(_ feedManager: FeedManager) -> some View {
        modifier(RefreshFeed(feedManager: feedManager))
    }
}

private struct RefreshFeed: ViewModifier {
    let feedManager: FeedManager
    @State private var pulls = 0    // changing this number fires the haptic

    func body(content: Content) -> some View {
        content
            .refreshable {
                pulls += 1
                await feedManager.refresh()
            }
            .sensoryFeedback(.impact(weight: .light), trigger: pulls)
    }
}

/// Small orange banner shown when the last sync failed but we still have
/// a saved copy to show, e.g. "No internet connection. Showing data from 2 hr ago."
struct FeedStatusBanner: View {
    let feedManager: FeedManager

    var body: some View {
        if let message = feedManager.errorMessage, feedManager.feed != nil {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "wifi.exclamationmark")
                Group {
                    if let synced = feedManager.lastSynced {
                        Text("\(message) Showing data from \(synced, format: .relative(presentation: .named)).")
                    } else {
                        Text("\(message) Showing saved data.")
                    }
                }
                .monospacedDigit()
            }
            .font(.footnote)
            .foregroundStyle(Theme.orange)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        }
    }
}

/// What to show when there's no feed at all yet: a spinner while loading,
/// or the error with a Try again button.
struct NoFeedView: View {
    let feedManager: FeedManager

    var body: some View {
        if feedManager.isLoading {
            ProgressView("Loading feed…")
                .tint(Theme.secondary)
                .foregroundStyle(Theme.secondary)
                .padding(.top, 80)
        } else {
            ContentUnavailableView {
                Label("No feed yet", systemImage: "antenna.radiowaves.left.and.right.slash")
            } description: {
                Text(feedManager.errorMessage ?? "Pull down to load the feed.")
            } actions: {
                Button("Try again") { Task { await feedManager.refresh() } }
                    .buttonStyle(.borderedProminent)
            }
            .foregroundStyle(Theme.text)
            .padding(.top, 40)
        }
    }
}
