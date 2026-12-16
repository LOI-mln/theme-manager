import CryptoKit
import Foundation
import ImageIO
import SwiftUI
import ThemeManagerCore
import UniformTypeIdentifiers

enum ImageSource: Hashable, Sendable {
    case file(URL)
    case remote(URL)

    var url: URL {
        switch self {
        case .file(let url), .remote(let url): return url
        }
    }
}

/// Loads downsampled images off the main thread, with a memory cache and,
/// for local files, a thumbnail cache on disk (decoding a 60 MP PNG is slow).
final class ImageLoader: @unchecked Sendable {
    static let shared = ImageLoader()

    private let memory = NSCache<NSString, CGImage>()
    private let diskDirectory: URL

    private init() {
        memory.countLimit = 400
        diskDirectory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("com.thememanager.app/thumbnails")
        try? FileManager.default.createDirectory(at: diskDirectory, withIntermediateDirectories: true)
    }

    func image(for source: ImageSource, maxPixel: Int) async -> CGImage? {
        let key = "\(maxPixel)|\(source.url.absoluteString)" as NSString
        if let cached = memory.object(forKey: key) { return cached }

        let image: CGImage?
        switch source {
        case .file(let url):
            image = await Task.detached(priority: .userInitiated) {
                self.localThumbnail(url, maxPixel: maxPixel)
            }.value
        case .remote(let url):
            image = await remoteImage(url, maxPixel: maxPixel)
        }
        if let image { memory.setObject(image, forKey: key) }
        return image
    }

    private func localThumbnail(_ url: URL, maxPixel: Int) -> CGImage? {
        let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
        let stamp = "\(url.path)|\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0)"
            + "|\(values?.fileSize ?? 0)|\(maxPixel)"
        let hash = SHA256.hash(data: Data(stamp.utf8)).map { String(format: "%02x", $0) }.joined()
        let cached = diskDirectory.appendingPathComponent(hash + ".jpg")

        if let source = CGImageSourceCreateWithURL(cached as CFURL, nil),
           let image = CGImageSourceCreateImageAtIndex(
               source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) {
            return image
        }
        guard let image = Self.downsample(CGImageSourceCreateWithURL(url as CFURL, nil), maxPixel) else {
            return nil
        }
        if let destination = CGImageDestinationCreateWithURL(
            cached as CFURL, UTType.jpeg.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(
                destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
            CGImageDestinationFinalize(destination)
        }
        return image
    }

    private func remoteImage(_ url: URL, maxPixel: Int) async -> CGImage? {
        guard let (data, response) = try? await RemoteCatalog.session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return Self.downsample(CGImageSourceCreateWithData(data as CFData, nil), maxPixel)
    }

    private static func downsample(_ source: CGImageSource?, _ maxPixel: Int) -> CGImage? {
        guard let source else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ] as CFDictionary)
    }
}

/// An image that fills (or fits) the space it is given and loads asynchronously.
struct ThumbnailView: View {
    let source: ImageSource
    var maxPixel = 640
    var contentMode = ContentMode.fill
    var placeholder = Color.primary.opacity(0.06)

    @State private var image: CGImage?
    @State private var failed = false

    var body: some View {
        placeholder
            .overlay {
                if let image {
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                        .transition(.opacity)
                } else if failed {
                    Image(systemName: "photo")
                        .font(.title2)
                        .foregroundStyle(.tertiary)
                }
            }
            .clipped()
            .animation(.easeOut(duration: 0.2), value: image != nil)
            .task(id: source) {
                image = nil
                failed = false
                let loaded = await ImageLoader.shared.image(for: source, maxPixel: maxPixel)
                guard !Task.isCancelled else { return }
                image = loaded
                failed = loaded == nil
            }
    }
}

extension Color {
    /// `#rrggbb`
    init?(hex: String) {
        guard hex.count == 7, hex.hasPrefix("#"), let value = UInt32(hex.dropFirst(), radix: 16) else {
            return nil
        }
        self.init(
            red: Double((value >> 16) & 0xff) / 255,
            green: Double((value >> 8) & 0xff) / 255,
            blue: Double(value & 0xff) / 255)
    }
}
