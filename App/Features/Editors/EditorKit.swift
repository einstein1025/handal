import SwiftUI
import UIKit

// 편집 화면들이 함께 쓰는 작은 부품 (W3 전용, 이름은 모두 Editor 로 시작).

// MARK: - EditorClosing

/// 저장을 누른 편집 창을 닫는 방법
@MainActor
enum EditorClosing {
    /// 창을 먼저 내리고 저장은 그 바로 뒤에 한다.
    /// 저장하면 캘린더와 가계부를 함께 다시 계산하느라 화면이 잠깐 바쁘다. 먼저 저장하면 단추를 누르고 나서
    /// 창이 한 박자 늦게 움직인다. 저장할 내용은 부르기 전에 다 만들어 두고 넘긴다.
    static func close(_ dismiss: DismissAction, thenSave save: @escaping @MainActor () -> Void) {
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 60_000_000)
            save()
        }
    }
}

// MARK: - EditorDefaults

enum EditorDefaults {
    /// 금액 입력 상한 (9억 9,999만 9,999원)
    static let maxAmount: Won = 999_999_999
    /// 상한을 넘었을 때 금액 아래에 잠깐 보여 주는 문장
    static let limitMessage = "최대 999,999,999원까지 입력할 수 있어요"

    /// 지출 키패드 위 빠른 입력 칩 (+1천 +5천 +1만 +5만)
    static let expenseQuickAmounts: [Won] = [1_000, 5_000, 10_000, 50_000]
    /// 수입은 단위가 커서 큰 칩 (+1만 +5만 +10만 +50만)
    static let incomeQuickAmounts: [Won] = [10_000, 50_000, 100_000, 500_000]

    /// 시각 문구: 20 → "오후 8시", 9 → "오전 9시", 0 → "오전 12시"
    static func hourText(_ hour: Int) -> String {
        let clamped = min(max(hour, 0), 23)
        let period = clamped < 12 ? "오전" : "오후"
        var display = clamped % 12
        if display == 0 {
            display = 12
        }
        return period + " " + String(display) + "시"
    }

    /// 빠른 입력 칩 글자: 1,000 → "+1천", 50,000 → "+5만", 1,000,000 → "+100만"
    static func quickChipLabel(_ value: Won) -> String {
        if value >= 10_000 && value % 10_000 == 0 {
            return "+" + WonFormat.number(value / 10_000) + "만"
        }
        if value >= 1_000 && value % 1_000 == 0 {
            return "+" + WonFormat.number(value / 1_000) + "천"
        }
        return "+" + WonFormat.number(value)
    }

    /// 금액 위의 물음: 오늘이면 "얼마를 썼나요?", 다른 날이면 날짜를 함께 묻는다.
    /// 키패드가 날짜 줄을 가려서, 다른 날에 적고 있다는 걸 모른 채 저장하기 쉽기 때문이다.
    static func amountQuestion(kind: TransactionKind, day: DayKey, today: DayKey) -> String {
        if day == today {
            return kind == .expense ? "얼마를 썼나요?" : "얼마가 들어왔나요?"
        }
        let date = dayPhrase(day, today: today) + "에 "
        if day > today {
            return date + (kind == .expense ? "얼마가 나가나요?" : "얼마가 들어오나요?")
        }
        return date + (kind == .expense ? "얼마를 썼나요?" : "얼마가 들어왔나요?")
    }

    /// 새 내역을 저장한 뒤의 안내: "지출을 저장했어요" / "12월 20일 지출을 저장했어요"
    static func savedMessage(kind: TransactionKind, day: DayKey, today: DayKey) -> String {
        let text = kind.displayName + "을 저장했어요"
        return day == today ? text : dayPhrase(day, today: today) + " " + text
    }

    /// 새 일정을 넣은 뒤의 안내: "일정을 추가했어요" / "1월 3일에 일정을 추가했어요"
    static func addedEventMessage(day: DayKey, today: DayKey) -> String {
        let text = "일정을 추가했어요"
        return day == today ? text : dayPhrase(day, today: today) + "에 " + text
    }

    /// "12월 20일" (다른 해면 "2027년 1월 3일")
    private static func dayPhrase(_ day: DayKey, today: DayKey) -> String {
        day.year == today.year ? DateText.monthDayLong(day) : DateText.fullDate(day)
    }

