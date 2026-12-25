import SwiftUI

/// 카드 이름 최대 길이 (결제수단 편집과 같다)
private let shellCardNameLimit = 12
/// "직접 입력" 구역 (이름 칸에 커서가 가면 키보드 위로 끌어올린다)
private let shellCardsCustomSectionID = "shell-cards-custom"

/// 온보딩 3단계: 자주 쓰는 카드 고르기.
/// 위쪽 카드 선반에 고른 카드가 실물처럼 쌓이고, 카드를 누르면 신용·체크가 바뀐다.
struct ShellOnboardingCardsPage: View {
    @Binding private var drafts: [ShellCardDraft]
    @Binding private var newCardKind: PaymentKind
    private let onFinish: () -> Void

    @State private var customName = ""
    @FocusState private var isNameFocused: Bool

    /// - Parameters:
    ///   - drafts: 고른 카드들
    ///   - newCardKind: 새로 고르는 카드의 종류 (신용/체크)
    ///   - onFinish: 마지막 버튼을 눌렀을 때
    init(drafts: Binding<[ShellCardDraft]>, newCardKind: Binding<PaymentKind>, onFinish: @escaping () -> Void) {
        self._drafts = drafts
        self._newCardKind = newCardKind
        self.onFinish = onFinish
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                content
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                bottomBar
            }
            .onChange(of: isNameFocused) { _, focused in
                guard focused else { return }
                revealCustomSection(using: proxy)
            }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 24) {
            ShellOnboardingHeadline(
                title: "자주 쓰는 카드를\n등록해 볼까요?",
                message: "카드별로 얼마나 썼는지, 실적까지 챙겨 드려요. 현금은 이미 준비돼 있어요."
            )
            VStack(alignment: .leading, spacing: 6) {
                shelf
                shelfHint
            }
            kindSection
            presetSection
            customSection
                .id(shellCardsCustomSectionID)
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 16)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }

    /// 키보드가 다 올라온 뒤 "직접 입력" 칸이 키보드·아래 버튼에 가리지 않게 끌어올린다.
    private func revealCustomSection(using proxy: ScrollViewProxy) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 320_000_000)
            withAnimation(Theme.snappy) {
                proxy.scrollTo(shellCardsCustomSectionID, anchor: .bottom)
            }
        }
    }

    // MARK: - Shelf

    private var shelf: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 16) {
                    if drafts.isEmpty {
                        placeholderCard
                            .transition(.opacity)
                    } else {
                        ForEach(drafts) { draft in
                            draftCard(draft)
                                .id(draft.id)
                                .transition(.scale(scale: 0.85).combined(with: .opacity))
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
            .padding(.horizontal, -24)
            .padding(.vertical, -10)
            .onChange(of: drafts.count) { oldCount, newCount in
                guard newCount > oldCount, let last = drafts.last else { return }
                withAnimation(Theme.snappy) {
                    proxy.scrollTo(last.id, anchor: .trailing)
                }
            }
        }
    }

    private var placeholderCard: some View {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
            .strokeBorder(Theme.track, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            .frame(width: 100, height: 158)
            .overlay {
                VStack(spacing: 6) {
                    Image(systemName: "creditcard")
                        .font(.title3)
                        .accessibilityHidden(true)
                    Text("카드를\n고르면\n여기에\n보여요")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.6)
                }
                .foregroundStyle(Theme.textTertiary)
                .padding(10)
            }
            .accessibilityElement(children: .combine)
    }

    private func draftCard(_ draft: ShellCardDraft) -> some View {
        Button {
            toggleKind(of: draft)
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                PaymentCardFace(name: draft.name, kind: draft.kind, color: draft.color, art: draft.art)
                    .padding(.bottom, 8)
                Text(draft.name)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .shrinksOnlyIfNeeded(0.75)
                Text(draft.kind.displayName)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            .frame(width: 100)
        }
        .buttonStyle(SoftPressButtonStyle())
        .accessibilityLabel(draft.name + ", " + draft.kind.displayName)
        .accessibilityHint("두 번 누르면 신용카드와 체크카드를 바꿔요")
        .overlay(alignment: .topTrailing) {
            removeButton(for: draft)
        }
    }

    private func removeButton(for draft: ShellCardDraft) -> some View {
        Button {
            remove(draft)
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Theme.background)
                .frame(width: 24, height: 24)
                .background(Theme.textPrimary, in: Circle())
                .overlay {
                    Circle()
                        .strokeBorder(Theme.background, lineWidth: 2)
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle(scale: 0.9))
        .offset(x: 14, y: -14)
        .accessibilityLabel(draft.name + " 빼기")
    }

    private var shelfHint: some View {
        Text(drafts.isEmpty
             ? "등록하지 않아도 괜찮아요. 설정 탭에서 언제든 추가할 수 있어요."
             : "카드를 누르면 신용카드·체크카드를 바꿀 수 있어요")
            .font(.footnote)
            .foregroundStyle(Theme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Kind

    private var kindSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("추가할 카드 종류")
            SegmentedPicker(selection: $newCardKind, options: [PaymentKind.credit, PaymentKind.debit]) { kind in
                kind.displayName
            }
        }
    }

    // MARK: - Presets

    private var presetSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionTitle("많이 쓰는 카드")
            presetChips
        }
    }

    private var presetChips: some View {
        let layout = ShellFlowLayout(spacing: 8, lineSpacing: 4)
        return layout {
            ForEach(shellCardPresets) { preset in
                presetChip(preset)
            }
        }
    }

    private func presetChip(_ preset: ShellCardPreset) -> some View {
        let added = drafts.contains { $0.name == preset.name }
        return ChipButton(
            preset.name,
            systemImage: added ? "checkmark" : "plus",
            isSelected: added,
            tint: preset.color.onSoft
        ) {
            togglePreset(preset)
        }
        .accessibilityHint(added ? "두 번 누르면 목록에서 빼요" : "두 번 누르면 추가해요")
    }

    // MARK: - Custom

    private var customSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("직접 입력")
            HStack(spacing: 8) {
                nameField
                addButton
            }
            customFootnote
        }
    }

    private var nameField: some View {
        TextField("예: 회사카드", text: $customName)
            .font(.body)
            .foregroundStyle(Theme.textPrimary)
            .focused($isNameFocused)
            .submitLabel(.done)
            .onSubmit(addCustom)
            .autocorrectionDisabled()
            .onChange(of: customName) { _, newValue in
                if newValue.count > shellCardNameLimit {
                    customName = String(newValue.prefix(shellCardNameLimit))
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .background(Theme.elevated, in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous))
            .accessibilityLabel("카드 이름")
    }

    private var addButton: some View {
        Button(action: addCustom) {
            Text("추가")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(canAddCustom ? Theme.textOnAccent : Theme.textTertiary)
                .lineLimit(1)
                .padding(.horizontal, 18)
                .frame(minHeight: 48)
                .background(
                    canAddCustom ? Theme.accent : Theme.elevated,
                    in: RoundedRectangle(cornerRadius: Theme.innerRadius, style: .continuous)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(SoftPressButtonStyle())
        .fixedSize()
        .disabled(!canAddCustom)
        .animation(Theme.quick, value: canAddCustom)
    }

    /// 이미 있는 이름이면 알려 주고, 아니면 글자 수
    private var customFootnote: some View {
        HStack {
            if isDuplicateName {
                Text("이미 고른 카드예요")
                    .foregroundStyle(Theme.warningText)
            }
            Spacer(minLength: 0)
            Text(verbatim: String(customName.count) + "/" + String(shellCardNameLimit))
                .monospacedDigit()
                .foregroundStyle(Theme.textTertiary)
                .accessibilityLabel(String(shellCardNameLimit) + "자 중 " + String(customName.count) + "자")
        }
        .font(.caption)
        .opacity(customName.isEmpty ? 0 : 1)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.textSecondary)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: - Bottom

    private var bottomBar: some View {
        Button {
            onFinish()
        } label: {
            Text(finishTitle)
        }
        .buttonStyle(FilledActionButtonStyle())
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(Theme.background)
    }

    private var finishTitle: String {
        drafts.isEmpty ? "카드 없이 시작할게요" : "카드 " + String(drafts.count) + "개 등록하고 시작하기"
    }

    // MARK: - Helpers

    private var trimmedCustomName: String {
        customName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isDuplicateName: Bool {
        let name = trimmedCustomName
        return !name.isEmpty && drafts.contains { $0.name == name }
    }

    private var canAddCustom: Bool {
        !trimmedCustomName.isEmpty && !isDuplicateName
    }

    // MARK: - Actions

    private func togglePreset(_ preset: ShellCardPreset) {
        if drafts.contains(where: { $0.name == preset.name }) {
            withAnimation(Theme.snappy) {
                drafts.removeAll { $0.name == preset.name }
            }
        } else {
            add(name: preset.name, color: preset.color)
        }
    }

    private func addCustom() {
        guard canAddCustom else {
            if trimmedCustomName.isEmpty {
                isNameFocused = false
            } else {
                Haptics.warning()
            }
            return
        }
        add(name: String(trimmedCustomName.prefix(shellCardNameLimit)), color: nextCustomColor())
        Haptics.lightImpact()
        customName = ""
    }

    private func add(name: String, color: PaletteColor) {
        let art = CardArt.suggested(for: color, used: Set(drafts.map { $0.art }))
        let draft = ShellCardDraft(name: name, kind: newCardKind, color: color, art: art)
        withAnimation(Theme.snappy) {
            drafts.append(draft)
        }
    }

    private func remove(_ draft: ShellCardDraft) {
        Haptics.lightImpact()
        withAnimation(Theme.snappy) {
            drafts.removeAll { $0.id == draft.id }
        }
    }

    private func toggleKind(of draft: ShellCardDraft) {
        guard let index = drafts.firstIndex(where: { $0.id == draft.id }) else { return }
        Haptics.selection()
        withAnimation(Theme.snappy) {
            drafts[index].kind = drafts[index].kind == .credit ? .debit : .credit
        }
    }

    /// 직접 입력한 카드 색: 아직 안 쓴 색부터 차례로
    private func nextCustomColor() -> PaletteColor {
        let used = Set(drafts.map { $0.color })
        if let unused = shellCustomCardColors.first(where: { !used.contains($0) }) {
            return unused
        }
        return shellCustomCardColors[drafts.count % shellCustomCardColors.count]
    }
}

// MARK: - Presets data

private struct ShellCardPreset: Identifiable {
    let name: String
    let color: PaletteColor
    var id: String { name }
}

private let shellCardPresets: [ShellCardPreset] = [
    ShellCardPreset(name: "국민카드", color: .orange),
    ShellCardPreset(name: "신한카드", color: .blue),
    ShellCardPreset(name: "삼성카드", color: .indigo),
    ShellCardPreset(name: "현대카드", color: .gray),
    ShellCardPreset(name: "롯데카드", color: .red),
    ShellCardPreset(name: "우리카드", color: .teal),
    ShellCardPreset(name: "하나카드", color: .mint),
    ShellCardPreset(name: "카카오뱅크", color: .yellow),
    ShellCardPreset(name: "토스뱅크", color: .cyan),
    ShellCardPreset(name: "아빠카드", color: .purple),
    ShellCardPreset(name: "엄마카드", color: .pink)
]

private let shellCustomCardColors: [PaletteColor] = [
    .blue, .orange, .purple, .green, .pink, .teal, .indigo, .red, .mint, .brown
]
