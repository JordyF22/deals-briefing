import SwiftUI

// The app's colors in one place. Change a hex value here and it changes everywhere.
enum Theme {
    static let background = Color(hex: 0x0B0D10)
    static let card       = Color(hex: 0x15181D)
    static let border     = Color(hex: 0x242932)
    static let text       = Color(hex: 0xF2F4F7)
    static let secondary  = Color(hex: 0x9AA3AF)
    static let green      = Color(hex: 0x34D399)
    static let blue       = Color(hex: 0x60A5FA)
    static let orange     = Color(hex: 0xFB923C)

    static let cornerRadius: CGFloat = 16
    static let screenMargin: CGFloat = 16      // left/right space on every tab
    static let bottomRoom: CGFloat = 40        // space under the last item, above the tab bar
}

extension Color {
    /// Make a color from a hex number like 0x34D399.
    init(hex: UInt32) {
        self.init(
            red:   Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue:  Double(hex & 0xFF) / 255
        )
    }
}

extension View {
    /// The rounded card look: dark fill, thin border.
    func cardStyle() -> some View {
        self
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerRadius)
                    .stroke(Theme.border, lineWidth: 1)
            )
    }

    /// The margins around a scrolling tab's content. Every tab uses this, so
    /// they all line up the same. The extra space at the bottom lets the last
    /// card scroll all the way up above the floating tab bar.
    func screenPadding() -> some View {
        self.padding(.horizontal, Theme.screenMargin)
            .padding(.top, 16)
            .padding(.bottom, Theme.bottomRoom)
    }

    /// Dark background behind a whole screen.
    func screenBackground() -> some View {
        self.background(Theme.background.ignoresSafeArea())
    }
}

extension View {
    /// A blurred, frosted top bar for pages opened from a list (lesson readers,
    /// past companies). Text scrolls UNDER the blur, so the back button never
    /// sits on top of words.
    func readerTopBar() -> some View {
        self.toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
}

/// Dates stored as "2026-12-27" (New York date), shown as "Dec 27".
enum ArchiveDate {
    static func short(_ text: String) -> String {
        guard let date = try? Date(text, strategy: .iso8601.year().month().day()) else { return text }
        // The text has no time, so format it in UTC; the phone's time zone could
        // show the day before.
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        style.timeZone = .gmt
        return date.formatted(style)
    }
}
