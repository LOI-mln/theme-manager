// Draws the app icon and writes assets/AppIcon.icns.
// Usage: swift scripts/make_icon.swift   (from the repository root)
import AppKit

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
        blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}

/// The icon on a 1024-point canvas (origin bottom-left), scaled to `pixels`.
func render(pixels: Int) -> CGImage {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)

    // macOS icon grid: an 824-point rounded square centered in the canvas.
    let frame = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: frame, cornerWidth: 185, cornerHeight: 185, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0x000000, 0.35))
    ctx.addPath(shape)
    ctx.setFillColor(color(0x140f33))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()

    // Dusk sky, from the top of the icon down to the horizon.
    let sky = CGGradient(
        colorsSpace: space,
        colors: [color(0x140f33), color(0x432079), color(0xb93c80), color(0xff8659), color(0xffc56e)] as CFArray,
        locations: [0, 0.34, 0.62, 0.84, 1])!
    ctx.drawLinearGradient(
        sky, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 440),
        options: [.drawsAfterEndLocation])

    // Sun, half hidden behind the far ridge.
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 70, color: color(0xffd98a, 0.9))
    ctx.setFillColor(color(0xfff3cf))
    ctx.fillEllipse(in: CGRect(x: 590, y: 500, width: 200, height: 200))
    ctx.restoreGState()

    func ridge(_ points: [(CGFloat, CGFloat)], _ fill: CGColor) {
        ctx.beginPath()
        ctx.move(to: CGPoint(x: 100, y: 100))
        for (x, y) in points { ctx.addLine(to: CGPoint(x: x, y: y)) }
        ctx.addLine(to: CGPoint(x: 924, y: 100))
        ctx.closePath()
        ctx.setFillColor(fill)
        ctx.fillPath()
    }
    ridge([(100, 450), (240, 545), (360, 475), (500, 610), (640, 495), (780, 565), (924, 480)], color(0x5a2a8a))
    ridge([(100, 330), (250, 440), (400, 345), (560, 480), (720, 365), (840, 430), (924, 375)], color(0x1b1140))

    // The palette pulled out of the wallpaper.
    for (index, swatch) in [0xffc56e, 0xff6f91, 0x9b6bff, 0x4cc9f0].enumerated() {
        let rect = CGRect(x: 248 + CGFloat(index) * 140, y: 168, width: 108, height: 108)
        ctx.setFillColor(color(UInt32(swatch)))
        ctx.fillEllipse(in: rect)
        ctx.setStrokeColor(color(0xffffff, 0.92))
        ctx.setLineWidth(9)
        ctx.strokeEllipse(in: rect.insetBy(dx: 4.5, dy: 4.5))
    }
    ctx.restoreGState()

    return ctx.makeImage()!
}

let fm = FileManager.default
let iconset = fm.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: iconset) }

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        let bitmap = NSBitmapImageRep(cgImage: render(pixels: points * scale))
        try bitmap.representation(using: .png, properties: [:])!.write(to: iconset.appendingPathComponent(name))
    }
}

try fm.createDirectory(atPath: "assets", withIntermediateDirectories: true)
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", "assets/AppIcon.icns"]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }
print("Wrote assets/AppIcon.icns")
