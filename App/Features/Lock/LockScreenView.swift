import SwiftUI

/// 앱 잠금 화면. 잠겨 있으면 앱 맨 위의 별도 창(`ShellSecurityWindow`)이 모든 시트·확인 창 위에 띄운다.
/// (`shellSecurityCurtain()` 오버레이도 같은 화면을 그려서, 창을 만들 수 없을 때의 안전장치가 된다.)
///
/// - 앱이 다시 활성화되면 RootView 가 한 번 자동으로 인증 창을 띄우고, 여기서는 버튼으로 다시 시도한다.
/// - `showsControls: false` 는 앱 전환기 가림막: 같은 자리에 같은 마크만 보이고 글자·버튼은 숨긴다.
///   그래서 잠금 화면 위에 가림막이 덮이거나 걷혀도 마크가 움직이지 않는다.
struct LockScreenView: View {
    @Environment(AppStore.self) private var store

    private let showsControls: Bool

    @State private var isUnlocking = false
    @State private var didFail = false

    /// - Parameter showsControls: 글자와 잠금 해제 버튼을 보여 줄지 (가림막이면 false)
    init(showsControls: Bool = true) {
        self.showsControls = showsControls
    }

    var body: some View {
        ZStack {
            Theme.background
                .ignoresSafeArea()
            ViewThatFits(in: .vertical) {
                content(markSize: 96, showsMessage: true)
                content(markSize: 64, showsMessage: false)
            }
        }
        .accessibilityElement(children: AccessibilityChildBehavior.contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityHidden(!showsControls)
    }

    // MARK: - Layout

    private func content(markSize: CGFloat, showsMessage: Bool) -> some View {
        VStack(spacing: 0) {
            Spacer(minLength: 20)
            ShellBrandMark(size: markSize, showsHalo: true)
                .padding(.bottom, 28)
            texts(showsMessage: showsMessage)
                .opacity(showsControls ? 1 : 0)
            Spacer(minLength: 20)
            unlockButton
                .opacity(showsControls ? 1 : 0)
                .allowsHitTesting(showsControls)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 16)
        .frame(maxWidth: 480)
    }

    private func texts(showsMessage: Bool) -> some View {
        VStack(spacing: 8) {
            Text("한달이 잠겨 있어요")
                .font(.title2.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if showsMessage {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
            }
        }
    }

    private var message: String {
        didFail ? "아래 버튼을 눌러 다시 시도해 주세요" : "소중한 기록을 안전하게 지키고 있어요"
    }

    private var unlockButton: some View {
        let service = AppLockService.shared
        let title = service.biometryName + "로 잠금 해제"
        return Button(action: unlock) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: service.biometrySystemImage)
            }
        }
        .buttonStyle(FilledActionButtonStyle())
        .accessibilityLabel(title)
    }

    // MARK: - Actions

    private func unlock() {
        guard showsControls, !isUnlocking else { return }
        isUnlocking = true
        Task { @MainActor in
            let success = await store.unlock()
            isUnlocking = false
            if !success {
                withAnimation(Theme.quick) {
                    didFail = true
                }
            }
        }
    }
}

#Preview {
    LockScreenView()
        .environment(AppStore.preview)
}
