import Foundation
import Observation

// Downloads feed.json, decodes it, and keeps the last good copy on disk so the
// app still shows something with no internet, or when a download is broken.
//
// @Observable means SwiftUI views redraw automatically when these properties change.
@Observable
final class FeedManager {
    // The key Settings uses with @AppStorage("feedURL"). @AppStorage is just a
    // SwiftUI wrapper around UserDefaults, so we read the same key here.
    static let urlKey = "feedURL"
    static let defaultURL = "https://jordyf22.github.io/deals-briefing/feed.json"
    private static let lastSyncedKey = "lastSynced"

    private(set) var feed: Feed?
    private(set) var isLoading = false
    private(set) var errorMessage: String?      // nil when the last sync worked
    private(set) var lastSynced: Date?

    // Where the last good download is saved.
    private let savedFileURL: URL

    /// Tests pass their own file so they never touch the app's real saved copy.
    init(savedFileURL: URL = URL.cachesDirectory.appending(path: "feed.json")) {
        self.savedFileURL = savedFileURL
        lastSynced = UserDefaults.standard.object(forKey: Self.lastSyncedKey) as? Date
        loadSavedCopy()
    }

    /// Download and decode the feed. Safe to call from pull-to-refresh,
    /// "Sync now", or app launch. Never throws: problems go in `errorMessage`.
    func refresh() async {
        guard !isLoading else { return }    // a sync is already running
        isLoading = true
        defer { isLoading = false }

        let text = UserDefaults.standard.string(forKey: Self.urlKey) ?? Self.defaultURL
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "https" || url.scheme == "http" else {
            errorMessage = "The feed URL in Settings isn't a valid web address."
            return
        }

        do {
            // Ask for a fresh copy instead of one the phone cached earlier.
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
            request.timeoutInterval = 20
            let (data, response) = try await URLSession.shared.data(for: request)

            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                errorMessage = "The server answered with error \(http.statusCode)."
                return
            }
            apply(data)
        } catch let error as URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                errorMessage = "No internet connection."
            case .timedOut:
                errorMessage = "The feed took too long to respond."
            case .cancelled:
                break   // the user let go of pull-to-refresh early; not a real error
            default:
                errorMessage = "Couldn't reach the feed."
            }
        } catch {
            errorMessage = "Something went wrong: \(error.localizedDescription)"
        }
    }

    /// Use a downloaded feed.json. If it's broken, the feed already on screen
    /// stays (nothing is replaced) and `errorMessage` says why.
    func apply(_ data: Data) {
        do {
            let decoded = try Self.decode(data)     // throws if it isn't a usable feed
            feed = decoded
            errorMessage = nil
            lastSynced = .now
            UserDefaults.standard.set(lastSynced, forKey: Self.lastSyncedKey)
            try? data.write(to: savedFileURL, options: .atomic)   // keep a copy for offline use
        } catch FeedError.empty {
            errorMessage = "The new feed was empty."
        } catch {
            errorMessage = "The new feed couldn't be read."
        }
    }

    // Show the last downloaded feed right away when the app opens.
    private func loadSavedCopy() {
        guard let data = try? Data(contentsOf: savedFileURL) else { return }
        feed = try? Self.decode(data)
    }

    /// Turn feed.json bytes into a Feed. Throws for anything that isn't a usable
    /// feed: not JSON, not an object, or nothing at all inside.
    /// Unknown fields are ignored, and missing or broken fields become nil/[]
    /// (see the custom decoders in Models/), so a newer backend never breaks the app.
    static func decode(_ data: Data) throws -> Feed {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase   // generated_at -> generatedAt
        let feed = try decoder.decode(Feed.self, from: data)
        if feed.isEmpty { throw FeedError.empty }
        return feed
    }
}

enum FeedError: Error {
    case empty
}
