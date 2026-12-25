import SwiftUI

/// 선택할 수 있는 캡슐 칩 (필터 "전체 / 지출 / 수입", 할부 개월, 금액 빠른 입력, 결제수단).
///
/// - 선택 안 됨: 회색 면 + 기본 글자색. 선택됨: 옅은 tint 면 + tint 글자 + tint 테두리.
/// - 보이는 높이 36pt, 누르는 영역은 위아래로 4pt 씩 더 넓다. 글자는 줄바꿈되지 않는다.
/// - 선택될 때 가벼운 햅틱.
///
///     ChipButton("지출", isSelected: filter == .expense) { filter = .expense }
///     ChipButton("+1만", systemImage: nil) { amount += 10_000 }
///     ChipButton(method.name, isSelected: selectedID == method.id) {
///         PaymentMethodIcon(method: method, size: 22)
///     } action: {
///         selectedID = method.id
///     }
struct ChipButton<Leading: View>: View {
    private let title: String
    private let systemImage: String?
    private let isSelected: Bool
    /// nil 이면 대표 색으로 꽉 채운다 (노랑 + 짙은 글자). 색을 주면 옅은 바탕 + 테두리
    private let tint: Color?
    private let leading: Leading
    private let action: () -> Void

    /// 글자 앞에 원하는 뷰(결제수단 아이콘 등)를 넣는 버전
    init(
        _ title: String,
        isSelected: Bool = false,
        tint: Color? = nil,
        @ViewBuilder leading: () -> Leading,
        action: @escaping () -> Void
    ) {
        self.init(storedTitle: title, systemImage: nil, isSelected: isSelected, tint: tint, leading: leading(), action: action)
    }

    private init(storedTitle: String, systemImage: String?, isSelected: Bool, tint: Color?, leading: Leading, action: @escaping () -> Void) {
        self.title = storedTitle
        self.systemImage = systemImage
        self.isSelected = isSelected
        self.tint = tint
        self.leading = leading
        self.action = action
    }

    private var textColor: Color {
        guard isSelected else { return Theme.textPrimary }
        return tint ?? Theme.textOnAccent
    }

    private var fillColor: Color {
        guard isSelected else { return Theme.elevated }
        return tint?.opacity(0.12) ?? Theme.accent
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                leading
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.footnote.weight(.semibold))
                }
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(textColor)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(fillColor, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(isSelected ? (tint ?? Color.clear) : Color.clear, lineWidth: 1.2)
            }
            .fixedSize()
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(Theme.quick, value: isSelected)
        .sensoryFeedback(.selection, trigger: isSelected) { _, newValue in
            newValue
        }
    }
}

extension ChipButton where Leading == EmptyView {
    /// 글자(+ 선택적으로 SF Symbol)만 있는 칩
    init(
        _ title: String,
        systemImage: String? = nil,
        isSelected: Bool = false,
        tint: Color? = nil,
        action: @escaping () -> Void
    ) {
        self.init(storedTitle: title, systemImage: systemImage, isSelected: isSelected, tint: tint, leading: EmptyView(), action: action)
    }
}
