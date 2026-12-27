import SwiftUI

/// "Beginner" and the lesson's track ("Credit cards 101"), under a title.
/// Shows nothing when a lesson has neither.
struct LevelChips: View {
    let difficulty: String?
    let track: String?

    var body: some View {
        let level = Difficulty.chip(difficulty)
        if level != nil || track != nil {
            FlowLayout(spacing: 8) {
                if let level {
                    Chip(text: level.text, color: level.color, bold: false)
                }
                if let track {
                    Label(track, systemImage: "list.number")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .overlay(Capsule().stroke(Theme.border))
                }
            }
        }
    }
}
