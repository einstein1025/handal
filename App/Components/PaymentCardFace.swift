import SwiftUI

/// 실제 카드처럼 보이는 결제수단 앞면 (가로:세로 = 1.586:1).
/// 결제수단 편집 화면의 미리보기, 결제수단 목록·상세 머리글, 온보딩 카드 등록에 쓴다.
///
/// - 색: `PaletteColor.solidFill` (실물 카드처럼 라이트/다크 모두 같은 색). 글자는 `onSolid`
///   (흰색, 노랑·민트·하늘 카드는 어두운 글자).
/// - 카드 이름(최대 12자)이 길면 줄어들고(최대 30%), 끝 4자리는 항상 보인다.
/// - 가로 160pt 정도의 작은 카드에서는 IC칩을 빼고 여백·글자를 줄여 이름이 아래에서 잘리지 않는다.
///   보통은 가로 폭을 정해서 쓴다 (`.frame(maxWidth: 320)` 또는 격자 칸).
/// - `isArchived`면 채도를 빼고 "보관됨" 표시를 붙인다.
/// - 아주 옅은 같은 색 그림자로 살짝 떠 보인다 (`showsShadow: false`로 끌 수 있다).
///
///     PaymentCardFace(name: name, kind: kind, color: color, lastDigits: lastDigits)
///         .frame(maxWidth: 320)
///     PaymentCardFace(method: method)
struct PaymentCardFace: View {
    private let name: String
    private let kind: PaymentKind
    private let palette: PaletteColor
    private let lastDigits: String
    private let isArchived: Bool
    private let showsShadow: Bool

    /// - Parameters:
    ///   - name: 카드 이름 (비어 있으면 "신용카드"/"체크카드"/"현금")
    ///   - kind: 결제수단 종류
    ///   - color: 카드 색
    ///   - lastDigits: 끝 4자리 (숫자만 골라 마지막 4자리를 쓴다)
    ///   - isArchived: 보관함 카드면 흐리게
    ///   - showsShadow: 옅은 그림자 (목록 안처럼 촘촘한 곳에서는 끈다)
    init(
        name: String,
        kind: PaymentKind,
        color: PaletteColor,
        lastDigits: String = "",
        isArchived: Bool = false,
        showsShadow: Bool = true
    ) {
        self.name = name
        self.kind = kind
        self.palette = color
        self.lastDigits = lastDigits
        self.isArchived = isArchived
        self.showsShadow = showsShadow
    }

    init(method: PaymentMethod, showsShadow: Bool = true) {
        self.init(
            name: method.name,
            kind: method.kind,
            color: method.color,
            lastDigits: method.lastDigits,
            isArchived: method.isArchived,
            showsShadow: showsShadow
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

    private var ink: Color { palette.onSolid }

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
            ZStack(alignment: .topTrailing) {
                palette.solidFill
                // 은은한 원 장식 (그라데이션 없이 반투명 면만)
                Circle()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 200, height: 200)
                    .offset(x: 80, y: -100)
                Circle()
                    .fill(Color.white.opacity(0.07))
                    .frame(width: 140, height: 140)
                    .offset(x: 30, y: 70)
            }
        }
        .aspectRatio(1.586, contentMode: .fit)
        .clipShape(shape)
        .overlay {
            // 카드 가장자리의 아주 얇은 빛 (어두운 바탕에서도 카드 윤곽이 보인다)
            shape
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.75)
                .allowsHitTesting(false)
        }
        .saturation(isArchived ? 0.15 : 1)
        .opacity(isArchived ? 0.8 : 1)
        .shadow(color: showsShadow && !isArchived ? palette.solidFill.opacity(0.28) : Color.clear, radius: 14, x: 0, y: 8)
        // 카드는 그림이므로 글자가 아주 커져도 모양이 깨지지 않게 상한을 둔다
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func faceContent(isCompact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Text(kind.displayName)
                    .font(.footnote.weight(.bold))
                    .lineLimit(1)
                    .opacity(0.9)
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
                Image(systemName: kind == .cash ? "banknote.fill" : "wave.3.right")
                    .font(.subheadline.weight(.semibold))
                    .opacity(0.85)
                    .accessibilityHidden(true)
            }

            Spacer(minLength: isCompact ? 6 : 10)

            if kind.isCard && !isCompact {
                chip
                    .padding(.bottom, 12)
                    .accessibilityHidden(true)
            }

            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(displayName)
                    .font(isCompact ? Font.headline : Font.title3.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                if !digits.isEmpty {
                    Text("•••• " + digits)
                        .font(isCompact ? Font.footnote.weight(.semibold) : Font.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                        .opacity(0.9)
                }
            }
        }
        .padding(isCompact ? 12 : 18)
    }

    /// IC칩 (반투명 면 + 가는 선 두 줄)
    private var chip: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(ink.opacity(0.28))
            .frame(width: 36, height: 26)
            .overlay {
                VStack(spacing: 6) {
                    Rectangle().fill(ink.opacity(0.22)).frame(height: 0.75)
                    Rectangle().fill(ink.opacity(0.22)).frame(height: 0.75)
                }
                .padding(.horizontal, 4)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .stroke(ink.opacity(0.25), lineWidth: 0.5)
            }
    }

    private var accessibilityText: String {
        var parts = [displayName, kind.displayName]
        if !digits.isEmpty {
            parts.append("끝자리 " + digits)
        }
        if isArchived {
            parts.append("보관됨")
        }
        return parts.joined(separator: ", ")
    }
}
