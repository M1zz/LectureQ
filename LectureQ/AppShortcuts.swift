import AppIntents
import Combine
import CoreSpotlight
import CoreTransferable
import LeeoKit
import SwiftData

// Siri · 단축어 (단축어 · Siri 로 질문 추가는 Pro 칸이다 — Purchases.swift `.shortcuts`).
//  - "질문노트에 질문 추가" → 무엇을 적을지 묻고, 앱을 열지 않고 지금 강의에 바로 적는다. 다른 앱이 넘긴 글도 받는다.
//  - "질문노트 풀지 못한 질문 뭐야" → 아직 풀지 못한 질문을 말하고 질문 목록으로 돌려준다.
//  - "질문노트에서 질문 적기" → 입력창을 연다(⌘⇧N 과 같다).
//  화면 없이 도는 인텐트도 `QuestionIntentGate.requirePro()` 로 화면과 같은 선을 지킨다.

/// 단축어·Spotlight·Siri 에서 들어온 요청을 화면(ContentView)에 넘기는 다리.
/// 앱이 꺼져 있다가 단축어로 켜져도, ContentView 가 구독하는 순간 현재 값을 받아 처리한다.
@MainActor
final class CaptureRequest: ObservableObject {
    static let shared = CaptureRequest()
    /// "질문 추가" — 입력창을 연다.
    @Published var isPending = false
    /// 다른 앱(장표스냅)이 넘긴 글. 입력창이 열릴 때 한 번 채우고 비운다 — 저장은 사용자가 누른다.
    var draft = ""
    /// Spotlight · Siri 에서 고른 질문 — 그 강의와 질문을 연다.
    @Published var openQuestionID: UUID?
}

/// 질문 입력창을 바로 연다 — 앱에서 ⌘⇧N 을 누른 것과 같다.
struct AddQuestionIntent: AppIntent {
    static let title: LocalizedStringResource = "질문 입력창 열기"
    static let description = IntentDescription("질문 노트를 열고 지금 보고 있는 강의에 질문을 적는 창을 띄웁니다.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        CaptureRequest.shared.isPending = true
        return .result()
    }
}

// MARK: - 질문을 Siri · Spotlight 가 찾게

/// 적어 둔 질문 하나. 질문 · 답 · 강의 이름으로 찾고, Spotlight 에 싣는다(macOS 15+). 누르면 그 질문이 열린다.
struct QuestionEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("질문", comment: "Siri/Spotlight: one question noted during a lecture")
    )
    static let defaultQuery = QuestionQuery()

    let id: UUID
    let text: String
    let answer: String
    let lectureTitle: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(String(text.prefix(80)))", subtitle: "\(lectureTitle)")
    }

    init(_ question: Question) {
        id = question.uuid
        text = question.text
        answer = question.answer
        lectureTitle = question.lecture?.title ?? ""
    }
}

/// 단축어에서 글을 받는 다음 동작(메모 · 메시지 · AI)에 넘기면 질문과 내가 적은 답이 간다.
extension QuestionEntity: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: \.plainText)
    }

    var plainText: String { answer.isEmpty ? text : "\(text)\n\(answer)" }
}

@available(macOS 15.0, iOS 18.0, *)
extension QuestionEntity: IndexedEntity {
    var attributeSet: CSSearchableItemAttributeSet {
        let set = defaultAttributeSet
        set.textContent = [text, answer].filter { !$0.isEmpty }.joined(separator: "\n")
        set.keywords = lectureTitle.isEmpty ? [] : [lectureTitle]
        return set
    }
}

struct QuestionQuery: EntityStringQuery {
    @Dependency private var container: ModelContainer

    func entities(for identifiers: [UUID]) async throws -> [QuestionEntity] {
        let wanted = Set(identifiers)
        return QuestionLibrary.questions(in: container).filter { wanted.contains($0.uuid) }.map(QuestionEntity.init)
    }

