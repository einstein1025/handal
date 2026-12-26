import SwiftUI
import UIKit

/// 위쪽 막대(이전 · 단계 표시 · 건너뛰기) 높이. 환영 화면에서는 막대가 숨고 그 자리까지 내용이 쓴다.
private let shellOnboardingBarHeight: CGFloat = 52

/// 첫 실행 안내 (3단계): 환영 → 한 달 예산 → 자주 쓰는 카드.
///
/// - RootView 가 `hasCompletedOnboarding == false` 일 때 전체 화면으로 띄운다 (아래로 밀어 닫을 수 없다).
/// - 마지막에 예산·카드를 저장하고 `hasCompletedOnboarding` 을 켜면 RootView 가 닫는다.
/// - "예시 데이터로 둘러볼게요"는 예시 데이터를 넣고 바로 닫는다 (토스트에서 되돌릴 수 있다).
struct OnboardingView: View {
    @Environment(AppStore.self) private var store

    @State private var step: ShellOnboardingStep = .welcome
    @State private var budgetDraft: Won = 0
    /// 예산 단계에서 "다음"을 눌렀는지 ("건너뛰기"면 저장하지 않는다)
    @State private var savesBudget = false
    @State private var cardDrafts: [ShellCardDraft] = []
    @State private var newCardKind: PaymentKind = .credit
    @State private var isFinishing = false

    init() {}

    var body: some View {
        pager
            .overlay(alignment: .top) {
                topBar
            }
            .background(Theme.background.ignoresSafeArea())
            .interactiveDismissDisabled()
    }

    // MARK: - Top bar

    /// 예산·카드 단계에서만 보이는 위쪽 막대. 환영 화면에서는 투명하고 터치도 받지 않는다.
    private var topBar: some View {
        let isWelcome = step == .welcome
        return HStack(spacing: 0) {
            GlyphCircleButton("chevron.left", label: "이전", style: .plain) {
                goBack()
            }
            .frame(width: 96, alignment: .leading)

            Spacer(minLength: 0)

            ShellOnboardingProgress(current: step.rawValue, total: ShellOnboardingStep.allCases.count)

            Spacer(minLength: 0)

            skipButton
                .frame(width: 96, alignment: .trailing)
        }
        .padding(.horizontal, 8)
        .frame(height: shellOnboardingBarHeight)
        .background {
            // 아래 내용이 막대 밑으로 스크롤돼도 글자가 겹쳐 보이지 않게
            Theme.background
                .ignoresSafeArea(edges: .top)
        }
        .opacity(isWelcome ? 0 : 1)
        .allowsHitTesting(!isWelcome)
        .accessibilityHidden(isWelcome)
    }

    /// 예산 단계에서만 보이는 "건너뛰기"
    private var skipButton: some View {
        Button {
            skipBudget()
        } label: {
            Text("건너뛰기")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
        .opacity(step == .budget ? 1 : 0)
        .disabled(step != .budget)
        .accessibilityHidden(step != .budget)
    }

    // MARK: - Pages

    /// 세 화면을 가로로 이어 붙이고 현재 단계만큼 밀어서 보여 준다.
    private var pager: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            HStack(spacing: 0) {
                welcomePage
                    .frame(width: width)
                    .accessibilityHidden(step != .welcome)
                budgetPage
                    .safeAreaPadding(.top, shellOnboardingBarHeight)
                    .frame(width: width)
                    .accessibilityHidden(step != .budget)
                cardsPage
                    .safeAreaPadding(.top, shellOnboardingBarHeight)
                    .frame(width: width)
                    .accessibilityHidden(step != .cards)
            }
            .frame(width: width, alignment: .leading)
            .offset(x: -width * CGFloat(step.rawValue))
        }
    }

    private var welcomePage: some View {
        ShellOnboardingWelcomePage(
            onStart: { go(to: .budget) },
            onExplore: exploreWithSampleData
        )
    }

    private var budgetPage: some View {
        ShellOnboardingBudgetPage(
            amount: $budgetDraft,
            daysInMonth: store.currentMonth.numberOfDays(calendar: store.calendar),
            onNext: confirmBudget,
            onSkip: skipBudget
        )
    }

    private var cardsPage: some View {
        ShellOnboardingCardsPage(
            drafts: $cardDrafts,
            newCardKind: $newCardKind,
            onFinish: finish
        )
    }

    // MARK: - Navigation

    private func go(to target: ShellOnboardingStep) {
        dismissKeyboard()
        withAnimation(.snappy(duration: 0.42)) {
            step = target
        }
    }

    private func goBack() {
        guard let previous = ShellOnboardingStep(rawValue: step.rawValue - 1) else { return }
        go(to: previous)
    }

    private func confirmBudget() {
        savesBudget = true
        go(to: .cards)
    }

    private func skipBudget() {
        savesBudget = false
        go(to: .cards)
    }

    // MARK: - Finish

    /// 예산·카드를 저장하고 안내를 마친다.
    private func finish() {
        guard !isFinishing else { return }
        isFinishing = true
        dismissKeyboard()
        if savesBudget && budgetDraft > 0 {
            store.setDefaultBudget(budgetDraft)
        }
        for draft in cardDrafts {
            store.save(PaymentMethod(name: draft.name, kind: draft.kind, color: draft.color, art: draft.art))
        }
        store.updateSettings { $0.hasCompletedOnboarding = true }
        Haptics.success()
        store.showToast("준비됐어요! + 버튼으로 첫 기록을 남겨 보세요", systemImage: "hand.wave.fill")
    }

    /// 예시 데이터를 넣고 바로 둘러본다 (예시 데이터를 넣으면 안내도 끝난 것으로 저장된다).
    private func exploreWithSampleData() {
        guard !isFinishing else { return }
        isFinishing = true
        store.loadSampleData()
        Haptics.success()
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

// MARK: - Step

private enum ShellOnboardingStep: Int, CaseIterable {
    case welcome
    case budget
    case cards
}

// MARK: - Progress

/// 단계 표시: 지금 단계는 긴 파란 알약, 지난 단계는 옅은 파랑, 남은 단계는 회색 점.
private struct ShellOnboardingProgress: View {
    let current: Int
    let total: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<total, id: \.self) { index in
                Capsule()
                    .fill(color(for: index))
                    .frame(width: index == current ? 22 : 7, height: 7)
            }
        }
        .animation(Theme.snappy, value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func color(for index: Int) -> Color {
        if index == current { return Theme.accentStrong }
        if index < current { return Theme.accentStrong.opacity(0.35) }
        return Theme.track
    }

    private var accessibilityText: String {
        String(total) + "단계 중 " + String(current + 1) + "단계"
    }
}

// MARK: - Shared pieces

/// 온보딩 화면 제목 (두 줄 큰 제목 + 설명). 글자가 커지면 줄이 늘어나고 잘리지 않는다.
/// 설명이 nil 이면 제목만 (작은 화면에서 공간이 모자랄 때).
struct ShellOnboardingHeadline: View {
    private let title: String
    private let message: String?

    init(title: String, message: String?) {
        self.title = title
        self.message = message
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.title.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let message {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 온보딩에서 고른 카드 (끝낼 때 결제수단으로 저장한다)
struct ShellCardDraft: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var kind: PaymentKind
    var color: PaletteColor
    var art: CardArt = .plain
}

#Preview {
    OnboardingView()
        .environment(AppStore.preview)
        .environment(AppRouter())
}
