import Foundation

/// 처음 실행할 때 넣는 기본 데이터 (현금 + 기본 카테고리).
enum DefaultData {
    static func makeInitial() -> AppData {
        var data = AppData()
        data.paymentMethods = [cashMethod]
        data.categories = makeCategories()
        return data
    }

    /// 기본 결제수단 "현금" (삭제할 수 없다)
    static var cashMethod: PaymentMethod {
        PaymentMethod(id: PaymentMethod.cashID, name: "현금", kind: .cash, color: .green, sortOrder: 0)
    }

    private static let expenseSeeds: [(name: String, symbol: String, color: PaletteColor)] = [
        ("식비", "fork.knife", .orange),
        ("카페", "cup.and.saucer.fill", .brown),
        ("교통", "bus.fill", .blue),
        ("쇼핑", "bag.fill", .pink),
        ("생활", "house.fill", .teal),
        ("구독", "play.rectangle.fill", .purple),
        ("통신", "iphone", .indigo),
        ("의료", "cross.case.fill", .red),
        ("문화", "ticket.fill", .mint),
        ("교육", "book.fill", .green),
        ("선물", "gift.fill", .yellow),
        ("여행", "airplane", .cyan),
        ("기타", "ellipsis.circle.fill", .gray),
    ]

    private static let incomeSeeds: [(name: String, symbol: String, color: PaletteColor)] = [
        ("월급", "banknote.fill", .blue),
        ("용돈", "heart.fill", .pink),
        ("알바비", "briefcase.fill", .indigo),
        ("부수입", "sparkles", .yellow),
        ("환급", "arrow.uturn.backward.circle.fill", .teal),
        ("이자", "percent", .green),
        ("기타", "ellipsis.circle.fill", .gray),
    ]

    static func makeCategories() -> [LedgerCategory] {
        var result: [LedgerCategory] = []
        for (index, seed) in expenseSeeds.enumerated() {
            result.append(LedgerCategory(kind: .expense, name: seed.name, symbol: seed.symbol, color: seed.color, sortOrder: index))
        }
        for (index, seed) in incomeSeeds.enumerated() {
            result.append(LedgerCategory(kind: .income, name: seed.name, symbol: seed.symbol, color: seed.color, sortOrder: index))
        }
        return result
    }

    /// 현금 결제수단이나 카테고리가 빠져 있으면 채워 넣는다. (백업 복원·데이터 손상 대비)
    static func ensureEssentials(_ data: inout AppData) {
        if !data.paymentMethods.contains(where: { $0.id == PaymentMethod.cashID }) {
            data.paymentMethods.insert(cashMethod, at: 0)
        }
        let defaults = makeCategories()
        for kind in TransactionKind.allCases where !data.categories.contains(where: { $0.kind == kind }) {
            data.categories.append(contentsOf: defaults.filter { $0.kind == kind })
        }
    }

    /// 이름으로 카테고리 ID 찾기 (예시 데이터 등에서 사용)
    static func categoryID(named name: String, kind: TransactionKind, in data: AppData) -> UUID? {
        data.categories.first(where: { $0.kind == kind && $0.name == name })?.id
    }
}
