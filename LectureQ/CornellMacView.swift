//
//  CornellMacView.swift
//  LectureQ
//
//  새 디자인의 Mac 화면 (→ CornellDesign.swift). 넓은 창이라 진짜 코넬 노트 한 장으로 선다:
//  왼쪽 단서 칸(시각 · 질문) | 하늘색 세로줄 | 오른쪽 메모 칸, 맨 아래 "배운 점".
//  창의 문법은 macOS 표준 그대로다: 강의는 사이드바, 창 제목은 강의 이름, 노트 / 복습은 도구 막대의
//  구획 단추, 질문 적기 · 메모 · 보기 · 강의는 도구 막대와 메뉴 막대. 고른 질문은 같은 창의 옆 칸에서 연다.
//

#if os(macOS)
import SwiftUI
import SwiftData
import LeeoKit

struct CornellMacRootView: View {
    let lectures: [Lecture]
    @Binding var selectedLecture: Lecture?
    @Binding var selectedQuestion: Question?
    let tab: CornellTab
    let totalQuestionCount: Int
    @Binding var memoFocus: UUID?
    let onDeleteBlock: (Block) -> Void
    let onDeleteQuestion: (Question) -> Void
    let onRename: (Lecture) -> Void
    let onDeleteLecture: (Lecture) -> Void

    /// 고른 강의를 uuid 로 잡는다 (@Model 객체를 선택 값으로 쓰면 저장 시점에 hash 가 바뀐다 → ContentView 의 설명).
    private var lectureID: Binding<UUID?> {
        Binding(get: { selectedLecture?.uuid },
                set: { id in selectedLecture = lectures.first { $0.uuid == id } })
    }

    private var showsQuestion: Binding<Bool> {
        Binding(get: { selectedQuestion != nil },
                set: { if !$0 { selectedQuestion = nil } })
    }

