import SwiftUI

/// 머리글 오른쪽의 + 버튼. 누르면 메뉴가 열린다: 빠른 입력 / 지출 입력 / 수입 입력 / 일정 추가 (순서 고정).
/// 캘린더와 가계부가 같은 자리에 같은 모양으로 쓴다. 화면 아래에 떠 있으면 달력 칸이나 금액을 가리기 때문이다.
/// 왼쪽의 검색 단추(`GlyphCircleButton` 의 `.header`)와 크기가 같은 노란 원이다 (사용자가 준 그림, 2026-12-29).
///
///     HeaderAddButton { kind in router.quickAdd(kind) }
struct HeaderAddButton: View {
    private let onSelect: (QuickAddKind) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selectionCount = 0

    init(onSelect: @escaping (QuickAddKind) -> Void) {
        self.onSelect = onSelect
    }

    var body: some View {
        Menu {
            AddMenuItems { kind in
                selectionCount += 1
                onSelect(kind)
            }
        } label: {
            HeaderGlyph(.plus, color: Theme.textOnAccent)
                // 메뉴에서 고르면 + 가 반의반 바퀴 돌며 톡 튄다 (다 돌면 처음과 같은 모양이다)
                .rotationEffect(.degrees(Double(selectionCount) * 90))
                .animation(reduceMotion ? nil : Motion.bounce, value: selectionCount)
                .frame(width: GlyphCircleButton.headerDiameter, height: GlyphCircleButton.headerDiameter)
                .background(Theme.accent, in: Circle())
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
                .pops(on: selectionCount)
        }
        .menuOrder(.fixed)
        // 메뉴 단추도 다른 단추처럼 눌리면 작아졌다 튕긴다
        .menuStyle(.button)
        .buttonStyle(SoftPressButtonStyle(scale: 0.86))
        .accessibilityLabel("추가")
        .accessibilityHint("지출, 수입, 일정을 추가할 수 있어요")
        .sensoryFeedback(.impact(weight: .light), trigger: selectionCount)
    }
}

// MARK: - DayAddButton

/// 고른 날의 날짜 줄 오른쪽 끝에 두는 "+ 추가". 머리글의 + 와 같은 메뉴가 열리고, 그 날짜로 적는다.
/// 달력 아래 하루 내용과 하루 창이 함께 쓴다. 목록 끝에 있던 "일정 +" "지출 +" "수입 +" 알약을 대신한다
/// (사용자 요청 2026-12-31).
///
///     DayAddButton { kind in add(kind) }
struct DayAddButton: View {
    private let onSelect: (QuickAddKind) -> Void

    @State private var selectionCount = 0

    init(onSelect: @escaping (QuickAddKind) -> Void) {
        self.onSelect = onSelect
    }

    var body: some View {
        Menu {
            AddMenuItems { kind in
                selectionCount += 1
                onSelect(kind)
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "plus")
                    .font(.footnote.weight(.bold))
                Text("추가")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Theme.accentText)
            .lineLimit(1)
            .fixedSize()
            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .menuStyle(.button)
        .buttonStyle(SoftPressButtonStyle(scale: 0.92))
        .accessibilityLabel("이 날에 추가")
        .accessibilityHint("지출, 수입, 일정을 이 날짜로 추가할 수 있어요")
        .sensoryFeedback(.impact(weight: .light), trigger: selectionCount)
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