    func entities(matching string: String) async throws -> [QuestionEntity] {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        return QuestionLibrary.questions(in: container).map(QuestionEntity.init).filter {
            [$0.text, $0.answer, $0.lectureTitle].contains { $0.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        }
    }

    /// 최근에 적은 질문부터.
    func suggestedEntities() async throws -> [QuestionEntity] {
        QuestionLibrary.questions(in: container).prefix(20).map(QuestionEntity.init)
    }
}

/// 질문을 연다. Spotlight · Siri 결과를 누르면 여기로 온다.
struct OpenQuestionIntent: OpenIntent {
    static let title = LocalizedStringResource("질문 열기", comment: "Siri/Spotlight: open a saved question")
    static let description = IntentDescription(
        LocalizedStringResource("고른 질문을 그 강의와 함께 앱에서 엽니다.", comment: "Siri: open question description")
    )

    @Parameter(title: LocalizedStringResource("질문", comment: "Siri: question parameter"),
               description: LocalizedStringResource("열 질문. 질문이나 답, 강의 이름으로 찾습니다.", comment: "Siri: question parameter description"))
    var target: QuestionEntity

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult {
        CaptureRequest.shared.openQuestionID = target.id
        return .result()
    }
}

enum QuestionLibrary {
    /// 적어 둔 질문, 최근 것부터. 빈 질문은 뺀다.
    static func questions(in container: ModelContainer) -> [Question] {
        let descriptor = FetchDescriptor<Question>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        return ((try? ModelContext(container).fetch(descriptor)) ?? []).filter { !$0.text.isEmpty }
    }

    /// 위젯에 보일 못 푼 질문을 지금 것에 맞춘다 (→ WidgetQuestions.swift).
    static func refreshWidget(_ container: ModelContainer) {
        widgetQuestions(questions(in: container)).save()
    }

    static func widgetQuestions(_ questions: [Question]) -> WidgetQuestions {
        let open = questions.filter { !$0.isResolved }.sorted { $0.createdAt < $1.createdAt }
        return WidgetQuestions(count: open.count, items: open.prefix(WidgetQuestions.limit).map {
            .init(id: $0.uuid, text: $0.text, lecture: $0.lecture?.title ?? "")
        })
    }

    /// Spotlight 에 싣는 질문을 지금 것에 맞춘다. 앱을 열 때와 뒤로 보낼 때 부른다.
    static func reindex(_ container: ModelContainer) async {
        guard #available(macOS 15.0, iOS 18.0, *) else { return }
        let index = CSSearchableIndex.default()
        try? await index.deleteAppEntities(ofType: QuestionEntity.self)
        try? await index.indexAppEntities(questions(in: container).map(QuestionEntity.init))
    }
}

// MARK: - 말로 질문 적기 · 풀지 못한 질문

enum QuestionIntentError: Error, CustomLocalizedStringResourceConvertible {
    case needsPro
    case empty
    case emptyAnswer
    case notFound
    case cannotSave

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .needsPro: "단축어와 Siri로 질문 추가는 질문노트 Pro에서 쓸 수 있어요. 앱에서 Pro를 열어 주세요."
        case .empty: "적을 질문이 비어 있어요."
        case .emptyAnswer: "답이 비어 있어요."
        case .notFound: "그 질문을 찾지 못했어요."
        case .cannotSave: "질문을 저장하지 못했어요. 다시 시도해 주세요."
        }
    }
}

enum QuestionIntentGate {
    /// 화면의 `purchases.allows(.shortcuts)` 와 같은 선. 상품을 아직 못 불러왔으면 먼저 영수증 · 상품을 읽는다.
    @MainActor
    static func requirePro() async throws {
        let purchases = PurchaseManager.shared
        if !purchases.isSelling { await purchases.refresh() }
        guard purchases.allows(.shortcuts) else { throw QuestionIntentError.needsPro }
    }

