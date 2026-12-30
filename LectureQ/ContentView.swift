import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import TipKit
import LeeoKit

// MARK: - 앱 글씨 크기 배율 (macOS는 dynamicTypeSize가 안 먹혀서 직접 배율 적용)

struct FontScaleKey: EnvironmentKey { static let defaultValue: CGFloat = 1.0 }
extension EnvironmentValues {
    var fontScale: CGFloat {
        get { self[FontScaleKey.self] }
        set { self[FontScaleKey.self] = newValue }
    }
}

struct ScaledFont: ViewModifier {
    @Environment(\.fontScale) private var scale
    var base: CGFloat
    var weight: Font.Weight = .regular
    var design: Font.Design = .default
    func body(content: Content) -> some View {
        content.leeoFont(size: base * scale, weight: weight, design: design)
    }
}

struct ScaledStyleFont: ViewModifier {
    @Environment(\.fontScale) private var scale
    var style: Font.TextStyle
    var weight: Font.Weight?
    var design: Font.Design = .default
    var mono: Bool = false

    static func base(_ s: Font.TextStyle) -> CGFloat {
        switch s {
        case .largeTitle: return 26
        case .title:      return 22
        case .title2:     return 17
        case .title3:     return 15
        case .headline:   return 13
        case .body:       return 13
        case .callout:    return 12
        case .subheadline:return 11
        case .footnote:   return 10
        case .caption:    return 10
        case .caption2:   return 10
        @unknown default: return 13
        }
    }

    @ViewBuilder func body(content: Content) -> some View {
        let w = weight ?? (style == .headline ? .semibold : .regular)
        let scaled = content.leeoFont(size: Self.base(style) * scale, weight: w, design: design, relativeTo: style)
        if mono { scaled.monospacedDigit() } else { scaled }
    }
}

extension View {
    /// 앱 글씨 크기 배율이 적용되는 폰트. base는 배율 1.0일 때 pt.
    func scaledFont(_ base: CGFloat, weight: Font.Weight = .regular,
                    design: Font.Design = .default) -> some View {
        modifier(ScaledFont(base: base, weight: weight, design: design))
    }

    /// 텍스트 스타일 기반 배율 폰트 (.body/.caption/.headline 등).
    func scaledFont(_ style: Font.TextStyle, weight: Font.Weight? = nil,
                    design: Font.Design = .default, monospacedDigit: Bool = false) -> some View {
        modifier(ScaledStyleFont(style: style, weight: weight, design: design, mono: monospacedDigit))
    }

    /// 앱 글씨 배율을 이 하위 트리에 적용한다.
    /// - fontScale: scaledFont(...)가 읽는 배율
    /// - 기본 폰트: 명시적 폰트가 없는 Text 도 배율에 맞게 커지도록 환경 기본 폰트를 배율만큼 키운다.
    func appFontScale(_ scale: CGFloat) -> some View {
        modifier(AppFontScale(scale: scale))
    }
}

