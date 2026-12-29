import AppIntents
import Foundation
import os

// 임시 시험: 위젯 단추가 글자 칸을 띄울 수 있는지. 앱에는 넣지 않는다.

enum LabLog {
    static let log = Logger(subsystem: "handal.lab", category: "record")
    static func mark(_ text: String) {
        let place = Bundle.main.bundleURL.lastPathComponent
        log.log("\(text, privacy: .public) @ \(place, privacy: .public)")
    }
}

/// A: 값이 비어 있는 채로 위젯 단추에 붙인다
struct LabAskIntent: AppIntent {
    static let title: LocalizedStringResource = "시험 비워 두기"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(
        title: "적을 내용",
        inputOptions: String.IntentInputOptions(keyboardType: .default, capitalizationType: .none, autocorrect: false),
        requestValueDialog: "무엇을 적을까요? 시험"
    )
    var line: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        LabLog.mark("A perform \(line)")
        return .result(dialog: "받았어요 \(line)")
    }
}

/// B: 돌아가는 도중에 묻는다
struct LabAskInsideIntent: AppIntent {
    static let title: LocalizedStringResource = "시험 안에서 묻기"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "적을 내용")
    var line: String?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        LabLog.mark("B start")
        do {
            let text = try await $line.requestValue("무엇을 적을까요? 시험")
            LabLog.mark("B got \(text)")
            return .result(dialog: "받았어요 \(text)")
        } catch {
            LabLog.mark("B failed \(String(describing: error))")
            throw error
        }
    }
}

/// C: 다른 일로 넘긴다
struct LabChainIntent: AppIntent {
    static let title: LocalizedStringResource = "시험 넘기기"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    func perform() async throws -> some IntentResult & OpensIntent {
        LabLog.mark("C start")
        return .result(opensIntent: LabAskIntent())
    }
}

/// D: 위젯이 아니라 앱 쪽에서 돌며 묻는다
struct LabAppAskIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "시험 앱에서 묻기"
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "적을 내용")
    var line: String?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        LabLog.mark("D start")
        do {
            let text = try await $line.requestValue("무엇을 적을까요? 시험")
            LabLog.mark("D got \(text)")
            return .result(dialog: "받았어요 \(text)")
        } catch {
            LabLog.mark("D failed \(String(describing: error))")
            throw error
        }
    }
}
