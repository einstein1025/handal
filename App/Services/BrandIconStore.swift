import Observation
import UIKit

/// 가게·서비스의 공식 아이콘을 앱스토어에서 받아 이 기기에 저장해 두고 쓴다.
///
/// - 회사 그림을 공개된 저장소에 올리지 않으려고 앱에 넣지 않고 받아 온다.
/// - 개인 기록은 보내지 않는다. 무엇을 썼는지와 상관없이 앱이 아는 곳(`Brand.all`) 전체를 한 번에 받는다.
/// - 받지 못하면 조용히 넘어가고(카테고리 아이콘이 보인다) 다음에 앱을 열 때 다시 받는다.
@MainActor
@Observable
final class BrandIconStore {
    static let shared = BrandIconStore()

    /// 앱 번호 → 아이콘
    private(set) var images: [Int: UIImage] = [:]

    /// 앱 번호 → 떼어 낸 로고. 처음 쓸 때 한 번만 만든다
    @ObservationIgnored private var marks: [Int: (icon: UIImage, mark: BrandMark?)] = [:]
    @ObservationIgnored private var loading: Task<Void, Never>? = nil
    @ObservationIgnored private var lastAttempt: Date? = nil

    private init() {}

    /// 아이콘에서 로고만 떼어 낸 것. 아이콘을 아직 못 받았으면 nil.
    func mark(for id: Int) -> BrandMark? {
        guard let icon = images[id] else { return nil }
        if let known = marks[id], known.icon === icon { return known.mark }
        let mark = BrandMark(icon: icon)
        marks[id] = (icon, mark)
        return mark
    }

    /// 저장해 둔 것을 읽고, 없거나 오래된 것만 받는다. 앱이 앞으로 올 때마다 불러도 된다.
    func load() async {
        // 단위 테스트에서는 인터넷을 쓰지 않는다
        guard NSClassFromString("XCTestCase") == nil else { return }
        if let loading {
            await loading.value
            return
        }
        if let lastAttempt, Date().timeIntervalSince(lastAttempt) < 600 { return }
        lastAttempt = Date()
        let task = Task { await self.refresh() }
        loading = task
        await task.value
        loading = nil
    }

    private func refresh() async {
        // 이미 보여 주고 있는 것은 다시 읽지 않는다
        let ids = Brand.all.map(\.id).filter { images[$0] == nil }
        guard !ids.isEmpty else { return }
        let saved = await Task.detached(priority: .utility) { BrandIconFiles.read(ids) }.value
        for (id, image) in saved.images {
            images[id] = image
        }
        guard !saved.outdated.isEmpty else { return }
        let addresses = await BrandIconFiles.addresses(of: saved.outdated)
        let wanted = saved.outdated.compactMap { id in addresses[id].map { (id, $0) } }
        // 한꺼번에 몰아 받지 않는다
        for start in stride(from: 0, to: wanted.count, by: 8) {
            let part = wanted[start..<min(start + 8, wanted.count)]
            await withTaskGroup(of: (Int, UIImage?).self) { group in
                for (id, url) in part {
                    group.addTask { (id, await BrandIconFiles.download(id, from: url)) }
                }
                for await (id, image) in group {
                    if let image { images[id] = image }
                }
            }
        }
    }
}

/// 아이콘 파일을 읽고 받고 저장하는 일 (화면을 막지 않게 따로 돈다)
private enum BrandIconFiles {
    /// 계절마다 아이콘을 바꾸는 가게가 있어서 가끔 다시 받는다
    private static let maxAge: TimeInterval = 30 * 86_400

    private static let folder = URL.cachesDirectory.appending(path: "BrandIcons", directoryHint: .isDirectory)

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 20
        return URLSession(configuration: configuration)
    }()

    private static func file(_ id: Int) -> URL {
        folder.appending(path: String(id) + ".jpg", directoryHint: .notDirectory)
    }

    static func read(_ ids: [Int]) -> (images: [Int: UIImage], outdated: [Int]) {
        var images: [Int: UIImage] = [:]
        var outdated: [Int] = []
        for id in ids {
            let url = file(id)
            guard let data = try? Data(contentsOf: url), let image = decoded(data) else {
                outdated.append(id)
                continue
            }
            images[id] = image
            let savedAt = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if Date().timeIntervalSince(savedAt ?? .distantPast) > maxAge {
                outdated.append(id)
            }
        }
        return (images, outdated)
    }

    private struct Lookup: Decodable {
        struct App: Decodable {
            let trackId: Int?
            let artworkUrl100: String?
        }

        let results: [App]
    }

    /// 앱 번호 → 아이콘 주소
    static func addresses(of ids: [Int]) async -> [Int: URL] {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")
        components?.queryItems = [
            URLQueryItem(name: "id", value: ids.map(String.init).joined(separator: ",")),
            URLQueryItem(name: "country", value: "kr"),
        ]
        guard let url = components?.url,
              let (data, _) = try? await session.data(from: url),
              let lookup = try? JSONDecoder().decode(Lookup.self, from: data) else { return [:] }
        var result: [Int: URL] = [:]
        for app in lookup.results {
            guard let id = app.trackId, let small = app.artworkUrl100,
                  let url = URL(string: small.replacingOccurrences(of: "100x100", with: "180x180")),
                  url.scheme == "https" else { continue }
            result[id] = url
        }
        return result
    }

    static func download(_ id: Int, from url: URL) async -> UIImage? {
        guard let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let image = decoded(data) else { return nil }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file(id), options: .atomic)
        return image
    }

    private static func decoded(_ data: Data) -> UIImage? {
        guard let image = UIImage(data: data), image.size.width > 0 else { return nil }
        return image.preparingForDisplay() ?? image
    }
}
