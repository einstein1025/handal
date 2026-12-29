import Observation
import UIKit

/// 가게·서비스의 공식 아이콘을 앱스토어(앱이 없는 곳은 공식 홈페이지)에서 받아 이 기기에 저장해 두고 쓴다.
///
/// - 회사 그림을 공개된 저장소에 올리지 않으려고 앱에 넣지 않고 받아 온다.
/// - 개인 기록은 보내지 않는다. 무엇을 썼는지와 상관없이 앱이 아는 곳(`Brand.all`) 전체를 한 번에 받는다.
/// - 받지 못하면 조용히 넘어가고(카테고리 아이콘이 보인다) 다음에 앱을 열 때 다시 받는다.
@MainActor
@Observable
final class BrandIconStore {
    static let shared = BrandIconStore()

    /// 가게 번호(`Brand.id`) → 아이콘
    private(set) var images: [Int: UIImage] = [:]

    /// 가게 번호 → 떼어 낸 로고. 처음 쓸 때 한 번만 만든다
    @ObservationIgnored private var marks: [Int: (icon: UIImage, mark: BrandMark?)] = [:]
    @ObservationIgnored private var loading: Task<Void, Never>? = nil
    @ObservationIgnored private var lastAttempt: Date? = nil
    /// 화면 없이 켜졌을 때 읽었는데 오래된 것. 앱을 열면 새로 받는다
    @ObservationIgnored private var oldOnes: Set<Int> = []

    private init() {}

    /// 아이콘에서 로고만 떼어 낸 것. 아이콘을 아직 못 받았으면 nil.
    func mark(for id: Int) -> BrandMark? {
        guard let icon = images[id] else { return nil }
        if let known = marks[id], known.icon === icon { return known.mark }
        let mark = BrandMark(icon: icon)
        marks[id] = (icon, mark)
        return mark
    }

    /// 앱이 화면 없이 켜졌을 때 이 내용에 나오는 가게의 그림만 바로 읽는다. 새로 받지는 않는다.
    func readSaved(for titles: [String]) {
        let ids = Set(titles.compactMap { Brand.named(in: $0)?.id }).filter { images[$0] == nil }
        let saved = BrandIconFiles.read(Array(ids))
        for (id, image) in saved.images {
            images[id] = image
        }
        oldOnes.formUnion(saved.outdated)
    }

    /// 저장해 둔 것을 읽고, 없거나 오래된 것만 받는다. 앱이 앞으로 올 때마다 불러도 된다.
    ///
    /// `titles` 는 기록에 있는 내용들. 거기에 나오는 가게는 로고까지 떼어 놓은 다음에 보여 준다.
    /// 그 일을 줄이 처음 보이는 순간에 하면, 가게가 많은 내역을 열거나 "다음"을 누를 때 화면이 멈칫한다.
    func load(for titles: [String] = []) async {
        // 단위 테스트에서는 인터넷을 쓰지 않는다
        guard NSClassFromString("XCTestCase") == nil else { return }
        if let loading {
            await loading.value
            return
        }
        if let lastAttempt, Date().timeIntervalSince(lastAttempt) < 600 { return }
        lastAttempt = Date()
        let task = Task { await self.refresh(titles) }
        loading = task
        await task.value
        loading = nil
    }

