import Foundation

/// Wikimedia Commons file search (https://commons.wikimedia.org/w/api.php).
/// Without a search text it lists the featured pictures, newest first.
enum Wikimedia {
    static let thumbnailWidth = 960
    /// Originals can be 100 MB panoramas; anything wider is downloaded as a 4K rendition.
    static let downloadWidth = 3840

    struct Response: Decodable {
        struct Continue: Decodable { let gsroffset: Int }
        struct Query: Decodable {
            struct SearchInfo: Decodable { let totalhits: Int }
            let searchinfo: SearchInfo?
            let pages: [String: Page]?
        }
        struct Page: Decodable {
            struct ImageInfo: Decodable {
                let size: Int
                let width: Int
                let height: Int
                let url: URL
                let thumburl: URL?
            }
            let pageid: Int
            let title: String
            let index: Int
            let imageinfo: [ImageInfo]?
        }

        let `continue`: Continue?
        let query: Query?
    }

    static func page(_ query: SearchQuery, cursor: String?, fetch: Fetch) async throws -> RemotePage {
        let data = try await fetch(url(query, offset: Int(cursor ?? "") ?? 0))
        return try decode(data, query: query)
    }

    static func url(_ query: SearchQuery, offset: Int) -> URL {
        let text = query.trimmedText
        var search = text.isEmpty ? #"incategory:"Featured pictures on Wikimedia Commons""# : text
        search += " filetype:bitmap"
        let minimum = query.minimumSize
        if minimum.width > 0 { search += " filew:>\(minimum.width - 1) fileh:>\(minimum.height - 1)" }

        var components = URLComponents(string: "https://commons.wikimedia.org/w/api.php")!
        components.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "generator", value: "search"),
            URLQueryItem(name: "gsrnamespace", value: "6"),  // files
            URLQueryItem(name: "gsrlimit", value: "50"),
            URLQueryItem(name: "gsroffset", value: String(offset)),
            URLQueryItem(name: "gsrinfo", value: "totalhits"),
            URLQueryItem(name: "gsrsort", value: text.isEmpty ? "create_timestamp_desc" : "relevance"),
            URLQueryItem(name: "gsrsearch", value: search),
            URLQueryItem(name: "prop", value: "imageinfo"),
            URLQueryItem(name: "iiprop", value: "url|size"),
            URLQueryItem(name: "iiurlwidth", value: String(thumbnailWidth)),
        ]
        return components.url!
    }

    static func decode(_ data: Data, query: SearchQuery) throws -> RemotePage {
        let response = try JSONDecoder().decode(Response.self, from: data)
        let pages = (response.query?.pages ?? [:]).values.sorted { $0.index < $1.index }
        let items: [RemoteWallpaper] = pages.compactMap { page in
            guard let info = page.imageinfo?.first, let thumbnail = info.thumburl.map(withoutQuery),
                  query.accepts(width: info.width, height: info.height) else { return nil }

            // Thumbnails are `…/960px-Name.jpg`; the same path with another width is a larger rendition.
            let prefix = "\(thumbnailWidth)px-"
            let resized = info.width > downloadWidth && thumbnail.lastPathComponent.hasPrefix(prefix)
            let full = resized
                ? thumbnail.deletingLastPathComponent().appendingPathComponent(
                    "\(downloadWidth)px-" + String(thumbnail.lastPathComponent.dropFirst(prefix.count)))
                : withoutQuery(info.url)
            guard WallpaperLibrary.isImage(full) else { return nil }  // TIFF and such

            let name = (page.title.replacingOccurrences(of: "File:", with: "") as NSString).deletingPathExtension
            return RemoteWallpaper(
                id: "wikimedia-\(page.pageid)", source: .wikimedia, thumbnail: thumbnail, full: full,
                fileName: "wikimedia-\(page.pageid).\(full.pathExtension.lowercased())",
                page: URL(string: "https://commons.wikimedia.org/?curid=\(page.pageid)"),
                width: resized ? downloadWidth : info.width,
                height: resized ? info.height * downloadWidth / info.width : info.height,
                title: name, fileSize: resized ? nil : info.size)
        }
        return RemotePage(
            items: items, next: response.continue.map { String($0.gsroffset) },
            total: response.query?.searchinfo?.totalhits)
    }

    /// The API appends tracking parameters to image URLs.
    private static func withoutQuery(_ url: URL) -> URL {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.query = nil
        return components?.url ?? url
    }
}
