import SwiftUI

/// A heading with a paragraph under it. Shows nothing if the text is null,
/// so missing fields simply disappear instead of showing a blank.
struct TextSection: View {
    let heading: String
    let text: String?
    var accent: Color = Theme.blue

    var body: some View {
        if let text, !text.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                SectionHeading(heading, color: accent)
                Text(text)
                    .font(.body)
                    .foregroundStyle(Theme.text)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A heading with a bulleted list under it. Shows nothing if the list is null or empty.
struct ListSection: View {
    let heading: String
    let items: [String]?
    var accent: Color = Theme.blue

    var body: some View {
        if let items, !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeading(heading, color: accent)
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").foregroundStyle(accent)
                        Text(item)
                            .foregroundStyle(Theme.text)
                            .monospacedDigit()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

/// Small uppercase label above a section, e.g. "HOW IT WORKS".
struct SectionHeading: View {
    let title: String
    let color: Color

    init(_ title: String, color: Color = Theme.blue) {
        self.title = title
        self.color = color
    }

    var body: some View {
        Text(title.uppercased())
            .font(.caption.weight(.bold))
            .tracking(0.8)
            .foregroundStyle(color)
    }
}
