import AppIntents
import OSLog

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
    case needsMore(QuickAddQuestion)
    /// 지금은 저장할 수 없다
    case refused(String)
}

/// 되물을 말과, 답을 이어 붙일 글
struct QuickAddQuestion: Equatable {
    /// "점심, 얼마였나요?"
    let ask: String
    /// 지금까지 적은 글
    var text: String = ""
    /// 몇 번째 줄이 모자란지
    var line: Int = 0
    /// 그 줄에서 이름은 알아들었는지. 이름까지 아는데 답을 못 알아들었으면 그 답은 버린다
    var hasName: Bool = false

    /// 답을 이은 글. 되묻는 말에는 다듬은 이름만 보이므로("GS25, 얼마였나요?") 답에 이름을 또 적어도 한 번만 남긴다
    func joined(with answer: String) -> String {
        var lines = QuickEntryParser.lines(of: text)
        guard lines.indices.contains(line) else { return answer }
        let written = lines[line].trimmingCharacters(in: .whitespacesAndNewlines)
        let more = answer.precomposedStringWithCanonicalMapping.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !written.isEmpty, !more.contains(written) else {
            lines[line] = more
            return lines.joined(separator: "\n")
        }
        let known = Set((written + " " + ShopName.natural(written)).lowercased().split(whereSeparator: \.isWhitespace))
        let words = ShopName.natural(more).split(whereSeparator: \.isWhitespace)
        let added = words.filter { !known.contains(Substring($0.lowercased())) }
        lines[line] = ([written] + added.map(String.init)).joined(separator: " ")
        return lines.joined(separator: "\n")
    }
}

/// 단축어와 앱의 저장소를 이어 주는 창구. 앱이 켜질 때 `HandalApp` 이 채운다 (화면 없이 뒤에서 켜질 때도).
/// 화면과 같은 저장소에 적어야, 켜져 있던 앱이 옛 내용으로 덮어쓰지 않는다.
@MainActor
final class QuickAddDesk {
    static let shared = QuickAddDesk()

    /// 적은 글을 저장한다. 되물은 뒤에는 그 답과 물었던 것을 함께 넘긴다
    var add: (@MainActor (_ text: String, _ question: QuickAddQuestion?) async -> QuickAddAnswer)?
}

/// 저장하지 못한 까닭. 아이폰이 그대로 보여 준다
struct QuickAddError: Error, CustomLocalizedStringResourceConvertible {
    let reason: String

    var localizedStringResource: LocalizedStringResource { "\(reason)" }
}

/// 시험용: 한 번 실행하는 동안 이어지는 기억
final class QuickAddSession: @unchecked Sendable {
    let id = UUID().uuidString.prefix(4)
    var question: QuickAddQuestion?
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

    private let session = QuickAddSession()

    static var parameterSummary: some ParameterSummary {
        Summary("한달에 \(\.$line) 적기")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let add = QuickAddDesk.shared.add else {
            throw QuickAddError(reason: "적지 못했어요. 한달을 열어 적어 주세요")
        }
        let log = Logger(subsystem: "handal.probe", category: "QuickAdd")
        log.notice("QuickAdd probe perform \(session.id, privacy: .public) line=\(line, privacy: .public) question=\(session.question?.ask ?? "-", privacy: .public)")
        if session.question != nil || line.contains("과자") {
            let asked = session.question
            session.question = nil
            switch await add(line, asked) {
            case .needsMore(let question):
                session.question = question
                throw $line.needsValueError("\(question.ask)")
            case .saved(let message):
                return .result(dialog: "\(message)")
            case .refused(let reason):
                throw QuickAddError(reason: reason)
            }
        }
        var answer = await add(line, nil)
        // 세 번까지만 되묻는다. 마지막 답도 꼭 읽어 본 다음에 그만둔다
        for _ in 0..<3 {
            guard case .needsMore(let question) = answer else { break }
            let more = try await $line.requestValue("\(question.ask)")
            answer = await add(more, question)
        }
        switch answer {
        case .saved(let message):
            return .result(dialog: "\(message)")
        case .refused(let reason):
            throw QuickAddError(reason: reason)
        case .needsMore:
            throw QuickAddError(reason: "알아듣지 못했어요. 한달을 열어 적어 주세요")
        }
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
