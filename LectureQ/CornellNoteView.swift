//
//  CornellNoteView.swift
//  LectureQ
//
//  새 디자인의 첫 화면: 강의 한 장. 보기는 **노트 · 복습** 둘이다 (→ CornellDesign.swift).
//  - 노트: 메모(타임블록)와 질문이 시간순으로 한 장에 선다. 아래 단추는 "질문 적기"와 "메모".
//  - 복습: 아직 못 푼 질문이 먼저, 그 아래 배운 점.
//  그래프 · 타임블록 모아보기 · 학습 상태 · 글씨 크기 · 설정은 ⋯ 메뉴, 강의 바꾸기 · 추가 · 가져오기는 강의 이름 메뉴.
//

#if os(iOS) || os(macOS)
import SwiftUI
import SwiftData
import LeeoKit
#if os(macOS)
import AppKit
#endif

#if os(iOS)
struct CornellRootView<LectureItems: View, MoreItems: View>: View {
    let lecture: Lecture?
    @Binding var selectedQuestion: Question?
    @Binding var tab: CornellTab
    /// 모든 강의에 남긴 질문 수 (복습 맨 아래 응원 부탁 카드가 센다).
    let totalQuestionCount: Int
    let onAddQuestion: () -> Void
    /// "메모" 단추가 적을 블록 (없으면 만들어서 돌려준다).
    let memoTarget: () -> UUID?
    let onDeleteBlock: (Block) -> Void
    let onDeleteQuestion: (Question) -> Void
    @ViewBuilder let lectureItems: () -> LectureItems
    @ViewBuilder let moreItems: () -> MoreItems

    /// 고른 질문을 uuid 로 잡는다 (@Model 객체를 선택 값으로 쓰면 저장 시점에 hash 가 바뀐다 → ContentView 의 설명).
    private var questionID: Binding<UUID?> {
        Binding(get: { selectedQuestion?.uuid },
                set: { if $0 == nil { selectedQuestion = nil } })
    }

