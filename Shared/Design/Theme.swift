import SwiftUI
import UIKit

// MARK: - Theme

/// 한달 디자인 토큰.
///
/// 방향: iOS 기본 감성 + 토스처럼 깔끔하게.
/// - 연회색 바탕 위에 흰 카드(모서리 22, continuous), 강조색은 파란색 하나.
/// - 큰 숫자는 굵고 숫자 폭 고정(`monospacedDigit`), 여백은 넉넉하게, 그림자는 떠 있는 요소에만 아주 옅게.
/// - 모든 색은 라이트/다크 모드에 맞춰 자동으로 바뀐다. 화면에서는 이 토큰(또는 시스템 시맨틱 색)만 쓰고
///   검정·흰색 글자를 직접 쓰지 않는다. (꽉 찬 강조색 위의 흰 글자는 예외)
/// - 앱과 위젯이 함께 컴파일한다. `UIApplication.shared` 사용 금지.
enum Theme {

    // MARK: Brand & status

    /// 강조색: 버튼, 선택 상태, 토요일, 오늘 표시
    static let accent: Color = .dynamic(light: "#3182F6", dark: "#4B91F7")
    /// 강조색을 옅게 깐 불투명 배경 (선택된 칩, 배지, 빈 화면 아이콘 원)
    static let accentSoft: Color = .dynamic(light: "#E8F3FF", dark: "#1B2B44")
    /// 수입 금액 색. 들어오는 돈은 어느 화면에서나 빨간색이다 (고정 지출·수입 카드와 같은 색).
    /// 작은 글자로도 쓰므로 대비가 충분한 `dangerText` 와 같은 색을 쓴다.
    static let income: Color = dangerText
    /// 지출 금액 색 (= 기본 글자색)
    static let expense: Color = textPrimary
    /// 위험·초과·일요일/공휴일
    static let danger: Color = .dynamic(light: "#F04452", dark: "#FF6B76")
    static let dangerSoft: Color = .dynamic(light: "#FFEEEF", dark: "#3A1E22")
    /// 주의 (예산 85% 이상 등)
    static let warning: Color = Color(uiColor: .systemOrange)
    static let warningSoft: Color = .dynamic(light: "#FFF3E0", dark: "#3A2A14")
    /// 좋음 (지난달보다 덜 씀, 예산 여유)
    static let success: Color = .dynamic(light: "#03B26C", dark: "#2FD18A")
    static let successSoft: Color = .dynamic(light: "#E5F8EF", dark: "#13301F")

    /// 작은 글자(15pt 이하)로 쓰는 초록. 라이트 모드의 `success`는 흰 바탕에서 2.8:1 이라 문장에는 흐리다.
    /// 흰 카드 위 4.5:1 이상. 아이콘·막대·큰 숫자는 `success`를 그대로 쓴다.
    ///
    ///     Text("지난달 이맘때보다 48,000원 덜 썼어요").foregroundStyle(Theme.successText)
    static let successText: Color = .dynamic(light: "#028752", dark: "#2FD18A")
    /// 작은 글자로 쓰는 주황 ("벌써 예산의 82%를 썼어요"). 흰 카드 위 4.5:1 이상.
    static let warningText: Color = .dynamic(light: "#AD6500", dark: "#FF9F0A")
    /// 작은 글자로 쓰는 빨강 ("예산을 32,000원 넘었어요"). 흰 카드 위 약 5:1, 회색 바탕 위 4.5:1 이상.
    /// `danger`(#F04452)는 흰 바탕에서 3.7:1 이라 아이콘·막대·굵은 큰 숫자에만 쓴다.
    static let dangerText: Color = .dynamic(light: "#D42536", dark: "#FF6B76")

    // MARK: Surfaces

