import SwiftUI

/// 편집 화면의 결제수단 고르기: 가로로 넘기는 칩 (작은 카드 아이콘 + 이름) + 맨 끝 "카드 추가".
///
/// - 카드(`Card(padding: 0)`) 안에 가로로 꽉 차게 넣는다. 좌우 여백(카드 안쪽 여백과 같은 20pt)은 스스로 준다.
/// - 고른 칩을 다시 누르면 선택이 풀린다 (결제수단 없이 기록).
/// - 보관한 결제수단은 목록에 없지만, 수정 중인 내역이 그것을 쓰고 있으면 흐리게 함께 보여 준다.
/// - "카드 추가"로 만든 카드는 바로 선택된다.
struct EditorPaymentChipsRow: View {
    @Environment(AppStore.self) private var store

    @Binding private var selection: UUID?
    private let onInteract: () -> Void

    @State private var isAddingMethod = false

    /// - Parameters:
    ///   - selection: 고른 결제수단 ID
    ///   - onInteract: 칩을 누를 때마다 (금액 키패드 닫기 등)
    init(selection: Binding<UUID?>, onInteract: @escaping () -> Void = {}) {
        self._selection = selection
        self.onInteract = onInteract
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(methods) { method in
                        chip(method)
                            .id(method.id)
                    }
                    addChip
                }
                .padding(.horizontal, Theme.cardPadding)
            }
            .onAppear {
                scrollToSelection(proxy, animated: false)
            }
            .onChange(of: selection) { _, _ in
                scrollToSelection(proxy, animated: true)
            }
        }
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

    // MARK: Chips

    private func chip(_ method: PaymentMethod) -> some View {
        ChipButton(title(of: method), isSelected: selection == method.id) {
            PaymentMethodIcon(method: method, size: 22)
        } action: {
            toggle(method.id)
        }
        .opacity(method.isArchived ? 0.6 : 1)
        .accessibilityValue(accessibilityValue(of: method))
    }

    private var addChip: some View {
        ChipButton("카드 추가", systemImage: "plus") {
            onInteract()
            isAddingMethod = true
        }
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
        withAnimation(Theme.quick) {
            selection = selection == id ? nil : id
        }
    }

    private func scrollToSelection(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let id = selection else { return }
        DispatchQueue.main.async {
            if animated {
                withAnimation(Theme.snappy) {
                    proxy.scrollTo(id, anchor: .center)
                }
            } else {
                proxy.scrollTo(id, anchor: .center)
            }
        }
    }
}