    private func question(_ id: UUID) -> Question? {
        lecture?.questions.first { $0.uuid == id } ?? (selectedQuestion?.uuid == id ? selectedQuestion : nil)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                if let lecture {
                    tabs(lecture)
                    Group {
                        switch tab {
                        case .note:
                            CornellNotePage(lecture: lecture,
                                            onOpen: { selectedQuestion = $0 },
                                            onAddQuestion: onAddQuestion,
                                            memoTarget: memoTarget,
                                            onDeleteBlock: onDeleteBlock,
                                            onDeleteQuestion: onDeleteQuestion)
                        case .review:
                            CornellReviewPage(lecture: lecture,
                                              totalQuestionCount: totalQuestionCount,
                                              onOpen: { selectedQuestion = $0 })
                        }
                    }
                    .id(lecture.uuid)
                } else {
                    EmptyHint("강의를 선택하세요")
                }
            }
            .background(CornellPalette.paper)
            .navigationTitle(lecture?.title ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: questionID) { id in
                if let question = question(id) {
                    CornellQuestionView(question: question, onOpen: { selectedQuestion = $0 })
                        .id(id)
                }
            }
        }
        .tint(CornellPalette.ink)
    }

    // MARK: 머리: 강의 이름(메뉴) · ⋯

    private var header: some View {
        HStack(spacing: 8) {
            Menu {
                lectureItems()
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(lecture?.title ?? String(localized: "강의 선택"))
                        .scaledFont(15.5, weight: .bold)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .scaledFont(8.5, weight: .bold)
                        .foregroundStyle(CornellPalette.sub)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(CornellPalette.ink)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityHint(Text("강의 선택"))

            Spacer(minLength: 8)

            Menu {
                moreItems()
            } label: {
                Image(systemName: "ellipsis")
                    .scaledFont(14, weight: .bold)
                    .foregroundStyle(CornellPalette.sub)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text("보기"))
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
    }

    // MARK: 노트 · 복습

    private func tabs(_ lecture: Lecture) -> some View {
        let unsolved = lecture.questions.filter { !$0.isResolved }.count
        return HStack(spacing: 0) {
            tabButton(.note) { Text("노트") }
            tabButton(.review) {
                unsolved > 0
                    ? Text("복습") + Text(verbatim: " · ") + Text("못 푼 질문 \(unsolved)")
                    : Text("복습")
            }
        }
        // 두 칸의 높이는 글자가 긴 쪽에 맞춘다 (세로로 늘어나 화면을 채우지 않게)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .bottom) {
            Rectangle().fill(CornellPalette.ink).frame(height: 1.5)
        }
    }

    private func tabButton(_ value: CornellTab, label: () -> Text) -> some View {
        let selected = tab == value
        return Button {
            tab = value
        } label: {
            label()
                .scaledFont(12, weight: .bold)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .foregroundStyle(selected ? CornellPalette.paper : CornellPalette.ink)
                .padding(.vertical, 9)
                .padding(.horizontal, 6)
                .frame(maxWidth: .infinity, minHeight: 40, maxHeight: .infinity)
                .background(selected ? CornellPalette.ink : CornellPalette.paper)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

// MARK: - 노트

struct CornellNotePage: View {
    let lecture: Lecture
    let onOpen: (Question) -> Void
    let onAddQuestion: () -> Void
    let memoTarget: () -> UUID?
    let onDeleteBlock: (Block) -> Void
    let onDeleteQuestion: (Question) -> Void

    @Environment(\.fontScale) private var scale
    @FocusState private var focusedBlock: UUID?
    @State private var settingsBlockID: UUID?

    private enum Entry: Identifiable {
        case memo(Block)
        case question(Question)

        var id: UUID {
            switch self {
            case .memo(let block): block.uuid
            case .question(let question): question.uuid
            }
        }
    }

    /// 한 장에 설 순서: 블록(메모)을 시작 시각순으로, 블록마다 그 시간의 질문을 시점순으로.
    /// 질문이 어느 블록에 드는지는 지금 화면과 같은 계산(computeBlockMarkers)을 쓴다.
    private var entries: [Entry] {
        let blocks = lecture.blocks.sorted { $0.startTime < $1.startTime }
        guard !blocks.isEmpty else {
            return lecture.questions.sorted { $0.createdAt < $1.createdAt }.map(Entry.question)
        }
        let markers = computeBlockMarkers(for: lecture)
        var result: [Entry] = []
        for block in blocks {
            result.append(.memo(block))
            let inBlock = (markers[block.uuid] ?? []).sorted {
                $0.frac != $1.frac ? $0.frac < $1.frac : $0.q.createdAt < $1.q.createdAt
            }
            result.append(contentsOf: inBlock.map { .question($0.q) })
        }
        return result
    }

    private var gutter: CGFloat { CornellMetrics.gutter(scale) }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(entries) { entry in
                        switch entry {
                        case .memo(let block):
                            CornellMemoRow(block: block, focused: $focusedBlock,
                                           onSettings: { settingsBlockID = block.uuid })
                        case .question(let question):
                            CornellQuestionRow(question: question, onOpen: onOpen)
                                .contextMenu {
                                    Button("삭제", role: .destructive) { onDeleteQuestion(question) }
                                }
                        }
                    }
                    Rectangle().fill(CornellPalette.line).frame(height: 1)
                }
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            // 여백 줄: 종이 한 장을 위에서 아래까지 가르는 하늘색 세로줄
            .background(alignment: .leading) {
                Rectangle().fill(CornellPalette.rule)
                    .frame(width: 1.5)
                    .padding(.leading, gutter)
                    .accessibilityHidden(true)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar(proxy) }
        }
        .sheet(isPresented: Binding(get: { settingsBlockID != nil },
                                    set: { if !$0 { settingsBlockID = nil } })) {
            if let block = lecture.blocks.first(where: { $0.uuid == settingsBlockID }) {
                CornellBlockSettings(block: block) {
                    settingsBlockID = nil
                    onDeleteBlock(block)
                }
                .appFontScale(scale)
                .appLocale()
                .presentationDetents([.medium])
            }
        }
    }

    // MARK: 아래 단추 둘

    private func bottomBar(_ proxy: ScrollViewProxy) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                askButton
                memoButton(proxy, fillsWidth: false)
            }
            VStack(spacing: 8) {
                askButton
                memoButton(proxy, fillsWidth: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(CornellPalette.paper)
        .overlay(alignment: .top) {
            Rectangle().fill(CornellPalette.line).frame(height: 1)
        }
    }

    /// 가장 자주 쓰는 동작. 단축키(⌘⇧N)도 여기 건다.
    private var askButton: some View {
        Button(action: onAddQuestion) {
            Label { Text("질문 적기") } icon: { Image(systemName: "questionmark") }
        }
        .buttonStyle(CornellFilledButtonStyle(fill: CornellPalette.unsolved))
        .keyboardShortcut("n", modifiers: [.command, .shift])
    }

    private func memoButton(_ proxy: ScrollViewProxy, fillsWidth: Bool) -> some View {
        Button("메모") {
            guard let id = memoTarget() else { return }
            // 새로 만든 블록이 한 장에 선 뒤에 그 줄로 가서 커서를 둔다.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                withAnimation { proxy.scrollTo(id, anchor: .center) }
                focusedBlock = id
            }
        }
        .buttonStyle(CornellOutlineButtonStyle(fillsWidth: fillsWidth))
    }
}

