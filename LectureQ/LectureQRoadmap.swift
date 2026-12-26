//
//  LectureQRoadmap.swift
//  LectureQ
//
//  **앞으로 만들 것**의 원본. 설정 ▸ 앞으로 만들 기능(`LeeoRoadmapView`)이 이 목록을 그대로 보여 준다.
//
//  ⚠️ 개발하다 "이건 다음에" 가 생기면 **여기에 한 줄을 더한다.** 코드의 TODO 주석으로만 남기지 않는다.
//     - 새 항목: `.planned`. 손대기 시작하면 `.building`. 내보내면 `.shipped("1.2.0")`.
//     - id 는 한 번 정하면 바꾸지 않는다(문구는 바꿔도 된다).
//     - 문구는 사용자 말로 쓴다(내부 이름 · 기술 용어 금지). 영어는 LectureQ/Localizable.xcstrings 에 넣는다
//       (앱의 다른 화면은 한국어 하나지만, 이 화면 문구만은 en · ko 를 둘 다 둔다).
//     - 사용자에게 보일 만한 것만 적는다. 리팩터링 · 시험 · 빌드 설정은 `.sprintcommander/tasks.json` 의 몫이다.
//

import SwiftUI
import LeeoKit

extension LectureQSpec {
    static var roadmap: [LeeoRoadmapItem] {
        // 새 디자인 "코넬 노트 한 장" 미리 써 보기 스위치 (→ CornellDesign.swift).
        // 새 짜임을 맞춘 기기(iPhone · Mac)에서만 줄이 보인다. 다른 기기는 켜도 바뀌는 것이 없어 숨긴다.
        (CornellDesign.isSupported ? [.newDesign()] : []) + plannedAndBuilding
    }

    private static var plannedAndBuilding: [LeeoRoadmapItem] {[
        // MARK: 다음에 만들어요
        .init(id: "siri-ai", status: .planned,
              title: NSLocalizedString("앱 이름 없이 Siri에게", comment: "Roadmap item: Siri without saying the app name"),
              detail: NSLocalizedString("Siri에게 앱 이름을 말하지 않아도 지난 질문을 찾아 열고, 새 질문을 바로 적어요.", comment: "Roadmap item detail: Siri without saying the app name")),
        .init(id: "sync.icloud", status: .shipped("1.0.3"),
              title: NSLocalizedString("여러 맥에서 이어 쓰기", comment: "Roadmap item: sync across devices"),
              detail: NSLocalizedString("다른 맥에서도 같은 강의와 질문을 이어서 써요.", comment: "Roadmap item detail: sync across devices")),
        .init(id: "backup", status: .planned,
              title: NSLocalizedString("백업과 내보내기", comment: "Roadmap item: backup and export"),
              detail: NSLocalizedString("강의와 질문을 파일로 저장하고 다시 불러올 수 있어요.", comment: "Roadmap item detail: backup and export")),
        .init(id: "notifications", status: .building,
              title: NSLocalizedString("알림", comment: "Roadmap item: notifications"),
              detail: NSLocalizedString("아직 답을 못 찾은 질문을 잊지 않도록 알맞은 때에 알려 줘요.", comment: "Roadmap item detail: notifications")),
        .init(id: "widgets", status: .building,
              title: NSLocalizedString("데스크탑 위젯", comment: "Roadmap item: desktop widgets"),
              detail: NSLocalizedString("앱을 열지 않고 데스크탑에서 남은 질문을 바로 확인해요.", comment: "Roadmap item detail: desktop widgets")),
        .init(id: "lock.faceid", status: .planned,
              title: NSLocalizedString("Touch ID 잠금", comment: "Roadmap item: Touch ID lock"),
              detail: NSLocalizedString("Touch ID로 앱을 잠가 내 질문 노트를 지켜요.", comment: "Roadmap item detail: Touch ID lock")),
        .init(id: "data.delete", status: .planned,
              title: NSLocalizedString("내 데이터 한 번에 지우기", comment: "Roadmap item: delete all data"),
              detail: NSLocalizedString("원하면 앱 안에서 강의와 질문을 모두 지울 수 있어요.", comment: "Roadmap item detail: delete all data")),
        .init(id: "whatsnew", status: .planned,
              title: NSLocalizedString("업데이트 소식", comment: "Roadmap item: what's new"),
              detail: NSLocalizedString("업데이트 뒤 처음 열 때 무엇이 새로 생겼는지 알려 줘요.", comment: "Roadmap item detail: what's new")),
        .init(id: "lang.english", status: .shipped("1.0"),
              title: NSLocalizedString("영어 지원", comment: "Roadmap item: English"),
              detail: NSLocalizedString("앱을 영어로도 쓸 수 있어요.", comment: "Roadmap item detail: English")),
        .init(id: "lang.more", status: .shipped("1.0"),
              title: NSLocalizedString("더 많은 언어", comment: "Roadmap item: more languages"),
              detail: NSLocalizedString("더 많은 나라 말로 앱을 쓸 수 있게 해요.", comment: "Roadmap item detail: more languages")),
        .init(id: "onboarding", status: .shipped("2026.50.1"),
              title: NSLocalizedString("처음 쓰는 법을 직접 해 보기", comment: "Roadmap item: hands-on first-run guide"),
              detail: NSLocalizedString("처음 열면 강의 만들기, 질문 적기, 해결하기를 한 번씩 직접 해 보며 익혀요.", comment: "Roadmap item detail: hands-on first-run guide")),
        .init(id: "a11y.voiceover", status: .building,
              title: NSLocalizedString("VoiceOver로 더 편하게", comment: "Roadmap item: better VoiceOver support"),
              detail: NSLocalizedString("화면 읽기 기능이 단추와 내용을 빠짐없이, 알맞은 순서로 읽어 줘요.", comment: "Roadmap item detail: better VoiceOver support")),
        .init(id: "a11y.largetext", status: .building,
              title: NSLocalizedString("큰 글씨에 맞춘 화면", comment: "Roadmap item: layouts that fit large text sizes"),
              detail: NSLocalizedString("글자 크기를 키워도 잘리지 않고 보기 좋게 다시 배치돼요.", comment: "Roadmap item detail: large text layouts")),
        .init(id: "a11y.contrast", status: .building,
              title: NSLocalizedString("보기 편한 색과 대비", comment: "Roadmap item: better colors and contrast"),
              detail: NSLocalizedString("대비를 높이거나 색을 구별하기 어려워도 내용을 알아볼 수 있어요.", comment: "Roadmap item detail: colors and contrast")),
        .init(id: "a11y.motion", status: .building,
              title: NSLocalizedString("움직임 줄이기", comment: "Roadmap item: reduce motion"),
              detail: NSLocalizedString("움직임 줄이기를 켜면 화면 효과가 차분해져요.", comment: "Roadmap item detail: reduce motion")),
    ]}
}

// MARK: - 화면

/// 설정 ▸ 앞으로 만들 기능. "이런 기능이 있으면 좋겠어요" 는 기능 제안으로 시작하는 피드백 화면을 연다.
struct RoadmapScreen: View {
    @State private var showFeedback = false

    var body: some View {
        LeeoRoadmapView<LectureQSpec>(onSuggest: { showFeedback = true })
            .navigationDestination(isPresented: $showFeedback) {
                LeeoFeedbackView<LectureQSpec>(initialType: .feature)
            }
    }
}
