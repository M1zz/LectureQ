import SwiftUI
import SwiftData
import LeeoKit

/// 첫 실행 안내 — 강의를 하나도 만들지 않은 처음 사용자에게 한 번만 보여 준다 (→ ContentView).
/// 이 앱의 전부인 세 동작을 글로 읽게 하지 않고 직접 한 번씩 해 보게 한다:
/// ① 강의 이름 적기 → ② ⌘⇧N 으로 질문 적기 → ③ 질문을 해결로 바꾸기.
/// 샘플이 아니라 진짜 강의와 질문을 만든다 — 해 본 것이 그대로 첫 기록이 되어, 닫으면 바로 이어 쓴다.
/// Return = 다음, Esc = 건너뛰기 (마지막 단계의 Esc 는 "나중에 할게요").
struct LectureQOnboardingView: View {
    /// 강의를 만들고 고른다 (ContentView 의 강의 추가와 같은 길).
    var createLecture: (String) -> Lecture
    /// 끝났다. completed = 마지막 단계까지 왔는가 (아니면 건너뜀).
    var onFinish: (_ completed: Bool) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Step: Int, CaseIterable { case lecture, capture, resolve }

    @State private var step = Step.lecture
    @State private var lectureName = ""
    @State private var lecture: Lecture?
    @State private var isWriting = false
    @State private var questionText = ""
    @State private var question: Question?
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            progressDots
                .padding(.bottom, 18)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch step {
                    case .lecture: lectureStep
                    case .capture: captureStep
                    case .resolve: resolveStep
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(step)
                .transition(reduceMotion ? .opacity : .move(edge: .trailing).combined(with: .opacity))
            }
            .scrollBounceBehavior(.basedOnSize)
            footer
                .padding(.top, 16)
        }
        .padding(28)
        .macFrame(width: 520, height: 380)
    }

    // MARK: 단계

    private var lectureStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            header("질문 노트에 오신 걸 환영해요",
                   "강의 중 생긴 질문을 놓치지 않고, 나중에 내 말로 답하는 노트예요.")
            VStack(alignment: .leading, spacing: 6) {
                Text("어떤 강의를 듣나요?")
                    .scaledFont(.headline)
                TextField("새 강의", text: $lectureName)
                    .textFieldStyle(.roundedBorder)
                    .scaledFont(.title3)
                    .focused($fieldFocused)
                    .onSubmit(next)
                    .accessibilityLabel("어떤 강의를 듣나요?")
            }
        }
        .onAppear { fieldFocused = true }
    }

    private var captureStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            #if os(macOS)
            header("궁금하면 바로 ⌘⇧N",
                   "강의를 듣다 떠오른 질문을 가장 쉬운 말로 적어 두세요. 시점은 지금 시각으로 채워져요.")
            #else
            header("궁금하면 바로 적어요",
                   "강의를 듣다 떠오른 질문을 가장 쉬운 말로 적어 두세요. 시점은 지금 시각으로 채워져요.")
            #endif
            if isWriting {
                TextField("궁금한 점을 최대한 쉬운 말로…", text: $questionText, axis: .vertical)
                    .textFieldStyle(.roundedBorder)
                    .scaledFont(.title3)
                    .lineLimit(1...4)
                    .focused($fieldFocused)
                    .onSubmit(next)
                    .onAppear { fieldFocused = true }
            } else {
                #if os(macOS)
                HStack(spacing: 8) {
                    ForEach(["⌘", "⇧", "N"], id: \.self) { key in
                        Text(verbatim: key)
                            .scaledFont(20, weight: .semibold, design: .rounded)
                            .frame(minWidth: 40, minHeight: 40)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                    }
                    Text("지금 눌러 보세요")
                        .scaledFont(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 6)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("지금 눌러 보세요")
                #endif
            }
        }
        // 진짜 단축키 ⌘⇧N 을 여기서 받는다 (시트가 떠 있는 동안 창 툴바의 같은 단추는 잠긴다).
        .background {
            Button("질문 적기") { startWriting() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .hidden()
                .accessibilityHidden(true)
        }
    }

    private var resolveStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            header("답을 적고 해결해요",
                   "나중에 내 말로 답을 정리하고, 질문 앞 ? 를 눌러 해결로 바꾸세요. 보기 메뉴의 요약에 배운 점이 모여요.")
            if let question {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    // 목록의 질문 줄과 같은 모양 — 미해결 = 주황 빈 ? / 해결 = 초록 꽉 찬 ?
                    Button(action: resolve) {
                        Image(systemName: question.isResolved ? "questionmark.circle.fill" : "questionmark.circle")
                            .scaledFont(20)
                            .foregroundStyle(question.isResolved ? .green : .orange)
                            .symbolEffect(.bounce, value: reduceMotion ? false : question.isResolved)
                    }
                    .buttonStyle(.plain)
                    .disabled(question.isResolved)
                    .accessibilityLabel("해결 여부")
                    .accessibilityValue(question.isResolved ? String(localized: "해결됨") : String(localized: "미해결"))
                    Text(question.text)
                        .scaledFont(.title3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
                if question.isResolved {
                    Label("해결했어요", systemImage: "checkmark")
                        .scaledFont(.callout)
                        .foregroundStyle(.green)
                }
            }
        }
    }

    private func header(_ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .scaledFont(.title, weight: .bold)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .scaledFont(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var progressDots: some View {
        HStack(spacing: 6) {
            ForEach(Step.allCases, id: \.self) { s in
                Capsule()
                    .fill(s.rawValue <= step.rawValue ? AnyShapeStyle(.tint) : AnyShapeStyle(.quaternary))
                    .frame(width: s == step ? 22 : 8, height: 8)
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: 아래 단추 — Return = 다음, Esc = 건너뛰기

    private var footer: some View {
        HStack {
            if step == .resolve {
                Button("나중에 할게요") { onFinish(true) }
                    .keyboardShortcut(.cancelAction)
            } else {
                Button("건너뛰기") { onFinish(false) }
                    .keyboardShortcut(.cancelAction)
            }
            Spacer()
            primaryButton
                .buttonStyle(.borderedProminent)
        }
    }

    /// 글을 쓰는 칸이 열려 있으면 Return 은 그 칸의 onSubmit 이 받는다 — 단추에도 걸면 두 번 불린다.
    @ViewBuilder
    private var primaryButton: some View {
        switch step {
        case .lecture:
            Button("다음", action: next)
        case .capture:
            if isWriting {
                Button("저장", action: next)
                    .disabled(questionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } else {
                Button("질문 적기", action: startWriting)
                    .keyboardShortcut(.defaultAction)
            }
        case .resolve:
            if question?.isResolved == true {
                Button("시작하기") { onFinish(true) }
                    .keyboardShortcut(.defaultAction)
            } else {
                Button("해결로 표시", action: resolve)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    // MARK: 동작

    private func next() {
        switch step {
        case .lecture:
            let name = lectureName.trimmingCharacters(in: .whitespacesAndNewlines)
            let created = createLecture(name.isEmpty ? String(localized: "새 강의") : name)
            lecture = created
            go(to: .capture)
        case .capture:
            saveQuestion()
        case .resolve:
            break
        }
    }

    private func startWriting() {
        guard step == .capture, !isWriting else { return }
        withAnimation(reduceMotion ? nil : .default) { isWriting = true }
    }

    /// QuickCaptureView 의 저장과 같다 — 진짜 첫 질문이다.
    private func saveQuestion() {
        let text = questionText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let lecture else { return }
        let q = Question(text: text, timeMark: timeMarkString(), lecture: lecture)
        context.insert(q)
        FeatureTips.donateQuestionSaved()
        LeeoAnalyticsCenter.track(.custom(name: "question_captured", parameters: [:]))
        question = q
        go(to: .resolve)
    }

    private func resolve() {
        guard let question, !question.isResolved else { return }
        withAnimation(reduceMotion ? nil : .default) { question.isResolved = true }
        LeeoEngagement.shared.registerSignificantEvent()
    }

    private func go(to next: Step) {
        fieldFocused = false
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { step = next }
    }
}
