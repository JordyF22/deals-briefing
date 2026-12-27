import Foundation
import SwiftUI

// Review cards (spaced repetition): reading something once is mostly forgotten
// within a week; being asked about it again a few days later is what makes it
// stick. So a lesson you mark read comes back as a question after 1 day,
// then 3, 7 and 21 days. "Got it" moves it to the next gap; "Again" starts
// over at 1 day. After the 21-day review it's done.
//
// Only lessons with a check_question in the library get review cards.
// Everything is stored on the phone (ArchiveEntry.reviewStage / nextReview).
enum Review {
    /// Days until the next review, by stage: 1st review after 1 day, then 3, 7, 21.
    static let gaps = [1, 3, 7, 21]

    /// You marked something read: schedule its first review (if it has a question).
    static func markedRead(_ entry: ArchiveEntry, hasQuestion: Bool, now: Date = .now) {
        guard hasQuestion, entry.nextReview == nil, entry.reviewStage == 0 else { return }
        entry.nextReview = day(after: now, adding: gaps[0])
    }

    /// You un-marked it: stop reviewing it.
    static func markedUnread(_ entry: ArchiveEntry) {
        entry.reviewStage = 0
        entry.nextReview = nil
    }

    /// You answered a review card.
    static func answered(_ entry: ArchiveEntry, gotIt: Bool, now: Date = .now) {
        if gotIt {
            entry.reviewStage += 1
            entry.nextReview = entry.reviewStage < gaps.count
                ? day(after: now, adding: gaps[entry.reviewStage])
                : nil                                   // all four reviews done
        } else {
            entry.reviewStage = 0
            entry.nextReview = day(after: now, adding: gaps[0])
        }
    }

    /// Due today or earlier.
    static func isDue(_ entry: ArchiveEntry, now: Date = .now) -> Bool {
        guard let next = entry.nextReview else { return false }
        return next <= now
    }

    /// The START of the day `days` from now, so a review scheduled "tomorrow"
    /// is ready first thing in the morning, not at this exact time.
    static func day(after date: Date, adding days: Int) -> Date {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: days, to: start) ?? start
    }
}

extension ArchiveEntry {
    /// The self-check question and answer, from the stored lesson or company.
    @MainActor var check: (question: String, answer: String)? {
        let pair: (String?, String?)
        if let item = briefingItem {
            pair = (item.checkQuestion, item.checkAnswer)
        } else if let company {
            pair = (company.checkQuestion, company.checkAnswer)
        } else {
            return nil
        }
        guard let question = pair.0, let answer = pair.1 else { return nil }
        return (question, answer)
    }
}

extension BriefingItem {
    var checkQuestion: String? {
        switch self {
        case .finance(let lesson): lesson.checkQuestion
        case .investing(let lesson): lesson.checkQuestion
        case .funFact(let fact): fact.checkQuestion
        case .history(let event): event.checkQuestion
        }
    }

    var checkAnswer: String? {
        switch self {
        case .finance(let lesson): lesson.checkAnswer
        case .investing(let lesson): lesson.checkAnswer
        case .funFact(let fact): fact.checkAnswer
        case .history(let event): event.checkAnswer
        }
    }
}

// MARK: - Related lessons and "Go deeper" links

extension BriefingItem {
    /// Ids of other lessons to read next ("related" in the lesson file).
    var relatedIDs: [String] {
        switch self {
        case .finance(let lesson): lesson.related ?? []
        case .investing(let lesson): lesson.related ?? []
        case .funFact(let fact): fact.related ?? []
        case .history(let event): event.related ?? []
        }
    }

    /// "go_deeper" links from the lesson file.
    var goDeeperLinks: [LessonLink] {
        switch self {
        case .finance(let lesson): lesson.goDeeper ?? []
        case .investing(let lesson): lesson.goDeeper ?? []
        case .funFact(let fact): fact.goDeeper ?? []
        case .history(let event): event.goDeeper ?? []
        }
    }
}

// MARK: - Difficulty and track labels

extension BriefingItem {
    var difficulty: String? {
        switch self {
        case .finance(let lesson): lesson.difficulty
        case .investing(let lesson): lesson.difficulty
        case .funFact(let fact): fact.difficulty
        case .history(let event): event.difficulty
        }
    }

    var track: String? {
        switch self {
        case .finance(let lesson): lesson.track
        case .investing(let lesson): lesson.track
        case .funFact(let fact): fact.track
        case .history(let event): event.track
        }
    }
}

enum Difficulty {
    /// "intermediate" -> "Intermediate", with a color: green, blue, orange.
    static func chip(_ level: String?) -> (text: String, color: Color)? {
        switch level {
        case "beginner": ("Beginner", Theme.green)
        case "intermediate": ("Intermediate", Theme.blue)
        case "advanced": ("Advanced", Theme.orange)
        default: nil
        }
    }
}
