import Foundation

/// 앱 데이터를 JSON 파일 하나(`handal-data.json`)로 저장하고 불러온다.
///
/// - 파일 위치: App Group 컨테이너. 앱과 위젯이 같은 파일을 본다.
///   그룹 이름은 `AppGroupResolver` 가 찾는다 (SideStore 로 설치하면 이름 뒤에 팀 ID 가 붙는다).
///   컨테이너를 쓸 수 없으면(App Group 없음, 서명 안 된 시뮬레이터 빌드) Application Support/Handal 을 쓴다.
/// - App Group 없이 쓰던 파일이 있으면, App Group 을 처음 쓸 수 있게 됐을 때 그쪽으로 옮긴다 (앱에서만).
/// - 위젯 확장에서는 읽기 전용으로 동작한다 (손상 파일 사본도 만들지 않는다).
/// - 테스트에서는 `init(directory:)` 로 임시 폴더를 지정한다.
final class DataFileStore: @unchecked Sendable {
    /// 불러온 결과
    enum LoadStatus: Equatable, Sendable {
        /// 파일을 정상적으로 읽음
        case loaded
        /// 파일이 없어 기본 데이터로 시작 (첫 실행)
        case missing
        /// 파일이 손상되어 기본 데이터로 시작. 원래 파일은 backupURL 에 복사해 둠 (실패하면 nil)
        case recoveredFromCorruption(backupURL: URL?)
        /// 파일은 있지만 읽을 수 없음 (권한 등). 기본 데이터를 돌려주며, 이 상태에서는 덮어쓰지 않는 게 안전하다.
        case unreadable
    }

    enum StoreError: LocalizedError {
        /// 한달 백업 형식이 아님
        case invalidBackup
        /// 파일을 읽을 수 없음
        case unreadableFile

        var errorDescription: String? {
            switch self {
            case .invalidBackup: return "한달 백업 파일이 아니에요"
            case .unreadableFile: return "파일을 읽을 수 없어요"
            }
        }
    }

    static let fileName = "handal-data.json"

    /// 앱·위젯 공용 저장소
    static let shared = DataFileStore()

    /// 데이터 파일이 있는 폴더
    let directoryURL: URL
    /// 위젯처럼 읽기만 하는 곳인지
    let isReadOnly: Bool
    /// App Group 컨테이너를 쓰는지 (false 면 Application Support 대체 경로 — 위젯이 데이터를 못 본다)
    let usesAppGroup: Bool
    /// 실제로 쓰는 App Group 이름 (App Group 을 못 쓰면 nil)
    let appGroupIdentifier: String?

    /// 데이터 파일 경로
    var fileURL: URL { directoryURL.appendingPathComponent(DataFileStore.fileName) }

    /// App Group 컨테이너(없으면 Application Support/Handal)를 쓴다. 위젯 확장(.appex)이면 읽기 전용.
    convenience init() {
        let isExtension = Bundle.main.bundleURL.pathExtension.lowercased() == "appex"
        if let group = AppGroupResolver.resolve() {
            if !isExtension {
                let legacyDirectory = DataFileStore.fallbackDirectory()
                let migrated = DataFileStore.migrateLegacyFileIfNeeded(from: legacyDirectory, to: group.containerURL)
                let legacyFile = legacyDirectory.appendingPathComponent(DataFileStore.fileName)
                let groupFile = group.containerURL.appendingPathComponent(DataFileStore.fileName)
                if !migrated,
                   FileManager.default.fileExists(atPath: legacyFile.path),
                   !FileManager.default.fileExists(atPath: groupFile.path) {
                    // 옮기지 못했다: 이번 실행은 옛 폴더를 그대로 쓰고, 다음 실행에서 다시 옮긴다
                    // (빈 App Group 폴더로 시작하면 다음 저장 때 파일이 생겨 다시는 옮기지 못한다)
                    self.init(directory: legacyDirectory, isReadOnly: false, usesAppGroup: false)
                    return
                }
            }
            self.init(directory: group.containerURL, isReadOnly: isExtension, usesAppGroup: true, appGroupIdentifier: group.identifier)
        } else {
            self.init(directory: DataFileStore.fallbackDirectory(), isReadOnly: isExtension, usesAppGroup: false)
        }
    }

    /// 지정한 폴더를 쓴다 (테스트용).
    init(directory: URL, isReadOnly: Bool = false, usesAppGroup: Bool = false, appGroupIdentifier: String? = nil) {
        self.directoryURL = directory
        self.isReadOnly = isReadOnly
        self.usesAppGroup = usesAppGroup
        self.appGroupIdentifier = appGroupIdentifier
    }

    /// 데이터 파일이 있는지
    var fileExists: Bool {
        FileManager.default.fileExists(atPath: fileURL.path)
    }

    // MARK: - Load / Save

