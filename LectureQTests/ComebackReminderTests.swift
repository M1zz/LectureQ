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
