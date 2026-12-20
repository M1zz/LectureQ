//
//  LectureQWidget.swift
//
//  홈 화면 · 데스크탑 · 잠금 화면에 아직 못 푼 질문 하나를 띄운다. 무료. 누르면 그 질문을 연다.
//  앱이 앱 그룹에 적어 둔 WidgetQuestions 만 읽는다.
//

import SwiftUI
import WidgetKit

struct QuestionEntry: TimelineEntry {
    let date: Date
    let questions: WidgetQuestions

    var item: WidgetQuestions.Item? { questions.item(on: date) }
}

struct QuestionProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuestionEntry { QuestionEntry(date: .now, questions: .load()) }

    func getSnapshot(in context: Context, completion: @escaping (QuestionEntry) -> Void) {
        completion(placeholder(in: context))
    }

    /// 자정마다 다음 질문으로. 이레치를 미리 준다.
    func getTimeline(in context: Context, completion: @escaping (Timeline<QuestionEntry>) -> Void) {
        let questions = WidgetQuestions.load(), today = Calendar.current.startOfDay(for: .now)
        let days = (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
        completion(Timeline(entries: days.map { QuestionEntry(date: $0, questions: questions) }, policy: .atEnd))
    }
}

struct QuestionWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: QuestionEntry

    /// 앱의 CornellUnsolvedText 와 같은 주황.
    private var unsolved: Color {
        scheme == .dark ? Color(red: 1, green: 0.604, blue: 0.384) : Color(red: 0.722, green: 0.267, blue: 0.039)
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .containerBackground(.background, for: .widget)
            .widgetURL(entry.item?.url)
    }

    @ViewBuilder private var content: some View {
        if let item = entry.item {
            VStack(alignment: .leading, spacing: 6) {
                if !isAccessory {
                    Text("못 푼 질문 \(entry.questions.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(unsolved)
                        .lineLimit(1)
                        .widgetAccentable()
                }
                Text(item.text)
                    .font(.headline)
                    .minimumScaleFactor(0.75)
                    .privacySensitive()
                if !isAccessory, !item.lecture.isEmpty {
                    Spacer(minLength: 0)
                    Text(item.lecture)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            Text("미해결 질문이 없어요")
                .font(isAccessory ? .caption : .subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var isAccessory: Bool {
        #if os(iOS)
        family == .accessoryRectangular
        #else
        false
        #endif
    }
}

@main
struct LectureQWidget: Widget {
    private var families: [WidgetFamily] {
        #if os(iOS)
        [.systemSmall, .systemMedium, .accessoryRectangular]
        #else
        [.systemSmall, .systemMedium]
        #endif
    }

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LectureQWidget", provider: QuestionProvider()) { entry in
            QuestionWidgetView(entry: entry)
                .appLocale()
        }
        .configurationDisplayName("아직 못 푼 질문")
        .description("아직 답을 못 찾은 질문을 날마다 하나씩 보여 줘요.")
        .supportedFamilies(families)
    }
}