    /// 데이터를 불러온다. 파일이 없거나 손상되었으면 기본 데이터. 항상 `DefaultData.ensureEssentials` 를 거친다.
    func load() -> AppData {
        loadWithStatus().data
    }

    /// 데이터와 불러온 상태를 함께 돌려준다.
    func loadWithStatus() -> (data: AppData, status: LoadStatus) {
        guard fileExists else {
            return (DataFileStore.makeDefaults(), .missing)
        }

        let raw: Data
        do {
            raw = try Data(contentsOf: fileURL)
        } catch {
            return (DataFileStore.makeDefaults(), .unreadable)
        }

        do {
            var decoded = try DataFileStore.decode(raw)
            // 읽지 못해 건너뛴 항목이 있으면, 다음 저장으로 사라지기 전에 원본을 따로 남겨 둔다.
            // (같은 내용의 사본이 이미 있으면 다시 만들지 않는다 — 저장 전까지 실행할 때마다 사본이 쌓이지 않게)
            if !isReadOnly, DataFileStore.droppedItemCount(raw: raw, decoded: decoded) > 0,
               !hasPreservedCopy(of: raw, label: "partial") {
                _ = preserveCurrentFile(label: "partial")
            }
            DefaultData.ensureEssentials(&decoded)
            return (decoded, .loaded)
        } catch {
            let backupURL = isReadOnly ? nil : preserveCorruptFile()
            return (DataFileStore.makeDefaults(), .recoveredFromCorruption(backupURL: backupURL))
        }
    }

    /// 원본 JSON 배열 길이와 디코딩된 개수를 비교해, 읽지 못하고 건너뛴 항목 수를 센다.
    /// (`ensureEssentials` 를 거치기 전의 값을 넘겨야 한다.)
    static func droppedItemCount(raw: Data, decoded: AppData) -> Int {
        guard let object = try? JSONSerialization.jsonObject(with: raw),
              let dictionary = object as? [String: Any] else { return 0 }
        let pairs: [(key: String, decodedCount: Int)] = [
            ("transactions", decoded.transactions.count),
            ("events", decoded.events.count),
            ("paymentMethods", decoded.paymentMethods.count),
            ("categories", decoded.categories.count),
            ("recurringRules", decoded.recurringRules.count),
        ]
        var dropped = 0
        for pair in pairs {
            let rawCount = (dictionary[pair.key] as? [Any])?.count ?? 0
            dropped += max(0, rawCount - pair.decodedCount)
        }
        return dropped
    }

    /// 원자적으로 저장한다 (쓰는 도중에 위젯이 읽어도 깨진 파일을 보지 않는다).
    /// 읽기 전용 저장소(위젯 확장)에서는 아무것도 쓰지 않는다 — 위젯의 오래된 사본이 앱 데이터를 덮어쓰지 않게.
    func save(_ data: AppData) throws {
        guard !isReadOnly else { return }
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let encoded = try DataFileStore.encode(data)
        try encoded.write(to: fileURL, options: .atomic)
    }

    // MARK: - Backup

    /// 백업 파일을 임시 폴더에 만든다: `한달-백업-yyyy-MM-dd.json`
    func exportBackup(_ data: AppData, now: Date = Date(), calendar: Calendar = .app) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("HandalBackup", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(DataFileStore.backupFileName(now: now, calendar: calendar))
        let encoded = try DataFileStore.encode(data, pretty: true)
        try encoded.write(to: url, options: .atomic)
        return url
    }

