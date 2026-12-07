//
//  CornellQuestionView.swift
//  LectureQ
//
//  새 디자인의 질문 하나 (→ CornellDesign.swift).
//  "해결됨" · "배운 점에 포함" 두 스위치 대신 **"답 적고 풀기" 하나**다: 내 말로 답을 적고 누르면
//  isResolved 와 isLearned 가 함께 켜진다. 배운 점에서 빼는 일은 복습의 "빼기"가 맡는다.
//  AI 프롬프트 다섯과 꼬리질문은 각각 한 줄이고, 시점은 위 막대의 작은 글자(누르면 고친다).
//

#if os(iOS) || os(macOS)
import SwiftUI
import SwiftData
#if os(macOS)
import AppKit
#else
import UIKit
#endif
import LeeoKit

struct CornellQuestionView: View {
    @Bindable var question: Question
    /// 원질문 · 꼬리질문으로 건너간다.
    let onOpen: (Question) -> Void
    /// Mac 의 옆 칸을 닫는다 (iPhone 은 뒤로 단추가 한다).
    var onClose: (() -> Void)? = nil

    @Environment(\.modelContext) private var context
    @Environment(\.fontScale) private var fontScale
    @Environment(\.openURL) private var openURL

    @State private var newFollowUp = ""
    @State private var showFollowUps = false
    @State private var copiedPrompt: AIPrompt?
    /// 답 되묻기 · 꼬리질문 뽑기 · 내 답 채점받기는 Plus 다 (→ Purchases.swift).
    @State private var purchases = PurchaseManager.shared
    @State private var paywallFeature: ProFeature?
    @State private var editingTime = false
    @State private var timeDraft = ""
    @FocusState private var answerFocused: Bool

    private var answer: String {
        question.answer.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    CornellMark(resolved: question.isResolved, size: 17)
                        .accessibilityHidden(false)
                        .accessibilityLabel(question.isResolved ? Text("해결됨") : Text("미해결"))
                    #if os(macOS)
                    // Mac 은 같은 창의 옆 칸이라 위 막대가 없다. 시점과 닫기를 이 줄에 둔다.
                    Spacer()
                    timeButton
                        .buttonStyle(.borderless)
                    if let onClose {
                        Button("닫기", action: onClose)
                            .keyboardShortcut(.escape, modifiers: [])
                    }
                    #endif
                }

                TextField("질문", text: $question.text, axis: .vertical)
                    .textFieldStyle(.plain)
                    .scaledFont(17, weight: .heavy)
                    .foregroundStyle(CornellPalette.ink)
                    .lineLimit(1...8)
                    .padding(.top, 8)

                // 이 질문이 나온 원질문 (있을 때만)
                ForEach(question.linkedFrom, id: \.uuid) { parent in
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Button {
                            onOpen(parent)
                        } label: {
                            (Text("원질문") + Text(verbatim: ": ") + Text(parent.text))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        unlinkButton(parent)
                    }
                    .scaledFont(11)
                    .foregroundStyle(CornellPalette.sub)
                    .padding(.top, 6)
                }

                answerBox
                    .padding(.top, 16)

                VStack(spacing: 0) {
                    aiRow
                    followUpRow
                    if showFollowUps { followUpList }
                    // 배운 점으로 정리된 답은 이어생각에서 새 생각의 출발 문장이 된다.
                    if question.isResolved, question.isLearned, !answer.isEmpty {
                        Button {
                            continueInThinkFlow()
                        } label: {
                            row(title: Text("이어생각에서 이어 생각하기"), trailing: nil, symbol: "arrow.up.forward")
                        }
                        .buttonStyle(.plain)
                    }
                    divider
                }
                .padding(.top, 14)