/// 메모 한 줄(타임블록 하나). 왼쪽 칸의 시각을 누르면 그 블록의 색 · 시작 · 기간 · 삭제.
private struct CornellMemoRow: View {
    @Bindable var block: Block
    var focused: FocusState<UUID?>.Binding
    let onSettings: () -> Void
    @Environment(\.fontScale) private var scale

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Button(action: onSettings) {
                Text(verbatim: timeMarkString(block.startTime))
                    .scaledFont(9.5, design: .monospaced)
                    .foregroundStyle(CornellPalette.sub)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.leading, 10)
                    .padding(.trailing, 4)
                    .padding(.vertical, 13)
                    .frame(width: CornellMetrics.gutter(scale), alignment: .topLeading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("블록 설정"))
            .accessibilityValue(Text(verbatim: timeMarkString(block.startTime)))

            TextField("", text: $block.notes,
                      prompt: Text("이 시간에 배운 내용·기억할 점을 메모하세요…"),
                      axis: .vertical)
                .scaledFont(13)
                .foregroundStyle(CornellPalette.ink)
                .focused(focused, equals: block.uuid)
                .accessibilityLabel(Text("블록 메모"))
                .padding(.leading, 12)
                .padding(.trailing, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .overlay(alignment: .top) {
            Rectangle().fill(CornellPalette.line).frame(height: 1)
        }
    }
}

/// 질문 한 줄. 푼 질문은 내가 적은 답이 바로 아래 선다. 꼬리질문은 들여 쓴다.
private struct CornellQuestionRow: View {
    let question: Question
    let onOpen: (Question) -> Void
    @Environment(\.fontScale) private var scale

