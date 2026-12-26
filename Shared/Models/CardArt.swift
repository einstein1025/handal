import Foundation

/// 카드 앞면. 기본은 무늬 없는 단색이고 (사용자 요청 2026-12-27), 원하면 카드 창의 "꾸미기"에서 무늬를 고른다.
/// 색은 카드 색(`PaletteColor`)이 정하고, 무늬는 이것이 정한다.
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
    /// 무늬 없이 카드 색 한 가지 (기본)
    case plain

    /// 카드에 고를 수 있는 무늬
    static let choices: [CardArt] = [.plain, .tiles, .circles, .arcs, .stripes, .check, .flower, .waves, .letter]

    /// 예전 버전이 카드마다 저절로 나눠 주던 무늬 (글자는 직접 골라야만 생긴다)
    private static let formerlyAutomatic: Set<CardArt> = [.tiles, .arcs, .flower, .circles, .check, .waves, .stripes]

    /// 예전 버전이 나눠 준 무늬를 단색으로 바꾼다 (한 번만, `AppSettings.hasPlainCards`).
    /// - Returns: 바뀐 카드의 원래 무늬 (되돌리기용)
    static func makePlain(in methods: inout [PaymentMethod]) -> [UUID: CardArt] {
        var previous: [UUID: CardArt] = [:]
        for index in methods.indices where !methods[index].isCash {
            guard let art = methods[index].art, formerlyAutomatic.contains(art) else { continue }
            previous[methods[index].id] = art
            methods[index].art = .plain
        }
        return previous
    }
}

extension PaymentMethod {
    /// 화면에 보여 줄 무늬: 현금은 늘 지폐, 카드는 고른 무늬 (없으면 단색)
    var shownArt: CardArt {
        if isCash { return .cash }
        guard let art, art != .cash else { return .plain }
        return art
    }
}
