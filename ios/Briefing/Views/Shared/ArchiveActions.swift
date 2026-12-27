import SwiftData
import SwiftUI

/// "Save to Vault" and "Mark read" buttons, shown at the bottom of every
/// lesson reader and company card. Tapping again undoes it.
struct ArchiveActions: View {
    let shown: ShownItem
    @Environment(\.modelContext) private var context

    // Watches the stored entry for this item, so the buttons update right away.
    @Query private var matches: [ArchiveEntry]

    init(shown: ShownItem) {
        self.shown = shown
        let key = shown.key
        _matches = Query(filter: #Predicate<ArchiveEntry> { $0.key == key })
    }

    private var isSaved: Bool { matches.first?.isSaved ?? false }
    private var isRead: Bool { matches.first?.isRead ?? false }

    var body: some View {
        // Side by side when they fit; stacked on narrow cards, so the labels
        // never wrap onto two lines.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) { saveButton; readButton }
            VStack(spacing: 10) { saveButton; readButton }
        }
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.bordered)
        .controlSize(.large)
        .sensoryFeedback(.selection, trigger: isSaved)
        .sensoryFeedback(.success, trigger: isRead) { _, new in new }
    }

    private var saveButton: some View {
        Button {
            let entry = Archive.entry(for: shown, in: context)
            entry.isSaved.toggle()
            entry.savedAt = entry.isSaved ? .now : nil
            try? context.save()
        } label: {
            Label(isSaved ? "In Vault" : "Save to Vault",
                  systemImage: isSaved ? "bookmark.fill" : "bookmark")
                .lineLimit(1)
                .fixedSize()                      // its real width, so ViewThatFits can measure it
                .frame(maxWidth: .infinity)
        }
        .tint(isSaved ? Theme.orange : Theme.blue)
    }

    private var readButton: some View {
        Button {
            let entry = Archive.entry(for: shown, in: context)
            entry.isRead.toggle()
            // Reading something schedules its review cards; un-reading stops them.
            // readAt feeds the streak on the Briefing tab.
            if entry.isRead {
                entry.readAt = .now
                Review.markedRead(entry, hasQuestion: entry.check != nil)
            } else {
                entry.readAt = nil
                Review.markedUnread(entry)
            }
            try? context.save()
        } label: {
            Label(isRead ? "Read" : "Mark read",
                  systemImage: isRead ? "checkmark.circle.fill" : "circle")
                .lineLimit(1)
                .fixedSize()
                .frame(maxWidth: .infinity)
        }
        .tint(isRead ? Theme.green : Theme.blue)
    }
}