    private var isFollowUp: Bool { !question.linkedFrom.isEmpty }
    private var answer: String { question.answer.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Button {
            onOpen(question)
        } label: {
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    CornellMark(resolved: question.isResolved)
                    if !question.timeMark.isEmpty {
                        Text(verbatim: question.timeMark)
                            .scaledFont(9.5, design: .monospaced)
                            .foregroundStyle(CornellPalette.sub)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                }
                .padding(.leading, 10)
                .padding(.trailing, 4)
                .padding(.top, 11)
                .frame(width: CornellMetrics.gutter(scale), alignment: .topLeading)

                VStack(alignment: .leading, spacing: 6) {
                    Text(question.text)
                        .scaledFont(13, weight: .bold)
                        .foregroundStyle(CornellPalette.ink)
                        .multilineTextAlignment(.leading)
                    if question.isResolved, !answer.isEmpty {
                        CornellAnswer(text: answer, lineLimit: 6)
                    }
                }
                .padding(.leading, isFollowUp ? 28 : 12)
                .padding(.trailing, 14)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) {
            Rectangle().fill(CornellPalette.line).frame(height: 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(question.isResolved ? Text("해결됨") : Text("미해결"))
        .accessibilityAddTraits(.isButton)
    }

    /// 들여쓰기는 VoiceOver 가 읽지 못하므로 꼬리질문임을 말로 알린다. 푼 질문은 답까지 읽는다.
    private var label: Text {
        var text = isFollowUp ? Text("꼬리질문") + Text(verbatim: ", ") + Text(question.text) : Text(question.text)
        if !question.timeMark.isEmpty { text = Text(verbatim: question.timeMark + ", ") + text }
        if question.isResolved, !answer.isEmpty { text = text + Text(verbatim: ". " + answer) }
        return text
    }
}

#endif

/// 블록 하나의 색 · 시작 · 기간 · 삭제 (지금 화면의 블록 설정과 같은 일). iPhone 은 시트, Mac 은 팝오버.
struct CornellBlockSettings: View {
    @Bindable var block: Block
    let onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirmingDelete = false

    private var durationOptions: [Int] {
        Array(Set([15, 30, 45, 60, 75, 90, 120, 150, 180] + [block.durationMinutes])).sorted()
    }

    private var hue: Double {
        if block.colorHue >= 0 { return block.colorHue }
        let bytes = withUnsafeBytes(of: block.uuid.uuid) { Array($0) }
        return Double(bytes.first ?? 0) / 255.0
    }

    /// 고른 색의 hue 만 저장한다 (채도 · 명도는 앱 톤으로 통일. 타임블록 모아보기와 지금 화면이 이 색을 쓴다).
    private var colorBinding: Binding<Color> {
        Binding(
            get: { Color(hue: hue, saturation: 0.62, brightness: 0.9) },
            set: { newColor in
                #if os(macOS)
                let ns = NSColor(newColor).usingColorSpace(.deviceRGB) ?? NSColor(newColor)
                block.colorHue = Double(ns.hueComponent)
                #else
                var hue: CGFloat = 0
                UIColor(newColor).getHue(&hue, saturation: nil, brightness: nil, alpha: nil)
                block.colorHue = Double(hue)
                #endif
            }
        )
    }

    var body: some View {
        #if os(macOS)
        form
            .formStyle(.grouped)
            .frame(width: 320)
            .fixedSize(horizontal: false, vertical: true)
        #else
        NavigationStack {
            form
                .navigationTitle("블록 설정")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("닫기") { dismiss() }
                    }
                }
        }
        #endif
    }

    private var form: some View {
            Form {
                ColorPicker("색상", selection: colorBinding, supportsOpacity: false)
                DatePicker("시작", selection: $block.startTime, displayedComponents: [.date, .hourAndMinute])
                Picker("기간", selection: $block.durationMinutes) {
                    ForEach(durationOptions, id: \.self) { minutes in
                        Text("\(minutes)분").tag(minutes)
                    }
                }
                Section {
                    Button("블록 삭제", role: .destructive) { confirmingDelete = true }
                }
            }
            .confirmationDialog("이 블록을 지울까요? 메모도 함께 사라져요.",
                                isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("삭제", role: .destructive) { onDelete() }
                Button("취소", role: .cancel) {}
            }
    }
}

// MARK: - 복습

/// 아직 못 푼 질문이 먼저, 그 아래 배운 점. 메모는 노트에 있으므로 되풀이하지 않는다.
struct CornellReviewPage: View {
    let lecture: Lecture
    let totalQuestionCount: Int
    let onOpen: (Question) -> Void

