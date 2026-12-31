import SwiftUI

/// 알약 모양 세그먼트 컨트롤 (2–3개 항목: 지출/수입, 신용/체크, 일요일/월요일).
/// 선택된 알약이 옆으로 미끄러져 멈추고, 바뀔 때 가벼운 햅틱이 온다.
/// 항목 이름은 한 줄이며, 좁으면 조금 줄어든다. 고른 글자는 탭 막대와 같은 갈색이다 (사용자 요청 2026-12-31).
///
///     SegmentedPicker(selection: $kind, options: TransactionKind.allCases) { $0.displayName }
///     SegmentedPicker(selection: $paymentKind, options: [.credit, .debit]) { $0.shortName }
struct SegmentedPicker<Value: Hashable>: View {
    @Binding private var selection: Value
    private let options: [Value]
    private let title: (Value) -> String
    private let trackColor: Color
    private let isCompact: Bool

    @Namespace private var pillNamespace

    /// - Parameters:
    ///   - selection: 선택된 값
    ///   - options: 보여 줄 값들 (순서대로)
    ///   - trackColor: 바탕 색 (기본: 카드 위에서 보이는 회색)
    ///   - isCompact: 다른 단추와 나란히 놓는 작은 모양 (캘린더의 월·주). 보이는 높이 28, 폭은 글자만큼
    ///   - title: 값 → 보이는 이름
    init(
        selection: Binding<Value>,
        options: [Value],
        trackColor: Color = Theme.elevated,
        isCompact: Bool = false,
        title: @escaping (Value) -> String
    ) {
        self._selection = selection
        self.options = options
        self.trackColor = trackColor
        self.isCompact = isCompact
        self.title = title
    }

    var body: some View {
        HStack(spacing: isCompact ? 0 : 4) {
            ForEach(options, id: \.self) { option in
                segment(for: option)
            }
        }
        .padding(.horizontal, isCompact ? 3 : 4)
        // 바탕 36pt = 알약 28pt + 위아래 4pt (작은 모양은 28 = 22 + 3). 눌리는 자리(44pt)는 바탕보다 조금 더 크다
        .background {
            Capsule()
                .fill(trackColor)
                .padding(.vertical, isCompact ? 8 : 4)
        }
        .padding(.vertical, isCompact ? 0 : -4)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func segment(for option: Value) -> some View {
        let isSelected = option == selection
        return Button {
            // 튕기는 값(`Motion.bounce`)을 쓰면 알약이 바탕 밖으로 삐져나온다
            withAnimation(Motion.settle) {
                selection = option
            }
        } label: {
            Text(title(option))
                .font(isCompact ? .footnote.weight(.semibold) : .subheadline.weight(.semibold))
                .foregroundStyle(isSelected ? Theme.accentText : Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, isCompact ? 12 : 8)
                .padding(.vertical, isCompact ? 0 : 3)
                // 기본 28pt, 글자가 커지면 알약도 같이 커진다 (글자가 알약 밖으로 넘치지 않게)
                .frame(maxWidth: isCompact ? nil : .infinity, minHeight: isCompact ? 22 : 28)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(Theme.segmentPill)
                            .shadow(color: Color.black.opacity(0.08), radius: 4, x: 0, y: 1)
                            .matchedGeometryEffect(id: "pill", in: pillNamespace)
                    }
                }
                .padding(.vertical, isCompact ? 11 : 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
