import SwiftUI

/// 편집 화면의 결제수단 고르기: 두 줄로 놓인 카드(작은 카드 그림 + 이름) + 맨 끝 "카드 추가".
///
/// - 카드(`Card(padding: 0)`) 안에 가로로 꽉 차게 넣는다. 좌우 여백(카드 안쪽 여백과 같은 20pt)은 스스로 준다.
/// - 고른 카드를 다시 누르면 선택이 풀린다 (결제수단 없이 기록).
/// - 보관한 결제수단은 목록에 없지만, 수정 중인 내역이 그것을 쓰고 있으면 흐리게 함께 보여 준다.
/// - "카드 추가"로 만든 카드는 바로 선택된다.
struct EditorPaymentChipsRow: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Binding private var selection: UUID?
    private let onInteract: () -> Void

    @State private var isAddingMethod = false

    @ScaledMetric(relativeTo: .subheadline) private var cardHeight: CGFloat = 62

    /// - Parameters:
    ///   - selection: 고른 결제수단 ID
    ///   - onInteract: 카드를 누를 때마다 (금액 키패드 닫기 등)
    init(selection: Binding<UUID?>, onInteract: @escaping () -> Void = {}) {
        self._selection = selection
        self.onInteract = onInteract
    }

    /// 아주 큰 글자에서는 이름이 잘리지 않게 한 줄에 하나씩
    private var columns: [GridItem] {
        let count = dynamicTypeSize.isAccessibilitySize ? 1 : 2
        return Array(repeating: GridItem(.flexible(), spacing: 10), count: count)
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(methods) { method in
                cell(method)
            }
            addCell
        }
        .padding(.horizontal, Theme.cardPadding)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .sheet(isPresented: $isAddingMethod) {
            PaymentMethodEditorView(methodID: nil, onSaved: { newID in
                selection = newID
            })
            .shellSecurityCurtain()
        }
    }

    // MARK: Data

    /// 보관하지 않은 결제수단 (현금 먼저) + 수정 중인 내역이 쓰는 보관한 결제수단
    private var methods: [PaymentMethod] {
        var list = store.activePaymentMethods
        if let id = selection,
           !list.contains(where: { $0.id == id }),
           let extra = store.paymentMethod(id) {
            list.append(extra)
        }
        return list
    }

    private func title(of method: PaymentMethod) -> String {
        let name = EditorDefaults.trimmed(method.name)
        return EditorDefaults.shortened(name.isEmpty ? method.kind.displayName : name, limit: 12)
    }

    // MARK: Cells

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 15, style: .continuous)
    }

    private func cell(_ method: PaymentMethod) -> some View {
        let isSelected = selection == method.id
        return Button {
            toggle(method.id)
        } label: {
            HStack(spacing: 11) {
                PaymentCardFace(method: method)
                    .frame(width: 27)
                Text(title(of: method))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.accentText)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .frame(height: cardHeight)
            .background(isSelected ? Theme.accentSoft : Theme.elevated, in: shape)
            .overlay {
                if isSelected {
                    shape.strokeBorder(Theme.accentStrong, lineWidth: 2)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.96))
        .opacity(method.isArchived ? 0.6 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title(of: method))
        .accessibilityValue(accessibilityValue(of: method))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var addCell: some View {
        Button {
            onInteract()
            isAddingMethod = true
        } label: {
            Label("카드 추가", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: cardHeight)
                .background {
                    shape.strokeBorder(
                        Theme.textTertiary.opacity(0.6),
                        style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])
                    )
                }
                .contentShape(shape)
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.96))
        .accessibilityLabel("새 카드 추가")
    }

    private func accessibilityValue(of method: PaymentMethod) -> String {
        var parts: [String] = [method.kind.displayName]
        let digits = EditorDefaults.trimmed(method.lastDigits)
        if !digits.isEmpty {
            parts.append("끝자리 " + digits)
        }
        if method.isArchived {
            parts.append("보관함")
        }
        return parts.joined(separator: ", ")
    }

    // MARK: Actions

    private func toggle(_ id: UUID) {
        onInteract()
        Haptics.selection()
        withAnimation(Theme.quick) {
            selection = selection == id ? nil : id
        }
    }
}
