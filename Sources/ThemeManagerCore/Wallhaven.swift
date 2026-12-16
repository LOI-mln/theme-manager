import Foundation

/// wallhaven.cc public API (https://wallhaven.cc/help/api).
/// Without an API key: safe-for-work results only, 45 requests per minute.
enum Wallhaven {
    struct Response: Decodable {
        struct Item: Decodable {
            struct Thumbs: Decodable { let large: URL }
            let id: String
            let url: URL
            let path: URL
            let dimension_x: Int
            let dimension_y: Int
            let file_size: Int
            let views: Int
            let favorites: Int
            let colors: [String]
            let thumbs: Thumbs
        }

        struct Meta: Decodable {
            let current_page: Int
            let last_page: Int
            let total: Int
            let seed: String?
        }

        let data: [Item]
        let meta: Meta
    }

    /// The cursor is `page` or `page|seed` (random sorting needs the seed to stay consistent).
    static func page(_ query: SearchQuery, cursor: String?, fetch: Fetch) async throws -> RemotePage {
        let parts = (cursor ?? "1").split(separator: "|", maxSplits: 1).map(String.init)
        let page = Int(parts[0]) ?? 1
        let seed = parts.count > 1 ? parts[1] : nil
        let data = try await fetch(url(query, page: page, seed: seed))
        return try decode(data)
    }

    static func decode(_ data: Data) throws -> RemotePage {
        let response = try JSONDecoder().decode(Response.self, from: data)
        let meta = response.meta
        let next = meta.current_page < meta.last_page
            ? "\(meta.current_page + 1)" + (meta.seed.map { "|\($0)" } ?? "")
            : nil
        let items = response.data.map { item in
            RemoteWallpaper(
                id: "wallhaven-\(item.id)", source: .wallhaven, thumbnail: item.thumbs.large,
                full: item.path, fileName: item.path.lastPathComponent, page: item.url,
                width: item.dimension_x, height: item.dimension_y, fileSize: item.file_size,
                favorites: item.favorites, views: item.views, colors: item.colors)
        }
        return RemotePage(items: items, next: next, total: meta.total)
    }

    static func url(_ query: SearchQuery, page: Int, seed: String? = nil) -> URL {
        var components = URLComponents(string: "https://wallhaven.cc/api/v1/search")!
        let flag = { (on: Bool) in on ? "1" : "0" }
        var items = [
            URLQueryItem(name: "categories", value: flag(query.general) + flag(query.anime) + flag(query.people)),
            URLQueryItem(name: "purity", value: "100"),
            URLQueryItem(name: "sorting", value: query.sorting.rawValue),
            URLQueryItem(name: "order", value: "desc"),
            URLQueryItem(name: "page", value: String(page)),
        ]
        if !query.trimmedText.isEmpty { items.append(URLQueryItem(name: "q", value: query.trimmedText)) }
        if query.sorting == .toplist { items.append(URLQueryItem(name: "topRange", value: query.topRange.rawValue)) }
        if !query.minimumResolution.isEmpty { items.append(URLQueryItem(name: "atleast", value: query.minimumResolution)) }
        if query.landscapeOnly { items.append(URLQueryItem(name: "ratios", value: "landscape")) }
        if query.sorting == .random, let seed { items.append(URLQueryItem(name: "seed", value: seed)) }
        components.queryItems = items
        return components.url!
    }
}
