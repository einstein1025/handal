import Foundation

/// 앱과 위젯이 함께 쓰는 App Group 을 찾는다.
///
/// - Xcode 로 설치하면 Info.plist 의 `AppGroupIdentifier`(예: `group.com.hong.handal`)를 그대로 쓴다.
/// - SideStore 로 설치하면 그룹 이름 뒤에 팀 ID 가 붙는다(예: `group.com.hong.handal.ABCDE12345`).
///   이 이름은 설치할 때 함께 들어오는 프로비저닝 프로필(`embedded.mobileprovision`)과,
///   SideStore 0.7.0-alpha 까지는 Info.plist 의 `ALTAppGroups` 에도 적혀 있다.
///
/// 후보를 정해진 순서로 시도해 컨테이너가 열리는 첫 그룹을 쓴다.
/// 앱과 위젯이 같은 규칙으로 고르고, SideStore 는 둘에게 같은 그룹을 주므로 같은 폴더를 보게 된다.
enum AppGroupResolver {
    /// 기본 App Group ID 가 들어 있는 Info.plist 키 (앱·위젯 Info.plist 모두에 있다)
    static let infoKey = "AppGroupIdentifier"
    /// AltStore·SideStore(0.7.0-alpha 까지)가 실제 그룹 이름을 적어 두는 Info.plist 키
    static let sideloadInfoKey = "ALTAppGroups"
    /// 프로필의 Entitlements 안에서 App Group 목록이 들어 있는 키
    static let entitlementKey = "com.apple.security.application-groups"
    /// 설치할 때 들어오는 프로비저닝 프로필 파일 이름 (앱과 위젯 번들 안에 각각 있다)
    static let profileFileName = "embedded.mobileprovision"

    struct Resolution: Equatable {
        /// 실제로 쓰는 그룹 이름
        let identifier: String
        /// 그 그룹의 폴더
        let containerURL: URL
    }

    /// 지금 실행 중인 앱(또는 위젯)이 열 수 있는 그룹과 그 폴더. 하나도 없으면 nil.
    static func resolve(bundle: Bundle = .main, fileManager: FileManager = .default) -> Resolution? {
        let list = candidates(
            base: declaredIdentifier(in: bundle),
            provisioned: provisionedGroups(in: bundle),
            sideloaded: bundle.object(forInfoDictionaryKey: sideloadInfoKey) as? [String] ?? []
        )
        for identifier in list {
            // iOS 에서는 권한이 없는 그룹이면 nil 을 돌려준다
            if let url = fileManager.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
                return Resolution(identifier: identifier, containerURL: url)
            }
        }
        return nil
    }

    /// Info.plist 에 적힌 기본 그룹 (빈 값이나 치환되지 않은 `$(…)` 값이면 nil)
    static func declaredIdentifier(in bundle: Bundle) -> String? {
        guard let raw = bundle.object(forInfoDictionaryKey: infoKey) as? String else { return nil }
        return normalized(raw)
    }

    /// 앞뒤 공백을 지우고, 비었거나 치환되지 않은 값이면 nil
    static func normalized(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("$(") else { return nil }
        return trimmed
    }

    /// 시도할 순서
    /// 1. 기본 그룹 그대로 (Xcode 로 설치했을 때)
    /// 2. 기본 그룹 + "." 로 시작하는 그룹 (SideStore 가 팀 ID 를 붙인 것). 짧은 것부터, 같으면 사전 순.
    /// 3. 2가 하나도 없고, 프로필·Info.plist 에 적힌 그룹이 딱 하나면 그 그룹
    /// - Parameters:
    ///   - base: Info.plist 의 기본 그룹
    ///   - provisioned: 프로비저닝 프로필에 적힌 그룹
    ///   - sideloaded: Info.plist `ALTAppGroups` 에 적힌 그룹
    static func candidates(base: String?, provisioned: [String], sideloaded: [String]) -> [String] {
        let known = Array(Set((provisioned + sideloaded).compactMap(normalized)))
            .sorted { lhs, rhs in
                lhs.count != rhs.count ? lhs.count < rhs.count : lhs < rhs
            }
        var result: [String] = []
        func append(_ identifier: String) {
            if !result.contains(identifier) {
                result.append(identifier)
            }
        }

        var suffixed: [String] = []
        if let base {
            append(base)
            suffixed = known.filter { $0.hasPrefix(base + ".") }
            for identifier in suffixed {
                append(identifier)
            }
        }
        if suffixed.isEmpty, known.count == 1 {
            append(known[0])
        }
        return result
    }

    /// 번들 안 프로비저닝 프로필에 적힌 그룹 (프로필이 없으면 빈 배열 — App Store·TestFlight 설치, 시뮬레이터)
    static func provisionedGroups(in bundle: Bundle) -> [String] {
        let url = bundle.bundleURL.appendingPathComponent(profileFileName)
        guard let data = try? Data(contentsOf: url) else { return [] }
        return provisionedGroups(fromProfile: data)
    }

    /// 프로필 파일(서명된 CMS 안에 XML plist 가 들어 있다)에서 Entitlements → App Group 목록을 꺼낸다.
    /// 만료일은 보지 않는다 (SideStore 는 7일마다 새 프로필만 설치하고 이 파일은 그대로 둔다).
    static func provisionedGroups(fromProfile data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else {
            return []
        }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let object = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil),
              let dictionary = object as? [String: Any],
              let entitlements = dictionary["Entitlements"] as? [String: Any],
              let groups = entitlements[entitlementKey] as? [String] else {
            return []
        }
        return groups
    }
}
