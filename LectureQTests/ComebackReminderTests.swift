import XCTest
@testable import LectureQ

/// 답을 못 찾은 질문 알림 — 오늘 그 시각이 지났으면 내일, 날마다 다음 질문으로 돌아간다.
final class ComebackReminderTests: XCTestCase {
    func testNextFireIsTodayOrTomorrow() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul")!
        let evening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 20))!
        let night = calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 22))!
        XCTAssertEqual(ComebackReminder.nextFire(after: evening, minutes: 21 * 60, calendar: calendar),
                       calendar.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 21)))
        XCTAssertEqual(ComebackReminder.nextFire(after: night, minutes: 21 * 60, calendar: calendar),
                       calendar.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 21)))
    }

    func testCyclesThroughOpenQuestions() {
        XCTAssertEqual((0..<5).compactMap { ComebackReminder.pick(day: $0, count: 3) }, [0, 1, 2, 0, 1])
        XCTAssertNil(ComebackReminder.pick(day: 0, count: 0))
    }
}

/// 위젯에 넘길 질문 — 못 푼 것만, 오래된 것부터, 날마다 다음 질문으로 (→ LectureQ/WidgetQuestions.swift)
final class WidgetQuestionsTests: XCTestCase {
    func testOnlyOpenQuestionsOldestFirst() {
        let questions = (0..<3).map { i in
            let q = Question(text: "질문 \(i)")
            q.createdAt = Date(timeIntervalSince1970: Double(i))
            return q
        }
        questions[1].isResolved = true
        let widget = QuestionLibrary.widgetQuestions(questions.reversed())
        XCTAssertEqual(widget.count, 2)
        XCTAssertEqual(widget.items.map(\.text), ["질문 0", "질문 2"])

        let today = Date.now, tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: today)!
        XCTAssertNotEqual(widget.item(on: today), widget.item(on: tomorrow))
        let midnight = Calendar.current.startOfDay(for: today)
        XCTAssertEqual(widget.item(on: midnight), widget.item(on: midnight.addingTimeInterval(3600 * 20)))
        XCTAssertNil(WidgetQuestions.empty.item(on: today))
        XCTAssertEqual(WidgetQuestions.questionID(from: widget.items[0].url), questions[0].uuid)
    }
}
