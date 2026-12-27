import SwiftUI
import UIKit

// MARK: - ManageRowLabel

/// 설정 목록 한 줄의 라벨: 회색 선 아이콘 + 제목 + 작은 설명 (+ 오른쪽 값). 머니차곡 설정처럼 두 줄로 적는다.
/// NavigationLink · Toggle · Picker · Button 의 라벨로 그대로 쓴다.
/// - 제목은 짧은 고정 문구라 한 줄, 좁으면 조금 줄어든다. 설명은 필요한 만큼 줄을 바꾼다.
/// - 값(금액·개수)은 한 줄, 숫자 폭 고정, 좁으면 줄어들고 제목보다 먼저 자리를 차지한다.
/// - 아주 큰 글자(손쉬운 사용 크기)에서는 제목이 줄바꿈되고 값은 설명 아래로 내려간다
///   (한 줄에 억지로 넣다가 "…"로 잘리지 않게).
///
///     NavigationLink(value: route) {
///         ManageRowLabel("매달 예산", detail: "한 달에 쓸 돈", symbol: "chart.pie", value: "1,000,000원")
///     }
///     Toggle(isOn: $flag) {
///         ManageRowLabel("공휴일 표시", detail: "빨간 날과 이름을 보여 줘요", symbol: "flag")
///     }
struct ManageRowLabel: View {
    private let title: String
    private let detail: String?
    private let symbol: String
    private let value: String?
    private let titleColor: Color
    private let iconColor: Color

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(
        _ title: String,
        detail: String? = nil,
        symbol: String,
        value: String? = nil,
        titleColor: Color = Theme.textPrimary,
        iconColor: Color = Theme.textSecondary
    ) {
        self.title = title
        self.detail = detail
        self.symbol = symbol
        self.value = value
        self.titleColor = titleColor
        self.iconColor = iconColor
    }

    var body: some View {
        HStack(spacing: 12) {
            SettingsIcon(symbol: symbol, color: iconColor)
            if dynamicTypeSize.isAccessibilitySize {
                stackedText
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    titleText
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    detailText
                }
                if let shownValue {
                    Spacer(minLength: 8)
                    valueText(shownValue)
                        .layoutPriority(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// 손쉬운 사용 크기: 제목(여러 줄) 아래에 설명과 값
    private var stackedText: some View {
        VStack(alignment: .leading, spacing: 2) {
            titleText
                .fixedSize(horizontal: false, vertical: true)
            detailText
            if let shownValue {
                valueText(shownValue)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var shownValue: String? {
        guard let value, !value.isEmpty else { return nil }
        return value
    }

    private var titleText: some View {
        Text(title)
            .font(.callout.weight(.medium))
            .foregroundStyle(titleColor)
    }

    @ViewBuilder
    private var detailText: some View {
        if let detail, !detail.isEmpty {
            Text(detail)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func valueText(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .monospacedDigit()
            .foregroundStyle(Theme.textSecondary)
            .shrinksOnlyIfNeeded(0.7)
    }
}

// MARK: - ManageAddRowLabel

/// 목록 끝의 "추가" 줄 라벨: 파란 + 아이콘과 제목 (설정 앱의 "… 추가" 줄처럼).
/// 버튼이 꺼져 있으면(순서 편집 중) 흐리게 보인다.
///
///     Button { add() } label: { ManageAddRowLabel("카드 추가") }
///         .disabled(isEditing)
struct ManageAddRowLabel: View {
    private let title: String
    private let iconWidth: CGFloat
    private let spacing: CGFloat

    @Environment(\.isEnabled) private var isEnabled

    /// - Parameters:
    ///   - iconWidth: 같은 목록 줄의 아이콘 크기. + 를 그 가운데에 두고, 글자를 위 줄 이름과 같은 자리에서 시작한다
    ///   - spacing: 같은 목록 줄의 아이콘과 이름 사이
    init(_ title: String, iconWidth: CGFloat = Theme.rowIconSize, spacing: CGFloat = 12) {
        self.title = title
        self.iconWidth = iconWidth
        self.spacing = spacing
    }

    var body: some View {
        HStack(spacing: spacing) {
            Image(systemName: "plus.circle.fill")
                .symbolRenderingMode(.monochrome)
                .font(.title3)
                .foregroundStyle(Theme.accentText)
                .frame(width: iconWidth)
                .accessibilityHidden(true)
            Text(title)
                .font(.callout)
                .foregroundStyle(Theme.accentText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .opacity(isEnabled ? 1 : 0.4)
        .contentShape(Rectangle())
    }
}

// MARK: - Sheet chrome

extension View {
    /// 관리 화면이 직접 띄우는 시트 내용에 붙인다 (전역 시트의 AppSheetView 와 같은 처리).
    /// 저장소·라우터를 확실히 넘기고, 잠금 화면·앱 전환기 가림막을 시트 위에도 덮는다
    /// (RootView 의 잠금 화면은 시트 뒤에 가려지기 때문).
    ///
    ///     .sheet(item: $target) { target in
    ///         CategoryEditorView(categoryID: target.categoryID, kind: target.kind)
    ///             .manageSheetChrome(store: store, router: router)
    ///     }
    func manageSheetChrome(store: AppStore, router: AppRouter) -> some View {
        self
            .shellSecurityCurtain()
            .environment(store)
            .environment(router)
    }
}

// MARK: - ManageShareSheet

/// 시스템 공유 시트 (UIActivityViewController). 백업 파일 내보내기에 쓴다.
/// `.sheet` 안에 넣어 띄우고, 끝나면(보냈든 취소했든) `onFinish(보냈는지)`를 부른다.
///
///     .sheet(item: $file) { file in
///         ManageShareSheet(items: [file.url]) { completed in file = nil }
///             .presentationDetents([.medium, .large])
///     }
struct ManageShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    var onFinish: (Bool) -> Void = { _ in }

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        let finish = onFinish
        controller.completionWithItemsHandler = { _, completed, _, _ in
            finish(completed)
        }
        return controller
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
