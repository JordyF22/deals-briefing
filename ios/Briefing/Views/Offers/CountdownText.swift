import SwiftUI

// "Ends in 2d 5h", updated every minute. Only shown when an offer has expires_at.
struct CountdownText: View {
    let expires: Date

    var body: some View {
        // TimelineView redraws this text once a minute so the countdown stays live.
        TimelineView(.periodic(from: .now, by: 60)) { context in
            Label(Self.text(from: context.date, to: expires), systemImage: "clock")
                .font(.caption.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.orange)
        }
    }

    static func text(from now: Date, to end: Date) -> String {
        let seconds = Int(end.timeIntervalSince(now))
        guard seconds > 0 else { return "Expired" }
        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60
        if days > 0 { return "Ends in \(days)d \(hours)h" }
        if hours > 0 { return "Ends in \(hours)h \(minutes)m" }
        return "Ends in \(max(minutes, 1))m"
    }
}
