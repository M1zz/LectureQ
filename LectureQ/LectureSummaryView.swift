import SwiftUI
import SwiftData
import LeeoKit

/// 한 강의를 한눈에: 던질 질문(미해결) + 배운 점(해결됨) + 메모를 요약해 보여준다.
struct LectureSummaryView: View {
    let lecture: Lecture
    @Environment(\.dismiss) private var dismiss
    /// 응원 부탁 카드가 세는 것 — 모든 강의에 남긴 질문.
    @Query private var allQuestions: [Question]
    @State private var paywall: ProFeature?

    private var questions: [Question] {
        lecture.questions.sorted { $0.createdAt < $1.createdAt }
    }
    private var toAsk: [Question] { questions.filter { !$0.isResolved } }
    // 배운 점 = 해결됐고 + 배운 점으로 포함(isLearned) 한 것
    private var learned: [Question] { questions.filter { $0.isResolved && $0.isLearned } }
    // 답은 있지만 "배운 점"에서 뺀 것
    private var excluded: [Question] { questions.filter { $0.isResolved && !$0.isLearned } }
    private var followUps: Int { questions.filter { !$0.linkedFrom.isEmpty }.count }

    var body: some View {
        VStack(spacing: 0) {
            // 컷의 호흡: 제목 → 숫자 한 줄 → 메모 · 질문 · 배운 점 순서로 드러난다.
            header
                .leeoStagger(0)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text("질문 \(questions.count) · 던질 질문 \(toAsk.count) · 배운 점 \(learned.count) · 꼬리질문 \(followUps)")
                        .scaledFont(.body)
                        .foregroundStyle(.secondary)
                        .leeoStagger(1)
                    // 응원 부탁 — 질문을 꽤 쌓아 온 Pro 사용자에게만, 드물게(강의를 마치고 돌아보는 자리)
                    if PurchaseManager.shared.tier == .pro {
                        LeeoTipAskSlot<LectureQSpec>(tipJar: PurchaseManager.shared.tipJar,
                                                     reached: LectureQTipMoments.reached(questionCount: allQuestions.count))
                    }
                    if !lecture.combinedNotes.isEmpty {
                        notesSection
                            .leeoStagger(2)
                    }
                    toAskSection
                        .leeoStagger(3)
                    learnedSection
                        .leeoStagger(4)
                    if !excluded.isEmpty {
                        excludedSection
                            .leeoStagger(5)
                    }
                }
                .padding(24)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .macFrame(minWidth: 640, minHeight: 560)
        .sheet(item: $paywall) { PaywallView(highlight: $0).appLocale() }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(lecture.title)
                    .scaledFont(.title2, weight: .bold)
                    .accessibilityAddTraits(.isHeader)
                Text(lecture.createdAt.formatted(AppLocale.dateStyle(date: .long, time: .omitted)))
                    .scaledFont(.body)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            exportButton
            Button("닫기") { dismiss() }
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(16)
    }

    /// 강의를 글 파일로 꺼낸다 (Pro). 잠겨 있으면 자물쇠를 보이고 Pro 칸을 연다.
    @ViewBuilder private var exportButton: some View {
        if PurchaseManager.shared.allows(.noteExport) {
            ShareLink(item: NoteExport(lecture), preview: SharePreview(lecture.title)) {
                Label("내보내기", systemImage: "square.and.arrow.up")
            }
        } else {
            Button { paywall = .noteExport } label: { Label("내보내기", systemImage: "lock") }
        }
    }

    // MARK: Notes

    private var notesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("메모")
            Text(lecture.combinedNotes)
                .scaledFont(.body)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: To-ask (unresolved)

    private var toAskSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("던질 질문", count: toAsk.count)
            if toAsk.isEmpty {
                emptyLine("모두 해결했어요")
            } else {
                ForEach(toAsk, id: \.uuid) { q in
                    HStack(alignment: .firstTextBaseline) {
                        Text(q.text)
                            .textSelection(.enabled)
                            // 꼬리질문은 들여써서 구분
                            .padding(.leading, q.linkedFrom.isEmpty ? 0 : 16)
                        Spacer()
                        if !q.timeMark.isEmpty {
                            Text(q.timeMark)
                                .scaledFont(.body, monospacedDigit: true)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    // MARK: Learned (resolved)

    private var learnedSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("배운 점", count: learned.count)
            if learned.isEmpty {
                emptyLine("질문을 해결로 표시하면 여기 모여요")
            } else {
                ForEach(learned, id: \.uuid) { q in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(q.text)
                                .scaledFont(.body, weight: .semibold)
                                .textSelection(.enabled)
                            Spacer()
                            Button("제외") {
                                withAnimation { q.isLearned = false }
                            }
                            .buttonStyle(.borderless)
                            .scaledFont(.body)
                            .foregroundStyle(.secondary)
                            .help("배운 점에서 제외 (답은 그대로 남아요)")
                        }
                        let answer = q.answer.trimmingCharacters(in: .whitespacesAndNewlines)
                        Text(answer.isEmpty ? String(localized: "답 메모가 비어 있어요") : answer)
                            .scaledFont(.body)
                            .foregroundStyle(answer.isEmpty ? .secondary : .primary)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    // MARK: Excluded (답은 있지만 배운 점 아님)

    private var excludedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("제외한 답", count: excluded.count)
            ForEach(excluded, id: \.uuid) { q in
                HStack(alignment: .firstTextBaseline) {
                    Text(q.text)
                        .scaledFont(.body)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                    Spacer()
                    Button("다시 넣기") {
                        withAnimation { q.isLearned = true }
                    }
                    .buttonStyle(.borderless)
                    .scaledFont(.body)
                    .help("다시 배운 점으로")
                }
            }
        }
    }

    // MARK: Helpers

    private func sectionTitle(_ title: LocalizedStringKey, count: Int? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title)
                .scaledFont(.title3, weight: .semibold)
            if let count {
                Text("\(count)")
                    .scaledFont(.body)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func emptyLine(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .foregroundStyle(.secondary)
    }
}
