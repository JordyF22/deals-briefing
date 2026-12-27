import SwiftData
import SwiftUI

/// "My takeaway": one sentence in your own words. Writing it is one of the
/// best ways to remember a lesson. Saved on the phone with the lesson in the
/// Archive, so the Archive doubles as your own notebook.
struct TakeawayBox: View {
    let shown: ShownItem
    @Environment(\.modelContext) private var context
    @State private var text = ""
    @State private var loaded = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeading("My takeaway", color: Theme.green)
            TextField("In one sentence, what will you remember?", text: $text, axis: .vertical)
                .lineLimit(2...6)
                .focused($focused)
                .foregroundStyle(Theme.text)
                .padding(12)
                .background(Theme.background, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(focused ? Theme.green : Theme.border))
                .submitLabel(.done)
                .onSubmit { focused = false }
            if !text.isEmpty {
                Text(focused ? "Saved as you type." : "Saved. It's also in the Archive.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondary)
            }
        }
        .task {
            // Load what you wrote before (once).
            guard !loaded else { return }
            text = Archive.entry(for: shown.key, in: context)?.takeaway ?? ""
            loaded = true
        }
        .onChange(of: text) { _, new in
            guard loaded else { return }
            let entry = Archive.entry(for: shown, in: context)
            let trimmed = new.trimmingCharacters(in: .whitespacesAndNewlines)
            entry.takeaway = trimmed.isEmpty ? nil : new
            try? context.save()
        }
        .toolbar {
            // A Done button above the keyboard, since the box can be several lines.
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focused = false }
            }
        }
    }
}
