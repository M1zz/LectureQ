import SwiftUI
import SwiftData
import UserNotifications

/// 정한 시간에 아직 답을 못 찾은 질문을 다시 꺼내 주는 알림 — 기기 안에서만 예약한다(서버 없음). 무료 기능이라 요금제 게이트가 없다.
/// 날마다 다른 질문이라 앞으로 14일을 하루씩 예약한다(64개 한도 안). 오래된 질문부터 돌아가며 꺼낸다.
/// 앱이 뒤로 갈 때 · 설정이 바뀔 때 다시 채운다. 풀지 못한 질문이 없으면 보내지 않는다. 누르면 그 질문을 연다.
enum ComebackReminder {
    static let onKey = "comeback.on"
    /// 자정부터 센 분.
    static let timeKey = "comeback.minutes"
    static let defaultMinutes = 21 * 60
    static let days = 14
    private static let idPrefix = "comeback.day."
    /// 질문을 읽을 저장소. 앱이 켜질 때 넣는다.
    @MainActor static var container: ModelContainer?

    /// 다음에 울릴 시각.
    static func nextFire(after now: Date, minutes: Int, calendar: Calendar = .current) -> Date? {
        calendar.nextDate(after: now, matching: DateComponents(hour: minutes / 60, minute: minutes % 60),
                          matchingPolicy: .nextTime)
    }

    /// n 번째 날에 꺼낼 질문 번호 — 오래된 것부터 돌아가며.
    static func pick(day n: Int, count: Int) -> Int? {
        count > 0 ? n % count : nil
    }

    /// 켜져 있으면 앞으로 14일을 다시 채우고, 꺼져 있으면 지운다.
    @MainActor static func refresh() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: (0..<days).map { idPrefix + "\($0)" })
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: onKey), let container else { return }
        let minutes = defaults.object(forKey: timeKey) as? Int ?? defaultMinutes
        let open = QuestionLibrary.questions(in: container).filter { !$0.isResolved }.reversed().map { $0 }
        guard !open.isEmpty, var fire = nextFire(after: .now, minutes: minutes) else { return }

        let calendar = Calendar.current
        for n in 0..<days {
            guard let i = pick(day: n, count: open.count) else { break }
            let question = open[i]
            let content = UNMutableNotificationContent()
            content.title = String(localized: "아직 답을 못 찾은 질문")
            content.subtitle = question.lecture?.title ?? ""
            content.body = question.text
            content.sound = .default
            content.userInfo = ["question": question.uuid.uuidString]
            let when = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
            center.add(UNNotificationRequest(identifier: idPrefix + "\(n)", content: content,
                                             trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: false)))
            guard let next = calendar.date(byAdding: .day, value: 1, to: fire) else { break }
            fire = next
        }
    }
}

/// 알림을 누르면 그 질문을 연다. 앱이 앞에 있어도 배너를 보인다.
final class ComebackReminderDelegate: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    static let shared = ComebackReminderDelegate()

    /// `@MainActor` 가 없으면 끝났다는 답이 메인 밖에서 나가 UIKit 이 앱을 멈춘다(알림을 누르면 꺼짐).
    @MainActor
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let raw = response.notification.request.content.userInfo["question"] as? String,
              let id = UUID(uuidString: raw) else { return }
        await MainActor.run { CaptureRequest.shared.openQuestionID = id }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}

/// 설정의 스위치 하나 + 시각. 처음 켤 때 권한을 묻고, 막혀 있으면 설정 앱으로 가는 한 줄을 보인다.
struct ComebackReminderRows: View {
    let title: LocalizedStringKey
    @AppStorage(ComebackReminder.onKey) private var on = false
    @AppStorage(ComebackReminder.timeKey) private var minutes = ComebackReminder.defaultMinutes
    @State private var denied = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        Toggle(title, isOn: $on)
            .onChange(of: on) { _, isOn in
                guard isOn else { return ComebackReminder.refresh() }
                Task {
                    let granted = (try? await UNUserNotificationCenter.current()
                        .requestAuthorization(options: [.alert, .sound])) ?? false
                    denied = !granted
                    if !granted { on = false }
                    ComebackReminder.refresh()
                }
            }
            .task {
                let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                denied = on && status == .denied
            }
        if on {
            DatePicker("시간", selection: time, displayedComponents: .hourAndMinute)
        }
        if denied {
            Button("알림이 꺼져 있어요. 설정에서 켜 주세요.") {
                #if os(macOS)
                let settings = "x-apple.systempreferences:com.apple.Notifications-Settings.extension"
                #else
                let settings = UIApplication.openSettingsURLString
                #endif
                if let url = URL(string: settings) { openURL(url) }
            }
            .font(.body)
        }
    }

    private var time: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        } set: { date in
            let c = Calendar.current.dateComponents([.hour, .minute], from: date)
            minutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            ComebackReminder.refresh()
        }
    }
}
