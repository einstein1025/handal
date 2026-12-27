import AppIntents

// 앱을 열지 않고 한 줄로 적기 (사용자 요청 2026-12-28: 다른 가계부처럼 잠금 화면에서 바로).
//
// 위젯과 우리가 만든 버튼에는 글자 칸이 없지만, 단축어는 모자란 값을 아이폰이 대신 물어봐 준다.
// 그래서 사람이 잠금 화면에 아이폰의 '단축어' 버튼을 놓고 "바로 적기"를 고르면, 앱을 열지 않고 글자 칸만 뜬다.
//
// 이 파일은 앱에만 둔다. 위젯에도 들어 있으면 아이폰이 위젯 쪽에서 실행할 수 있는데, 거기서는 저장할 수 없다.

/// 앱을 열지 않고 적은 결과
enum QuickAddAnswer: Equatable {
    /// 저장했다. 어떻게 적었는지 들려준다
    case saved(String)
    /// 모자란 것이 있다 (금액이나 일정 이름). 저장하지 않고 되묻는다
    case needsMore(String)
    /// 지금은 저장할 수 없다
    case refused(String)
}

/// 단축어와 앱의 저장소를 이어 주는 창구. 앱이 켜질 때 `HandalApp` 이 채운다 (화면 없이 뒤에서 켜질 때도).
/// 화면과 같은 저장소에 적어야, 켜져 있던 앱이 옛 내용으로 덮어쓰지 않는다.
@MainActor
final class QuickAddDesk {
    static let shared = QuickAddDesk()

    var add: (@MainActor (String) async -> QuickAddAnswer)?

    /// 되물어 받은 답을 처음 글에 잇는다. 답에 처음 글까지 다시 적었으면 답만 쓴다
    static func joined(_ text: String, _ more: String) -> String {
        let first = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let second = more.trimmingCharacters(in: .whitespacesAndNewlines)
        if first.isEmpty || second.contains(first) { return second }
        return first + " " + second
    }
}

/// 저장하지 못한 까닭. 아이폰이 그대로 보여 준다
struct QuickAddError: Error, CustomLocalizedStringResourceConvertible {
    let reason: String

    var localizedStringResource: LocalizedStringResource { "\(reason)" }
}

/// 바로 적기: 아이폰이 띄운 글자 칸에 한 줄로 적으면 앱을 열지 않고 저장한다.
struct QuickAddIntent: AppIntent {
    static let title: LocalizedStringResource = "바로 적기"
    static let description = IntentDescription("한달을 열지 않고 지출, 수입, 일정을 한 줄로 적어요")
    /// 적기만 하고 아무것도 보여 주지 않으므로 잠긴 채로도 된다 (버튼에 따라 아이폰이 먼저 얼굴을 확인할 수 있다)
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    /// 기본값이 없어서 실행할 때마다 아이폰이 물어본다. 자판 종류를 정하지 않으면 한글 자판이 안 나올 수 있다
    @Parameter(
        title: "적을 내용",
        inputOptions: String.IntentInputOptions(keyboardType: .default, capitalizationType: .none, autocorrect: false),
        requestValueDialog: "무엇을 적을까요? 예) 점심 12000"
    )
    var line: String

    static var parameterSummary: some ParameterSummary {
        Summary("한달에 \(\.$line) 적기")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let add = QuickAddDesk.shared.add else {
            throw QuickAddError(reason: "적지 못했어요. 한달을 열어 적어 주세요")
        }
        var text = line
        for _ in 0..<3 {
            switch await add(text) {
            case .saved(let message):
                return .result(dialog: "\(message)")
            case .needsMore(let question):
                let more = try await $line.requestValue("\(question)")
                text = QuickAddDesk.joined(text, more)
            case .refused(let reason):
                throw QuickAddError(reason: reason)
            }
        }
        throw QuickAddError(reason: "알아듣지 못했어요. 한달을 열어 적어 주세요")
    }
}

/// 단축어 앱, 잠금 화면의 단축어 버튼, Siri 에서 바로 고를 수 있게 내놓는다. 앱을 한 번 열면 나타난다.
struct HandalShortcuts: AppShortcutsProvider {
    static let shortcutTileColor: ShortcutTileColor = .yellow

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: QuickAddIntent(),
            phrases: [
                "\(.applicationName)에 바로 적기",
                "\(.applicationName) 바로 적기",
                "\(.applicationName)에 적어 줘",
            ],
            shortTitle: "바로 적기",
            systemImageName: "square.and.pencil"
        )
    }
}