    var body: some View {
        NavigationSplitView {
            List(selection: lectureID) {
                ForEach(lectures, id: \.uuid) { lecture in
                    Text(lecture.title)
                        .lineLimit(1)
                        .tag(lecture.uuid as UUID?)
                        .contextMenu {
                            Button("강의 이름 바꾸기…") { onRename(lecture) }
                            Button("삭제", role: .destructive) { onDeleteLecture(lecture) }
                        }
                }
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 320)
        } detail: {
            Group {
                if let lecture = selectedLecture {
                    Group {
                        switch tab {
                        case .note:
                            CornellMacNotePage(lecture: lecture,
                                               selectedQuestion: $selectedQuestion,
                                               memoFocus: $memoFocus,
                                               onDeleteBlock: onDeleteBlock,
                                               onDeleteQuestion: onDeleteQuestion)
                        case .review:
                            CornellReviewPage(lecture: lecture,
                                              totalQuestionCount: totalQuestionCount,
                                              onOpen: { selectedQuestion = $0 })
                                .frame(maxWidth: 760, alignment: .leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .id(lecture.uuid)
                } else {
                    EmptyHint("강의를 선택하세요")
                }
            }
            .background(CornellPalette.paper)
            // 창 제목은 강의 이름이다 (앱 이름을 띄우지 않는다).
            .navigationTitle(selectedLecture?.title ?? String(localized: "강의 선택"))
            .inspector(isPresented: showsQuestion) {
                Group {
                    if let question = selectedQuestion {
                        CornellQuestionView(question: question,
                                            onOpen: { selectedQuestion = $0 },
                                            onClose: { selectedQuestion = nil })
                            .id(question.uuid)
                    }
                }
                .inspectorColumnWidth(min: 320, ideal: 400, max: 560)
            }
        }
    }
}

// MARK: - 노트 한 장

struct CornellMacNotePage: View {
    let lecture: Lecture
    @Binding var selectedQuestion: Question?
    @Binding var memoFocus: UUID?
    let onDeleteBlock: (Block) -> Void
    let onDeleteQuestion: (Question) -> Void

    @Environment(\.fontScale) private var scale
    @FocusState private var focusedBlock: UUID?

    /// 단서 칸 너비. 글씨를 키우면 함께 넓어진다.
    private var cueWidth: CGFloat { min(440, max(260, 300 * scale)) }

    private var blocks: [Block] { lecture.blocks.sorted { $0.startTime < $1.startTime } }

    /// 배운 점 = 풀었고(isResolved) 배운 점에 넣은(isLearned) 것. 복습 · 지금 화면의 요약과 같은 기준이다.
    private var learned: [Question] {
        lecture.questions.filter { $0.isResolved && $0.isLearned }.sorted { $0.createdAt < $1.createdAt }
    }

    var body: some View {
        let markers = computeBlockMarkers(for: lecture)
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        if blocks.isEmpty {
                            // 블록을 모두 지운 강의: 질문만 단서 칸에 선다
                            row(cue: lecture.questions.sorted { $0.createdAt < $1.createdAt }, block: nil)
                        }
                        ForEach(blocks, id: \.uuid) { block in
                            let inBlock = (markers[block.uuid] ?? []).sorted {
                                $0.frac != $1.frac ? $0.frac < $1.frac : $0.q.createdAt < $1.q.createdAt
                            }
                            row(cue: inBlock.map(\.q), block: block)
                                .id(block.uuid)
                        }
                    }
                    // 여백 줄: 단서 칸과 메모 칸을 가르는 하늘색 세로줄
                    .background(alignment: .leading) {
                        Rectangle().fill(CornellPalette.rule)
                            .frame(width: 1.5)
                            .padding(.leading, cueWidth)
                            .accessibilityHidden(true)
                    }

                    learnedSection
                }
            }
            .onChange(of: memoFocus) { _, id in
                guard let id else { return }
                memoFocus = nil
                // 새로 만든 블록이 한 장에 선 뒤에 그 줄로 가서 커서를 둔다.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    withAnimation { proxy.scrollTo(id, anchor: .center) }
                    focusedBlock = id
                }
            }
        }
    }

    private func row(cue: [Question], block: Block?) -> some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if let block {
                    CornellMacBlockTime(block: block, onDelete: { onDeleteBlock(block) })
                }
                ForEach(cue, id: \.uuid) { question in
                    cueItem(question)
                }
            }
            .padding(.vertical, 8)
            .frame(width: cueWidth, alignment: .topLeading)

            if let block {
                CornellMacMemoField(block: block, focused: $focusedBlock)
            } else {
                Spacer(minLength: 0)
            }
        }
        .overlay(alignment: .top) {
            Rectangle().fill(CornellPalette.line).frame(height: 1)
        }
    }

    /// 단서 칸의 질문 한 줄. 누르면 같은 창의 옆 칸에서 그 질문이 열린다. 꼬리질문은 들여 쓴다.
    private func cueItem(_ question: Question) -> some View {
        let isFollowUp = !question.linkedFrom.isEmpty
        let selected = selectedQuestion?.uuid == question.uuid
        return Button {
            selectedQuestion = question
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                CornellMark(resolved: question.isResolved, size: 13)
                Text(question.text)
                    .scaledFont(13, weight: .semibold)
                    .foregroundStyle(CornellPalette.ink)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !question.timeMark.isEmpty {
                    Text(verbatim: question.timeMark)
                        .scaledFont(10, design: .monospaced)
                        .foregroundStyle(CornellPalette.sub)
                }
            }
            .padding(.leading, isFollowUp ? 30 : 12)
            .padding(.trailing, 12)
            .padding(.vertical, 6)
            .background(selected ? CornellPalette.rule.opacity(0.45) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("삭제", role: .destructive) { onDeleteQuestion(question) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isFollowUp
                            ? Text("꼬리질문") + Text(verbatim: ", ") + Text(question.text)
                            : Text(question.text))
        .accessibilityValue(question.isResolved ? Text("해결됨") : Text("미해결"))
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    // MARK: 맨 아래: 배운 점

    private var learnedSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            (Text("배운 점") + Text(verbatim: " · \(learned.count)"))
                .scaledFont(10.5, weight: .bold, design: .monospaced)
                .foregroundStyle(CornellPalette.learned)
                .leeoRolling(learned.count)
                .padding(.bottom, 8)
                .accessibilityAddTraits(.isHeader)
            ForEach(learned, id: \.uuid) { question in
                let answer = question.answer.trimmingCharacters(in: .whitespacesAndNewlines)
                Button {
                    selectedQuestion = question
                } label: {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(question.text)
                            .scaledFont(13, weight: .semibold)
                            .foregroundStyle(CornellPalette.ink)
                            .multilineTextAlignment(.leading)
                        if !answer.isEmpty {
                            CornellAnswer(text: answer)
                        }
                    }
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .overlay(alignment: .top) {
                    Rectangle().fill(CornellPalette.line).frame(height: 1)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 28)
        .frame(maxWidth: 820, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) {
            Rectangle().fill(CornellPalette.ink).frame(height: 1.5)
        }
    }
}

/// 단서 칸 맨 위의 블록 시각. 누르면 그 블록의 색 · 시작 · 기간 · 삭제.
private struct CornellMacBlockTime: View {
    let block: Block
    let onDelete: () -> Void
    @State private var showSettings = false
    @Environment(\.fontScale) private var scale

    var body: some View {
        Button {
            showSettings = true
        } label: {
            Text(verbatim: timeMarkString(block.startTime) + " – " + timeMarkString(block.endTime))
                .scaledFont(10, design: .monospaced)
                .foregroundStyle(CornellPalette.sub)
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("블록 설정"))
        .accessibilityValue(Text(verbatim: timeMarkString(block.startTime)))
        .popover(isPresented: $showSettings, arrowEdge: .trailing) {
            CornellBlockSettings(block: block) {
                showSettings = false
                onDelete()
            }
            .appFontScale(scale)
            .appLocale()
        }
        .contextMenu {
            Button("블록 삭제", role: .destructive, action: onDelete)
        }
    }
}

/// 메모 칸: 그 블록의 메모를 바로 적는다.
private struct CornellMacMemoField: View {
    @Bindable var block: Block
    var focused: FocusState<UUID?>.Binding

    var body: some View {
        TextField("", text: $block.notes,
                  prompt: Text("이 시간에 배운 내용·기억할 점을 메모하세요…"),
                  axis: .vertical)
            .textFieldStyle(.plain)
            .scaledFont(13)
            .foregroundStyle(CornellPalette.ink)
            .lineSpacing(3)
            .focused(focused, equals: block.uuid)
            .accessibilityLabel(Text("블록 메모"))
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

// MARK: - 메뉴 막대 명령

/// 메뉴 막대가 부르는 일들. 새 화면이 떠 있을 때만 창이 내놓는다 (→ ContentView.cornellActions).
struct CornellActions {
    var addLecture: () -> Void
    var importMarkdown: () -> Void
    var addQuestion: () -> Void
    var addMemo: () -> Void
    var showNote: () -> Void
    var showReview: () -> Void
    var showGraph: () -> Void
    var showTimeline: () -> Void
    var showState: () -> Void
}

private struct CornellActionsKey: FocusedValueKey {
    typealias Value = CornellActions
}

extension FocusedValues {
    var cornellActions: CornellActions? {
        get { self[CornellActionsKey.self] }
        set { self[CornellActionsKey.self] = newValue }
    }
}

/// 파일 메뉴에 강의 · 질문 · 메모, 보기 메뉴에 노트 · 복습 · 그래프 · 타임블록 · 학습 상태.
/// 단축키는 도구 막대 단추가 이미 갖고 있어 여기에는 겹쳐 달지 않는다.
/// 스위치가 꺼진 지금 화면에서는 줄이 생기지 않는다.
struct CornellCommands: Commands {
    @FocusedValue(\.cornellActions) private var actions

    var body: some Commands {
        CommandGroup(after: .newItem) {
            if let actions {
                Divider()
                Button("강의 추가", action: actions.addLecture)
                Button("마크다운에서 가져오기…", action: actions.importMarkdown)
                Divider()
                Button("질문 적기", action: actions.addQuestion)
                Button("메모", action: actions.addMemo)
            }
        }
        CommandGroup(before: .toolbar) {
            if let actions {
                Button("노트", action: actions.showNote)
                Button("복습", action: actions.showReview)
                Divider()
                Button("그래프", action: actions.showGraph)
                Button("타임블록", action: actions.showTimeline)
                Button("학습 상태", action: actions.showState)
                Divider()
            }
        }
    }
}

#endif
