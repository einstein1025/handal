import SwiftUI

/// 온보딩 1단계: 앱 소개 + "시작하기" / "예시 데이터로 둘러볼게요".
struct ShellOnboardingWelcomePage: View {
    private let onStart: () -> Void
    private let onExplore: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasAppeared = false

    init(onStart: @escaping () -> Void, onExplore: @escaping () -> Void) {
        self.onStart = onStart
        self.onExplore = onExplore
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                hero
                features
                    .padding(.top, 32)
                privacyNote
                    .padding(.top, 24)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomBar
        }
        .onAppear(perform: playEntrance)
    }

    // MARK: - Hero

    private var hero: some View {
        VStack(spacing: 0) {
            ShellBrandMark(size: 100, showsHalo: true)
                .scaleEffect(hasAppeared ? 1 : 0.82)
                .opacity(hasAppeared ? 1 : 0)
                .padding(.top, 28)
                .padding(.bottom, 28)

            Text("한달에 오신 걸 환영해요")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accentText)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 8)

            Text("일정도 돈도\n한 달을 한눈에")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            Text("캘린더와 가계부를 한곳에 담았어요")
                .font(.body)
                .foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Features

    private var features: some View {
        VStack(alignment: .leading, spacing: 22) {
            ForEach(shellWelcomeFeatures) { feature in
                featureRow(feature)
                    .opacity(hasAppeared ? 1 : 0)
                    .offset(y: hasAppeared ? 0 : 14)
                    .animation(featureAnimation(order: feature.id), value: hasAppeared)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func featureRow(_ feature: ShellWelcomeFeature) -> some View {
        HStack(alignment: .center, spacing: 14) {
            CategoryIcon(symbol: feature.symbol, color: feature.color, size: 46, outline: .roundedSquare)
            VStack(alignment: .leading, spacing: 3) {
                Text(feature.title)
                    .font(.headline)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(feature.message)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private func featureAnimation(order: Int) -> Animation? {
        guard !reduceMotion else { return nil }
        return .spring(response: 0.6, dampingFraction: 0.85).delay(0.25 + Double(order) * 0.08)
    }

    private var privacyNote: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "lock.fill")
                .font(.caption.weight(.semibold))
                .accessibilityHidden(true)
            Text("기록은 서버로 보내지 않고 이 기기에만 저장해요")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.textTertiary)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Bottom

    private var bottomBar: some View {
        VStack(spacing: 4) {
            Button {
                onStart()
            } label: {
                Text("시작하기")
            }
            .buttonStyle(FilledActionButtonStyle())

            Button {
                onExplore()
            } label: {
                Text("예시 데이터로 둘러볼게요")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accentText)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SoftPressButtonStyle())
            .accessibilityHint("예시 내역과 일정을 넣고 바로 시작해요. 설정 탭에서 지울 수 있어요.")
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(Theme.background)
    }

    // MARK: - Entrance

    private func playEntrance() {
        guard !hasAppeared else { return }
        if reduceMotion {
            hasAppeared = true
        } else {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.8).delay(0.1)) {
                hasAppeared = true
            }
        }
    }
}

// MARK: - Features data

private struct ShellWelcomeFeature: Identifiable {
    let id: Int
    let symbol: String
    let color: PaletteColor
    let title: String
    let message: String
}

private let shellWelcomeFeatures: [ShellWelcomeFeature] = [
    ShellWelcomeFeature(
        id: 0,
        symbol: "calendar",
        color: .blue,
        title: "일정과 지출을 한 달력에",
        message: "그날의 일정과 쓴 돈을 한눈에 확인해요"
    ),
    ShellWelcomeFeature(
        id: 1,
        symbol: "chart.pie.fill",
        color: .green,
        title: "예산은 알아서 챙겨요",
        message: "남은 예산과 하루에 쓸 수 있는 금액을 알려 드려요"
    ),
    ShellWelcomeFeature(
        id: 2,
        symbol: "creditcard.fill",
        color: .orange,
        title: "카드·할부·구독도 한 번에",
        message: "매달 나가는 돈은 날짜가 되면 자동으로 기록돼요"
    )
]
