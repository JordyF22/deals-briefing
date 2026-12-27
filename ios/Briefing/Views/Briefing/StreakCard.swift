import SwiftData
import SwiftUI

/// Top of the Briefing tab: your reading streak, and on Sundays a short
/// recap of the week. A day counts once you mark one lesson read.
struct StreakCard: View {
    @Query(filter: #Predicate<ArchiveEntry> { $0.readAt != nil }) private var read: [ArchiveEntry]
    @Query(filter: #Predicate<ArchiveEntry> { $0.nextReview != nil }) private var scheduled: [ArchiveEntry]

    var body: some View {
        let dates = read.compactMap(\.readAt)
        let streak = Streak.current(readDates: dates)
        let readToday = Streak.readToday(readDates: dates)

        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: streak > 0 ? "flame.fill" : "flame")
                    .font(.title2)
                    .foregroundStyle(readToday ? Theme.orange : Theme.secondary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(streak > 0 ? "\(streak)-day streak" : "Start a streak")
                        .font(.headline)
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                    Text(subtitle(streak: streak, readToday: readToday))
                        .font(.subheadline)
                        .foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 0)
            }
            .cardStyle()

            if Streak.isSunday() {
                weeklyRecap(readCount: Streak.readThisWeek(readDates: dates))
            }
        }
    }

    private func subtitle(streak: Int, readToday: Bool) -> String {
        if readToday { return "You've read today. See you tomorrow." }
        if streak > 0 { return "Read one lesson today to keep it going." }
        return "Read one lesson and tap Mark read."
    }

    /// "Your week: 5 read · 2 due for review"
    private func weeklyRecap(readCount: Int) -> some View {
        let due = scheduled.filter { Review.isDue($0) }.count
        return HStack(spacing: 12) {
            Image(systemName: "calendar.badge.checkmark")
                .font(.title2)
                .foregroundStyle(Theme.blue)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Your week")
                    .font(.headline)
                    .foregroundStyle(Theme.text)
                Text("\(readCount) read in the last 7 days · \(due) due for review")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 0)
        }
        .cardStyle()
    }
}
