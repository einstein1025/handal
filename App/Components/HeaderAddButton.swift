import SwiftUI

/// 화면과 하루 창 위쪽의 노란 + 버튼. 누르면 메뉴가 열린다: 빠른 입력 / 지출 입력 / 수입 입력 / 일정 추가 (순서 고정).
/// 추가는 어디서나 이 단추 하나로 한다. 날짜 옆에 있던 "+ 추가"는 이리로 합쳤다 (사용자 요청 2026-12-31).
/// 화면 아래에 떠 있으면 달력 칸이나 금액을 가리기 때문에 위쪽에 둔다.
/// 옆의 회색 단추(`GlyphCircleButton`)와 크기가 같은 노란 원이다.
///
///     HeaderAddButton { kind in router.quickAdd(kind) }
///     HeaderAddButton(dayTitle: "12월 29일") { … }      // 메뉴 맨 위에 "12월 29일에 추가"
struct HeaderAddButton: View {
    private let dayTitle: String?
    private let diameter: CGFloat
    private let onSelect: (QuickAddKind) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectionCount = 0

    /// - Parameters:
    ///   - dayTitle: 고른 날에 적을 때 그 날의 이름 ("12월 29일"). 어느 날로 들어가는지 메뉴에 적어 준다
    ///   - diameter: 보이는 원 지름. 옆에 있는 회색 단추와 같게 맞춘다
    init(
        dayTitle: String? = nil,
        diameter: CGFloat = GlyphCircleButton.headerDiameter,
        onSelect: @escaping (QuickAddKind) -> Void
    ) {
        self.dayTitle = dayTitle
        self.diameter = diameter
        self.onSelect = onSelect
    }

    private var menuTitle: String? {
        dayTitle.map { $0 + "에 추가" }
    }

    var body: some View {
        Menu {
            if let menuTitle {
                Section(menuTitle) { items }
            } else {
                items
            }
        } label: {
            HeaderGlyph(.plus, color: Theme.textOnAccent)
                // 메뉴에서 고르면 + 가 반의반 바퀴 돌며 톡 튄다 (다 돌면 처음과 같은 모양이다)
                .rotationEffect(.degrees(Double(selectionCount) * 90))
                .animation(reduceMotion ? nil : Motion.bounce, value: selectionCount)
                .frame(width: diameter, height: diameter)
                .background(Theme.accent, in: Circle())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
                .pops(on: selectionCount)
        }
        .menuOrder(.fixed)
        // 메뉴 단추도 다른 단추처럼 눌리면 작아졌다 튕긴다
        .menuStyle(.button)
        .buttonStyle(SoftPressButtonStyle(scale: 0.86))
        .accessibilityLabel(menuTitle ?? "추가")
        .accessibilityHint("지출, 수입, 일정을 추가할 수 있어요")
        .sensoryFeedback(.impact(weight: .light), trigger: selectionCount)
    }

    private var items: some View {
        AddMenuItems { kind in
            selectionCount += 1
            onSelect(kind)
        }
    }
}

// MARK: - AddMenuItems

/// 추가 메뉴의 줄: 빠른 입력 / 지출 입력 / 수입 입력 / 일정 추가 (순서 고정)
private struct AddMenuItems: View {
    let onSelect: (QuickAddKind) -> Void

    var body: some View {
        item(.quick, title: "빠른 입력")
        Divider()
        item(.expense, title: "지출 입력")
        item(.income, title: "수입 입력")
        Divider()
        item(.event, title: "일정 추가")
    }

    private func item(_ kind: QuickAddKind, title: String) -> some View {
        Button {
            onSelect(kind)
        } label: {
            Label(title, systemImage: kind.systemImage)
        }
    }
}
