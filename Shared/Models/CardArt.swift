import Foundation

/// 카드 앞면 그림. 지갑 속 카드, 카드 창, 결제수단 고르기에서 같은 그림으로 카드를 알아본다.
/// 그림 파일과 색은 `CardArt+Style.swift` 에 있다.
enum CardArt: String, Codable, CaseIterable, Hashable, Sendable {
    /// 노을
    case sunset
    /// 달밤
    case moon
    /// 벚꽃
    case blossom
    /// 바다
    case sea
    /// 들판
    case meadow
    /// 오로라
    case aurora
    /// 눈마을
    case snow
    /// 지폐 (현금에만 쓰고 고를 수는 없다)
    case cash
    /// 그림 없이 카드 색 한 가지
    case plain

    /// 카드에 고를 수 있는 그림 (단색 제외)
    static let pictures: [CardArt] = [.sunset, .moon, .blossom, .sea, .meadow, .aurora, .snow]

    /// 그림을 고르지 않은 카드는 카드 색과 어울리는 그림으로 보여 준다
    static func standard(for color: PaletteColor) -> CardArt {
        switch color {
        case .blue, .gray: return .snow
        case .indigo: return .moon
        case .purple: return .aurora
        case .pink: return .blossom
        case .red, .orange, .yellow, .brown: return .sunset
        case .green: return .meadow
        case .mint, .teal, .cyan: return .sea
        }
    }

    /// 새 카드에 처음 줄 그림: 색과 어울리는 그림을 이미 다른 카드가 쓰면 아직 안 쓴 그림을 준다
    static func suggested(for color: PaletteColor, used: Set<CardArt>) -> CardArt {
        let matching = standard(for: color)
        guard used.contains(matching) else { return matching }
        return pictures.first { !used.contains($0) } ?? matching
    }

    /// 그림이 없는 카드에 서로 다른 그림을 나눠 준다. 이미 고른 그림은 바꾸지 않는다.
    /// - Returns: 바뀐 카드가 있으면 true
    @discardableResult
    static func fillMissing(in methods: inout [PaymentMethod]) -> Bool {
        var used = Set(methods.compactMap { $0.isCash ? nil : $0.art })
        var changed = false
        let order = methods.indices.sorted { methods[$0].sortOrder < methods[$1].sortOrder }
        for index in order where !methods[index].isCash && methods[index].art == nil {
            let art = suggested(for: methods[index].color, used: used)
            methods[index].art = art
            used.insert(art)
            changed = true
        }
        return changed
    }
}

extension PaymentMethod {
    /// 화면에 보여 줄 그림: 현금은 늘 지폐, 카드는 고른 그림 (없으면 색에 맞춘 그림)
    var shownArt: CardArt {
        if isCash { return .cash }
        guard let art, art != .cash else { return CardArt.standard(for: color) }
        return art
    }
}
