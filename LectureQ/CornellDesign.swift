//
//  CornellDesign.swift
//  LectureQ
//
//  새 디자인 "코넬 노트 한 장"의 스위치 · 색 · 함께 쓰는 조각.
//  설정 ▸ 앞으로 만들 기능 ▸ 새 디자인 미리 써 보기(`design.new`)를 켠 iPhone 과 Mac 에서 보인다.
//  iPhone 은 한 칸짜리 한 장(→ CornellNoteView.swift), Mac 은 단서 칸과 메모 칸이 나란한 한 장(→ CornellMacView.swift).
//  꺼져 있으면(기본) 화면도 색도 지금 그대로다 (→ ContentView.rootLayout).
//
//  짜임: 왼쪽 좁은 칸(시각 · 질문 표시) | 하늘색 세로줄 | 오른쪽 내용. 보기는 노트 · 복습 둘.
//  데이터는 그대로다. "답 적고 풀기"는 isResolved 와 isLearned 를 함께 켜고, 복습의 "빼기"는 isLearned 만 끈다.
//

import SwiftUI
#if os(iOS)
import UIKit
#endif

enum CornellDesign {
    /// 새 짜임을 맞춘 기기인가. 지금은 iPhone 과 Mac 이다.
    /// iPad · Vision Pro 는 스위치를 켜도 지금 화면이 나오고, 스위치 줄도 보이지 않는다 (→ LectureQRoadmap).
    static var isSupported: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #elseif os(macOS)
        true
        #else
        false
        #endif
    }
}

#if os(iOS) || os(macOS)

/// 색 (Assets.xcassets 의 Cornell*.colorset: 라이트 · 다크 · 고대비 네 모양).
/// 주황은 아직 못 푼 질문, 초록은 내 말로 풀어 배운 점. 나머지는 흰 종이에 먹색 글자.
enum CornellPalette {
    static let paper = Color("CornellPaper")
    static let ink = Color("CornellInk")
    /// 보조 글자 (시각 · 작은 설명)
    static let sub = Color("CornellSub")
    /// 줄 사이 가로줄
    static let line = Color("CornellLine")
    /// 여백 줄: 왼쪽 칸과 내용을 가르는 하늘색 세로줄. 글자에는 쓰지 않는다.
    static let rule = Color("CornellRule")
    /// 못 푼 주황: 물음표 표시 · "질문 적기"
    static let unsolved = Color("CornellUnsolved")
    /// 주황을 글자로 쓸 때
    static let unsolvedText = Color("CornellUnsolvedText")
    /// 배운 초록: 풀린 표시 · 답 옆 줄 · "답 적고 풀기"
    static let learned = Color("CornellLearned")
    /// 주황 · 초록 바탕 위의 글자와 기호
    static let onMark = Color("CornellOnMark")
}

enum CornellMetrics {
    /// 왼쪽 칸 너비. 글씨를 키우면 시각이 들어갈 만큼만 함께 넓어진다.
    static func gutter(_ scale: CGFloat) -> CGFloat { min(84, max(52, 40 * scale)) }
    static let corner: CGFloat = 6
}

enum CornellTab: Hashable {
    case note, review
}

/// 질문 표시: 못 푼 질문은 주황 물음표, 푼 질문은 초록 체크. 색 없이도 모양으로 구별된다.
struct CornellMark: View {
    let resolved: Bool
    var size: CGFloat = 15

    var body: some View {
        Image(systemName: resolved ? "checkmark.circle.fill" : "questionmark.circle.fill")
            .symbolRenderingMode(.palette)
            .foregroundStyle(CornellPalette.onMark, resolved ? CornellPalette.learned : CornellPalette.unsolved)
            .scaledFont(size)
            .accessibilityHidden(true)
    }
}

/// 내가 적은 답: 초록 줄 옆에 선다.
struct CornellAnswer: View {
    let text: String
    var lineLimit: Int? = nil

    var body: some View {
        Text(text)
            .scaledFont(12)
            .foregroundStyle(CornellPalette.ink)
            .multilineTextAlignment(.leading)
            .lineLimit(lineLimit)
            .padding(.leading, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                Rectangle().fill(CornellPalette.learned).frame(width: 2)
            }
    }
}

/// 꽉 찬 단추 (주황 "질문 적기" · 초록 "답 적고 풀기"). 그림자 없이 색과 모서리만.
struct CornellFilledButtonStyle: ButtonStyle {
    let fill: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaledFont(13, weight: .bold)
            .foregroundStyle(CornellPalette.onMark)
            .multilineTextAlignment(.center)
            .padding(.vertical, 13)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(fill, in: RoundedRectangle(cornerRadius: CornellMetrics.corner))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Rectangle())
    }
}

/// 테두리 단추 ("메모" · "못 푼 질문으로 되돌리기").
struct CornellOutlineButtonStyle: ButtonStyle {
    var fillsWidth = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaledFont(13, weight: .bold)
            .foregroundStyle(CornellPalette.ink)
            .multilineTextAlignment(.center)
            .padding(.vertical, 13)
            .padding(.horizontal, 22)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: 48)
            .background(CornellPalette.paper, in: RoundedRectangle(cornerRadius: CornellMetrics.corner))
            .overlay(RoundedRectangle(cornerRadius: CornellMetrics.corner)
                .strokeBorder(CornellPalette.ink, lineWidth: 1.5))
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Rectangle())
    }
}

#endif
