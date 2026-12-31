import SwiftUI
import UIKit

// MARK: - Theme

/// 한달 디자인 토큰.
///
/// 방향: 흰 바탕, 노란 대표 색, 인쇄한 카드처럼 번짐 없는 꽉 찬 색. 오리는 마스코트로 몇 군데만. 깔끔하고 쓰기 편하되 우리만의 색을 쓴다 (사용자 요청 2026-12-26).
/// - 화면 바탕은 완전한 흰색, 묶음이 필요한 곳(설정·입력 창)만 옅은 회색 카드. 대표 색은 오리의 노란색.
/// - 회색과 글자색에는 누런 기를 섞지 않는다. 섞으면 흰 바탕까지 때 탄 것처럼 보인다 (사용자 지적 2026-12-26).
///   글자는 검정 대신 짙은 청회색, 나머지 색도 채도를 낮춘다 (사용자가 준 시안 v4.3, 2026-12-29).
/// - 노란색은 면(버튼, 달력의 고른 날)에만 쓰고 그 위 글자는 짙은 갈색이다. 흰 바탕의 글자·아이콘에는 노란색이
///   흐려서 `accentText`(갈색)를, 그래프 선·진행 막대·스위치에는 조금 진한 `accentStrong`을 쓴다.
/// - 큰 숫자는 굵고 숫자 폭 고정(`monospacedDigit`), 여백은 넉넉하게, 그림자는 떠 있는 요소에만 아주 옅게.
/// - 모든 색은 라이트/다크 모드에 맞춰 자동으로 바뀐다. 화면에서는 이 토큰(또는 시스템 시맨틱 색)만 쓰고
///   검정·흰색 글자를 직접 쓰지 않는다. (그림 카드 위의 흰 글자는 예외)
/// - 앱과 위젯이 함께 컴파일한다. `UIApplication.shared` 사용 금지.
enum Theme {

    // MARK: Brand & status

    /// 대표 색 (오리의 노랑): 큰 버튼, 머리글의 + 버튼처럼 꽉 찬 면. 위 글자는 `textOnAccent`.
    /// 달력의 오늘은 `today`, 고른 날은 `selectedDay` 를 쓴다
    static let accent: Color = .dynamic(light: "#FFE08A", dark: "#FFD969")
    /// 그래프 선·진행 막대·스위치·고른 테두리에 쓰는 조금 진한 노랑
    static let accentStrong: Color = .dynamic(light: "#F3BC42", dark: "#FFCB52")
    /// 흰 바탕 위의 글자·아이콘·누르는 글자에 쓰는 색 (흰 바탕 위 약 6:1)
    static let accentText: Color = .dynamic(light: "#7A5B16", dark: "#FFD969")
    /// 흰 아이콘이 올라가는 진한 면 (줄을 옆으로 밀면 나오는 버튼)
    static let accentDeep: Color = .dynamic(light: "#B27A0C", dark: "#B27A0C")
    /// 대표 색을 옅게 깐 불투명 배경 (고른 칩, 배지, 빈 화면 아이콘 원)
    static let accentSoft: Color = .dynamic(light: "#FFF3CC", dark: "#3A311A")
    /// 수입 금액 색. 들어오는 돈은 어느 화면에서나 빨간색이다 (고정 지출·수입 카드와 같은 색).
    /// 작은 글자로도 쓰므로 대비가 충분한 `dangerText` 와 같은 색을 쓴다.
    static let income: Color = dangerText
    /// 지출 금액 색 (= 기본 글자색)
    static let expense: Color = textPrimary
    /// 위험 (밀어서 지우기 버튼, 경고 아이콘). 가계부의 예산 초과는 `budgetOver`·`overText`, 공휴일은 `holiday`
    static let danger: Color = .dynamic(light: "#E5625A", dark: "#E76F67")
    static let dangerSoft: Color = .dynamic(light: "#FCEBE9", dark: "#3A1F1E")
    /// 주의 (보관·건너뛰기 버튼, 주의 아이콘, 위젯의 예산 85% 이상)
    static let warning: Color = Color(uiColor: .systemOrange)
    static let warningSoft: Color = .dynamic(light: "#FFF3E0", dark: "#3A2A14")
    /// 좋음 (지난달보다 덜 씀, 예산 여유)
    static let success: Color = .dynamic(light: "#03B26C", dark: "#2FD18A")
    static let successSoft: Color = .dynamic(light: "#E5F8EF", dark: "#13301F")

