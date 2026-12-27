import SwiftUI

// The four briefing cards. Used by the segmented control and the reader.
enum BriefingKind: String, CaseIterable, Identifiable {
    case finance, investing, funFact, history

    var id: String { rawValue }

    /// Short name for the segmented control.
    var shortName: String {
        switch self {
        case .finance: "Finance"
        case .investing: "Investing"
        case .funFact: "Fun Fact"
        case .history: "History"
        }
    }

    var icon: String {
        switch self {
        case .finance: "dollarsign.circle"
        case .investing: "chart.line.uptrend.xyaxis"
        case .funFact: "lightbulb"
        case .history: "clock.arrow.circlepath"
        }
    }

    var color: Color {
        switch self {
        case .finance: Theme.green
        case .investing: Theme.blue
        case .funFact: Theme.orange
        case .history: Theme.secondary
        }
    }

    /// Which cards today's briefing actually has. History is left out
    /// when market_history is null, so its card is hidden.
    static func available(in briefing: DailyBriefing) -> [BriefingKind] {
        var kinds: [BriefingKind] = []
        if briefing.financeAlpha != nil { kinds.append(.finance) }
        if briefing.investingConcept != nil { kinds.append(.investing) }
        if briefing.funFact != nil { kinds.append(.funFact) }
        if briefing.marketHistory != nil { kinds.append(.history) }
        return kinds
    }
}
