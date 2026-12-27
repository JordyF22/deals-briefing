import SwiftData
import SwiftUI

/// "Review: 3 due" at the top of the Briefing tab. Hidden when nothing is due.
struct ReviewDueCard: View {
    // Everything with a review scheduled; we count the ones due now.
    @Query(filter: #Predicate<ArchiveEntry> { $0.nextReview != nil }) private var scheduled: [ArchiveEntry]

    var body: some View {
        let due = scheduled.filter { Review.isDue($0) }.count
        if due > 0 {
            NavigationLink { ReviewView() } label: {
                HStack(spacing: 12) {
                    Image(systemName: "brain.head.profile")
                        .font(.title2)
                        .foregroundStyle(Theme.orange)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Review")
                            .font(.headline)
                            .foregroundStyle(Theme.text)
                        Text("\(due) card\(due == 1 ? "" : "s") due. A minute of recall makes it stick.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondary)
                            .monospacedDigit()
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.secondary)
                }
                .cardStyle()
            }
            .buttonStyle(.plain)
        }
    }
}

/// One review card at a time: the question, "Show answer", then
/// "Again" (back to 1 day) or "Got it" (next gap: 3, 7, then 21 days).
struct ReviewView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<ArchiveEntry> { $0.nextReview != nil },
           sort: \ArchiveEntry.nextReview) private var scheduled: [ArchiveEntry]
    @State private var showAnswer = false
    @State private var doneThisSession = 0

    // Due cards that have a question (a library edit could have removed one).
    private var due: [ArchiveEntry] { scheduled.filter { Review.isDue($0) && $0.check != nil } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let entry = due.first, let check = entry.check {
                    Text("\(due.count) left")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(Theme.secondary)
                    card(entry, question: check.question, answer: check.answer)
                } else {
                    ContentUnavailableView {
                        Label("All caught up", systemImage: "checkmark.seal")
                    } description: {
                        Text(doneThisSession > 0
                             ? "You reviewed \(doneThisSession) card\(doneThisSession == 1 ? "" : "s"). The next ones come back in a few days."
                             : "Nothing to review right now. Lessons you mark read come back here after 1, 3, 7 and 21 days.")
                    }
                    .foregroundStyle(Theme.text)
                    .padding(.top, 40)
                }
            }
            .screenPadding()
        }
        .screenBackground()
        .navigationTitle("Review")
        .navigationBarTitleDisplayMode(.inline)
        .readerTopBar()
        .sensoryFeedback(.success, trigger: doneThisSession)
    }

    private func card(_ entry: ArchiveEntry, question: String, answer: String) -> some View {
        let kind = entry.archiveKind?.briefingKind
        return VStack(alignment: .leading, spacing: 16) {
            Label("\(kind?.shortName ?? "Company") · \(entry.title)", systemImage: kind?.icon ?? "building.2")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(kind?.color ?? Theme.blue)
                .lineLimit(2)

            Text(question)
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.text)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)

            if showAnswer {
                VStack(alignment: .leading, spacing: 6) {
                    SectionHeading("Answer", color: Theme.green)
                    Text(answer)
                        .foregroundStyle(Theme.text)
                        .monospacedDigit()
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 12) {
                    Button { record(entry, gotIt: false) } label: {
                        Label("Again", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity)
                    }
                    .tint(Theme.orange)
                    Button { record(entry, gotIt: true) } label: {
                        Label("Got it", systemImage: "checkmark").frame(maxWidth: .infinity)
                    }
                    .tint(Theme.green)
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.large)
            } else {
                Text("Think of your answer first, then check.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                Button { showAnswer = true } label: {
                    Text("Show answer").frame(maxWidth: .infinity)
                }
                .font(.headline)
                .buttonStyle(.borderedProminent)
                .tint(Theme.blue)
                .foregroundStyle(Theme.background)
                .controlSize(.large)
            }
        }
        .cardStyle()
    }

    private func record(_ entry: ArchiveEntry, gotIt: Bool) {
        Review.answered(entry, gotIt: gotIt)
        try? context.save()
        showAnswer = false
        doneThisSession += 1
    }
}
