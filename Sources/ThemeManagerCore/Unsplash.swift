import Foundation

/// A curated set of Unsplash photos, listed by Lorem Picsum (https://picsum.photos).
/// Unsplash's own API needs a key; this list does not. No search.
enum Unsplash {
    static let pageSize = 100

    struct Photo: Decodable {
        let id: String
        let author: String
        let width: Int
        let height: Int
        let url: URL
        let download_url: URL
    }

    static func page(_ query: SearchQuery, cursor: String?, fetch: Fetch) async throws -> RemotePage {
        let page = Int(cursor ?? "") ?? 1
        let data = try await fetch(URL(string: "https://picsum.photos/v2/list?page=\(page)&limit=\(pageSize)")!)
        return try decode(data, query: query, page: page)
    }

    static func decode(_ data: Data, query: SearchQuery, page: Int) throws -> RemotePage {
        let photos = try JSONDecoder().decode([Photo].self, from: data)
        let items: [RemoteWallpaper] = photos.compactMap { photo in
            guard query.accepts(width: photo.width, height: photo.height),
                  let thumbnail = URL(string: "https://picsum.photos/id/\(photo.id)/640/400") else { return nil }
            return RemoteWallpaper(
                id: "unsplash-\(photo.id)", source: .unsplash, thumbnail: thumbnail,
                full: photo.download_url, fileName: "unsplash-\(photo.id).jpg", page: photo.url,
                width: photo.width, height: photo.height, credit: photo.author)
        }
        return RemotePage(items: items, next: photos.count == pageSize ? String(page + 1) : nil, total: nil)
    }
}
