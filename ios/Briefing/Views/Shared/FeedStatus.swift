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

/// Shown above every tab's content when we already have a feed on screen:
///  - while syncing: a small "Updating…" line
///  - when the last sync failed: an orange "Couldn't update" banner, e.g.
///    "Couldn't update. No internet connection. Showing saved data from 2 hr ago."
struct FeedStatusBanner: View {
    let feedManager: FeedManager

    var body: some View {
        if feedManager.feed != nil {
            if feedManager.isLoading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(Theme.secondary)
                    Text("Updating…")
                }
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else if let message = feedManager.errorMessage {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Couldn't update").fontWeight(.semibold)
                        Group {
                            if let synced = feedManager.lastSynced {
                                Text("\(message) Showing saved data from \(synced, format: .relative(presentation: .named)).")
                            } else {
                                Text("\(message) Showing saved data.")
                            }
                        }
                        .monospacedDigit()
                    }
                }
                .font(.footnote)
                .foregroundStyle(Theme.orange)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            }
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
