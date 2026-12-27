import SwiftUI

// Full-screen scrolling reader that shows every field of one briefing card.
struct ReaderView: View {
    let kind: BriefingKind
    let briefing: DailyBriefing

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                switch kind {
                case .finance: finance
                case .investing: investing
                case .funFact: funFact
                case .history: history
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
    }

    // Big title at the top of the page, with an optional small label above it.
    private func header(_ title: String?, eyebrow: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(eyebrow, systemImage: kind.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(kind.color)
            Text(title ?? "Untitled")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Theme.text)
                .monospacedDigit()
        }
    }

    @ViewBuilder private var finance: some View {
        if let lesson = briefing.financeAlpha {
            header(lesson.title, eyebrow: "Finance")
            TextSection(heading: "The hook", text: lesson.hook, accent: Theme.green)
            TextSection(heading: "How it works", text: lesson.howItWorks)
            ListSection(heading: "Real numbers example", items: lesson.realNumbersExample, accent: Theme.green)
            ListSection(heading: "Action steps", items: lesson.actionSteps)
            ListSection(heading: "Risks & catches", items: lesson.risksAndCatches, accent: Theme.orange)
        }
    }

    @ViewBuilder private var investing: some View {
        if let lesson = briefing.investingConcept {
            header(lesson.title, eyebrow: "Investing")
            if let tag = lesson.categoryTag { Chip(text: tag) }
            TextSection(heading: "In plain English", text: lesson.plainEnglishSummary)
            TextSection(heading: "Real-world example", text: lesson.realWorldExample, accent: Theme.green)
            TextSection(heading: "Key takeaway", text: lesson.keyTakeaway, accent: Theme.orange)
        }
    }

    @ViewBuilder private var funFact: some View {
        if let fact = briefing.funFact {
            header(fact.headline, eyebrow: "Fun Fact")
            if let category = fact.category { Chip(text: category) }
            TextSection(heading: "The fact", text: fact.theFact, accent: Theme.orange)
            TextSection(heading: "Why it's interesting", text: fact.whyItsInteresting)
        }
    }

    @ViewBuilder private var history: some View {
        if let event = briefing.marketHistory {
            header(event.headline, eyebrow: event.label ?? "Market history")
            HStack {
                if let year = event.year {
                    Chip(text: String(year), color: Theme.blue, bold: true)   // "1987", no comma
                }
                if let category = event.category { Chip(text: category) }
            }
            TextSection(heading: "The story", text: event.story)
            TextSection(heading: "Why it mattered", text: event.whyItMattered, accent: Theme.orange)
            TextSection(heading: "Lesson for today", text: event.lessonForToday, accent: Theme.green)
        }
    }
}
