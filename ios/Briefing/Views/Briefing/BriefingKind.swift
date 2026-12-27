import SwiftUI

// The four briefing sections. Used by the segmented control and the reader.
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

    /// Which sections have something today. The Briefing tab always shows all
    /// four (empty ones say so); this tells whether the whole briefing is empty.
    static func available(in briefing: DailyBriefing) -> [BriefingKind] {
        allCases.filter { kind in
            !briefing.items(for: kind).isEmpty
                || (kind == .history && !briefing.moreFromThisDay.isEmpty)
        }
    }
}

/// One lesson of any type, so cards and the reader can handle all four the same way.
enum BriefingItem {
    case finance(FinanceAlpha)
    case investing(InvestingConcept)
    case funFact(FunFact)
    case history(MarketHistory)

    var kind: BriefingKind {
        switch self {
        case .finance: .finance
        case .investing: .investing
        case .funFact: .funFact
        case .history: .history
        }
    }
}

/// Which card was tapped: the section and its position (0, 1 or 2).
/// NavigationLink uses this to open the right reader.
struct BriefingPage: Hashable {
    let kind: BriefingKind
    let index: Int
}

/// A lesson opened with "Next lesson": its section and archive key
/// ("finance:fa-002"), looked up in the feed's lesson library.
struct LibraryPage: Hashable {
    let kind: BriefingKind
    let key: String
}

extension DailyBriefing {
    /// The lessons in one section: up to 3 for finance, investing and fun fact;
    /// 0 or 1 for history.
    func items(for kind: BriefingKind) -> [BriefingItem] {
        switch kind {
        case .finance: financeAlpha.map { .finance($0) }
        case .investing: investingConcept.map { .investing($0) }
        case .funFact: funFact.map { .funFact($0) }
        case .history: marketHistory.map { [.history($0)] } ?? []
        }
    }
}
