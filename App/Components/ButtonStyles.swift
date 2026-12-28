import SwiftUI

// MARK: - SoftPressButtonStyle

/// 누르면 살짝 작아지고 옅어졌다가, 손을 떼면 튕기며 돌아오는 버튼 스타일.
/// 카드 전체, 칩, 작은 링크처럼 "덩어리"를 누르는 버튼에 쓴다. 라벨의 빈 공간까지 눌리도록
/// `contentShape(Rectangle())`를 준다. 카드 안의 목록 행에는 `RowPressButtonStyle`이 더 자연스럽다.
/// 아이폰의 "동작 줄이기"를 켜면 작아지지 않고 옅어지기만 한다.
///
///     Button { openBudget() } label: { BudgetCard(...) }
///         .buttonStyle(SoftPressButtonStyle())
struct SoftPressButtonStyle: ButtonStyle {
    /// 눌렀을 때 크기 비율
    var scale: CGFloat = 0.95

    func makeBody(configuration: Configuration) -> some View {
        SoftPressButtonBody(configuration: configuration, scale: scale)
    }
}

private struct SoftPressButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let scale: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(configuration.isPressed ? Motion.press : Motion.bounce, value: configuration.isPressed)
    }
}

// MARK: - RowPressButtonStyle

/// 목록 행을 누르면 행 뒤에 옅은 회색 둥근 면이 깔리는 버튼 스타일 (iOS 목록·토스 내역 느낌).
/// 행 크기는 그대로이고, 회색 면만 좌우로 `horizontalBleed`만큼 넓게 그려서 글자에 붙지 않는다.
/// 카드 안쪽 여백(20)보다 작은 값을 쓰면 카드 밖으로 넘치지 않는다.
///
///     ForEach(entries) { entry in
///         Button { edit(entry) } label: {
///             TransactionRow(entry: entry, category: …, paymentMethod: …)
///         }
///         .buttonStyle(RowPressButtonStyle())
///     }
struct RowPressButtonStyle: ButtonStyle {
    /// 눌림 면이 행보다 좌우로 더 나가는 길이
    var horizontalBleed: CGFloat = 10
    /// 눌림 면 색 (회색 면 위의 행이면 `Theme.track` 처럼 한 단계 진한 색)
    var pressedFill: Color = Theme.elevated

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(pressedFill)
                    .padding(.horizontal, -horizontalBleed)
                    .opacity(configuration.isPressed ? 1 : 0)
            }
            .animation(.easeOut(duration: configuration.isPressed ? 0.08 : 0.3), value: configuration.isPressed)
    }
}

// MARK: - FilledActionButtonStyle

/// 꽉 찬 큰 버튼 (하단 "저장", "완료", "시작하기"). 높이 50(글자가 커지면 같이 커진다), 모서리 16,
/// 가로로 꽉 찬다. `.disabled(true)`면 회색으로 보인다 (금액을 입력하기 전의 저장 버튼 등).
/// 위험한 동작은 `tint: Theme.danger`.
///
///     Button("저장") { save() }
///         .buttonStyle(FilledActionButtonStyle())
///         .disabled(amount == 0)
///
///     Button("나중에 할게요") { skip() }
///         .buttonStyle(FilledActionButtonStyle(isProminent: false))
struct FilledActionButtonStyle: ButtonStyle {
    /// 버튼 색. nil 이면 대표 색(노랑 바탕 + 짙은 글자)
    var tint: Color? = nil
    /// true: 색으로 꽉 찬 버튼. false: 옅은 색 배경 + 색 글자 (보조 버튼)
    var isProminent: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        FilledActionButtonBody(configuration: configuration, tint: tint, isProminent: isProminent)
    }
}

private struct FilledActionButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let tint: Color?
    let isProminent: Bool

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.Radius.button, style: .continuous)
    }

    /// 꽉 찬 버튼은 못 누를 때 회색 바탕 + 회색 글자. 통째로 옅게 하면 흰 글자가 묻혀 읽히지 않는다
    private var textColor: Color {
        guard isProminent else { return tint ?? Theme.textPrimary }
        guard isEnabled else { return Theme.textTertiary }
        return tint == nil ? Theme.textOnAccent : Theme.textOnDeep
    }

    /// 흰 화면과 회색 화면 어느 쪽에 놓여도 버튼 모양이 보이는 색
    private var fillColor: Color {
        guard isProminent else { return tint?.opacity(0.12) ?? Theme.elevated }
        return isEnabled ? (tint ?? Theme.accent) : Theme.textTertiary.opacity(0.22)
    }

    var body: some View {
        configuration.label
            .font(.headline)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(textColor)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(fillColor, in: shape)
            .contentShape(shape)
            .opacity(isEnabled || isProminent ? 1 : 0.38)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(configuration.isPressed ? Motion.press : Motion.bounce, value: configuration.isPressed)
            .animation(.snappy(duration: 0.2), value: isEnabled)
    }
}