    /// 화면 바탕 (grouped canvas)
    static let background: Color = .dynamic(light: "#F2F4F6", dark: "#000000")
    /// 달력 화면 바탕. 아이폰 기본 캘린더처럼 카드 없이 화면 끝까지 펼친다 (밝게: 흰색, 어둡게: 검정)
    static let calendarBackground: Color = .dynamic(light: "#FFFFFF", dark: "#000000")
    /// 카드 바탕
    static let card: Color = .dynamic(light: "#FFFFFF", dark: "#1C1C1E")
    /// 카드 안의 한 단계 올라온 면 (칩, 세그먼트 배경, 타일, 입력칸)
    static let elevated: Color = .dynamic(light: "#F2F4F6", dark: "#2C2C2E")
    /// 진행 막대·링의 바탕 트랙 (카드 위에서 잘 보이는 회색)
    static let track: Color = .dynamic(light: "#E9ECEF", dark: "#3A3A3C")
    /// 구분선 (hairline)
    static let separator: Color = .dynamic(light: "#E5E8EB", dark: "#38383A")
    /// 세그먼트 컨트롤의 선택된 알약
    static let segmentPill: Color = .dynamic(light: "#FFFFFF", dark: "#545458")
    /// 위젯 바탕 (`.containerBackground(for: .widget) { Theme.widgetBackground }`)
    static let widgetBackground: Color = .dynamic(light: "#FFFFFF", dark: "#1C1C1E")
    /// 떠 있는 표면(머티리얼)의 머리카락 테두리
    static let floatingStroke: Color = .dynamic(
        light: UIColor(white: 0, alpha: 0.06),
        dark: UIColor(white: 1, alpha: 0.12)
    )
    /// 떠 있는 표면의 아주 옅은 그림자
    static let floatingShadow: Color = Color.black.opacity(0.10)
    /// 시트·잠금 화면 뒤를 덮는 반투명 막
    static let scrim: Color = Color.black.opacity(0.35)

    /// 같은 값의 다른 이름 (읽기 편한 쪽을 쓰면 된다)
    static let cardBackground: Color = card
    static let secondaryFill: Color = elevated
    static let hairline: Color = separator

    // MARK: Text

    static let textPrimary: Color = .dynamic(light: "#191F28", dark: "#F2F3F5")
    static let textSecondary: Color = .dynamic(light: "#6B7684", dark: "#A0A6B1")
    /// 아주 옅은 글자 (자리표시·비활성·보조 기호). 회색 면(`elevated`) 위 작은 글자에는 쓰지 말고
    /// `textSecondary`를 쓴다 (라이트 모드에서 2.8:1 밖에 안 된다).
    static let textTertiary: Color = .dynamic(light: "#8B95A1", dark: "#6E7480")
    /// 꽉 찬 강조색 위의 글자
    static let textOnAccent: Color = .white

    // MARK: Calendar

    static let sunday: Color = danger
    static let saturday: Color = accent
    static let holiday: Color = danger
    static let today: Color = accent

    /// 요일(1 = 일 … 7 = 토)과 공휴일 여부에 맞는 날짜 글자색
    static func dayNumberColor(weekday: Int, isHoliday: Bool) -> Color {
        if isHoliday || weekday == 1 { return sunday }
        if weekday == 7 { return saturday }
        return textPrimary
    }

    // MARK: Radius

    /// 카드 모서리
    static let cardRadius: CGFloat = 22
    /// 카드 안 요소(타일, 입력칸, 버튼) 모서리
    static let innerRadius: CGFloat = 14
    /// 작은 요소 모서리
    static let smallRadius: CGFloat = 8

    enum Radius {
        static let card: CGFloat = 22
        static let inner: CGFloat = 14
        static let small: CGFloat = 8
        /// 큰 버튼 (저장, 완료)
        static let button: CGFloat = 16
    }

    // MARK: Spacing (4 / 8 / 12 / 16 / 20 / 24 / 32)

    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let s: CGFloat = 12
        static let m: CGFloat = 16
        static let l: CGFloat = 20
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    /// 카드 안쪽 여백
    static let cardPadding: CGFloat = 20
    /// 화면 좌우 여백
    static let screenPadding: CGFloat = 16
    /// 카드 사이 간격
    static let cardSpacing: CGFloat = 12
    /// 목록 한 줄 최소 높이
    static let rowHeight: CGFloat = 60
    /// TransactionRow 의 글자가 시작하는 위치 (아이콘 40 + 간격 12).
    /// 행 사이 구분선을 글자 시작에 맞출 때: `InsetHairline(leadingInset: Theme.rowTextInset)`
    static let rowTextInset: CGFloat = 52
    /// 위젯 안쪽 여백 (시스템 기본 여백을 쓰지 않을 때)
    static let widgetPadding: CGFloat = 16

