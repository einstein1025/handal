import AppIntents
import Observation

/// 앱 밖의 버튼(잠금 화면·제어 센터·동작 버튼)이 앱을 열면서 남기는 "이 화면을 열어 줘" 쪽지.
///
/// 버튼은 위젯처럼 주소(handal://…)로 앱을 열 수 없어서, 앱이 켜진 뒤 `OpenQuickEntryIntent` 가 여기에 적고
/// `HandalApp` 이 꺼내 딥링크와 같은 길로 처리한다. 앱이 꺼져 있었다면 첫 화면이 뜰 때까지 여기에 남아 있다.
@MainActor
@Observable
final class OpenRequest {
    static let shared = OpenRequest()

    private(set) var link: HandalDeepLink?

    func open(_ link: HandalDeepLink) {
        self.link = link
    }

    /// 꺼내면 비운다 (같은 버튼을 또 눌러도 다시 열리게)
    func take() -> HandalDeepLink? {
        defer { link = nil }
        return link
    }
}

/// 버튼이 열 수 있는 화면
enum OpenTarget: String, AppEnum {
    case quickEntry

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "화면")
    static let caseDisplayRepresentations: [OpenTarget: DisplayRepresentation] = [
        .quickEntry: DisplayRepresentation(title: "빠른 입력")
    ]
}

/// 앱을 열고 빠른 입력 창을 바로 띄운다 (사용자 요청 2026-12-27: 잠금 화면에서 빠른 입력으로).
///
/// 이 파일은 앱과 위젯 양쪽에 들어 있어야 한다. 그래야 아이폰이 앱을 앞으로 띄운 뒤 `perform` 을 앱에서 실행한다.
struct OpenQuickEntryIntent: OpenIntent {
    static let title: LocalizedStringResource = "빠른 입력 열기"
    static let description = IntentDescription("한 줄로 적는 빠른 입력 창을 바로 열어요")

    @Parameter(title: "화면", default: .quickEntry)
    var target: OpenTarget

    @MainActor
    func perform() async throws -> some IntentResult {
        OpenRequest.shared.open(.quickEntry)
        return .result()
    }
}
