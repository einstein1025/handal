import SwiftUI

/// 날짜 숫자와 그 뒤의 동그라미. 달력 탭의 세 가지 보기와 구독 달력이 함께 쓴다.
/// 오늘은 산호색 동그라미에 흰 숫자, 고른 날은 옅은 노란 동그라미, 오늘을 고르면 산호색에 얇은 노란 테
/// (사용자가 준 시안 v4.3, 2026-12-29). 고르는 순간 동그라미가 작게 시작해 톡 커진다.
///
///     CalDayBadge(day: 22, isToday: false, isSelected: true, numberColor: Theme.textPrimary,
///                 fontSize: 15, height: 22, diameter: 26)
struct CalDayBadge: View {
    private let day: Int
    private let isToday: Bool
    private let isSelected: Bool
    private let numberColor: Color
    private let fontSize: CGFloat
    private let weight: Font.Weight
    private let height: CGFloat
    private let diameter: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - numberColor: 오늘도 고른 날도 아닐 때의 숫자 색 (주말·공휴일)
    ///   - weight: 오늘도 고른 날도 아닐 때의 굵기
    ///   - height: 숫자 줄 높이. 동그라미가 더 커도 자리는 이만큼만 차지한다
    ///   - diameter: 동그라미 지름
    init(
        day: Int,
        isToday: Bool,
        isSelected: Bool,
        numberColor: Color,
        fontSize: CGFloat,
        weight: Font.Weight = .semibold,
        height: CGFloat,
        diameter: CGFloat
    ) {
        self.day = day
        self.isToday = isToday
        self.isSelected = isSelected
        self.numberColor = numberColor
        self.fontSize = fontSize
        self.weight = weight
        self.height = height
        self.diameter = diameter
    }

    var body: some View {
        Text(verbatim: String(day))
            .font(.system(size: fontSize, weight: isToday || isSelected ? .bold : weight))
            .monospacedDigit()
            .foregroundStyle(textColor)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(width: diameter, height: height)
            .background {
                circles
            }
            .animation(reduceMotion ? Theme.quick : Motion.bounce, value: isSelected)
    }

    private var textColor: Color {
        if isToday { return Theme.textOnToday }
        return isSelected ? Theme.textOnSelectedDay : numberColor
    }

    private var circles: some View {
        ZStack {
            if isToday {
                Circle()
                    .fill(Theme.today)
                    .frame(width: diameter, height: diameter)
            }
            if isSelected {
                selectedMark
                    .transition(markTransition)
            }
        }
        .frame(width: diameter, height: diameter)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var selectedMark: some View {
        if isToday {
            Circle()
                .strokeBorder(Theme.accent, lineWidth: 1.5)
                .frame(width: diameter + 1, height: diameter + 1)
        } else {
            Circle()
                .fill(Theme.selectedDay)
                .frame(width: diameter, height: diameter)
        }
    }

    private var markTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .scale(scale: 0.6).combined(with: .opacity),
            removal: .opacity
        )
    }
}
