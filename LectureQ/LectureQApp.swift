import SwiftUI
import SwiftData
import LeeoKit
import TipKit
import AppIntents
import UserNotifications

@main
struct LectureQApp: App {
    let container: ModelContainer
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // 단위 테스트(LectureQTests)가 이 앱을 호스트로 띄울 때: 사용자의 실제 저장 파일을 열지 않고,
        // 통계·플래그 네트워크도 타지 않는다. 테스트는 메모리 저장소만 쓴다.
        if Self.isRunningUnitTests {
            container = try! ModelContainer(
                for: Lecture.self, Question.self, Block.self,
                configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none))
            return
        }
        // LeeoKit 계약을 켜는 한 줄 (→ LectureQSpec.swift). 실행 횟수 기록 · 익명 사용 통계 · 원격 킬스위치 갱신
        // · DEBUG 프리플라이트. 통계·플래그는 피드백 허브(CloudKit)로 간다.
        // 크래시 진단(MetricKit)은 macOS 에선 LeeoKit 안에서 no-op.
        // 통계는 원격 플래그(→ LectureQFlags.swift)로 끌 수 있다 — 지난 실행에서 받아 둔 값을 읽는다.
        LeeoKit.bootstrap(
            LectureQSpec.self,
            flags: LectureQFlag.self,
            usageReporting: LeeoRemoteFlags.isEnabled(LectureQFlag.usageReportingEnabled)
        )
        // 사용 팁(→ FeatureTips.swift). 스크린샷 데모 모드에서는 팁이 찍히지 않게 켜지 않는다.
        if !DemoMode.isOn {
            try? Tips.configure([.displayFrequency(.daily)])
        }
        container = Self.makeContainer()
        // Siri · Spotlight 의 질문 찾기가 같은 저장소를 읽게 한다 (→ AppShortcuts.swift)
        let container = container
        AppDependencyManager.shared.add(dependency: container)
        // 답을 못 찾은 질문 알림이 같은 저장소를 읽고, 누르면 그 질문을 연다 (→ ComebackReminder.swift).
        ComebackReminder.container = container
        UNUserNotificationCenter.current().delegate = ComebackReminderDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                #if os(macOS)
                .frame(minWidth: 960, minHeight: 600)
                #endif
                // 큰 글씨를 따라가되, 손쉬운 사용 크기(AX1~)에서는 시간 열 · 질문 화면이 넘쳐 xxxLarge 에서 멈춘다.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .storeFallbackNotice()
                .satisfactionCheckIfEnabled()
                // 개발자가 보낸 의견에 답장하면, 앱이 앞으로 올 때 답장을 시트로 보여 준다 (LeeoKit).
                .leeoFeedbackReplyNotice(LectureQSpec.self)
                // 감사 · 축하, 그리고 두 번째 실행부터 Siri 에게 할 말을 한 번 알린다 (LeeoKit).
                .leeoCelebrations(appName: LectureQSpec.displayName)
                // App Store 이벤트 링크(<번들 ID>://paywall)로 열리면 요금제를 띄운다 (LeeoKit).
                .leeoPaywallLink { PaywallView() }
                // 영수증 · 상품 · 구독을 읽는다 (→ Purchases.swift). 팁 결제도 같은 리스너가 받는다.
                .task { if !Self.isRunningUnitTests { await PurchaseManager.shared.refresh() } }
                .appLocale()
                // 답을 못 찾은 질문 알림을 지금 질문으로 다시 채운다.
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background { ComebackReminder.refresh() }
                    QuestionLibrary.refreshWidget(container)
                }
                // 질문을 적거나 풀면 위젯도 바로 바뀐다 (→ WidgetQuestions.swift).
                .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave).receive(on: RunLoop.main)) { _ in
                    QuestionLibrary.refreshWidget(container)
                }
        }
        .modelContainer(container)
        #if os(macOS)
        // 새 디자인의 메뉴 막대 명령. 새 화면이 떠 있을 때만 줄이 생긴다 (→ CornellMacView.swift).
        .commands { CornellCommands() }
        #endif

        #if os(macOS)
        // 앱 메뉴 ▸ 설정… (⌘,) — 피드백 · 리뷰 · 문의 · 정책 링크 (iPhone · iPad 는 사이드바의 설정 버튼)
        Settings {
            SettingsView()
                .appLocale()
        }
        #endif
    }

    /// XCTest 가 앱을 호스트로 실행 중인가.
    static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    /// 데이터가 사라지지 않도록, 눈에 보이는 실제 파일에 SwiftData 저장소를 만든다.
    /// 경로: (앱 컨테이너)/Library/Application Support/LectureQ/LectureQ.store
    static func makeContainer() -> ModelContainer {
        let schema = Schema([Lecture.self, Question.self, Block.self])
        #if DEBUG
        if DemoMode.isOn { return DemoMode.makeContainer(schema: schema) }
        #endif
        let storeURL = storeFileURL()
        let config = storeConfiguration(schema: schema, url: storeURL)

        do {
            let container = try ModelContainer(for: schema, configurations: [config])
            print("✅ LectureQ 저장 파일: \(storeURL.path)")
            return container
        } catch {
            // 저장 파일을 절대 임의로 삭제하지 않는다. 파일은 그대로 두고 이번 실행만 메모리에서 열며,
            // 지금 적는 것이 남지 않는다는 걸 사용자에게 알린다 (예전에는 여기서 앱을 멈췄다).
            print("⚠️ 저장 파일을 열지 못함: \(storeURL.path)")
            return StoreFallback.memoryContainer(schema: schema, after: error)
        }
    }

    /// 저장소 설정. 공책은 **사용자 자신의 iCloud 개인 저장소**(iCloud.com.lectureq.LectureQ)로 Mac · iPhone · iPad 를 오간다.
    /// 컨테이너를 꼭 이름으로 못박는다 — 기본값(.automatic)은 엔타이틀먼트의 첫 컨테이너를 고르는데,
    /// 피드백 허브(iCloud.com.Ysoup.FeedbackHub)는 익명 통계·피드백용이라 공책이 그리로 가면 안 된다.
    /// iCloud 에 로그인하지 않은 기기에서는 이 기기 안에만 저장된다.
    static let cloudContainer = "iCloud.com.lectureq.LectureQ"

    static func storeConfiguration(schema: Schema, url: URL) -> ModelConfiguration {
        ModelConfiguration(schema: schema, url: url, allowsSave: true, cloudKitDatabase: .private(cloudContainer))
    }

    /// 저장 폴더가 없으면 만들고, 저장 파일의 전체 경로를 돌려준다.
    static func storeFileURL() -> URL {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("LectureQ", isDirectory: true)
        if !fm.fileExists(atPath: dir.path) {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir.appendingPathComponent("LectureQ.store")
    }
}