    /// 질문을 적을 강의: 앱에서 마지막으로 본 강의, 없으면 가장 최근 강의(`lectures` 는 최신순).
    static func lecture(lastUUID: String, in lectures: [Lecture]) -> Lecture? {
        lectures.first { !lastUUID.isEmpty && $0.uuid.uuidString == lastUUID } ?? lectures.first
    }
}

extension Lecture {
    /// 이름 없는 새 강의와 지금 시각 블록 하나 — 강의 없이 질문을 적으려 할 때 (ContentView 와 같은 길).
    static func insertQuick(into context: ModelContext) -> Lecture {
        let lecture = Lecture(title: String(localized: "새 강의"))
        context.insert(lecture)
        let block = Block(startTime: .now)
        block.lecture = lecture
        context.insert(block)
        return lecture
    }
}

extension Question {
    /// 질문 하나를 적는다 — 입력창과 Siri 가 같은 길로 간다.
    @discardableResult
    static func capture(_ text: String, timeMark: String, lecture: Lecture, in context: ModelContext) -> Question {
        let question = Question(text: text, timeMark: timeMark, lecture: lecture)
        context.insert(question)
        FeatureTips.donateQuestionSaved()
        // 강의 중 질문을 붙잡는 순간 — 허브 품질 탭의 '핵심 기능' 칸 (docs/usage-spec.json)
        LeeoAnalyticsCenter.track(.custom(name: "question_captured", parameters: [:]))
        return question
    }

    /// 푼다: 해결됨 + 배운 점에 포함. 화면의 "답 적고 풀기"와 Siri 가 같은 길로 간다.
    @MainActor
    func solve() {
        isResolved = true
        isLearned = true
        // 질문을 풀어낸 순간: 만족도 질문의 근거가 되는 긍정 행동
        LeeoEngagement.shared.registerSignificantEvent()
    }

    /// 말로 적은 답을 붙이고 푼다. 이미 적어 둔 답은 지우지 않고 그 아래에 잇는다.
    @MainActor
    func solve(answer newAnswer: String) {
        let current = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        answer = current.isEmpty ? newAnswer : current + "\n" + newAnswer
        solve()
    }
}

/// "질문노트에 질문 추가" — 무엇을 적을지 묻고, 앱을 열지 않고 지금 강의에 적는다.
/// 앱이 화면에 쓰는 것과 같은 저장소(mainContext)에 적어 화면과 어긋나지 않는다.
struct SaveQuestionIntent: AppIntent {
    static let title: LocalizedStringResource = "질문 추가"
    static let description = IntentDescription("말하거나 다른 앱이 넘긴 질문을 지금 보고 있는 강의에 바로 적습니다. 시점은 지금 시각입니다.")

    @Parameter(title: "질문", requestValueDialog: IntentDialog("어떤 질문을 적을까요?"))
    var text: String

    @Dependency private var container: ModelContainer

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$text) 적기")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<QuestionEntity> & ProvidesDialog {
        try await QuestionIntentGate.requirePro()
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw QuestionIntentError.empty }

        let context = container.mainContext
        let lectures = (try? context.fetch(FetchDescriptor<Lecture>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)]))) ?? []
        let last = UserDefaults.standard.string(forKey: "lastLectureUUID") ?? ""
        let lecture = QuestionIntentGate.lecture(lastUUID: last, in: lectures) ?? Lecture.insertQuick(into: context)
        let question = Question.capture(trimmed, timeMark: timeMarkString(), lecture: lecture, in: context)
        do {
            try context.save()
        } catch {
            context.rollback()
            throw QuestionIntentError.cannotSave
        }
        return .result(value: QuestionEntity(question), dialog: "‘\(lecture.title)’에 질문을 적었어요.")
    }
}

