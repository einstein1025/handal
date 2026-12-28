import SwiftUI

extension View {
    /// 방금 새로 적은 내역(`store.justAdded`)의 줄 뒤에 옅은 노란 면이 잠깐 켜졌다가 스르르 꺼진다.
    /// 입력 창이 닫힌 뒤 어디에 적혔는지 바로 눈에 띄게 하려고 쓴다.
    /// 자리나 크기는 움직이지 않으므로 "동작 줄이기"에서도 그대로 쓴다.
    ///
    ///     Button { … } label: { TransactionRow(…) }
    ///         .padding(.horizontal, 10)
    ///         .ledgerJustAddedGlow(entry.transactionID)
    ///
    /// - Parameter transactionID: 이 줄의 저장된 내역. nil 이면 아무것도 하지 않는다
    func ledgerJustAddedGlow(_ transactionID: UUID?) -> some View {
        modifier(LedgerJustAddedGlow(transactionID: transactionID))
    }
}

/// `ledgerJustAddedGlow` 의 실제 동작. 켜지는 때는 여기서 늦추고, 꺼지는 때는 저장소가 `justAdded` 를 비울 때다.
struct LedgerJustAddedGlow: ViewModifier {
    let transactionID: UUID?

    @Environment(AppStore.self) private var store
    @State private var isGlowing = false

    /// 입력 창이 내려갈 때까지 기다리는 시간
    static let sheetClosingTime: Double = 0.35

    /// 목록에 줄이 들고 나는 움직임. 새로 적은 줄은 입력 창이 내려가는 동안 기다렸다가 들어온다 (창에 가려 못 보고 지나가지 않게)
    static func rowAnimation(isAdding: Bool) -> Animation {
        isAdding ? Motion.settle.delay(sheetClosingTime) : Motion.settle
    }

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.accentSoft)
                    .opacity(isGlowing ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .onChange(of: isJustAdded, initial: true) { _, isNew in
                glow(isNew)
            }
    }

    private var isJustAdded: Bool {
        guard let transactionID else { return false }
        return store.justAdded.contains(transactionID)
    }

    private func glow(_ isNew: Bool) {
        guard isNew != isGlowing else { return }
        withAnimation(isNew ? Motion.settle.delay(Self.sheetClosingTime) : Motion.grow) {
            isGlowing = isNew
        }
    }
}
