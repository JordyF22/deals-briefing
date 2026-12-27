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

    /// Dark background behind a whole screen.
    func screenBackground() -> some View {
        self.background(Theme.background.ignoresSafeArea())
    }
}