/// "질문노트 풀지 못한 질문 뭐야" — 아직 풀지 못한 질문, 최근 것부터.
struct UnresolvedQuestionsIntent: AppIntent {
    static let title: LocalizedStringResource = "풀지 못한 질문"
    static let description = IntentDescription("아직 답을 찾지 못한 질문을 최근 것부터 가져옵니다.")

    @Dependency private var container: ModelContainer

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[QuestionEntity]> & ProvidesDialog {
        try await QuestionIntentGate.requirePro()
        let open = QuestionLibrary.questions(in: container).filter { !$0.isResolved }
        guard let latest = open.first else {
            return .result(value: [], dialog: "풀지 못한 질문이 없어요.")
        }
        return .result(value: open.map(QuestionEntity.init),
                       dialog: "풀지 못한 질문: \(open.count)개. 가장 최근 질문: ‘\(String(latest.text.prefix(80)))’")
    }
}

/// "질문노트에 답 적기" — 고른 질문에 내 말로 정리한 답을 적고 푼다. 답은 배운 점에 들어간다.
struct AnswerQuestionIntent: AppIntent {
    static let title: LocalizedStringResource = "답 적고 풀기"
    static let description = IntentDescription("고른 질문에 내 말로 정리한 답을 적고 풀린 질문으로 바꿉니다. 답은 배운 점에 들어갑니다.")

    @Parameter(title: "질문", requestValueDialog: IntentDialog("어떤 질문에 답할까요?"))
    var question: QuestionEntity

    @Parameter(title: "답", requestValueDialog: IntentDialog("배운 점을 내 말로 말해 주세요."))
    var answer: String

    @Dependency private var container: ModelContainer

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$question)에 답 적기: \(\.$answer)")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<QuestionEntity> & ProvidesDialog {
        try await QuestionIntentGate.requirePro()
        let trimmed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw QuestionIntentError.emptyAnswer }

        let context = container.mainContext
        let id = question.id
        guard let saved = try? context.fetch(FetchDescriptor<Question>(predicate: #Predicate { $0.uuid == id })).first else {
            throw QuestionIntentError.notFound
        }
        saved.solve(answer: trimmed)
        do {
            try context.save()
        } catch {
            context.rollback()
            throw QuestionIntentError.cannotSave
        }
        return .result(value: QuestionEntity(saved),
                       dialog: "‘\(String(saved.text.prefix(60)))’ 질문을 풀었어요. 답은 배운 점에 들어갔어요.")
    }
}

// MARK: - Siri 문구

struct LectureQShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SaveQuestionIntent(),
            phrases: [
                "\(.applicationName)에 질문 하나 추가해 줘",
                "\(.applicationName)에 질문 추가",
                "\(.applicationName) 질문 추가",
                "\(.applicationName)에 질문 저장해줘"
            ],
            shortTitle: "질문 추가",
            systemImageName: "questionmark.bubble"
        )
        AppShortcut(
            intent: UnresolvedQuestionsIntent(),
            phrases: [
                "\(.applicationName)에서 아직 못 푼 질문 알려 줘",
                "\(.applicationName) 풀지 못한 질문 뭐야",
                "\(.applicationName)에서 안 풀린 질문 보여줘"
            ],
            shortTitle: "풀지 못한 질문",
            systemImageName: "questionmark.circle"
        )
        AppShortcut(
            intent: AnswerQuestionIntent(),
            phrases: [
                "\(.applicationName)에서 질문에 답 적을래",
                "\(.applicationName)에 답 적기",
                "\(.applicationName)에서 질문 풀기"
            ],
            shortTitle: "답 적고 풀기",
            systemImageName: "checkmark.circle"
        )
        AppShortcut(
            intent: AddQuestionIntent(),
            phrases: [
                "\(.applicationName)에서 질문 입력창 열어 줘",
                "\(.applicationName)에서 질문 적기",
                "\(.applicationName) 입력창 열어줘"
            ],
            shortTitle: "질문 입력창",
            systemImageName: "square.and.pencil"
        )
    }
}