    /// 앞뒤 공백 제거
    static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 제목처럼 한 줄이어야 하는 값에 줄바꿈이 들어왔을 때 고친 값.
    /// 여러 줄로 보이는 입력칸(axis: .vertical)은 리턴 키가 줄바꿈으로 들어온다.
    /// - 리턴 키(줄바꿈만 더해짐): 줄바꿈을 빼서 원래 값으로 돌리고 isReturn = true
    /// - 리턴 키와 함께 자동 고침·텍스트 대치가 적용됨(맨 끝에 줄바꿈 하나): 고친 글은 두고 isReturn = true
    /// - 여러 줄을 붙여 넣음: 줄마다 앞뒤 공백을 빼고 한 칸 띄어 한 줄로 잇는다
    /// - 줄바꿈이 없으면 nil (고칠 것 없음)
    static func singleLine(old: String, new: String) -> (text: String, isReturn: Bool)? {
        guard new.contains(where: \.isNewline) else { return nil }
        if new.filter({ !$0.isNewline }) == old {
            return (old, true)
        }
        if !old.contains(where: \.isNewline),
           new.filter(\.isNewline).count == 1,
           new.last?.isNewline == true {
            return (String(new.dropLast()), true)
        }
        let joined = new.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return (joined, false)
    }

    /// 가로 스크롤 칩처럼 폭을 정할 수 없는 곳에서 쓰는 글자 줄이기 ("스타벅스 리저브 강남…")
    static func shortened(_ text: String, limit: Int) -> String {
        let clean = trimmed(text)
        guard limit > 1, clean.count > limit else { return clean }
        return String(clean.prefix(limit - 1)) + "…"
    }

    /// 가장 최근에 직접 기록한 지출의 결제수단 (보관하지 않은 것만). 매일 기록할 때 한 번 덜 누르게.
    @MainActor
    static func recentPaymentMethodID(in store: AppStore) -> UUID? {
        let activeIDs = Set(store.activePaymentMethods.map { $0.id })
        let recent = store.data.transactions
            .filter { $0.kind == .expense && $0.recurringRuleID == nil && $0.paymentMethodID != nil }
            .max { $0.createdAt < $1.createdAt }
        guard let id = recent?.paymentMethodID, activeIDs.contains(id) else { return nil }
        return id
    }
}

// MARK: - EditorShakeEffect

/// 금액 한도를 넘었을 때 좌우로 살짝 흔든다. `animatableData` 를 1 올릴 때마다 한 번 흔들리고, 갈수록 잦아든다.
/// 아이폰의 "동작 줄이기"를 켰으면 `travel: 0` 을 준다.
///
///     .modifier(EditorShakeEffect(animatableData: CGFloat(shakeCount)))
///     withAnimation(.linear(duration: 0.4)) { shakeCount += 1 }
struct EditorShakeEffect: GeometryEffect {
    var animatableData: CGFloat
    var travel: CGFloat
    var shakes: Double

    init(animatableData: CGFloat, travel: CGFloat = 7, shakes: Double = 3) {
        self.animatableData = animatableData
        self.travel = travel
        self.shakes = shakes
    }

    func effectValue(size: CGSize) -> ProjectionTransform {
        let progress = Double(animatableData)
        let part = progress - progress.rounded(.down)
        let wave = sin(progress * Double.pi * 2 * shakes) * (1 - part)
        let offset = travel * CGFloat(wave)
        return ProjectionTransform(CGAffineTransform(translationX: offset, y: 0))
    }
}

// MARK: - EditorAmountHeader

/// 편집 화면 맨 위의 큰 금액 (토스 송금 화면 느낌).
/// 누르면 금액 키패드가 열리고, 입력 중에는 금액 옆에서 커서가 깜빡인다.
struct EditorAmountHeader: View {
    private let label: String
    private let amount: Won
    private let kind: TransactionKind
    private let isActive: Bool
    private let shakeCount: Int
    private let warning: String?
    private let detail: String?
    private let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 32

