import SwiftData
import SwiftUI

// Full-screen scrolling reader that shows every field of one lesson.
struct ReaderView: View {
    let item: BriefingItem
    let date: String?           // the briefing day it's from (for the archive)
    @State private var openLink: SafariLink?
    @Environment(\.modelContext) private var context

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                switch item {
                case .finance(let lesson): finance(lesson)
                case .investing(let lesson): investing(lesson)
                case .funFact(let fact): funFact(fact)
                case .history(let event): history(event)
                }

                // Related lessons and "Go deeper" links (if the lesson has any).
                MoreToLearn(related: item.relatedIDs, links: item.goDeeperLinks)

                // Save to Vault / Mark read, at the bottom of every lesson.
                if let shown = ShownItem(item, date: date ?? Archive.today()) {
                    Divider().overlay(Theme.border)
                    TakeawayBox(shown: shown)
                    ArchiveActions(shown: shown)
                }
            }
            .padding(20)
            .padding(.bottom, Theme.bottomRoom)   // room to scroll the buttons above the tab bar
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .readerTopBar()             // blurred top bar: the back button never sits on text
        // Every lesson you open goes in the Archive (lessons from "Next lesson" too).
        .task {
            if let shown = ShownItem(item, date: date ?? Archive.today()) {
                _ = Archive.entry(for: shown, in: context)
                try? context.save()
            }
        }
        .safariSheet($openLink)
    }

    // Big title at the top of the page, with an optional small label above it.
    private func header(_ title: String?, eyebrow: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(eyebrow, systemImage: item.kind.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(item.kind.color)
            Text(title ?? "Untitled")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Theme.text)
                .monospacedDigit()
            LevelChips(difficulty: item.difficulty, track: item.track)
        }
    }

    @ViewBuilder private func finance(_ lesson: FinanceAlpha) -> some View {
        header(lesson.title, eyebrow: "Finance")
        TextSection(heading: "The hook", text: lesson.hook, accent: Theme.green)
        TextSection(heading: "How it works", text: lesson.howItWorks)
        ListSection(heading: "Real numbers example", items: lesson.realNumbersExample, accent: Theme.green)
        ListSection(heading: "Action steps", items: lesson.actionSteps)
        ListSection(heading: "Risks & catches", items: lesson.risksAndCatches, accent: Theme.orange)
    }

    @ViewBuilder private func investing(_ lesson: InvestingConcept) -> some View {
        header(lesson.title, eyebrow: "Investing")
        if let tag = lesson.categoryTag { Chip(text: tag) }
        TextSection(heading: "In plain English", text: lesson.plainEnglishSummary)
        TextSection(heading: "Real-world example", text: lesson.realWorldExample, accent: Theme.green)
        TextSection(heading: "Key takeaway", text: lesson.keyTakeaway, accent: Theme.orange)
    }

    @ViewBuilder private func funFact(_ fact: FunFact) -> some View {
        header(fact.headline, eyebrow: "Fun Fact")
        if let category = fact.category { Chip(text: category) }
        TextSection(heading: "The fact", text: fact.theFact, accent: Theme.orange)
        TextSection(heading: "Why it's interesting", text: fact.whyItsInteresting)
    }

    @ViewBuilder private func history(_ event: MarketHistory) -> some View {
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

        // Where this card came from. Wikipedia events have no "why it mattered"
        // or "lesson" (we never make those up), so link to the full article.
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading("Source", color: Theme.secondary)
            Text(event.isFromWikipedia ? "Wikipedia, \"On this day\"" : "Your market history library")
                .foregroundStyle(Theme.text)
            if event.url != nil {
                Button("Read on Wikipedia", systemImage: "safari") {
                    openLink = SafariLink(event.url)
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.bordered)
                .tint(Theme.blue)
            }
        }
    }
}