private extension View {
    /// 만족도 질문("즐겁게 쓰고 계신가요?") — 조건(실행 횟수·설치 일수·질문 해결 같은 긍정 행동)이 맞을 때만
    /// LeeoKit 이 스스로 묻는다. 원격 플래그로 끌 수 있고, 스크린샷 데모 모드에서는 묻지 않는다.
    @ViewBuilder
    func satisfactionCheckIfEnabled() -> some View {
        if !DemoMode.isOn, LeeoRemoteFlags.isEnabled(LectureQFlag.satisfactionPromptEnabled) {
            self.leeoSatisfactionCheck(LectureQSpec.self)
        } else {
            self
        }
    }
}

// MARK: - 저장소를 못 연 날

enum StoreFallback {
    /// 이번 실행이 임시(메모리) 저장소로 열렸는가
    private(set) static var isActive = false

    static func memoryContainer(schema: Schema, after error: Error) -> ModelContainer {
        isActive = true
        print("⚠️ 저장소를 열지 못해 이번 실행은 메모리에서 엽니다: \(error)")
        do {
            return try ModelContainer(
                for: schema,
                configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            )
        } catch {
            // 메모리 저장소마저 안 되는 건 스키마 자체가 잘못된 것 — 개발 중에 바로 드러난다
            fatalError("메모리 저장소도 열지 못함: \(error)")
        }
    }
}

extension View {
    /// 임시 저장소로 열렸으면 한 번 알린다. 앱의 맨 바깥 화면에 붙인다.
    func storeFallbackNotice() -> some View {
        modifier(StoreFallbackNotice())
    }
}

private struct StoreFallbackNotice: ViewModifier {
    @State private var isPresented = StoreFallback.isActive

    func body(content: Content) -> some View {
        content.alert("기록을 열지 못했어요", isPresented: $isPresented) {
        } message: {
            Text("저장된 기록은 지워지지 않았어요. 다만 지금 적는 내용은 저장되지 않으니, 앱을 껐다 켜 보세요.")
        }
    }
}
