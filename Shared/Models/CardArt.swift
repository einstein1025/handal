import Foundation

/// 카드 앞면에 찍는 무늬. 색은 카드 색(`PaletteColor`)이 정하고, 무늬는 이것이 정한다.
/// 그리는 방법은 `CardPrint.swift` 에 있다.
enum CardArt: String, Codable, CaseIterable, Hashable, Sendable {
    /// 반의반 원 타일 네 장
    case tiles
    /// 큰 동그라미와 작은 동그라미
    case circles
    /// 겹겹이 놓인 둥근 띠
    case arcs
    /// 비스듬한 줄
    case stripes
    /// 체크
    case check
    /// 꽃
    case flower
    /// 물결
    case waves
    /// 카드 이름 첫 글자를 크게
    case letter
    /// 지폐 (현금에만 쓰고 고를 수는 없다)
    case cash
    /// 무늬 없이 카드 색 한 가지
    case plain

    /// 카드에 고를 수 있는 무늬
    static let choices: [CardArt] = [.tiles, .circles, .arcs, .stripes, .check, .flower, .waves, .letter, .plain]

    /// 자동으로 나눠 주는 무늬 (글자·단색은 직접 고를 때만)
    static let automatic: [CardArt] = [.tiles, .arcs, .flower, .circles, .check, .waves, .stripes]

    /// 무늬를 고르지 않은 카드는 카드 색과 어울리는 무늬로 보여 준다
    static func standard(for color: PaletteColor) -> CardArt {
        switch color {
        case .orange, .indigo: return .tiles
        case .blue, .purple: return .arcs
        case .pink, .red: return .flower
        case .yellow, .teal: return .circles
        case .green, .gray: return .check
        case .cyan, .brown: return .waves
        case .mint: return .stripes
        }
    }

    /// 새 카드에 처음 줄 무늬: 색과 어울리는 무늬를 이미 다른 카드가 쓰면 아직 안 쓴 무늬를 준다
    static func suggested(for color: PaletteColor, used: Set<CardArt>) -> CardArt {
        let matching = standard(for: color)
        guard used.contains(matching) else { return matching }
        return automatic.first { !used.contains($0) } ?? matching
    }

    /// 무늬가 없는 카드에 서로 다른 무늬를 나눠 준다. 이미 고른 무늬는 바꾸지 않는다.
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
    /// 화면에 보여 줄 무늬: 현금은 늘 지폐, 카드는 고른 무늬 (없으면 색에 맞춘 무늬)
    var shownArt: CardArt {
        if isCash { return .cash }
        guard let art, art != .cash else { return CardArt.standard(for: color) }
        return art
    }
}
