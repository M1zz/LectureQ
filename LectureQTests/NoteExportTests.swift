import SwiftData
import XCTest
@testable import LectureQ

/// 강의 → 글 파일. 화면의 요약과 같은 것만, 같은 차례로 나간다.
final class NoteExportTests: XCTestCase {
    @MainActor
    func testExportHoldsNotesLearnedAndOpenQuestions() throws {
        let container = try ModelContainer(for: Lecture.self, Block.self, Question.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
        let context = container.mainContext
        let lecture = Lecture(title: "스위프트 / 동시성")
        context.insert(lecture)
        let late = Block(startTime: .now, notes: "둘째 메모"), early = Block(startTime: .now.addingTimeInterval(-7200), notes: " 첫 메모\n")
        for block in [late, early] { block.lecture = lecture; context.insert(block) }

        func ask(_ text: String, mark: String = "", answer: String = "", resolved: Bool = false, learned: Bool = true, at offset: Double) -> Question {
            let question = Question(text: text, timeMark: mark, lecture: lecture)
            question.answer = answer
            question.isResolved = resolved
            question.isLearned = learned
            question.createdAt = .now.addingTimeInterval(offset)
            context.insert(question)
            return question
        }
        _ = ask("actor 는 왜?", mark: "12:34", answer: "데이터 경쟁을 막으려고", resolved: true, at: 1)
        _ = ask("뺀 답", answer: "싣지 않는다", resolved: true, learned: false, at: 2)
        let root = ask("Sendable 은?", at: 3)
        root.related.append(ask("class 도 되나?", at: 4))

        let export = NoteExport(lecture)
        let order = ["# 스위프트 / 동시성", "첫 메모\n\n둘째 메모", "### actor 는 왜? (12:34)\n\n데이터 경쟁을 막으려고",
                     "- Sendable 은?\n  - class 도 되나?"].map { export.text.range(of: $0)?.lowerBound }
        XCTAssertFalse(order.contains(nil), export.text)
        XCTAssertEqual(order.compactMap { $0 }, order.compactMap { $0 }.sorted())
        XCTAssertFalse(export.text.contains("뺀 답"))
        XCTAssertEqual(export.fileName, "스위프트   동시성.md")
    }

    func testFileNameIsNeverEmpty() {
        XCTAssertEqual(NoteExport(title: " ../ ", text: "").fileName, "LectureQ.md")
        XCTAssertLessThanOrEqual(NoteExport(title: String(repeating: "가", count: 300), text: "").fileName.count, 83)
    }
}