/// 앱 배율에 iOS 설정의 글자 크기(더 큰 텍스트)까지 곱한 기본 폰트. 맥에서는 배율만 적용된다.
private struct AppFontScale: ViewModifier {
    let scale: CGFloat
    @ScaledMetric(relativeTo: .body) private var base: CGFloat = 13
    func body(content: Content) -> some View {
        content.environment(\.fontScale, scale)
            .environment(\.font, .system(size: base * scale))
    }
}

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Lecture.createdAt, order: .reverse) private var lectures: [Lecture]
    @Query private var allQuestions: [Question]   // 그래프에서 uuid 로 질문을 찾기 위함
    /// 블록 카드 왼쪽 시간 칸 너비 (BlockView 와 같은 값) — 글자를 키우면 함께 넓어진다.
    @ScaledMetric(relativeTo: .caption) private var timeGutterWidth: CGFloat = 56

    @State private var selectedLecture: Lecture?
    @State private var selectedQuestion: Question?
    @State private var showQuickCapture = false
    @State private var showGraph = false
    @State private var showSummary = false
    @State private var showTimeline = false
    /// iPhone · iPad 의 설정 (Mac 은 앱 메뉴 ▸ 설정… ⌘,)
    @State private var showSettings = false
    /// iPhone(좁은 화면)에서 보이는 칸: 질문 목록 → 질문 · 메모
    @State private var compactColumn: NavigationSplitViewColumn = .sidebar
    #if os(macOS)
    private let isCompact = false
    #else
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var isCompact: Bool { sizeClass == .compact }
    #endif
    @State private var showState = false
    @State private var showUnresolvedOnly = false
    /// 설정 ▸ 앞으로 만들 기능 ▸ 새 디자인 미리 써 보기. 꺼져 있으면(기본) 지금 화면 그대로다.
    /// 켜면 iPhone 은 "코넬 노트 한 장"(→ CornellNoteView.swift), Mac 은 단서 칸과 메모 칸이 나란한 한 장
    /// (→ CornellMacView.swift)이 보인다. iPad · Vision Pro 는 켜도 지금 화면이다.
    @AppStorage(LeeoPreview.key("design.new")) private var newDesign = false
    #if os(iOS) || os(macOS)
    @State private var cornellTab: CornellTab = .note
    #endif
    #if os(macOS)
    /// 도구 막대의 "메모"가 커서를 둘 블록 (노트가 받아서 그 줄로 간다).
    @State private var cornellMemoFocus: UUID?
    private var usesCornellMac: Bool { newDesign && CornellDesign.isSupported }
    #endif
    @State private var showImporter = false
    @State private var importError: String?
    /// 이름을 바꾸는 중인 강의. 새 강의를 만들면 바로 묻는다 — 메모 칸까지 가지 않아도 되게.
    @State private var renamingLecture: Lecture?
    @State private var renameText = ""

    // 무료 · Plus · Pro (→ Purchases.swift). 잠긴 자리를 누르면 그 기능이 든 칸을 앞세운 페이월이 뜬다.
    @State private var purchases = PurchaseManager.shared
    @State private var paywallFeature: ProFeature?
    /// 구독 졸업 제안 (구독 6개월째 · 갱신 7일 전에 한 번씩).
    @State private var showGraduation = false

    // 첫 실행 안내(→ OnboardingView.swift). 강의가 하나도 없는 처음 사용자에게만 한 번 띄운다.
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @State private var showOnboarding = false

    // 단축어 "질문 추가"(→ AppShortcuts.swift)가 입력창을 열어 달라고 할 때 받는 곳
    @ObservedObject private var captureRequest = CaptureRequest.shared
    /// Siri · Spotlight 에서 고른 질문 — 그 강의로 옮긴 뒤 고른다.
    @State private var pendingQuestionID: UUID?
    @Environment(\.scenePhase) private var scenePhase

    // 질문이 쌓이면 보기 메뉴(요약·그래프)를 알려 주는 팁 (→ FeatureTips.swift)
    private let reviewTip = ReviewViewsTip()

    // 마지막으로 보던 강의를 기억했다가 다음 실행 때 복원한다.
    @AppStorage("lastLectureUUID") private var lastLectureUUID = ""

    // 앱 내 글씨 크기 배율 (− aA + 로 조절, 기본 index 1 = 1.0배)
    @AppStorage("fontScaleIndex") private var fontScaleIndex = 1
    private let fontScales: [CGFloat] = [0.85, 1.0, 1.15, 1.3, 1.5, 1.75, 2.0]
    /// 사용자가 고른 배율 (메뉴에 보이는 %)
    private var userFontScale: CGFloat {
        fontScales[min(max(fontScaleIndex, 0), fontScales.count - 1)]
    }
    /// 실제 배율. 글씨 기준값이 Mac(본문 13pt)이라 iPhone · iPad 는 17/13 을 곱해 본문 17pt 에 맞춘다.
    private var fontScale: CGFloat {
        #if os(macOS)
        userFontScale
        #else
        userFontScale * 17 / 13
        #endif
    }

    /// 화면의 뿌리. 새 디자인 스위치가 켜진 iPhone 은 코넬 노트 한 장, 그 밖에는 지금의 세 칸.
    /// 시트 · 알림 · 단축어 처리는 둘이 함께 쓴다(→ body).
    @ViewBuilder
    private var rootLayout: some View {
        #if os(iOS)
        if newDesign && CornellDesign.isSupported {
            cornellRoot
        } else {
            legacySplit
        }
        #elseif os(macOS)
        if usesCornellMac {
            cornellMacRoot
        } else {
            legacySplit
        }
        #else
        legacySplit
        #endif
    }

    #if os(macOS)
    /// Mac 의 새 화면: 표준 사이드바(강의) | 코넬 노트 한 장 | 고른 질문(같은 창의 옆 칸).
    private var cornellMacRoot: some View {
        CornellMacRootView(
            lectures: lectures,
            selectedLecture: $selectedLecture,
            selectedQuestion: $selectedQuestion,
            tab: cornellTab,
            totalQuestionCount: allQuestions.count,
            memoFocus: $cornellMemoFocus,
            onDeleteBlock: deleteBlock,
            onDeleteQuestion: { question in
                if selectedQuestion?.uuid == question.uuid { selectedQuestion = nil }
                context.delete(question)
            },
            onRename: { askName($0, current: $0.title) },
            onDeleteLecture: { lecture in
                if selectedLecture?.uuid == lecture.uuid { selectedLecture = nil }
                context.delete(lecture)
            }
        )
        .focusedSceneValue(\.cornellActions, cornellActions)
    }

    /// 메뉴 막대 명령이 부르는 일들 (→ CornellMacView.swift 의 CornellCommands).
    private var cornellActions: CornellActions {
        CornellActions(
            addLecture: addLecture,
            importMarkdown: { unlock(.markdownImport) { showImporter = true } },
            addQuestion: { showQuickCapture = true },
            addMemo: addMemoFromToolbar,
            showNote: { cornellTab = .note },
            showReview: { cornellTab = .review },
            showGraph: { if selectedLecture != nil { unlock(.graph) { showGraph = true } } },
            showTimeline: { unlock(.timeline) { showTimeline = true } },
            showState: {
                if selectedLecture != nil {
                    unlock(selectedLectureHasState ? nil : .learningState) { showState = true }
                }
            })
    }

    private func addMemoFromToolbar() {
        cornellTab = .note
        cornellMemoFocus = memoTargetBlock()
    }

    /// Mac 새 화면의 도구 막대: 노트 / 복습 · 질문 적기 · 메모 · 보기 · 강의.
    @ToolbarContentBuilder
    private var cornellMacToolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Picker("보기", selection: $cornellTab) {
                Text("노트").tag(CornellTab.note)
                cornellReviewLabel.tag(CornellTab.review)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                showQuickCapture = true
            } label: {
                Label { Text("질문 적기") } icon: { AddQuestionSymbol() }
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .help("질문 추가 (⌘⇧N)")
            .disabled(selectedLecture == nil)

            Button(action: addMemoFromToolbar) {
                Label("메모", systemImage: "square.and.pencil")
            }
            .help("메모")
            .disabled(selectedLecture == nil)

            Menu {
                Button("블록 추가") { addBlockToCurrent() }
                    .disabled(selectedLecture == nil)
                Divider()
                graphButton
                timelineButton
                stateButton
                Divider()
                fontSizeMenu
            } label: {
                Label("보기", systemImage: "ellipsis.circle")
            }
            .help("보기")

            Menu {
                lectureActionItems
            } label: {
                Label("강의 추가", systemImage: "plus")
            }
            .help("강의 추가")
        }
    }

    private var cornellReviewLabel: Text {
        let unsolved = selectedLecture?.questions.filter { !$0.isResolved }.count ?? 0
        return unsolved > 0
            ? Text("복습") + Text(verbatim: " · ") + Text("못 푼 질문 \(unsolved)")
            : Text("복습")
    }
    #endif

    #if os(iOS)
    private var cornellRoot: some View {
        CornellRootView(
            lecture: selectedLecture,
            selectedQuestion: $selectedQuestion,
            tab: $cornellTab,
            totalQuestionCount: allQuestions.count,
            onAddQuestion: { showQuickCapture = true },
            memoTarget: memoTargetBlock,
            onDeleteBlock: deleteBlock,
            onDeleteQuestion: { question in
                if selectedQuestion?.uuid == question.uuid { selectedQuestion = nil }
                context.delete(question)
            },
            lectureItems: { lectureMenuItems },
            moreItems: { cornellMoreItems }
        )
    }

    /// ⋯ 메뉴: 노트 · 복습 두 칸 밖으로 옮긴 것들 (블록 추가 · 그래프 · 타임블록 · 학습 상태 · 글씨 크기 · 설정).
    @ViewBuilder
    private var cornellMoreItems: some View {
        Button("블록 추가") { addBlockToCurrent() }
            .disabled(selectedLecture == nil)
        Divider()
        graphButton
        timelineButton
        stateButton
        Divider()
        fontSizeMenu
        Divider()
        Button("설정") { showSettings = true }
            .keyboardShortcut(",", modifiers: .command)
    }
    #endif

    #if os(iOS) || os(macOS)
    /// "메모" 단추가 적을 블록: 지금 시각을 담은 블록이 있으면 그것, 없으면 지금 시각으로 새 블록.
    private func memoTargetBlock() -> UUID? {
        guard let lecture = selectedLecture else { return nil }
        let now = Date.now
        if let current = lecture.blocks
            .filter({ $0.startTime <= now && now <= $0.endTime })
            .max(by: { $0.startTime < $1.startTime }) {
            return current.uuid
        }
        return addBlockToCurrent()?.uuid
    }
    #endif

    private var legacySplit: some View {
        NavigationSplitView(preferredCompactColumn: $compactColumn) {
            sidebar
                .appFontScale(fontScale)
                #if !os(macOS)
                // iPhone 은 질문 목록이 첫 화면이라 거기에, iPad 는 가장 넓은 질문 칸 위에 단다.
                .toolbar { if isCompact { mainToolbar } }
                #endif
        } content: {
            memoColumn
                .appFontScale(fontScale)
        } detail: {
            Group {
                if let q = selectedQuestion {
                    QuestionDetailView(question: q)
                        .id(q.uuid)
                } else {
                    EmptyHint("질문을 선택하세요")
                }
            }
            .appFontScale(fontScale)
            #if !os(macOS)
            .toolbar { if !isCompact { mainToolbar } }
            #endif
        }
    }

    var body: some View {
        rootLayout
        // 피사계 심도: 입력창 · 요약 같은 시트가 뜬 동안 뒤의 공책이 물러난다 (지금 디자인 · 새 디자인 둘 다).
        .leeoDepth(showQuickCapture || showSummary || showGraph || showTimeline || showState || showSettings)
        .appFontScale(fontScale)
        .sheet(isPresented: $showOnboarding) {
            LectureQOnboardingView(
                createLecture: { name in
                    let lecture = addLectureQuick()
                    lecture.title = name
                    return lecture
                },
                onFinish: { completed in
                    // 끝까지 왔으면 completed, 도중에 [건너뛰기] 면 skipped — 한 번만 (본 것으로 표시되므로)
                    LeeoAnalyticsCenter.track(.custom(
                        name: completed ? "onboarding_completed" : "onboarding_skipped", parameters: [:]))
                    hasSeenOnboarding = true
                    showOnboarding = false
                }
            )
            .appFontScale(fontScale)
            .appLocale()
            .interactiveDismissDisabled()
        }
        .sheet(isPresented: $showQuickCapture) {
            QuickCaptureView(lecture: selectedLecture ?? lectures.first)
                .appFontScale(fontScale)
                .appLocale()
        }
        .sheet(isPresented: $showGraph) {
            if let lecture = selectedLecture {
                GraphContainerView(lecture: lecture, onSelectQuestion: navigateToQuestion)
                    .macFrame(minWidth: 900, minHeight: 640)
                    .appFontScale(fontScale)
                    .appLocale()
            }
        }
        .sheet(isPresented: $showSummary) {
            if let lecture = selectedLecture {
                LectureSummaryView(lecture: lecture)
                    .appFontScale(fontScale)
                    .appLocale()
            }
        }
        .sheet(isPresented: $showTimeline) {
            TimelineView()
                .appFontScale(fontScale)
                .appLocale()
        }
        .sheet(isPresented: $showState) {
            if let lecture = selectedLecture {
                LectureStateView(lecture: lecture)
                    .appFontScale(fontScale)
                    .appLocale()
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .appLocale()
        }
        .sheet(item: $paywallFeature) { feature in
            PaywallView(highlight: feature)
                .appFontScale(fontScale)
                .appLocale()
        }
        .sheet(isPresented: $showGraduation) {
            LeeoGraduationOfferView(graduate: purchases.graduateProduct) {
                await purchases.refresh()
            }
            .appFontScale(fontScale)
            .appLocale()
        }
        .onChange(of: purchases.subscription, initial: true) { _, _ in
            if purchases.takeGraduationOffer() { showGraduation = true }
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: importContentTypes) { result in
            switch result {
            case .success(let url):
                do {
                    let lecture = try LectureMarkdownImporter.importFile(at: url, in: context)
                    selectedQuestion = nil
                    selectedLecture = lecture
                    // 대화를 강의로 옮겨 온 것 — 만족도 질문의 근거가 되는 긍정 행동
                    LeeoEngagement.shared.registerSignificantEvent()
                } catch {
                    importError = error.localizedDescription
                }
            case .failure(let error):
                importError = error.localizedDescription
            }
        }
        .alert("가져오기 실패", isPresented: .init(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )) {
            Button("확인", role: .cancel) { importError = nil }
        } message: {
            Text(importError ?? "")
        }
        .alert("강의 이름", isPresented: .init(
            get: { renamingLecture != nil },
            set: { if !$0 { renamingLecture = nil } }
        ), presenting: renamingLecture) { lecture in
            TextField(lecture.title, text: $renameText)
            Button("취소", role: .cancel) {}
            Button("저장") {
                let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { lecture.title = name }
            }
        }
        .onAppear {
            restoreSelection()
            presentOnboardingIfNeeded()
        }
        .onOpenURL { url in
            // 위젯을 누르면 그 질문을 연다 (→ WidgetQuestions.swift)
            if let id = WidgetQuestions.questionID(from: url) { captureRequest.openQuestionID = id } else { handleHandoff(url) }
        }
        .onReceive(captureRequest.$isPending) { pending in
            guard pending else { return }
            captureRequest.isPending = false
            openCaptureFromShortcut()
        }
        .onReceive(captureRequest.$openQuestionID) { id in
            guard let id, let question = allQuestions.first(where: { $0.uuid == id }) else { return }
            captureRequest.openQuestionID = nil
            if let lecture = question.lecture, lecture.uuid != selectedLecture?.uuid {
                pendingQuestionID = id      // 강의를 바꾸면 고른 질문이 비워지므로 바뀐 뒤에 고른다.
                selectedLecture = lecture
            } else {
                selectedQuestion = question
            }
        }
        // 앱을 열 때와 뒤로 보낼 때 Spotlight 의 질문을 지금 것에 맞춘다.
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase != .inactive, !DemoMode.isOn { Task { await QuestionLibrary.reindex(context.container) } }
        }
        .onChange(of: selectedLecture) { _, newValue in
            // 강의를 바꿀 때마다 기억해 둔다. (nil이면 지우지 않고 유지)
            if let lecture = newValue {
                if !DemoMode.isOn { lastLectureUUID = lecture.uuid.uuidString }
                selectedQuestion = pendingQuestionID.flatMap { id in lecture.questions.first { $0.uuid == id } }
                pendingQuestionID = nil
                ensureBlocks(lecture)
                ensureCoverage(lecture)
            }
        }
        .onChange(of: coverageSignature) { _, _ in
            // 블록 밖(시점 초과) 질문이 생기면 블록을 자동 추가
            ensureCoverage(selectedLecture)
        }
        #if os(macOS)
        .toolbar {
            if usesCornellMac {
                cornellMacToolbar
            } else {
                mainToolbar
            }
        }
        #endif
        .onChange(of: selectedQuestion) { _, q in
            if q != nil { compactColumn = .detail }
        }
    }

    #if os(macOS)
    private static let secondaryPlacement = ToolbarItemPlacement.automatic
    private var addPlacement: ToolbarItemPlacement { .primaryAction }
    #else
    private static let secondaryPlacement = ToolbarItemPlacement.topBarTrailing
    /// iPhone 은 위 막대가 좁아 질문 추가를 엄지가 닿는 아래 막대로 내린다.
    private var addPlacement: ToolbarItemPlacement { isCompact ? .bottomBar : .primaryAction }
    #endif

    /// 강의 전환 · 미해결만 · 보기 · 질문 추가. Mac 은 창 툴바, iPhone · iPad 는 칸 위 (→ body).
    @ToolbarContentBuilder
    private var mainToolbar: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            lectureMenu
        }

        // 아이콘 없이 글자만. 자주 쓰는 것만 남기고 나머지는 "보기" 메뉴로 묶는다.
        // (iPhone · iPad 는 자리를 정해 두지 않으면 … 메뉴로 접힌다)
        if canFilterUnresolved {
            ToolbarItem(placement: Self.secondaryPlacement) {
                Toggle("미해결만", isOn: $showUnresolvedOnly)
                    .help("미해결 질문만 보기")
                    .fixedSize()
            }
        }
        ToolbarItem(placement: Self.secondaryPlacement) {
            viewMenu
                .fixedSize()
        }

        // 단축키를 거는 질문 추가는 여기 하나다 (리스트 안 버튼은 스크롤되면 단축키가 안 먹을 수 있음)
        // 가장 자주 쓰는 동작이라 강조색으로 채운 심볼 버튼. ? 말풍선에 + 배지를 얹은 심볼 (→ AddQuestionSymbol).
        ToolbarItem(placement: addPlacement) {
            Button {
                showQuickCapture = true
            } label: {
                Label { Text("질문 추가") } icon: { AddQuestionSymbol() }
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderedProminent)
            .fixedSize()
            .keyboardShortcut("n", modifiers: [.command, .shift])
            .help("질문 추가 (⌘⇧N)")
        }
        #if !os(macOS)
        if isCompact {
            ToolbarItem(placement: .bottomBar) {
                Button("메모") { compactColumn = .content }
                    .disabled(selectedLecture == nil)
            }
        }
        #endif
    }

    /// 강의를 다르게 보는 화면들 + 글씨 크기를 한 곳에 모은 메뉴.
    private var viewMenu: some View {
        Menu("보기") {
            Button("요약") {
                showSummary = true
                FeatureTips.markReviewOpened()
            }
                .disabled(selectedLecture == nil)
                .keyboardShortcut("1", modifiers: .command)

            graphButton
            timelineButton
            stateButton

            Divider()

            fontSizeMenu

            #if !os(macOS)
            // Mac 은 앱 메뉴 ▸ 설정… (⌘,)
            Divider()
            Button("설정") { showSettings = true }
                .keyboardShortcut(",", modifiers: .command)
            #endif
        }
        .help("요약·그래프·타임블록·학습 상태·글씨 크기")
        .popoverTip(reviewTip, arrowEdge: .top)
    }

    // 보기 메뉴의 줄들. 새 디자인의 ⋯ 메뉴도 같은 줄을 쓴다.

    private var graphButton: some View {
        Button {
            unlock(.graph) {
                showGraph = true
                FeatureTips.markReviewOpened()
            }
        } label: { gatedLabel("그래프", .graph) }
            .disabled(selectedLecture == nil)
            .keyboardShortcut("2", modifiers: .command)
    }

    private var timelineButton: some View {
        Button {
            unlock(.timeline) { showTimeline = true }
        } label: { gatedLabel("타임블록", .timeline) }
            .keyboardShortcut("3", modifiers: .command)
    }

    // 이미 적어 둔 학습 상태는 칸과 상관없이 언제나 열어 본다.
    private var stateButton: some View {
        Button {
            unlock(selectedLectureHasState ? nil : .learningState) { showState = true }
        } label: { gatedLabel("학습 상태", selectedLectureHasState ? nil : .learningState) }
            .disabled(selectedLecture == nil)
            .keyboardShortcut("4", modifiers: .command)
    }

    private var fontSizeMenu: some View {
        Menu("글씨 크기 (\(Int(userFontScale * 100))%)") {
            Button("크게") {
                fontScaleIndex = min(fontScales.count - 1, fontScaleIndex + 1)
            }
            .disabled(fontScaleIndex == fontScales.count - 1)
            .keyboardShortcut("+", modifiers: .command)

            Button("작게") {
                fontScaleIndex = max(0, fontScaleIndex - 1)
            }
            .disabled(fontScaleIndex == 0)
            .keyboardShortcut("-", modifiers: .command)

            Button("기본 크기") {
                fontScaleIndex = 1
            }
            .disabled(fontScaleIndex == 1)
            .keyboardShortcut("0", modifiers: .command)
        }
    }

    // MARK: 잠긴 자리

    /// 열려 있으면 하던 일을, 잠겨 있으면 그 기능의 페이월을.
    private func unlock(_ feature: ProFeature?, _ action: () -> Void) {
        if let feature, !purchases.allows(feature) {
            paywallFeature = feature
        } else {
            action()
        }
    }

    /// 잠긴 메뉴 줄에는 자물쇠를 붙인다. 눌러 보기 전에 알 수 있어야 한다.
    @ViewBuilder
    private func gatedLabel(_ title: LocalizedStringKey, _ feature: ProFeature?) -> some View {
        if let feature, !purchases.allows(feature) {
            Label(title, systemImage: "lock")
        } else {
            Text(title)
        }
    }

    /// 미해결만 거르기는 걸러 낼 해결된 질문이 있을 때만 뜻이 있다. 켜 둔 동안에는 끌 수 있게 남긴다.
    private var canFilterUnresolved: Bool {
        showUnresolvedOnly || (selectedLecture?.questions.contains { $0.isResolved } ?? false)
    }

    private var selectedLectureHasState: Bool {
        guard let lecture = selectedLecture else { return false }
        return !(lecture.currentState.isEmpty && lecture.goalState.isEmpty && lecture.wantToLearn.isEmpty)
    }

    /// 새 강의. 무료는 강의 10개까지 만든다 — 이미 만든 강의는 몇 개든 그대로 보고 고치고 지운다.
    private func addLecture() {
        guard purchases.allowsNewLecture(existing: lectures.count) else {
            paywallFeature = .unlimitedLectures
            return
        }
        let lecture = addLectureQuick()
        askName(lecture, current: "")
    }

    /// 강의 이름을 묻는다. 새 강의는 빈 칸(자리 글자 "새 강의")으로 열어 바로 칠 수 있게 한다.
    private func askName(_ lecture: Lecture, current: String) {
        renameText = current
        renamingLecture = lecture
    }

    /// 처음 쓰는 사람(강의 0개)에게만 안내를 띄운다. 이미 강의가 있으면 업데이트 사용자이므로 띄우지 않고 본 것으로 둔다.
    private func presentOnboardingIfNeeded() {
        // 스크린샷 데모 · 단위 테스트에서는 띄우지 않는다.
        guard !hasSeenOnboarding, !DemoMode.isOn, !LectureQApp.isRunningUnitTests else { return }
        if lectures.isEmpty, !captureRequest.isPending {
            showOnboarding = true
        } else {
            hasSeenOnboarding = true
        }
    }

    /// com.lectureq.lectureq://handoff/question?text=…&lecture=… — 다른 앱(장표스냅)이 넘긴 글로 질문 입력창을 연다.
    /// 값은 한 줄로 잇고 길이를 자른다. 적던 질문이 있으면 덮지 않는다.
    private func handleHandoff(_ url: URL) {
        guard url.host == "handoff", url.path == "/question", !showQuickCapture else { return }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String, limit: Int) -> String {
            let raw = items.first(where: { $0.name == name })?.value ?? ""
            return String(raw.split(whereSeparator: \.isWhitespace).joined(separator: " ").prefix(limit))
        }
        let text = value("text", limit: 300)
        guard !text.isEmpty else { return }
        openCaptureFromShortcut(draft: text, lectureName: value("lecture", limit: 80))
    }

    /// 단축어 "질문 추가": ⌘⇧N 과 같은 입력창을 연다. 강의가 하나도 없으면 먼저 하나 만든다
    /// (강의 없이 연 입력창은 저장할 곳이 없다). 열려 있던 다른 창(안내·요약 등)은 닫고 연다.
    /// 다른 앱이 넘긴 글(`draft`)도 같은 문으로 들어온다 — 앱 밖에서 입력창을 여는 일이라 잠금도 같다.
    /// 같은 이름의 강의가 있으면 그 강의에 적고, 없으면 지금 강의에 발표 이름을 앞에 붙여 적는다.
    private func openCaptureFromShortcut(draft: String = "", lectureName: String = "") {
        let hadSheet = showOnboarding || showGraph || showSummary || showTimeline || showState || paywallFeature != nil
        if showOnboarding { hasSeenOnboarding = true }
        showOnboarding = false
        showGraph = false
        showSummary = false
        showTimeline = false
        showState = false
        paywallFeature = nil
        // 단축어 · Siri 로 질문 추가는 Pro 다. 앱은 열렸으니 Pro 칸을 보인다 (⌘⇧N 은 언제나 무료).
        guard purchases.allows(.shortcuts) else {
            DispatchQueue.main.asyncAfter(deadline: .now() + (hadSheet ? 0.4 : 0)) {
                paywallFeature = .shortcuts
            }
            return
        }
        if lectures.isEmpty { addLectureQuick() }
        if let lecture = lectures.first(where: { !lectureName.isEmpty && $0.title == lectureName }) {
            selectedLecture = lecture
            captureRequest.draft = draft
        } else {
            captureRequest.draft = lectureName.isEmpty ? draft : "\(lectureName) · \(draft)"
        }
        // 닫히는 시트와 겹치면 새 시트가 뜨지 않으므로, 닫힌 뒤에 연다.
        DispatchQueue.main.asyncAfter(deadline: .now() + (hadSheet ? 0.4 : 0)) {
            showQuickCapture = true
        }
    }

    /// 가져오기 파일 선택창에서 허용할 타입 (.md, 일반 텍스트).
    private var importContentTypes: [UTType] {
        var types: [UTType] = [.plainText, .text]
        if let md = UTType(filenameExtension: "md") { types.append(md) }
        if let markdown = UTType("net.daringfireball.markdown") { types.append(markdown) }
        return types
    }

    // MARK: Sidebar — 질문 리스트만 (강의 선택은 툴바 메뉴로 숨김)

    private var sidebar: some View {
        questionsPane
            .navigationSplitViewColumnWidth(min: 240, ideal: 300)
    }

    /// 툴바에 들어가는 강의 전환·추가·삭제 메뉴 (사이드바에서 숨긴 강의 선택 UI)
    private var lectureMenu: some View {
        Menu {
            lectureMenuItems
        } label: {
            #if os(macOS)
            Text(selectedLecture?.title ?? String(localized: "강의 선택"))
            #else
            // 칸 위 막대는 좁다 — 긴 강의 이름이 다른 버튼을 … 메뉴로 밀어내지 않게 폭을 정한다.
            Text(selectedLecture?.title ?? String(localized: "강의 선택"))
                .lineLimit(1)
                .frame(maxWidth: 160)
            #endif
        }
    }

    /// 강의 메뉴의 줄들. 새 디자인의 강의 이름 메뉴도 같은 줄을 쓴다.
    @ViewBuilder
    private var lectureMenuItems: some View {
            // 선택 기준을 SwiftData 모델 객체가 아니라 안정적인 uuid 로 둔다.
            // (@Model 객체를 Picker 선택/태그로 쓰면 insert 직후 영구 ID 부여 시
            //  hash 가 바뀌어 SwiftUI Picker 내부 캐시가 깨지며 크래시가 남)
            Picker("강의 선택", selection: Binding<UUID?>(
                get: { selectedLecture?.uuid },
                set: { id in selectedLecture = lectures.first { $0.uuid == id } }
            )) {
                ForEach(lectures, id: \.uuid) { lecture in
                    Text(lecture.title).tag(lecture.uuid as UUID?)
                }
            }
            .pickerStyle(.inline)

            Divider()
            lectureActionItems
    }

    /// 강의 추가 · 가져오기 · 이름 바꾸기 · 삭제. Mac 새 화면의 도구 막대 메뉴도 같은 줄을 쓴다.
    @ViewBuilder
    private var lectureActionItems: some View {
            Button("강의 추가", action: addLecture)
            // 가져오기도 결국 "강의를 하나 만드는" 동작이라 이 메뉴에 둔다.
            Button {
                unlock(.markdownImport) { showImporter = true }
            } label: { gatedLabel("마크다운에서 가져오기…", .markdownImport) }
            if let lecture = selectedLecture {
                Button("강의 이름 바꾸기…") { askName(lecture, current: lecture.title) }
                Button("현재 강의 삭제", role: .destructive, action: deleteCurrentLecture)
            }
    }

    // MARK: 질문 리스트 (사이드바)

    @ViewBuilder
    private var questionsPane: some View {
        if let lecture = selectedLecture {
            let rows = orderedHierarchy(lecture)
                .filter { showUnresolvedOnly ? !$0.question.isResolved : true }

            // 선택·행 식별을 @Model(Question) 객체가 아니라 안정적인 uuid 로 둔다.
            // (@Model 객체를 List selection/tag/ForEach id 로 쓰면 insert·save 시점에 영구 ID가 부여되며
            //  hash 가 바뀌어 SwiftUI 내부 Dictionary 가 깨진다 — "Duplicate keys of type 'Question'" 크래시)
            List(selection: Binding<UUID?>(
                get: { selectedQuestion?.uuid },
                set: { id in
                    selectedQuestion = id.flatMap { uid in
                        lecture.questions.first { $0.uuid == uid }
                    }
                }
            )) {
                ForEach(rows, id: \.question.uuid) { row in
                    QuestionRow(question: row.question, depth: row.depth)
                        .tag(row.question.uuid as UUID?)
                        .contextMenu {
                            Button("삭제", role: .destructive) {
                                if selectedQuestion?.uuid == row.question.uuid { selectedQuestion = nil }
                                context.delete(row.question)
                            }
                        }
                }
            }
            .overlay {
                if rows.isEmpty {
                    if showUnresolvedOnly {
                        EmptyHint("미해결 질문이 없어요")
                    } else {
                        // 빈 목록이 곧 첫 질문을 남기는 자리다 — 툴바와 같은 심볼(AddQuestionSymbol)의 버튼을 가운데에 둔다
                        VStack(spacing: 10) {
                            Button {
                                showQuickCapture = true
                            } label: {
                                Label { Text("질문 추가") } icon: { AddQuestionSymbol() }
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            Text(verbatim: "⌘⇧N")
                                .scaledFont(.body, monospacedDigit: true)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        } else {
            EmptyHint("강의를 선택하세요")
        }
    }

    /// 그래프에서 "이동"한 질문으로 이동한다.
    /// 다른 강의의 질문이면 강의를 먼저 바꾼다. (강의 변경 onChange 가 selectedQuestion 을 nil 로
    /// 만들기 때문에, 질문 선택은 그 다음 런루프로 미뤄 클로버되지 않게 한다.)
    private func navigateToQuestion(_ id: UUID) {
        guard let q = allQuestions.first(where: { $0.uuid == id }) else { return }
        if let lecture = q.lecture, lecture.uuid != selectedLecture?.uuid {
            selectedLecture = lecture
        }
        DispatchQueue.main.async { selectedQuestion = q }
    }

    /// 앱을 켤 때: 마지막으로 보던 강의가 있으면 복원하고, 없으면 가장 상단(최신) 강의를 선택한다.
    private func restoreSelection() {
        guard selectedLecture == nil else { return }
        if !lastLectureUUID.isEmpty,
           let remembered = lectures.first(where: { $0.uuid.uuidString == lastLectureUUID }) {
            selectedLecture = remembered
        } else {
            selectedLecture = lectures.first   // 최신순 정렬이므로 first = 가장 상단
        }
        #if DEBUG
        applyDemoScreen()
        #endif
    }

    #if DEBUG
    /// 스크린샷 데모 모드: 창 크기를 맞추고, 보여줄 질문·시트를 연다.
    private func applyDemoScreen() {
        guard DemoMode.isOn else { return }
        let lecture = lectures.first { $0.title == DemoMode.mainLectureTitle }
        selectedLecture = lecture
        // 강의 변경 onChange 가 질문 선택을 지우므로 다음 런루프에서 고른다.
        DispatchQueue.main.async {
            DemoMode.sizeMainWindow()
            // iPhone 의 첫 화면(질문 목록) · 메모 칸을 찍을 때는 질문을 고르지 않는다.
            switch DemoMode.screen {
            case "list": break
            case "memo": compactColumn = .content
            // 새 디자인의 복습 칸 · 아직 못 푼 꼬리질문 하나 (스위치가 꺼져 있으면 쓰이지 않는 장면)
            case "review":
                #if os(iOS) || os(macOS)
                cornellTab = .review
                #endif
            case "open":
                selectedQuestion = lecture?.questions
                    .sorted { $0.createdAt < $1.createdAt }
                    .first { !$0.isResolved && !$0.linkedFrom.isEmpty }
            default: selectedQuestion = lecture?.questions.first { $0.text == DemoMode.focusQuestion }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                switch DemoMode.screen {
                case "capture":  showQuickCapture = true
                case "graph":    showGraph = true
                case "summary":  showSummary = true
                case "timeline": showTimeline = true
                case "state":    showState = true
                default: break
                }
                // 시트의 첫 TextEditor 에 잡힌 커서가 찍히지 않게 포커스를 뺀다 (질문 입력 시트는 제외).
                if DemoMode.screen != "capture" {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                        #if os(macOS)
                        NSApp.keyWindow?.makeFirstResponder(nil)
                        #endif
                    }
                }
            }
        }
    }
    #endif

    /// 새 강의를 만들고(초기 블록 1개 포함) 바로 선택해 메인에 표시한다.
    @discardableResult
    private func addLectureQuick() -> Lecture {
        let lecture = Lecture.insertQuick(into: context)
        selectedLecture = lecture
        selectedQuestion = nil
        return lecture
    }

    private func deleteCurrentLecture() {
        guard let lecture = selectedLecture else { return }
        selectedLecture = nil
        context.delete(lecture)
    }

    /// 현재 강의에 새 블록을 지금 시각으로 추가한다.
    /// 직전(가장 최근 시작) 블록의 기간을 "지금까지"로 맞춰, 블록이 다음 블록 생성 전까지 이어지게 한다.
    @discardableResult
    private func addBlockToCurrent() -> Block? {
        guard let lecture = selectedLecture else { return nil }
        let now = Date.now
        if let prev = lecture.blocks
            .filter({ $0.startTime <= now })
            .max(by: { $0.startTime < $1.startTime }) {
            let mins = Int((now.timeIntervalSince(prev.startTime) / 60).rounded())
            if mins >= 1 { prev.durationMinutes = mins }
        }
        let block = Block(startTime: now)
        block.lecture = lecture
        context.insert(block)
        return block
    }

    /// 블록을 지운다. 역관계를 먼저 끊어 강의의 blocks 배열에서 즉시 사라지게 하고,
    /// 그 강의의 자동 블록 생성을 꺼서 지운 블록이 커버리지 보정으로 되살아나지 않게 한다.
    private func deleteBlock(_ block: Block) {
        let lecture = block.lecture
        lecture?.autoBlockCoverage = false
        block.lecture = nil
        context.delete(block)
        try? context.save()
    }

    /// 강의에 블록이 하나도 없으면(신규/레거시) 레거시 메모·시간으로 초기 블록을 만든다.
    /// 단, 사용자가 블록을 직접 지운 강의(autoBlockCoverage == false)는 건드리지 않는다.
    private func ensureBlocks(_ lecture: Lecture?) {
        guard let lecture, lecture.blocks.isEmpty, lecture.autoBlockCoverage else { return }
        let block = Block(startTime: lecture.startTime,
                          durationMinutes: lecture.durationMinutes,
                          notes: lecture.notes)
        block.lecture = lecture
        context.insert(block)
    }

    /// 유효 시각(timeMark 또는 작성시각)이 어느 블록에도 안 드는 질문이 있으면,
    /// 그 시각을 담는 작은 블록을(이웃 블록과 겹치지 않게) 만든다. 한 번에 하나씩.
    /// 사용자가 블록을 직접 지운 강의에서는 동작하지 않는다(지운 블록이 되살아나는 것을 막는다).
    private func ensureCoverage(_ lecture: Lecture?) {
        guard let lecture, lecture.autoBlockCoverage else { return }
        let blocks = lecture.blocks.sorted { $0.startTime < $1.startTime }
        guard let first = blocks.first else { return }

        func covered(_ q: Question) -> Bool {
            blocks.contains { b in
                let d = questionTime(q, onDay: b.startTime)
                return d >= b.startTime && d <= b.endTime
            }
        }

        for q in lecture.questions where !covered(q) {
            let qd = questionTime(q, onDay: first.startTime)

            // qd 주변에 기본 ±30분 창을 잡되, 이웃 블록과 겹치지 않게 자른다.
            let prevEnd = blocks.filter { $0.endTime <= qd }.map(\.endTime).max()
            let nextStart = blocks.filter { $0.startTime >= qd }.map(\.startTime).min()

            var start = qd.addingTimeInterval(-30 * 60)
            var end = qd.addingTimeInterval(30 * 60)
            if let p = prevEnd, start < p { start = p }
            if let n = nextStart, end > n { end = n }
            if start > qd { start = qd }
            if end < qd.addingTimeInterval(60) { end = qd.addingTimeInterval(60) }

            let minutes = max(5, Int(ceil(end.timeIntervalSince(start) / 60.0)))
            let block = Block(startTime: start, durationMinutes: minutes)
            block.lecture = lecture
            context.insert(block)
            return   // 하나만 추가하고 종료 (서명 변화로 재호출됨)
        }
    }

    /// 블록 커버리지 재계산 트리거용 서명 (질문·timeMark·블록 구성이 바뀌면 갱신)
    private var coverageSignature: String {
        guard let l = selectedLecture else { return "" }
        let marks = l.questions.map(\.timeMark).joined(separator: ",")
        let blockSig = l.blocks
            .sorted { $0.startTime < $1.startTime }
            .map { "\(Int($0.startTime.timeIntervalSince1970))-\($0.durationMinutes)" }
            .joined(separator: ";")
        return "\(l.uuid.uuidString)|\(l.questions.count)|\(marks)|\(blockSig)"
    }

    // MARK: 가운데 열 — 강의 제목 + 블록들(타임블록/메모)

    @ViewBuilder
    private var memoColumn: some View {
        if let lecture = selectedLecture {
            let blocks = lecture.blocks.sorted { $0.startTime < $1.startTime }
            let markers = computeBlockMarkers(for: lecture)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    TextField("강의 이름", text: Bindable(lecture).title)
                        .textFieldStyle(.plain)
                        .scaledFont(22, weight: .bold)
                        .padding(.leading, 4)

                    ForEach(blocks, id: \.uuid) { block in
                        BlockView(block: block,
                                  markers: markers[block.uuid] ?? [],
                                  onSelectQuestion: { selectedQuestion = $0 },
                                  onDelete: { deleteBlock(block) })
                            .contextMenu {
                                Button("블록 삭제", role: .destructive) {
                                    deleteBlock(block)
                                }
                            }
                    }

                    // 마지막 블록 아래, 새 블록이 생길 바로 그 자리에 점선 빈 카드로 둔다
                    Button { addBlockToCurrent() } label: {
                        Label("블록 추가", systemImage: "plus")
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10)
                                .strokeBorder(.tint.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                    }
                    .buttonStyle(.borderless)
                    .padding(.leading, timeGutterWidth + 10)   // 블록 카드와 같은 줄 (시간 칸 + 간격 10)
                }
                .padding(16)
            }
            .navigationTitle(lecture.title)
            .hidingWindowTitle()   // 강의명은 툴바 메뉴·열 제목에 이미 보이므로 창 제목은 숨긴다
            .navigationSplitViewColumnWidth(min: 340, ideal: 440)
        } else {
            // 강의가 없을 때 창 제목에 앱 이름이 나오지 않게 한다 (메인 화면에는 앱 이름을 띄우지 않는다).
            EmptyHint("강의를 선택하세요")
                .navigationTitle(Text("강의 선택"))
                .hidingWindowTitle()
        }
    }

    /// 강의의 질문을 원질문 → 꼬리질문 순서로 펼쳐, 각 행의 들여쓰기 깊이와 함께 돌려준다.
    private func orderedHierarchy(_ lecture: Lecture) -> [(question: Question, depth: Int)] {
        let all = lecture.questions
        var result: [(question: Question, depth: Int)] = []
        var visited = Set<UUID>()

        func dfs(_ q: Question, _ depth: Int) {
            guard visited.insert(q.uuid).inserted else { return }
            result.append((q, depth))
            for child in q.related.sorted(by: { $0.createdAt < $1.createdAt }) {
                dfs(child, depth + 1)
            }
        }

        // 부모가 없는 질문을 루트로 시작
        let roots = all.filter { $0.linkedFrom.isEmpty }
            .sorted { $0.createdAt < $1.createdAt }
        for root in roots { dfs(root, 0) }

        // 순환 등으로 아직 안 들른 질문은 루트로 취급해 마저 표시
        for q in all.sorted(by: { $0.createdAt < $1.createdAt }) where !visited.contains(q.uuid) {
            dfs(q, 0)
        }
        return result
    }
}

struct QuestionRow: View {
    @Bindable var question: Question
    var depth: Int = 0

    var body: some View {
        // 꼬리질문은 들여쓰기만으로 구분한다.
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            // 내가 만든 질문임을 보여주는 질문 심볼. 눌러서 해결 여부를 바꾼다.
            // 미해결 = 주황 빈 ? / 해결 = 초록 꽉 찬 ?
            Button {
                question.isResolved.toggle()
                // 질문을 풀어낸 순간 — 만족도 질문의 근거가 되는 긍정 행동
                if question.isResolved { LeeoEngagement.shared.registerSignificantEvent() }
            } label: {
                Image(systemName: question.isResolved ? "questionmark.circle.fill" : "questionmark.circle")
                    .scaledFont(14)
                    .foregroundStyle(question.isResolved ? .green : .orange)
            }
            .buttonStyle(.plain)
            .help(question.isResolved ? String(localized: "해결됨: 눌러서 미해결로") : String(localized: "미해결: 눌러서 해결됨으로"))
            .accessibilityLabel("해결 여부")
            .accessibilityValue(question.isResolved ? String(localized: "해결됨") : String(localized: "미해결"))
            .accessibilityHint(question.isResolved ? String(localized: "누르면 미해결로 바꿉니다") : String(localized: "누르면 해결됨으로 바꿉니다"))

            Text(question.text)
                .scaledFont(13)
                .lineLimit(2)
                // 들여쓰기는 VoiceOver 가 읽지 못하므로 꼬리질문임을 말로 알린다.
                .accessibilityLabel(depth > 0
                                    ? Text("꼬리질문") + Text(verbatim: ", ") + Text(question.text)
                                    : Text(question.text))
                .foregroundStyle(question.isResolved ? .secondary : .primary)

            Spacer(minLength: 4)

            if !question.timeMark.isEmpty {
                Text(question.timeMark)
                    .scaledFont(.body, monospacedDigit: true)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
        .padding(.leading, CGFloat(depth) * 18)
    }
}

extension View {
    /// 툴바의 창 제목을 숨긴다 (macOS 15+. 14에서는 그대로 둔다).
    @ViewBuilder
    func hidingWindowTitle() -> some View {
        // iPhone · iPad 도 같다 — 강의 이름은 칸 맨 위의 고칠 수 있는 제목이 이미 보여 준다.
        #if os(macOS)
        if #available(macOS 15.0, *) {
            self.toolbar(removing: .title)
        } else {
            self
        }
        #else
        self.navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
        #endif
    }
}

/// 아이콘 없이 글자 한 줄로 보여주는 빈 상태 안내.
struct EmptyHint: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }

    var body: some View {
        Text(text)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