    /// 작은 글자(15pt 이하)로 쓰는 초록. 라이트 모드의 `success`는 흰 바탕에서 2.8:1 이라 문장에는 흐리다.
    /// 회색 카드와 옅은 초록 위에서도 4.5:1 이상. 아이콘·막대·큰 숫자는 `success`를 그대로 쓴다.
    ///
    ///     Text("지난달 이맘때보다 48,000원 덜 썼어요").foregroundStyle(Theme.successText)
    static let successText: Color = .dynamic(light: "#02804E", dark: "#2FD18A")
    /// 작은 글자로 쓰는 주황 ("벌써 예산의 82%를 썼어요"). 회색 카드와 옅은 주황 위에서도 4.5:1 이상.
    static let warningText: Color = .dynamic(light: "#A35F00", dark: "#FF9F0A")
    /// 작은 글자로 쓰는 빨강 (삭제 줄, 수입 금액). 흰 바탕 위 약 4.9:1, 회색 카드 위 4.5:1.
    /// `danger`(#E5625A)는 흰 바탕에서 3.4:1 이라 아이콘·막대·굵은 큰 숫자에만 쓴다.
    static let dangerText: Color = .dynamic(light: "#C9423D", dark: "#FF8079")

    // MARK: Surfaces

    /// 화면 바탕 (흰색)
    static let background: Color = .dynamic(light: "#FFFFFF", dark: "#111113")
    /// 달력 화면 바탕. 아이폰 기본 캘린더처럼 카드 없이 화면 끝까지 펼친다
    static let calendarBackground: Color = background
    /// 묶음 카드 바탕 (설정·입력 창). 흰 바탕에서 살짝 구분되는 옅은 회색
    static let card: Color = .dynamic(light: "#F6F7F9", dark: "#1C1C1E")
    /// 카드 안의 한 단계 올라온 면 (칩, 세그먼트 배경, 타일, 입력칸)
    static let elevated: Color = .dynamic(light: "#F0F2F5", dark: "#2A2A2D")
    /// 진행 막대·링의 바탕 트랙 (흰 바탕과 카드 위에서 모두 보이는 회색)
    static let track: Color = .dynamic(light: "#E8EBEF", dark: "#3A3A3D")
    /// 구분선 (hairline)
    static let separator: Color = .dynamic(light: "#E8EBEF", dark: "#343437")
    /// 세그먼트 컨트롤의 선택된 알약
    static let segmentPill: Color = .dynamic(light: "#FFFFFF", dark: "#55555A")
    /// 달 이름 알약(‹ 2026년 12월 ›). 흰 바탕 위에 옅은 그림자로 떠 보인다
    static let monthPill: Color = .dynamic(light: "#FFFFFF", dark: "#232326")
    static let monthPillShadow: Color = .dynamic(
        light: UIColor(red: 0.17, green: 0.20, blue: 0.25, alpha: 0.10),
        dark: UIColor(white: 0, alpha: 0.35)
    )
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

    static let textPrimary: Color = .dynamic(light: "#2C3440", dark: "#F2F4F7")
    /// 한 건씩의 지출 금액. 굵은 합계보다 한 걸음 물러나 보이게 조금 옅다 (`RecordAmountLabel`, 흰 바탕에서 8:1)
    static let recordAmount: Color = .dynamic(light: "#484F5A", dark: "#CDD2D9")
    static let textSecondary: Color = .dynamic(light: "#656F7D", dark: "#A9B0BA")
    /// 아주 옅은 글자 (자리표시·비활성·보조 기호). 회색 면(`elevated`) 위 작은 글자에는 쓰지 말고
    /// `textSecondary`를 쓴다 (라이트 모드에서 2.9:1 밖에 안 된다. 흰 바탕과 카드 위에서는 3:1 이상).
    static let textTertiary: Color = .dynamic(light: "#878F9A", dark: "#7B828D")
    /// 꽉 찬 강조색 위의 글자
    static let textOnAccent: Color = Color(hex: "#4B3D16")
    /// 빨강·초록처럼 진한 색 면 위의 글자
    static let textOnDeep: Color = .white

    // MARK: Calendar

    /// 토요일 숫자와 요일. 파랑은 쓰지 않는다 (사용자 요청 2026-12-31). 일요일은 `holiday`
    static let weekend: Color = .dynamic(light: "#818993", dark: "#8B929C")
    /// 일요일과 공휴일의 숫자, 공휴일 이름 (이름은 작은 글자라 흰 바탕에서 4.5:1 이상)
    static let holiday: Color = .dynamic(light: "#B75A57", dark: "#F08F88")
    /// 오늘 동그라미. 그 위 숫자는 `textOnToday`
    static let today: Color = .dynamic(light: "#E56B62", dark: "#E47168")
    static let textOnToday: Color = .white
    /// 고른 날 동그라미. 그 위 숫자는 `textOnSelectedDay`
    static let selectedDay: Color = .dynamic(light: "#FFE394", dark: "#5A4A1E")
    static let textOnSelectedDay: Color = .dynamic(light: "#4B3D16", dark: "#FFE9AE")