    init(
        label: String,
        amount: Won,
        kind: TransactionKind,
        isActive: Bool,
        shakeCount: Int = 0,
        warning: String? = nil,
        detail: String? = nil,
        action: @escaping () -> Void
    ) {
        self.label = label
        self.amount = amount
        self.kind = kind
        self.isActive = isActive
        self.shakeCount = shakeCount
        self.warning = warning
        self.detail = detail
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Text(label)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
                    .shrinksOnlyIfNeeded(0.85)
                amountLine
                    .modifier(EditorShakeEffect(animatableData: CGFloat(shakeCount), travel: reduceMotion ? 0 : 7))
                helperLine
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(amountText)
        .accessibilityHint(accessibilityHintText)
        .accessibilityAddTraits(.isButton)
    }

    private var amountLine: some View {
        HStack(alignment: .center, spacing: 3) {
            Text(amountText)
                .font(.system(size: amountSize, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(amountColor)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText(value: Double(amount)))
                .layoutPriority(1)
            if isActive {
                EditorBlinkingCaret(height: amountSize * 0.9)
            } else {
                // 눌러서 금액을 고칠 수 있다는 표시
                Image(systemName: "pencil")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textTertiary)
                    .padding(.leading, 5)
            }
            Spacer(minLength: 0)
        }
        // 숫자가 굴러가는 동안 옆의 커서도 함께 밀린다
        .animation(Theme.quick, value: amount)
    }

    @ViewBuilder
    private var helperLine: some View {
        if let warning {
            Text(warning)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.dangerText)
                .shrinksOnlyIfNeeded(0.75)
        } else if isActive {
            // "1만 2,000원" 줄은 자릿수를 확인하는 적는 동안에만 보인다 (다 적은 화면에서는 같은 금액이 두 번이 된다).
            // 적는 동안에는 높이가 바뀌어 화면이 들썩이지 않게 빈 줄도 자리를 차지한다
            Text(unitsText)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .shrinksOnlyIfNeeded(0.75)
        }
    }

    private var amountText: String {
        let number = WonFormat.number(max(0, amount)) + "원"
        if kind == .income && amount > 0 {
            return "+" + number
        }
        return number
    }

    private var unitsText: String {
        amount >= 10_000 ? WonFormat.koreanUnits(amount) : " "
    }

    private var amountColor: Color {
        if amount <= 0 { return Theme.textTertiary }
        return kind == .income ? Theme.income : Theme.textPrimary
    }

    private var accessibilityHintText: String {
        isActive ? "아래 키패드로 금액을 입력해요" : "두 번 탭하면 금액을 입력해요"
    }
}

/// 금액 옆에서 깜빡이는 커서
struct EditorBlinkingCaret: View {
    private let height: CGFloat

    init(height: CGFloat) {
        self.height = height
    }

