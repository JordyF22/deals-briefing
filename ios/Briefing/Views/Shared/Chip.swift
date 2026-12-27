import SwiftUI

/// A small rounded label, e.g. a value badge "$300" or a tag "travel".
struct Chip: View {
    let text: String
    var color: Color = Theme.secondary
    var bold = false

    var body: some View {
        Text(text)
            .font(bold ? .subheadline.weight(.bold) : .caption.weight(.medium))
            .monospacedDigit()
            .foregroundStyle(color)
            .padding(.horizontal, bold ? 10 : 8)
            .padding(.vertical, bold ? 5 : 3)
            .background(color.opacity(0.15), in: Capsule())
    }
}