    /// 요일(1 = 일 … 7 = 토)과 공휴일 여부에 맞는 날짜 글자색
    static func dayNumberColor(weekday: Int, isHoliday: Bool) -> Color {
        if isHoliday || weekday == 1 { return holiday }
        return weekday == 7 ? weekend : textPrimary
    }

    /// 달력 맨 위 요일 글자색: 일요일은 옅은 빨강, 나머지는 회색 (토요일은 조금 더 옅다)
    static func weekdayLabelColor(_ weekday: Int) -> Color {
        if weekday == 1 { return holiday }
        return weekday == 7 ? weekend : textSecondary
    }

    // MARK: Ledger bars & lines

    /// 예산 막대에서 쓴 만큼
    static let budgetBar: Color = .dynamic(light: "#F6D578", dark: "#E9C25E")
    /// 예산 막대에서 100%를 넘긴 만큼. 수입의 빨강과 헷갈리지 않게 주황이다 (사용자 요청 2026-12-31)
    static let budgetOver: Color = .dynamic(light: "#F0A15A", dark: "#E39A52")
    /// "133,390원 초과" 글자. 옅은 주황(`overSoft`) 위의 작은 글자로도 쓰므로 4.5:1 이상
    static let overText: Color = .dynamic(light: "#AD5600", dark: "#FFB066")
    /// "116.7% 사용" 알약의 바탕
    static let overSoft: Color = .dynamic(light: "#FFF1E0", dark: "#3A2A14")
    /// 위젯처럼 멀리서 보는 곳의 예산 초과 (링, 큰 숫자)
    static let overStrong: Color = .dynamic(light: "#DD6E1E", dark: "#F59A4A")
    /// 결제수단별 지출 막대와 할부 회차. 예산 막대와 같은 노랑
    static let barFill: Color = .dynamic(light: "#F4CF6C", dark: "#D9B355")
    static let barTrack: Color = .dynamic(light: "#EFF0F2", dark: "#333438")
    /// 누적 지출: 이번 달 선(노랑), 지난달 점선, 예산을 넘은 구간(주황)
    static let flowLine: Color = .dynamic(light: "#E5AE38", dark: "#FFCB52")
    static let flowLast: Color = .dynamic(light: "#C0C5CC", dark: "#62666E")
    static let flowOver: Color = .dynamic(light: "#E27A2B", dark: "#F59A4A")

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
    static let rowHeight: CGFloat = 54
    /// 목록 줄 앞의 아이콘 자리. 사용자가 만든 그림에서 쟀다 (40 → 36 → 30, 2026-12-31).
    /// 가게 로고는 이 안에서 조금 더 작다 (`LedgerIcon.logoShare`)
    static let rowIconSize: CGFloat = 30
    /// 흰 바탕에 상자 없이 펼치는 화면(가계부)에서 구역 사이 간격
    static let sectionSpacing: CGFloat = 36
    /// TransactionRow 의 글자가 시작하는 위치 (아이콘 30 + 간격 12).
    /// 행 사이 구분선을 글자 시작에 맞출 때: `InsetHairline(leadingInset: Theme.rowTextInset)`
    static let rowTextInset: CGFloat = rowIconSize + 12
    /// 위젯 안쪽 여백 (시스템 기본 여백을 쓰지 않을 때)
    static let widgetPadding: CGFloat = 16

    // MARK: Typography (SF Pro, Dynamic Type 대응 텍스트 스타일)

    // 금액은 두 크기만 쓴다. 더한 금액은 18, 한 건은 15. 어느 화면에서나 같다
    // ("숫자의 크기를 좀 많이 줄이고 너무 커", 사용자가 만든 그림에서 쟀다, 2026-12-31).

    /// 화면의 큰 금액: 수입·지출, 예산, 카드·카테고리 창의 합계 (AmountText(size:)에 넘긴다)
    static let heroAmountSize: CGFloat = 18
    /// 날짜와 구역의 합계 (제목 줄 오른쪽 끝). 옆의 날짜(16)보다 한 단계 크고, 한 건씩(15)과 한눈에 구별된다
    /// (사용자가 만든 수정안, 2026-12-31. 화면 맨 위 금액보다 커지지는 않게 한다)
    static let sectionAmountSize: CGFloat = 18
    /// 목록 한 줄의 금액
    static let rowAmountSize: CGFloat = 15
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
