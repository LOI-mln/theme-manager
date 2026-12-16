import Foundation

/// Bing's photo of the day in 4K. Bing itself only lists the last two weeks, so the list of
/// past days comes from the community archive at bing.npanuhin.me; the images are served by Bing.
enum Bing {
    static let pageSize = 48

    struct Entry: Decodable, Sendable {
        let title: String?
        let caption: String?
        let copyright: String?
        let date: String
        let bing_url: URL?
    }

    /// Bing's own endpoint, used when the archive is unreachable.
    struct Official: Decodable {
        struct Image: Decodable {
            let startdate: String
            let urlbase: String
            let title: String?
            let copyright: String?
        }
        let images: [Image]
    }

    /// The archive is one large file; keep it for the session.
    private actor Cache {
        var entries: [Entry]?
        func store(_ entries: [Entry]) { self.entries = entries }
    }
    private static let cache = Cache()

    static func page(cursor: String?, fetch: Fetch) async throws -> RemotePage {
        let entries = try await entries(fetch: fetch)
        let offset = Int(cursor ?? "") ?? 0
        let slice = entries.dropFirst(offset).prefix(pageSize)
        let end = offset + slice.count
        return RemotePage(
            items: slice.compactMap(wallpaper), next: end < entries.count ? String(end) : nil,
            total: entries.count)
    }

    private static func entries(fetch: Fetch) async throws -> [Entry] {
        if let cached = await cache.entries { return cached }
        let entries: [Entry]
        do {
            let data = try await fetch(URL(string: "https://bing.npanuhin.me/US/en.json")!)
            entries = try decodeArchive(data)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            entries = try await official(fetch: fetch)
        }
        await cache.store(entries)
        return entries
    }

    /// 4K entries of the archive, newest first.
    static func decodeArchive(_ data: Data) throws -> [Entry] {
        try JSONDecoder().decode([Entry].self, from: data)
            .filter { $0.bing_url != nil }
            .sorted { $0.date > $1.date }
    }

    private static func official(fetch: Fetch) async throws -> [Entry] {
        var entries: [Entry] = []
        for index in [0, 8] {
            let url = URL(string: "https://www.bing.com/HPImageArchive.aspx?format=js&idx=\(index)&n=8&mkt=en-US")!
            let images = try JSONDecoder().decode(Official.self, from: try await fetch(url)).images
            entries += images.map {
                Entry(title: $0.title, caption: nil, copyright: $0.copyright, date: $0.startdate,
                      bing_url: URL(string: "https://www.bing.com\($0.urlbase)_UHD.jpg"))
            }
        }
        var seen: Set<String> = []
        return entries.filter { seen.insert($0.date).inserted }
    }

    static func wallpaper(_ entry: Entry) -> RemoteWallpaper? {
        guard let full = entry.bing_url,
              let thumbnail = URL(string: full.absoluteString + "&w=640&h=360&rs=1&c=4") else { return nil }
        let credit = [entry.caption == nil ? nil : entry.title, entry.copyright]
            .compactMap { $0 }.joined(separator: " · ")
        return RemoteWallpaper(
            id: "bing-\(entry.date)", source: .bing, thumbnail: thumbnail, full: full,
            fileName: "bing-\(entry.date).jpg", width: 3840, height: 2160,
            title: entry.caption ?? entry.title, credit: credit.isEmpty ? nil : credit)
    }
}
