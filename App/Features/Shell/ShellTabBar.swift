import SwiftUI

// MARK: - Tab bar

/// 화면 아래의 캘린더 · 가계부 · 설정. 넓고 낮은 흰 막대에 선 아이콘을 두고, 고른 탭만 옅은 노란 알약에 갈색으로 보인다
/// (사용자가 준 그림, 2026-12-29). 다른 탭을 누르면 알약이 옆으로 미끄러진다.
///
/// 아이폰의 탭 막대는 색과 크기를 이렇게 바꿀 수 없어서 감추고 이것을 얹는다. 감추는 일과 화면마다 마지막 줄이
/// 가리지 않게 자리를 비우는 일은 `clearsTabBar` 가 한다.
///
///     tabView.overlay { ShellTabBar(selection: router.tab, bottomGap: 25) { tab in … } }
struct ShellTabBar: View {
    private let selection: AppTab
    private let bottomGap: CGFloat
    private let onSelect: (AppTab) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - selection: 지금 탭
    ///   - bottomGap: 화면 맨 아래에서 막대까지의 거리 (`ShellTabBarLayout.bottomGap`)
    ///   - onSelect: 눌렀을 때. 이미 열려 있는 탭을 눌러도 불린다
    init(selection: AppTab, bottomGap: CGFloat, onSelect: @escaping (AppTab) -> Void) {
        self.selection = selection
        self.bottomGap = bottomGap
        self.onSelect = onSelect
    }

