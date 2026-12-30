import SwiftUI
import LeeoKit

/// 앱 메뉴 ▸ 설정… (⌘,) 창.
/// 피드백 보내기 · 보낸 피드백 · 리뷰 남기기 · 개인정보/지원 링크 · 버전은 LeeoSupportSection 이 둔다.
struct SettingsView: View {
    private static let subscriptionsURL = URL(string: "https://apps.apple.com/account/subscriptions")!

    // 요금제 (→ Purchases.swift, PaywallView.swift)
    @State private var purchases = PurchaseManager.shared
    @State private var showingPaywall = false
    /// 페이월을 평생으로 골라 둔 채 여는가 ('평생으로 바꾸기').
    @State private var paywallTerm: PlanTerm = .yearly
    /// 구독을 평생으로 바꾸는 시트 (→ LeeoGraduationOfferView).
    @State private var showingGraduation = false
    @State private var restoreMessage: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                planSection

                // 정한 시간에 답을 못 찾은 질문 — 무료 (→ ComebackReminder.swift)
                Section {
                    ComebackReminderRows(title: "풀지 못한 질문 알림")
                }

                Section("지원") {
                    LeeoSupportSection<LectureQSpec>()
                }

                Section {
                    NavigationLink(LeeoRoadmapText.entry) { RoadmapScreen() }
                    LeeoShareAppLink<LectureQSpec>()
                }
            }
            .formStyle(.grouped)
            // 피사계 심도: 요금제 · 졸업 제안이 뜬 동안 설정이 뒤로 물러난다.
            .leeoDepth(showingPaywall || showingGraduation)
            #if !os(macOS)
            .navigationTitle("설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { dismiss() }
                }
            }
            #endif
        }
        .macFrame(width: 480, height: 600)
        .sheet(isPresented: $showingPaywall) {
            PaywallView(initialTerm: paywallTerm)
                .appLocale()
        }
        .sheet(isPresented: $showingGraduation) {
            LeeoGraduationOfferView(graduate: purchases.graduateProduct) {
                await purchases.refresh()
            }
            .appLocale()
        }
    }

    /// 요금제와 응원: 지금 쓰는 칸 · 요금제 보기 · 구독 관리 · 평생으로 바꾸기, 내 회원 카드 · 응원 · 선물, 구매 복원.
    private var planSection: some View {
        Section {
            // 산 사람은 눌러서 내 회원 카드로 들어간다
            LeeoPlanLink<LectureQSpec>(purchases.tier.plan) {
                LabeledContent("지금 쓰는 칸", value: purchases.tier.title)
            } plans: {
                PaywallView().appLocale()
            }
            if purchases.isEarlyUser {
                Text("처음부터 함께해 주셔서 Pro를 그대로 드려요.")
                    .foregroundStyle(.secondary)
            }
            if purchases.tier < .pro {
                Button("요금제 보기") { openPaywall(.yearly) }
            }
            if purchases.subscription != nil {
                Link(LeeoLadderText.manageSubscription, destination: Self.subscriptionsURL)
            }
            // 평생이 아닌 사람에게 늘 선다. 구독 중이면 졸업가로, 아니면 평생을 골라 둔 요금제로.
            if !purchases.ownsLifetimePro, !purchases.ownsPlusLifetime {
                Button(LeeoLadderText.switchToLifetimeEntry) {
                    if purchases.subscription != nil, purchases.graduateProduct != nil {
                        showingGraduation = true
                    } else {
                        openPaywall(.lifetime)
                    }
                }
            }
            LeeoTipJarLink<LectureQSpec>(tipJar: PurchaseManager.shared.tipJar)
            if let first = PurchaseManager.shared.store.gifts.first, let last = PurchaseManager.shared.store.gifts.last {
                GiftLink(first: first, last: last, gifts: PurchaseManager.shared.store.gifts)
            }
            Button("구매 복원") {
                Task {
                    restoreMessage = nil
                    await purchases.restore()
                    if purchases.tier == .free { restoreMessage = purchases.failureMessage }
                }
            }
            .disabled(purchases.isWorking)
            if let restoreMessage {
                Text(restoreMessage)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text(LeeoTipText.planSection)
        }
    }

    private func openPaywall(_ term: PlanTerm) {
        paywallTerm = term
        showingPaywall = true
    }
}

// MARK: - 선물하기

/// 설정 ▸ 선물하기. 들어가면 칸 · 기간(Plus · Pro 1개월 · 1년)을 고르고 선물하는 한 화면이다(LeeoKit `LeeoGiftPickerView`).
/// ⚠️ 상품이 App Store 에서 와야 줄이 선다(`isAvailable`). 이미 보냈거나 결제만 되고 코드를 못 받은 선물이 있으면 늘 선다.
/// ⚠️ 선물 엔진은 따로 지켜본다 — 상품은 앱이 뜬 뒤에 온다. 적힌 순서대로 불러오므로 마지막이 오면 다 온 것이다.
/// ⚠️ 선물 화면 문구는 LeeoKit 카탈로그(`LeeoGiftText`)에 있다. 설정 줄 "선물하기" 만 앱 카탈로그에 있다.
private struct GiftLink: View {
    @ObservedObject var first: LeeoGiftStore
    @ObservedObject var last: LeeoGiftStore
    let gifts: [LeeoGiftStore]
    @State private var showSupport = false

    private var senders: [LeeoGiftStore] {
        gifts.filter { $0.isAvailable || $0.pendingCount > 0 || !$0.sentGifts.isEmpty }
    }

    var body: some View {
        let senders = self.senders
        if !senders.isEmpty {
            NavigationLink {
                LeeoGiftPickerView<LectureQSpec>(gifts: senders, showsRedeemLink: false,
                                                 onContactSupport: { showSupport = true })
                    .sheet(isPresented: $showSupport) {
                        NavigationStack {
                            LeeoFeedbackView<LectureQSpec>(initialType: .bug,
                                                           extraInfo: gifts.flatMap(\.supportLines),
                                                           initialCategory: .purchase)
                        }
                    }
            } label: {
                Label("선물하기", systemImage: "gift")
            }
        }
    }
}
