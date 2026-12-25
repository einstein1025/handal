import SwiftUI

/// 실제 카드처럼 보이는 결제수단 앞면 (가로:세로 = 1.586:1).
/// 결제수단 편집 화면의 미리보기, 결제수단 목록·상세 머리글, 온보딩 카드 등록에 쓴다.
///
/// - 바탕은 카드 그림(`CardArt`). 단색 카드는 `PaletteColor.solidFill` 에 `onSolid` 글자.
/// - 카드 이름(최대 12자)이 길면 줄어들고(최대 30%), 끝 4자리는 항상 보인다.
/// - 가로 160pt 정도의 작은 카드에서는 IC칩을 빼고 여백·글자를 줄여 이름이 아래에서 잘리지 않는다.
///   보통은 가로 폭을 정해서 쓴다 (`.frame(maxWidth: 320)` 또는 격자 칸).
/// - `isArchived`면 채도를 빼고 "보관됨" 표시를 붙인다.
/// - 아주 옅은 같은 색 그림자로 살짝 떠 보인다 (`showsShadow: false`로 끌 수 있다).
///
///     PaymentCardFace(name: name, kind: kind, color: color, lastDigits: lastDigits)
///         .frame(maxWidth: 320)
///     PaymentCardFace(method: method)
///     PaymentCardFace(method: method, amountLabel: "12월에 쓴 돈", amount: 385_300)  // 카드 창의 큰 카드
struct PaymentCardFace: View {
    private let name: String
    private let kind: PaymentKind
    private let palette: PaletteColor
    private let art: CardArt
    private let lastDigits: String
    private let isArchived: Bool
    private let showsShadow: Bool
    private let amountLabel: String?
    private let amount: Won

    /// - Parameters:
    ///   - name: 카드 이름 (비어 있으면 "신용카드"/"체크카드"/"현금")
    ///   - kind: 결제수단 종류
    ///   - color: 카드 색 (단색 카드의 바탕)
    ///   - art: 카드 그림 (nil 이면 색에 맞춘 그림)
    ///   - lastDigits: 끝 4자리 (숫자만 골라 마지막 4자리를 쓴다)
    ///   - isArchived: 보관함 카드면 흐리게
    ///   - showsShadow: 옅은 그림자 (목록 안처럼 촘촘한 곳에서는 끈다)
    ///   - amountLabel: 있으면 아래에 이름 대신 "라벨 + 금액"을 크게 적고, 이름은 위에 적는다
    ///   - amount: 그 금액
    init(
        name: String,
        kind: PaymentKind,
        color: PaletteColor,
        art: CardArt? = nil,
        lastDigits: String = "",
        isArchived: Bool = false,
        showsShadow: Bool = true,
        amountLabel: String? = nil,
        amount: Won = 0
    ) {
        self.name = name
        self.kind = kind
        self.palette = color
        self.art = kind == .cash ? .cash : (art ?? CardArt.standard(for: color))
        self.lastDigits = lastDigits
        self.isArchived = isArchived
        self.showsShadow = showsShadow
        self.amountLabel = amountLabel
        self.amount = amount
    }