    // MARK: Typography (SF Pro, Dynamic Type 대응 텍스트 스타일)

    /// 히어로 금액 크기 (AmountText(size:)에 넘긴다)
    /// 화면에서 가장 큰 금액이지만 너무 크지 않게 둔다 (32 → 28, 사용자 요청 2026-12-23)
    static let heroAmountSize: CGFloat = 28
    /// 화면 큰 제목 (34 bold)
    static let largeTitleFont: Font = .largeTitle.weight(.bold)
    /// 카드 제목 (17 semibold)
    static let cardTitleFont: Font = .headline
    /// 본문 (16)
    static let bodyFont: Font = .callout
    /// 보조 본문 (15)
    static let subheadlineFont: Font = .subheadline
    /// 설명 (13)
    static let captionFont: Font = .footnote
    /// 작은 설명 (12)
    static let smallCaptionFont: Font = .caption

    /// 숫자용 고정 크기 글꼴 (숫자 폭 고정). 크기가 Dynamic Type 에 따라 바뀌어야 하면 AmountText 를 쓴다.
    static func amountFont(size: CGFloat, weight: Font.Weight = .bold) -> Font {
        Font.system(size: size, weight: weight).monospacedDigit()
    }

    // MARK: Motion

    /// 기본 전환 (탭, 선택, 달 이동)
    static let snappy: Animation = .snappy
    /// 부드러운 값 변화 (진행 막대, 링)
    static let smooth: Animation = .smooth
    /// 아주 짧은 반응 (칩 선택, 누름)
    static let quick: Animation = .snappy(duration: 0.25)
}

// MARK: - Color helpers

extension Color {
    /// "#3182F6", "3182F6" 또는 투명도까지 "#3182F629"(RRGGBBAA) 형식.
    /// 형식이 잘못되면 회색을 돌려준다.
    init(hex: String) {
        let c = themeHexComponents(hex)
        self.init(.sRGB, red: c.red, green: c.green, blue: c.blue, opacity: c.alpha)
    }

    /// 라이트/다크 모드에 따라 바뀌는 색 (hex 문자열, RRGGBB 또는 RRGGBBAA)
    static func dynamic(light: String, dark: String) -> Color {
        dynamic(light: UIColor(themeHex: light), dark: UIColor(themeHex: dark))
    }

    /// 라이트/다크 모드에 따라 바뀌는 색
    static func dynamic(light: UIColor, dark: UIColor) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        })
    }
}

fileprivate extension UIColor {
    convenience init(themeHex hex: String) {
        let c = themeHexComponents(hex)
        self.init(red: CGFloat(c.red), green: CGFloat(c.green), blue: CGFloat(c.blue), alpha: CGFloat(c.alpha))
    }
}

/// hex 문자열 → 0...1 범위의 RGBA
fileprivate func themeHexComponents(_ hex: String) -> (red: Double, green: Double, blue: Double, alpha: Double) {
    var cleaned = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    if cleaned.hasPrefix("#") {
        cleaned.removeFirst()
    }
    let fallback: (red: Double, green: Double, blue: Double, alpha: Double) = (0.55, 0.58, 0.63, 1)
    guard let value = UInt64(cleaned, radix: 16) else { return fallback }
    switch cleaned.count {
    case 6:
        return (
            red: Double((value >> 16) & 0xFF) / 255.0,
            green: Double((value >> 8) & 0xFF) / 255.0,
            blue: Double(value & 0xFF) / 255.0,
            alpha: 1
        )
    case 8:
        return (
            red: Double((value >> 24) & 0xFF) / 255.0,
            green: Double((value >> 16) & 0xFF) / 255.0,
            blue: Double((value >> 8) & 0xFF) / 255.0,
            alpha: Double(value & 0xFF) / 255.0
        )
    default:
        return fallback
    }
}