    /// 백업 파일을 읽어 검증한 데이터를 돌려준다 (fileImporter 의 보안 범위 URL 도 처리).
    func importBackup(from url: URL) throws -> AppData {
        let isAccessing = url.startAccessingSecurityScopedResource()
        defer {
            if isAccessing {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let raw: Data
        do {
            raw = try Data(contentsOf: url)
        } catch {
            throw StoreError.unreadableFile
        }
        return try DataFileStore.decodeBackup(raw)
    }

    /// 백업 파일 이름: `한달-백업-yyyy-MM-dd.json`
    static func backupFileName(now: Date = Date(), calendar: Calendar = .app) -> String {
        "한달-백업-\(DayKey(date: now, calendar: calendar).description).json"
    }

    /// 백업 데이터 검증 + 디코딩. 한달 데이터의 키가 하나도 없으면 invalidBackup.
    static func decodeBackup(_ raw: Data) throws -> AppData {
        guard let object = try? JSONSerialization.jsonObject(with: raw),
              let dictionary = object as? [String: Any] else {
            throw StoreError.invalidBackup
        }
        let knownKeys: Set<String> = [
            "schemaVersion", "transactions", "events", "paymentMethods", "categories", "recurringRules", "settings",
        ]
        guard dictionary.keys.contains(where: { knownKeys.contains($0) }) else {
            throw StoreError.invalidBackup
        }
        guard var decoded = try? decode(raw) else {
            throw StoreError.invalidBackup
        }
        // 항목이 잔뜩 있는데 하나도 읽지 못했다면 한달 백업이 아니라고 본다 (지금 데이터를 빈 데이터로 덮어쓰지 않게).
        let listKeys = ["transactions", "events", "paymentMethods", "categories", "recurringRules"]
        var rawItemCount = 0
        for key in listKeys {
            rawItemCount += (dictionary[key] as? [Any])?.count ?? 0
        }
        let decodedItemCount = decoded.transactions.count + decoded.events.count + decoded.paymentMethods.count
            + decoded.categories.count + decoded.recurringRules.count
        if rawItemCount > 0 && decodedItemCount == 0 {
            throw StoreError.invalidBackup
        }
        DefaultData.ensureEssentials(&decoded)
        return decoded
    }

    // MARK: - Coding

    /// 날짜는 ISO 8601, 키는 정렬해서 저장한다.
    static func makeEncoder(pretty: Bool = false) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = pretty ? [.sortedKeys, .prettyPrinted] : [.sortedKeys]
        return encoder
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    static func encode(_ data: AppData, pretty: Bool = false) throws -> Data {
        try makeEncoder(pretty: pretty).encode(data)
    }

    static func decode(_ raw: Data) throws -> AppData {
        try makeDecoder().decode(AppData.self, from: raw)
    }

    // MARK: - Private

    private static func makeDefaults() -> AppData {
        var initial = DefaultData.makeInitial()
        DefaultData.ensureEssentials(&initial)
        return initial
    }

    /// App Group 을 쓸 수 없을 때 쓰는 폴더: Application Support/Handal
    static func fallbackDirectory() -> URL {
        let fileManager = FileManager.default
        let base = (try? fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("Handal", isDirectory: true)
    }

    /// App Group 없이 쓰던 데이터 파일을 App Group 폴더로 옮긴다.
    /// - App Group 쪽에 이미 데이터 파일이 있으면 아무것도 하지 않는다 (덮어쓰지 않는다).
    /// - 임시 이름으로 복사한 뒤 이름을 바꿔서, 위젯이 반쯤 복사된 파일을 읽지 않게 한다.
    /// - 옮긴 뒤 옛 파일은 `handal-data.migrated-<시각>.json` 으로 이름을 바꿔 남겨 둔다 (다시 옮기거나 옛 내용을 읽지 않게).
    /// - Returns: 옮겼으면 true
    @discardableResult
    static func migrateLegacyFileIfNeeded(from legacyDirectory: URL, to groupDirectory: URL, now: Date = Date()) -> Bool {
        let fileManager = FileManager.default
        guard legacyDirectory.standardizedFileURL.path != groupDirectory.standardizedFileURL.path else { return false }
        let legacyFile = legacyDirectory.appendingPathComponent(fileName)
        let groupFile = groupDirectory.appendingPathComponent(fileName)
        guard fileManager.fileExists(atPath: legacyFile.path),
              !fileManager.fileExists(atPath: groupFile.path) else { return false }

        let staging = groupDirectory.appendingPathComponent("handal-data.migrating.json")
        do {
            try fileManager.createDirectory(at: groupDirectory, withIntermediateDirectories: true)
            if fileManager.fileExists(atPath: staging.path) {
                try fileManager.removeItem(at: staging)
            }
            try fileManager.copyItem(at: legacyFile, to: staging)
            try fileManager.moveItem(at: staging, to: groupFile)
        } catch {
            try? fileManager.removeItem(at: staging)
            return false
        }
        let retired = legacyDirectory.appendingPathComponent("handal-data.migrated-\(Int(now.timeIntervalSince1970)).json")
        try? fileManager.moveItem(at: legacyFile, to: retired)
        return true
    }

    /// 손상된 파일을 `handal-data.corrupt-<timestamp>.json` 으로 복사해 둔다.
    private func preserveCorruptFile() -> URL? {
        preserveCurrentFile(label: "corrupt")
    }

    /// 지금 데이터 파일을 `handal-data.<label>-<timestamp>.json` 으로 복사해 둔다.
    private func preserveCurrentFile(label: String) -> URL? {
        let fileManager = FileManager.default
        let stamp = Int(Date().timeIntervalSince1970)
        let target = directoryURL.appendingPathComponent("handal-data.\(label)-\(stamp).json")
        do {
            if fileManager.fileExists(atPath: target.path) {
                try fileManager.removeItem(at: target)
            }
            try fileManager.copyItem(at: fileURL, to: target)
            return target
        } catch {
            return nil
        }
    }

    /// `handal-data.<label>-*.json` 중 raw 와 내용이 같은 사본이 이미 있는지
    private func hasPreservedCopy(of raw: Data, label: String) -> Bool {
        let prefix = "handal-data.\(label)-"
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: directoryURL.path) else { return false }
        for name in names where name.hasPrefix(prefix) {
            if let existing = try? Data(contentsOf: directoryURL.appendingPathComponent(name)), existing == raw {
                return true
            }
        }
        return false
    }
}