    init(method: PaymentMethod, showsShadow: Bool = true, amountLabel: String? = nil, amount: Won = 0) {
        self.init(
            name: method.name,
            kind: method.kind,
            color: method.color,
            art: method.shownArt,
            lastDigits: method.lastDigits,
            isArchived: method.isArchived,
            showsShadow: showsShadow,
            amountLabel: amountLabel,
            amount: amount
        )
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 18, style: .continuous)
    }

    private var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? kind.displayName : trimmed
    }

    private var digits: String {
        String(lastDigits.filter { $0.isNumber }.suffix(4))
    }

    private var ink: Color { CardArtView.ink(for: art, palette: palette) }

    var body: some View {
        // 큰 카드(편집 미리보기)는 IC칩까지, 작은 카드(목록·격자, 높이 ≈ 100pt)는 칩을 빼고 여백을 줄여
        // 카드 이름이 아래에서 잘리지 않게 한다.
        ViewThatFits(in: .vertical) {
            faceContent(isCompact: false)
            faceContent(isCompact: true)
        }
        .foregroundStyle(ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            CardArtView(art: art, palette: palette, showsBottomShade: true)
        }
        .aspectRatio(1.586, contentMode: .fit)
        .clipShape(shape)
        .overlay {
            // 카드 가장자리의 아주 얇은 빛 (어두운 바탕에서도 카드 윤곽이 보인다)
            shape
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.5), Color.white.opacity(0.12)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
        }
        .saturation(isArchived ? 0.15 : 1)
        .opacity(isArchived ? 0.8 : 1)
        .shadow(color: showsShadow && !isArchived ? Color.black.opacity(0.2) : Color.clear, radius: 12, x: 0, y: 7)
        // 카드는 그림이므로 글자가 아주 커져도 모양이 깨지지 않게 상한을 둔다
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func faceContent(isCompact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Text(amountLabel == nil ? kind.displayName : displayName)
                    .font(amountLabel == nil ? Font.footnote.weight(.bold) : Font.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if isArchived {
                    Text("보관됨")
                        .font(.caption2.weight(.bold))
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(ink.opacity(0.18), in: Capsule())
                        .fixedSize()
                }
                Spacer(minLength: 8)
                // 지폐 그림에는 이미 돈 모양이 있다
                if kind.isCard {
                    Image(systemName: "wave.3.right")
                        .font(.subheadline.weight(.semibold))
                        .opacity(0.9)
                        .accessibilityHidden(true)
                }
            }

            Spacer(minLength: isCompact ? 6 : 10)

            if kind.isCard && !isCompact {
                chip
                    .padding(.bottom, 12)
                    .accessibilityHidden(true)
            }

            HStack(alignment: .lastTextBaseline, spacing: 8) {
                bottomText(isCompact: isCompact)
                Spacer(minLength: 8)
                if !digits.isEmpty {
                    Text("•••• " + digits)
                        .font(isCompact ? Font.footnote.weight(.semibold) : Font.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                        .opacity(0.95)
                }
            }
        }
        // 그림의 밝은 자리(구름, 해) 위에서도 글자가 또렷하게
        .shadow(color: Color.black.opacity(art == .plain ? 0 : 0.28), radius: 2, x: 0, y: 1)
        .padding(isCompact ? 12 : 18)
    }

    @ViewBuilder
    private func bottomText(isCompact: Bool) -> some View {
        if let amountLabel {
            VStack(alignment: .leading, spacing: 0) {
                Text(amountLabel)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                AmountText(amount, size: isCompact ? 20 : 24, weight: .bold, color: ink, minimumScale: 0.5, keepsSize: true)
            }
            .layoutPriority(1)
        } else {
            Text(displayName)
                .font(isCompact ? Font.headline : Font.title3.weight(.bold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    /// IC칩 (금색 면 + 가는 선)
    private var chip: some View {
        CardChip()
            .frame(width: 38, height: 28)
    }

    private var accessibilityText: String {
        var parts = [displayName, kind.displayName]
        if let amountLabel {
            parts.append(amountLabel + " " + WonFormat.full(amount))
        }
        if !digits.isEmpty {
            parts.append("끝자리 " + digits)
        }
        if isArchived {
            parts.append("보관됨")
        }
        return parts.joined(separator: ", ")
    }
}

/// 카드의 금색 IC칩
struct CardChip: View {
    var body: some View {
        GeometryReader { proxy in
            let line = max(0.5, proxy.size.width * 0.028)
            RoundedRectangle(cornerRadius: proxy.size.width * 0.16, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(hex: "#FBEDB8"), Color(hex: "#E3BC62")],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay {
                    // 가운데 네모와 가로선
                    ZStack {
                        Rectangle()
                            .fill(Color(hex: "#A97F2E").opacity(0.55))
                            .frame(height: line)
                        RoundedRectangle(cornerRadius: proxy.size.width * 0.08, style: .continuous)
                            .fill(Color(hex: "#F2D98F"))
                            .stroke(Color(hex: "#A97F2E").opacity(0.55), lineWidth: line)
                            .frame(width: proxy.size.width * 0.34, height: proxy.size.height * 0.5)
                    }
                }
        }
        .accessibilityHidden(true)
    }
}
