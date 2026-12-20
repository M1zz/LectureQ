import Foundation
import WidgetKit

/// 위젯(LectureQWidget)이 그릴 아직 못 푼 질문들. 앱이 앱 그룹에 적어 두고 위젯은 읽기만 한다 —
/// 위젯이 저장소를 열지 않으니 iCloud 동기화를 두 번 켤 일이 없다.
struct WidgetQuestions: Codable, Equatable {
    struct Item: Codable, Equatable {
        let id: UUID
        let text: String
        let lecture: String

        /// 위젯을 누르면 여는 주소.
        var url: URL { URL(string: "com.lectureq.lectureq://question/\(id.uuidString)")! }
    }

    static let group = "group.com.lectureq.LectureQ"
    private static let key = "widget.questions"
    /// 위젯에 넘길 질문 수. 하루에 하나씩 돌아가며 보인다.
    static let limit = 30

    /// 아직 못 푼 질문 수 전부.
    let count: Int
    /// 오래된 것부터.
    let items: [Item]

    static let empty = WidgetQuestions(count: 0, items: [])

    /// 그날 보일 질문. 날마다 다음 질문으로 돌아간다.
    func item(on day: Date, calendar: Calendar = .current) -> Item? {
        guard !items.isEmpty else { return nil }
        // era 로 세면 옛 시간대 차이 때문에 자정 직후가 어제로 나온다 — 2001년 첫날부터 센다.
        let number = calendar.dateComponents([.day], from: calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 0)),
                                             to: calendar.startOfDay(for: day)).day ?? 0
        return items[number % items.count]
    }

    /// 위젯 주소가 가리키는 질문.
    static func questionID(from url: URL) -> UUID? {
        url.host() == "question" ? UUID(uuidString: url.lastPathComponent) : nil
    }

    static func load() -> WidgetQuestions {
        UserDefaults(suiteName: group)?.data(forKey: key)
            .flatMap { try? JSONDecoder().decode(Self.self, from: $0) } ?? .empty
    }

    /// 바뀌었을 때만 적고 위젯을 다시 그리게 한다.
    func save() {
        guard self != Self.load() else { return }
        UserDefaults(suiteName: Self.group)?.set(try? JSONEncoder().encode(self), forKey: Self.key)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
