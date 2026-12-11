import XCTest
import SwiftData
@testable import LectureQ

/// Siri 로 적는 질문이 어느 강의에 들어가는가, 입력창과 같은 길로 저장되는가.
@MainActor
final class QuestionIntentTests: XCTestCase {

    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: Lecture.self, Question.self, Block.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        return ModelContext(container)
    }

    func testPicksLastViewedLectureThenLatest() {
        let latest = Lecture(title: "최근")
        let older = Lecture(title: "예전")
        let lectures = [latest, older]

        XCTAssertTrue(QuestionIntentGate.lecture(lastUUID: older.uuid.uuidString, in: lectures) === older)
        // 기억한 강의가 지워졌거나 없으면 가장 최근 강의
        XCTAssertTrue(QuestionIntentGate.lecture(lastUUID: UUID().uuidString, in: lectures) === latest)
        XCTAssertTrue(QuestionIntentGate.lecture(lastUUID: "", in: lectures) === latest)
        XCTAssertNil(QuestionIntentGate.lecture(lastUUID: "", in: []))
    }

    func testCaptureSavesIntoLecture() throws {
        let context = try makeContext()
        let lecture = Lecture.insertQuick(into: context)
        XCTAssertEqual(lecture.blocks.count, 1)

        let question = Question.capture("왜 하늘은 파랄까?", timeMark: "10:05", lecture: lecture, in: context)
        try context.save()

        let saved = try context.fetch(FetchDescriptor<Question>())
        XCTAssertEqual(saved.count, 1)
        XCTAssertEqual(saved.first?.text, "왜 하늘은 파랄까?")
        XCTAssertTrue(question.lecture === lecture)
        XCTAssertEqual(QuestionEntity(question).plainText, "왜 하늘은 파랄까?")
    }

    func testSolveWithAnswerKeepsEarlierAnswerAndMarksLearned() throws {
        let context = try makeContext()
        let lecture = Lecture.insertQuick(into: context)
        let question = Question.capture("힙은 왜 느릴까?", timeMark: "10:10", lecture: lecture, in: context)
        question.isLearned = false

        question.solve(answer: "정렬을 지키려고 매번 자리를 바꾼다.")
        XCTAssertTrue(question.isResolved)
        XCTAssertTrue(question.isLearned)
        XCTAssertEqual(question.answer, "정렬을 지키려고 매번 자리를 바꾼다.")

        // 이미 적어 둔 답은 지우지 않고 아래에 잇는다
        question.solve(answer: "그래도 꺼내기는 빠르다.")
        XCTAssertEqual(question.answer, "정렬을 지키려고 매번 자리를 바꾼다.\n그래도 꺼내기는 빠르다.")
        try context.save()
        XCTAssertEqual(QuestionEntity(question).answer, question.answer)
    }
}