    private func refresh(_ titles: [String]) async {
        // 이미 보여 주고 있는 것은 다시 읽지 않는다
        let brands = Brand.all.filter { images[$0.id] == nil || oldOnes.contains($0.id) }
        oldOnes = []
        guard !brands.isEmpty else { return }
        let ids = brands.map(\.id)
        let used = await Task.detached(priority: .userInitiated) { BrandIconFiles.brandIDs(in: titles) }.value
        let saved = await Task.detached(priority: .userInitiated) { BrandIconFiles.read(ids, cuttingOut: used) }.value
        for (id, image) in saved.images {
            if let mark = saved.marks[id] { marks[id] = (image, mark) }
            images[id] = image
        }
        guard !saved.outdated.isEmpty else { return }
        let outdated = Set(saved.outdated)
        let addresses = await BrandIconFiles.addresses(of: brands.filter { outdated.contains($0.id) })
        // `Brand.all` 의 차례대로라서, 느릴 수 있는 홈페이지 그림은 앱스토어 아이콘을 다 받은 뒤에 받는다
        let wanted = saved.outdated.compactMap { id in addresses[id].map { (id, $0) } }
        // 한꺼번에 몰아 받지 않는다
        for start in stride(from: 0, to: wanted.count, by: 8) {
            let part = wanted[start..<min(start + 8, wanted.count)]
            await withTaskGroup(of: (Int, UIImage?, BrandMark?).self) { group in
                for (id, url) in part {
                    group.addTask {
                        let image = await BrandIconFiles.download(id, from: url)
                        return (id, image, used.contains(id) ? image.flatMap { BrandMark(icon: $0) } : nil)
                    }
                }
                for await (id, image, mark) in group {
                    guard let image else { continue }
                    if let mark { marks[id] = (image, mark) }
                    images[id] = image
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
        // 가게 홈페이지에 이 앱의 이름을 알리지 않는다
        configuration.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0"]
        return URLSession(configuration: configuration)
    }()

    private static func file(_ id: Int) -> URL {
        folder.appending(path: String(id) + ".jpg", directoryHint: .notDirectory)
    }

    /// 이 내용들에 나오는 가게
    static func brandIDs(in titles: [String]) -> Set<Int> {
        Set(Set(titles).compactMap { Brand.named(in: $0)?.id })
    }

    /// 저장해 둔 그림을 읽는다. `used` 에 든 가게는 로고도 떼어 둔다.
    static func read(
        _ ids: [Int],
        cuttingOut used: Set<Int> = []
    ) -> (images: [Int: UIImage], marks: [Int: BrandMark], outdated: [Int]) {
        var images: [Int: UIImage] = [:]
        var marks: [Int: BrandMark] = [:]
        var outdated: [Int] = []
        for id in ids {
            let url = file(id)
            guard let data = try? Data(contentsOf: url), let image = decoded(data) else {
                outdated.append(id)
                continue
            }
            images[id] = image
            if used.contains(id) { marks[id] = BrandMark(icon: image) }
            let savedAt = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            if Date().timeIntervalSince(savedAt ?? .distantPast) > maxAge {
                outdated.append(id)
            }
        }
        return (images, marks, outdated)
    }

    private struct Lookup: Decodable {
        struct App: Decodable {
            let trackId: Int?
            let artworkUrl100: String?
        }

        let results: [App]
    }

    /// 가게 번호 → 아이콘 주소
    static func addresses(of brands: [Brand]) async -> [Int: URL] {
        var result: [Int: URL] = [:]
        var apps: [String: [Int]] = [:]
        for brand in brands {
            if let picture = brand.picture {
                result[brand.id] = picture
            } else {
                apps[brand.country, default: []].append(brand.id)
            }
        }
        for (country, ids) in apps {
            // 한 번에 물을 수 있는 앱 수에 한도가 있다
            for start in stride(from: 0, to: ids.count, by: 100) {
                let part = Array(ids[start..<min(start + 100, ids.count)])
                let found = await appAddresses(of: part, country: country)
                result.merge(found) { first, _ in first }
            }
        }
        return result
    }

    private static func appAddresses(of ids: [Int], country: String) async -> [Int: URL] {
        var components = URLComponents(string: "https://itunes.apple.com/lookup")
        components?.queryItems = [
            URLQueryItem(name: "id", value: ids.map(String.init).joined(separator: ",")),
            URLQueryItem(name: "country", value: country),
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
              data.count < 3_000_000,
              let image = decoded(data) else { return nil }
        // 앱스토어의 것은 그대로, 홈페이지의 것은 앱 아이콘처럼 다듬어서 저장한다
        var icon = image
        var content = data
        if id < 0 {
            guard let squared = BrandMarkMaker.squared(image), let png = squared.pngData() else { return nil }
            icon = squared
            content = png
        }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? content.write(to: file(id), options: .atomic)
        return icon
    }

    private static func decoded(_ data: Data) -> UIImage? {
        // 여기서 미리 풀어 두지 않는다. 수백 개 가운데 실제로 보이는 것은 몇 개뿐이다
        guard let image = UIImage(data: data), image.size.width > 0 else { return nil }
        return image
    }
}