                Text("작성 \(question.createdAt.formatted(AppLocale.dateStyle(date: .abbreviated, time: .shortened)))")
                    .scaledFont(10)
                    .foregroundStyle(CornellPalette.sub)
                    .padding(.top, 14)
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(CornellPalette.paper)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { timeButton }
        }
        #endif
        .alert("시점", isPresented: $editingTime) {
            TextField("HH:mm", text: $timeDraft)
                #if os(iOS)
                .keyboardType(.numbersAndPunctuation)
                #endif
            Button("저장") {
                question.timeMark = AppLocale.latinDigits(timeDraft.trimmingCharacters(in: .whitespaces))
            }
            Button("지금") { question.timeMark = timeMarkString() }
            Button("취소", role: .cancel) {}
        }
        .sheet(item: $paywallFeature) { feature in
            PaywallView(highlight: feature)
                .appFontScale(fontScale)
                .appLocale()
        }
    }

    /// 시점: 작은 글자. 누르면 고친다.
    private var timeButton: some View {
        Button {
            timeDraft = question.timeMark
            editingTime = true
        } label: {
            if question.timeMark.isEmpty {
                Text("시점")
            } else {
                Text(verbatim: question.timeMark)
                    .font(.system(.subheadline, design: .monospaced))
            }
        }
        .foregroundStyle(CornellPalette.sub)
        .accessibilityLabel(Text("시점"))
        .accessibilityValue(Text(verbatim: question.timeMark))
    }

    // MARK: 내 말로 적은 답

    private var answerBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("내 말로 적은 답")
                .scaledFont(9.5, design: .monospaced)
                .foregroundStyle(CornellPalette.sub)
            ZStack(alignment: .topLeading) {
                if question.answer.isEmpty {
                    Text("답을 내 말로 적으면 이 질문은 풀린 것이 되고, 복습의 배운 점에 들어갑니다.")
                        .scaledFont(13)
                        .foregroundStyle(CornellPalette.sub)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                TextField("", text: $question.answer, axis: .vertical)
                    .textFieldStyle(.plain)
                    .scaledFont(13)
                    .foregroundStyle(CornellPalette.ink)
                    .lineLimit(3...)
                    .focused($answerFocused)
                    .accessibilityLabel(Text("답"))
                    .accessibilityHint(Text("이 질문의 답을 내 말로 정리해 적습니다"))
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: CornellMetrics.corner)
            .strokeBorder(question.isResolved ? CornellPalette.learned : CornellPalette.ink, lineWidth: 1.5))
        .contentShape(Rectangle())
        .onTapGesture { answerFocused = true }
    }

    // MARK: 아래 단추: 답 적고 풀기

    private var bottomBar: some View {
        Group {
            if question.isResolved {
                Button("못 푼 질문으로 되돌리기") { question.isResolved = false }
                    .buttonStyle(CornellOutlineButtonStyle(fillsWidth: true))
            } else {
                Button("답 적고 풀기") { solve() }
                    .buttonStyle(CornellFilledButtonStyle(fill: CornellPalette.learned))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(CornellPalette.paper)
    }

    /// 답이 비어 있으면 먼저 적게 하고, 적혀 있으면 푼다: 해결됨 + 배운 점에 포함을 함께 켠다.
    private func solve() {
        guard !answer.isEmpty else {
            answerFocused = true
            return
        }
        question.isResolved = true
        question.isLearned = true
        answerFocused = false
        // 질문을 풀어낸 순간: 만족도 질문의 근거가 되는 긍정 행동
        LeeoEngagement.shared.registerSignificantEvent()
    }

    // MARK: 한 줄씩: AI 프롬프트 · 꼬리질문

    private var divider: some View {
        Rectangle().fill(CornellPalette.line).frame(height: 1)
    }

    private func row(title: Text, trailing: Text?, symbol: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            title
                .scaledFont(13, weight: .bold)
                .foregroundStyle(CornellPalette.ink)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let trailing {
                trailing
                    .scaledFont(12)
                    .foregroundStyle(CornellPalette.sub)
                    .lineLimit(1)
            }
            Image(systemName: symbol)
                .scaledFont(9, weight: .semibold)
                .foregroundStyle(CornellPalette.sub)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 13)
        .contentShape(Rectangle())
        .overlay(alignment: .top) { divider }
    }

    /// 앱에 이미 적힌 맥락(강의 · 그 시점 메모 · 학습 상태 · 원질문)을 채운 프롬프트 다섯 가지를 복사한다.
    private var aiRow: some View {
        Menu {
            ForEach(AIPrompt.allCases) { prompt in
                if let feature = prompt.feature, !purchases.allows(feature) {
                    Button { paywallFeature = feature } label: { Label(prompt.title, systemImage: "lock") }
                } else {
                    Button(prompt.title) { copy(prompt) }
                        .disabled(prompt.unavailableReason(for: question) != nil)
                }
            }
            Divider()
            Link("가이드 열기", destination: SiteURL.page("ai-guide.html"))
        } label: {
            row(title: Text("AI에게 물어볼 말 복사"),
                trailing: copiedPrompt.map { Text("\($0.title) 복사됨") } ?? Text("다섯 가지"),
                symbol: "chevron.forward")
        }
    }

    private func copy(_ prompt: AIPrompt) {
        guard prompt.unavailableReason(for: question) == nil else { return }
        let text = makePrompt(prompt, for: question)
        #if os(macOS)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        #else
        UIPasteboard.general.string = text
        #endif
        withAnimation { copiedPrompt = prompt }
    }

    private var followUpRow: some View {
        Button {
            withAnimation { showFollowUps.toggle() }
        } label: {
            row(title: Text("꼬리질문 적기"),
                trailing: question.related.isEmpty ? nil : Text(verbatim: "\(question.related.count)"),
                symbol: showFollowUps ? "chevron.down" : "chevron.forward")
        }
        .buttonStyle(.plain)
        .accessibilityValue(showFollowUps ? Text(verbatim: "") : Text(verbatim: "\(question.related.count)"))
    }

    private var followUpList: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(question.related, id: \.uuid) { child in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Button {
                        onOpen(child)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            CornellMark(resolved: child.isResolved, size: 12)
                            Text(child.text)
                                .scaledFont(12)
                                .foregroundStyle(CornellPalette.ink)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(child.isResolved ? Text("해결됨") : Text("미해결"))
                    unlinkButton(child)
                }
            }

            TextField("꼬리질문", text: $newFollowUp)
                .textFieldStyle(.plain)
                .scaledFont(12)
                .foregroundStyle(CornellPalette.ink)
                .submitLabel(.done)
                .onSubmit(addFollowUp)
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .overlay(RoundedRectangle(cornerRadius: CornellMetrics.corner)
                    .strokeBorder(CornellPalette.line, lineWidth: 1))

            Menu("기존 질문을 꼬리질문으로 연결") {
                ForEach(linkCandidates, id: \.uuid) { candidate in
                    Button(candidate.text) { question.related.append(candidate) }
                }
            }
            .scaledFont(12)
            .disabled(linkCandidates.isEmpty)
        }
        .padding(.leading, 4)
        .padding(.bottom, 14)
    }

    /// 같은 강의의 질문 가운데 자기 자신도, 이미 이어진 것도 아닌 것.
    private var linkCandidates: [Question] {
        guard let lecture = question.lecture else { return [] }
        let linked = Set(question.allRelated.map(\.uuid))
        return lecture.questions
            .filter { $0.uuid != question.uuid && !linked.contains($0.uuid) }
            .sorted { $0.createdAt < $1.createdAt }
    }

    /// 적은 글로 새 질문을 만들어 이 질문의 꼬리질문으로 잇는다. 만든 시점(지금)을 찍는다.
    private func addFollowUp() {
        let text = newFollowUp.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let child = Question(text: text, timeMark: timeMarkString(), lecture: question.lecture)
        context.insert(child)
        question.related.append(child)
        newFollowUp = ""
    }

    private func unlinkButton(_ other: Question) -> some View {
        Button("해제") {
            question.related.removeAll { $0.uuid == other.uuid }
            question.linkedFrom.removeAll { $0.uuid == other.uuid }
        }
        .buttonStyle(.plain)
        .scaledFont(11)
        .foregroundStyle(CornellPalette.sub)
        .frame(minHeight: 28)
        .contentShape(Rectangle())
    }

    /// 배운 점을 이어생각의 새 생각으로 넘긴다 (thinkflow://handoff/thought?text=…). 앱이 없으면 App Store 를 연다.
    private func continueInThinkFlow() {
        var link = URLComponents()
        link.scheme = "thinkflow"
        link.host = "handoff"
        link.path = "/thought"
        link.queryItems = [URLQueryItem(name: "text", value: String(answer.prefix(300)))]
        guard let url = link.url else { return }
        openURL(url) { accepted in
            if !accepted, let store = URL(string: "https://apps.apple.com/app/id6779270691") {
                openURL(store)
            }
        }
    }
}

#endif
