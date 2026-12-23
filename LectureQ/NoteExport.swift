import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// 강의 하나를 글 파일(마크다운)로 꺼낸다. 요약 화면의 '내보내기'가 쓴다 (Pro).
/// 화면의 요약과 같은 차례 · 같은 규칙으로 적는다: 메모 → 배운 점 → 던질 질문. 배운 점에서 뺀 답은 싣지 않는다.
struct NoteExport: Transferable, Equatable {
    var title: String
    var text: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .noteMarkdown) { note in
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appendingPathComponent(note.fileName)
            try note.text.write(to: file, atomically: true, encoding: .utf8)
            return SentTransferredFile(file)
        }
        // 글만 받는 곳(메시지 · 메모)에는 글로 간다.
        ProxyRepresentation(exporting: \.text)
    }

    /// 파일 이름에 쓸 수 없는 글자는 빼고, 비면 강의 이름 대신 "LectureQ".
    var fileName: String {
        let name = title.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|").union(.newlines).union(.controlCharacters))
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: ".").union(.whitespaces))
        return String((name.isEmpty ? "LectureQ" : name).prefix(80)) + ".md"
    }
}

extension NoteExport {
    init(_ lecture: Lecture) {
        let questions = lecture.questions.sorted { $0.createdAt < $1.createdAt }
        var parts = ["# \(lecture.title)",
                     lecture.createdAt.formatted(AppLocale.dateStyle(date: .long, time: .omitted))]

        let notes = lecture.combinedNotes
        if !notes.isEmpty { parts += ["## " + String(localized: "메모"), notes] }

        let learned = questions.filter { $0.isResolved && $0.isLearned }
        if !learned.isEmpty {
            parts.append("## " + String(localized: "배운 점"))
            for question in learned {
                parts.append("### " + Self.line(question))
                let answer = question.answer.trimmingCharacters(in: .whitespacesAndNewlines)
                if !answer.isEmpty { parts.append(answer) }
            }
        }

        let toAsk = questions.filter { !$0.isResolved }
        if !toAsk.isEmpty {
            parts.append("## " + String(localized: "던질 질문"))
            // 꼬리질문은 한 칸 들여 쓴다.
            parts.append(toAsk.map { ($0.linkedFrom.isEmpty ? "- " : "  - ") + Self.line($0) }.joined(separator: "\n"))
        }
        self.init(title: lecture.title, text: parts.joined(separator: "\n\n") + "\n")
    }

    private static func line(_ question: Question) -> String {
        let text = question.text.components(separatedBy: .newlines).joined(separator: " ")
        return question.timeMark.isEmpty ? text : "\(text) (\(question.timeMark))"
    }
}

extension UTType {
    /// 마크다운을 모르는 기기에서는 보통 글 파일로.
    static let noteMarkdown = UTType(filenameExtension: "md", conformingTo: .text) ?? .plainText
}

extension Lecture {
    /// 블록들의 메모(+레거시 강의 메모)를 시간순으로 합친다.
    var combinedNotes: String {
        var parts = blocks
            .sorted { $0.startTime < $1.startTime }
            .map { $0.notes.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let legacy = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if !legacy.isEmpty && !parts.contains(legacy) { parts.insert(legacy, at: 0) }
        return parts.joined(separator: "\n\n")
    }
}