    private var questions: [Question] {
        lecture.questions.sorted { $0.createdAt < $1.createdAt }
    }
    private var unsolved: [Question] { questions.filter { !$0.isResolved } }
    /// 배운 점 = 풀었고(isResolved) 배운 점에 넣은(isLearned) 것. 지금 화면의 요약과 같은 기준이다.
    private var learned: [Question] { questions.filter { $0.isResolved && $0.isLearned } }
    /// 풀었지만 배운 점에서 뺀 것
    private var excluded: [Question] { questions.filter { $0.isResolved && !$0.isLearned } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                sectionTitle(Text("아직 못 푼 질문"), count: unsolved.count, color: CornellPalette.unsolvedText)
                if unsolved.isEmpty {
                    emptyLine("모두 해결했어요")
                } else {
                    ForEach(unsolved, id: \.uuid) { unsolvedRow($0) }
                }

                sectionTitle(Text("배운 점"), count: learned.count, color: CornellPalette.learned)
                    .padding(.top, 22)
                if learned.isEmpty {
                    emptyLine("질문을 해결로 표시하면 여기 모여요")
                } else {
                    ForEach(learned, id: \.uuid) { learnedRow($0) }
                }

                if !excluded.isEmpty {
                    sectionTitle(Text("제외한 답"), count: excluded.count, color: CornellPalette.sub)
                        .padding(.top, 22)
                    ForEach(excluded, id: \.uuid) { excludedRow($0) }
                }

                // 응원 부탁: 질문을 꽤 쌓아 온 Pro 사용자에게만, 드물게 (지금 화면의 요약과 같은 자리)
                if PurchaseManager.shared.tier == .pro {
                    LeeoTipAskSlot<LectureQSpec>(tipJar: PurchaseManager.shared.tipJar,
                                                 reached: LectureQTipMoments.reached(questionCount: totalQuestionCount))
                        .padding(.top, 22)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func sectionTitle(_ title: Text, count: Int, color: Color) -> some View {
        (title + Text(verbatim: " · \(count)"))
            .scaledFont(10.5, weight: .bold, design: .monospaced)
            .foregroundStyle(color)
            .leeoRolling(count)
            .padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }

    private func emptyLine(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .scaledFont(12)
            .foregroundStyle(CornellPalette.sub)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { divider }
    }

    private var divider: some View {
        Rectangle().fill(CornellPalette.line).frame(height: 1)
    }

    private func unsolvedRow(_ question: Question) -> some View {
        Button {
            onOpen(question)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if !question.timeMark.isEmpty {
                    Text(verbatim: question.timeMark)
                        .scaledFont(9.5, design: .monospaced)
                        .foregroundStyle(CornellPalette.sub)
                }
                Text(question.text)
                    .scaledFont(13, weight: .bold)
                    .foregroundStyle(CornellPalette.ink)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .scaledFont(9, weight: .semibold)
                    .foregroundStyle(CornellPalette.sub)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) { divider }
    }

    private func learnedRow(_ question: Question) -> some View {
        let answer = question.answer.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Button {
                    onOpen(question)
                } label: {
                    Text(question.text)
                        .scaledFont(13, weight: .bold)
                        .foregroundStyle(CornellPalette.ink)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // 풀었지만 배운 점에는 넣고 싶지 않은 것 (답은 그대로 남는다)
                Button("빼기") {
                    withAnimation { question.isLearned = false }
                }
                .buttonStyle(.plain)
                .scaledFont(11)
                .foregroundStyle(CornellPalette.sub)
                .frame(minHeight: 28)
                .contentShape(Rectangle())
            }
            if answer.isEmpty {
                Text("답 메모가 비어 있어요")
                    .scaledFont(12)
                    .foregroundStyle(CornellPalette.sub)
            } else {
                CornellAnswer(text: answer)
            }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) { divider }
    }

    private func excludedRow(_ question: Question) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Button {
                onOpen(question)
            } label: {
                Text(question.text)
                    .scaledFont(12)
                    .foregroundStyle(CornellPalette.sub)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button("다시 넣기") {
                withAnimation { question.isLearned = true }
            }
            .buttonStyle(.plain)
            .scaledFont(11, weight: .semibold)
            .foregroundStyle(CornellPalette.ink)
            .frame(minHeight: 28)
            .contentShape(Rectangle())
        }
        .padding(.vertical, 10)
        .overlay(alignment: .top) { divider }
    }
}

#endif
