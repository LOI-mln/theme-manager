import CoreGraphics
import Foundation
import ImageIO

public enum DominantColor {
    /// Average color of an image as a `#rrggbb` hex string (the seed for the palette).
    public static func hex(of image: URL) throws -> String {
        guard let source = CGImageSourceCreateWithURL(image as CFURL, nil),
              let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 50,
              ] as CFDictionary)
        else { throw ThemeError.unreadableImage(image.lastPathComponent) }

        let width = thumb.width, height = thumb.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { throw ThemeError.unreadableImage(image.lastPathComponent) }
        context.draw(thumb, in: CGRect(x: 0, y: 0, width: width, height: height))

        var r = 0, g = 0, b = 0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            r += Int(pixels[i]); g += Int(pixels[i + 1]); b += Int(pixels[i + 2])
        }
        let n = width * height
        return String(format: "#%02x%02x%02x", r / n, g / n, b / n)
    }
}