    var body: some View {
        bar
            .padding(.horizontal, ShellTabBarLayout.sideInset)
            .padding(.bottom, bottomGap)
            .background(alignment: .bottom) {
                fade
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            // 화면 맨 아래에서부터 잰다. 자판이 올라와도 따라 올라가지 않는다
            .ignoresSafeArea(.all, edges: .bottom)
    }

    private var bar: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                item(tab)
            }
        }
        .background {
            pill
        }
        .padding(ShellTabBarLayout.pillInset)
        .frame(height: ShellTabBarLayout.height)
        .background {
            surface
        }
        // 화면이 아니라 알약만 움직인다
        .animation(reduceMotion ? nil : Motion.settle, value: selection)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private func item(_ tab: AppTab) -> some View {
        let isSelected = tab == selection
        return Button {
            onSelect(tab)
        } label: {
            VStack(spacing: 2) {
                ShellTabIcon(tab: tab, lineWidth: isSelected ? 2 : 1.7)
                    .pops(on: isSelected, scale: 1.08)
                Text(tab.title)
                    .font(.system(size: 11, weight: isSelected ? .bold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Theme.accentText : Theme.textSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.94))
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        // 글자를 아주 크게 쓰는 사람은 꾹 누르면 가운데에 크게 보인다 (아이폰 탭 막대와 같다)
        .accessibilityShowsLargeContentViewer {
            Label(tab.title, systemImage: tab.systemImage)
        }
    }

    /// 고른 탭 뒤의 노란 알약. 하나를 옮기기만 해서, 미끄러지는 동안 다른 탭의 글자를 덮지 않는다
    private var pill: some View {
        GeometryReader { proxy in
            let width = proxy.size.width / CGFloat(AppTab.allCases.count)
            let index = AppTab.allCases.firstIndex(of: selection) ?? 0
            Capsule()
                .fill(Theme.accentSoft)
                .frame(width: width, height: proxy.size.height)
                .offset(x: width * CGFloat(index))
        }
        .accessibilityHidden(true)
    }

    /// 흰 막대: 옅은 그림자와 머리카락 테두리만
    private var surface: some View {
        Capsule()
            .fill(Theme.widgetBackground)
            .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: 3)
            .overlay {
                Capsule()
                    .strokeBorder(Theme.floatingStroke, lineWidth: 0.5)
            }
    }

    /// 막대 옆과 밑으로 지나가는 글자가 비쳐 지저분해 보이지 않게, 막대에 닿으면서 바탕색으로 사라지게 한다
    private var fade: some View {
        LinearGradient(
            stops: [
                Gradient.Stop(color: Theme.background.opacity(0), location: 0),
                Gradient.Stop(color: Theme.background.opacity(0.82), location: 0.34),
                Gradient.Stop(color: Theme.background, location: 0.66),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: bottomGap + ShellTabBarLayout.height + 8)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Icons

/// 탭 아이콘. 카테고리 선 아이콘(`LineIcon`)과 같은 24×24 칸에 같은 방법으로 그렸다. 색은 바깥의 글자색을 따른다
private struct ShellTabIcon: View {
    let tab: AppTab
    /// 21pt 로 그릴 때의 선 굵기
    let lineWidth: CGFloat

    var body: some View {
        LineIconShape(drawing: ShellTabIconArt.path(for: tab))
            .stroke(style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            .frame(width: 21, height: 21)
            .accessibilityHidden(true)
    }
}

enum ShellTabIconArt {
    static func path(for tab: AppTab) -> Path {
        paths[tab] ?? Path()
    }

    private static let paths: [AppTab: Path] = drawings.compactMapValues { LineIconArt.parse($0) }

    static let drawings: [AppTab: String] = [
        // 고리 두 개와 점 여섯 개가 있는 달력
        .calendar:
            "M5.6 4.3|L18.4 4.3|C19.84 4.3 21 5.46 21 6.9|L21 18.9|C21 20.34 19.84 21.5 18.4 21.5|L5.6 21.5|C4.16 21.5 3 20.34 3 18.9|L3 6.9|C3 5.46 4.16 4.3 5.6 4.3|Z|M3.1 9.7|L20.9 9.7|M8 2.4|L8 6.1|M16 2.4|L16 6.1|M7.95 13.6|L8.05 13.6|M11.95 13.6|L12.05 13.6|M15.95 13.6|L16.05 13.6|M7.95 17.5|L8.05 17.5|M11.95 17.5|L12.05 17.5|M15.95 17.5|L16.05 17.5",
        // 지갑
        .ledger:
            "M18.7 7.2|L18.7 5|C18.7 3.9 17.8 3 16.7 3|L5.3 3|C4.14 3 3.2 3.94 3.2 5.1|C3.2 6.26 4.14 7.2 5.3 7.2|L18.6 7.2|C19.93 7.2 21 8.27 21 9.6|L21 11.2|M3.2 5.1|L3.2 18.4|C3.2 19.95 4.45 21.2 6 21.2|L18.6 21.2|C19.93 21.2 21 20.13 21 18.8|L21 16.6|M17.6 11.2|L21 11.2|C21.55 11.2 22 11.65 22 12.2|L22 15.6|C22 16.15 21.55 16.6 21 16.6|L17.6 16.6|C16.11 16.6 14.9 15.39 14.9 13.9|C14.9 12.41 16.11 11.2 17.6 11.2|Z",
        // 톱니가 둥근 톱니바퀴
        .manage:
            "M12 2.15|C11.14 2.15 10.23 2.57 9.84 3.93|C9.45 5.29 9.09 5.77 8.58 6.07|C8.06 6.37 7.47 6.44 6.1 6.1|C4.72 5.75 3.9 6.33 3.47 7.08|C3.04 7.82 2.95 8.82 3.93 9.84|C4.92 10.86 5.15 11.4 5.15 12|C5.15 12.6 4.92 13.14 3.93 14.16|C2.95 15.18 3.04 16.18 3.47 16.92|C3.9 17.67 4.72 18.25 6.1 17.9|C7.47 17.56 8.06 17.63 8.58 17.93|C9.09 18.23 9.45 18.71 9.84 20.07|C10.23 21.43 11.14 21.85 12 21.85|C12.86 21.85 13.77 21.43 14.16 20.07|C14.55 18.71 14.91 18.23 15.42 17.93|C15.94 17.63 16.53 17.56 17.9 17.9|C19.28 18.25 20.1 17.67 20.53 16.92|C20.96 16.18 21.05 15.18 20.07 14.16|C19.08 13.14 18.85 12.6 18.85 12|C18.85 11.4 19.08 10.86 20.07 9.84|C21.05 8.82 20.96 7.82 20.53 7.08|C20.1 6.33 19.28 5.75 17.9 6.1|C16.53 6.44 15.94 6.37 15.42 6.07|C14.91 5.77 14.55 5.29 14.16 3.93|C13.77 2.57 12.86 2.15 12 2.15|Z|M12 9|C13.66 9 15 10.34 15 12|C15 13.66 13.66 15 12 15|C10.34 15 9 13.66 9 12|C9 10.34 10.34 9 12 9|Z",
    ]
}

// MARK: - Layout

/// 탭 막대의 치수. 사용자가 준 그림에서 쟀다 (402pt 화면 기준)
enum ShellTabBarLayout {
    static let height: CGFloat = 58
    static let sideInset: CGFloat = 38
    /// 노란 알약과 막대 가장자리 사이
    static let pillInset: CGFloat = 4.5

    /// 안전 영역이 이보다 크면 자판이 올라온 것이다 (홈 표시선이 있는 아이폰은 34, 없으면 0)
    static let largestSafeArea: CGFloat = 60

    /// 화면 맨 아래에서 막대까지. 홈 표시선이 있으면 그 위에 놓는다
    static func bottomGap(safeArea: CGFloat) -> CGFloat {
        safeArea > 0 ? 25 : 10
    }

    /// 안전 영역의 아래 끝에서 막대 위 끝까지. 화면마다 이만큼 비운다
    static func clearance(safeArea: CGFloat) -> CGFloat {
        max(0, bottomGap(safeArea: safeArea) + height - safeArea)
    }
}

private struct ShellTabBarClearanceKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// 탭 막대에 가리는 높이 (안전 영역 아래 끝에서부터). `RootView` 가 정해 준다
    var shellTabBarClearance: CGFloat {
        get { self[ShellTabBarClearanceKey.self] }
        set { self[ShellTabBarClearanceKey.self] = newValue }
    }
}

extension View {
    /// 아이폰의 탭 막대를 감추고, 마지막 줄이 우리 막대에 가리지 않게 아래를 비운다. 내용은 막대 밑으로 그대로 지나간다.
    /// `NavigationStack` 바깥에서 비우면 안쪽 화면까지 전해지지 않을 수 있어, 탭의 첫 화면과 밀어 넣는 화면마다 붙인다.
    func clearsTabBar() -> some View {
        modifier(ShellTabBarClearance())
    }
}

private struct ShellTabBarClearance: ViewModifier {
    @Environment(\.shellTabBarClearance) private var clearance

    func body(content: Content) -> some View {
        content
            .safeAreaPadding(.bottom, clearance)
            .toolbar(.hidden, for: .tabBar)
    }
}