    var body: some View {
        TimelineView(.periodic(from: Date(), by: 0.5)) { context in
            let phase = Int(context.date.timeIntervalSinceReferenceDate * 2) % 2
            Capsule()
                .fill(Theme.accentStrong)
                .frame(width: 3, height: height)
                .opacity(phase == 0 ? 1 : 0.12)
                .animation(.easeInOut(duration: 0.18), value: phase)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - EditorAmountStep

/// 금액만 적는 단계의 모양 (지출·수입 창과 고정 지출·수입 창이 함께 쓴다).
/// 숫자판이 떠 있는 동안에는 다른 카드를 숨겨서, 숫자판이 내용을 가리는 느낌이 없게 한다.
enum EditorAmountStep {
    /// 금액 위 여백. 숫자판 위 남는 자리의 가운데쯤에 오게 한다 (작은 아이폰에서도 다 보이는 크기)
    static let topPadding: CGFloat = 56

    /// 숫자판이 내려가면 나머지 카드가 살짝 올라오며 나타난다 ("동작 줄이기"를 켜면 옅어지기만 한다)
    @MainActor static var fieldsTransition: AnyTransition {
        if UIAccessibility.isReduceMotionEnabled { return .opacity }
        return AnyTransition.offset(y: 28).combined(with: .opacity)
    }

    /// 금액 단계와 그다음 단계 모두 흰 바탕 (카드는 옅은 회색이라 구분된다)
    static let background: Color = Theme.background
}

// MARK: - EditorKeypadPanel

/// 화면 아래에서 올라오는 금액 입력판: 빠른 입력 칩 + AmountKeypad + 확인 버튼.
/// 바탕은 화면과 같은 색이라 떠 있는 판처럼 보이지 않는다 (`Theme.background` 바탕 위에 둔다).
struct EditorKeypadPanel: View {
    @Binding private var amount: Won
    private let maxAmount: Won
    private let quickAmounts: [Won]
    private let confirmTitle: String
    private let isConfirmEnabled: Bool
    private let onExceed: () -> Void
    private let onConfirm: () -> Void

    @State private var warningCount = 0
    @State private var chipTapCount = 0

    init(
        amount: Binding<Won>,
        maxAmount: Won = EditorDefaults.maxAmount,
        quickAmounts: [Won] = EditorDefaults.expenseQuickAmounts,
        confirmTitle: String = "확인",
        isConfirmEnabled: Bool = true,
        onExceed: @escaping () -> Void = {},
        onConfirm: @escaping () -> Void
    ) {
        self._amount = amount
        self.maxAmount = maxAmount
        self.quickAmounts = quickAmounts
        self.confirmTitle = confirmTitle
        self.isConfirmEnabled = isConfirmEnabled
        self.onExceed = onExceed
        self.onConfirm = onConfirm
    }

    var body: some View {
        VStack(spacing: 8) {
            if !quickAmounts.isEmpty {
                quickRow
            }
            AmountKeypad(amount: $amount, maxAmount: maxAmount, onExceed: onExceed)
            Button(action: onConfirm) {
                Text(confirmTitle)
            }
            .buttonStyle(FilledActionButtonStyle())
            .disabled(!isConfirmEnabled)
            .padding(.top, 4)
        }
        .padding(.horizontal, Theme.screenPadding)
        .padding(.bottom, 8)
        .background {
            Theme.background
                .ignoresSafeArea(edges: .bottom)
        }
        .sensoryFeedback(.warning, trigger: warningCount)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: chipTapCount)
    }

    private var quickRow: some View {
        HStack(spacing: 8) {
            ForEach(quickAmounts, id: \.self) { value in
                quickChip(value)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private func quickChip(_ value: Won) -> some View {
        Button {
            add(value)
        } label: {
            Text(EditorDefaults.quickChipLabel(value))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(Theme.elevated, in: Capsule())
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
        .accessibilityLabel(WonFormat.full(value) + " 더하기")
    }

    private func add(_ value: Won) {
        let current = max(0, amount)
        let (sum, overflow) = current.addingReportingOverflow(value)
        if overflow || sum > maxAmount {
            warningCount += 1
            onExceed()
            return
        }
        amount = sum
        chipTapCount += 1
    }
}

// MARK: - EditorSaveBar

/// 화면 아래에 붙어 있는 큰 저장 버튼.
/// `isProminent: false` 면 회색 보조 버튼 (금액이 없을 때 "금액 입력하기"처럼 다음 할 일을 알려 줄 때).
struct EditorSaveBar: View {
    private let title: String
    private let isEnabled: Bool
    private let isProminent: Bool
    private let action: () -> Void

    init(title: String, isEnabled: Bool, isProminent: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.isEnabled = isEnabled
        self.isProminent = isProminent
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
        }
        .buttonStyle(FilledActionButtonStyle(isProminent: isProminent))
        .disabled(!isEnabled)
        .padding(.horizontal, Theme.screenPadding)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background {
            Theme.background
                .ignoresSafeArea(edges: .bottom)
        }
        .background(alignment: .top) {
            // 내용이 버튼 뒤로 지나갈 때 뚝 잘리지 않고 부드럽게 사라지게 (날짜 창의 아래 버튼과 같다)
            LinearGradient(
                colors: [Theme.background.opacity(0), Theme.background],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 16)
            .offset(y: -16)
            .allowsHitTesting(false)
        }
    }
}

// MARK: - EditorToggleRow

/// 카드 안의 켜고 끄는 줄: 제목 + 작은 설명(여러 줄 가능) + 스위치
struct EditorToggleRow: View {
    private let title: String
    private let caption: String?
    private let captionColor: Color
    @Binding private var isOn: Bool

    init(title: String, caption: String? = nil, captionColor: Color = Theme.textSecondary, isOn: Binding<Bool>) {
        self.title = title
        self.caption = caption
        self.captionColor = captionColor
        self._isOn = isOn
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.callout)
                    .foregroundStyle(Theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let caption, !caption.isEmpty {
                    Text(caption)
                        .font(.footnote)
                        .foregroundStyle(captionColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(Theme.accentStrong)
        .padding(.vertical, 8)
        .frame(minHeight: 48)
    }
}

// MARK: - EditorActionRow

/// 편집 화면 아래쪽 동작 줄 ("복사해서 새로 기록", "삭제" 등)
struct EditorActionRow: View {
    private let title: String
    private let systemImage: String
    private let tint: Color
    private let action: () -> Void

    init(title: String, systemImage: String, tint: Color = Theme.accentText, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.callout.weight(.semibold))
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPressButtonStyle(horizontalBleed: 0))
    }
}

// MARK: - EditorFieldLabel

/// 카드 안 입력칸 위의 작은 제목 ("내용", "카드 이름") + 오른쪽 보조 글자(글자 수 등)
struct EditorFieldLabel: View {
    private let title: String
    private let trailing: String?

    init(_ title: String, trailing: String? = nil) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let trailing {
                Text(trailing)
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
    }
}

// MARK: - Single-line title input

extension View {
    /// 길면 여러 줄로 보이는 제목 입력칸(`TextField(…, axis: .vertical)`)에 붙인다.
    /// 줄바꿈은 값에 남기지 않는다. 리턴 키를 누르면 onReturn (다음 칸으로·키보드 닫기).
    func editorSingleLineText(_ text: Binding<String>, onReturn: @escaping () -> Void) -> some View {
        onChange(of: text.wrappedValue) { oldValue, newValue in
            guard let fixed = EditorDefaults.singleLine(old: oldValue, new: newValue) else { return }
            text.wrappedValue = fixed.text
            if fixed.isReturn {
                onReturn()
            }
        }
    }
}

// MARK: - Discard guard

extension View {
    /// 편집 화면의 "취소" 버튼 + 작성 중일 때 "변경사항 버리기" 확인.
    /// 작성 중에는 "취소"를 누르든 창을 아래로 밀든 똑같이 묻는다 (아이폰 기본 캘린더와 같다).
    /// NavigationStack 안쪽 내용에 붙인다.
    func editorDiscardGuard(isDirty: Bool, onCancel: @escaping () -> Void) -> some View {
        modifier(EditorDiscardGuardModifier(isDirty: isDirty, onCancel: onCancel))
    }
}

private struct EditorDiscardGuardModifier: ViewModifier {
    let isDirty: Bool
    let onCancel: () -> Void

    @Environment(AppRouter.self) private var router
    @State private var isConfirming = false
    /// 라우터에 작성 중 상태를 알릴 때 쓰는 이 편집 화면의 이름표
    @State private var editorID = UUID()

    func body(content: Content) -> some View {
        content
            // 작성 중이면 위젯·알림을 눌러도 이 화면을 덮지 않는다 (HandalApp.onOpenURL)
            .onAppear {
                router.setEditor(editorID, isDirty: isDirty)
            }
            .onChange(of: isDirty) { _, dirty in
                router.setEditor(editorID, isDirty: dirty)
            }
            .onDisappear {
                router.setEditor(editorID, isDirty: false)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        if isDirty {
                            askToDiscard()
                        } else {
                            onCancel()
                        }
                    }
                    // 확인 창은 누른 버튼에 붙인다 (iOS 26 부터는 붙인 자리에서 피어난다)
                    .confirmationDialog("작성 중인 내용이 있어요", isPresented: $isConfirming, titleVisibility: .visible) {
                        Button("변경사항 버리기", role: .destructive) {
                            onCancel()
                        }
                        Button("계속 편집", role: .cancel) {}
                    } message: {
                        Text("지금 닫으면 바꾼 내용이 저장되지 않아요")
                    }
                }
            }
            .interactiveDismissDisabled(isDirty)
            .background {
                EditorDismissAttemptObserver {
                    if isDirty {
                        askToDiscard()
                    }
                }
            }
    }

    private func askToDiscard() {
        guard !isConfirming else { return }
        Haptics.warning()
        isConfirming = true
    }
}
