import AsBuiltCore
import CoreGraphics
import Foundation

/// Pictures for the demo archive's photos, drawn on the device (a sky, the ground and a structure, in colours
/// from the photo's id), so the demo needs no image files.
enum DemoArt {
    static func photo(for item: MediaItem, width: Int = 1200, height: Int = 900) -> Data? {
        var seed = UInt64(truncatingIfNeeded: item.id.unicodeScalars.reduce(5381) { ($0 << 5) &+ $0 &+ Int($1.value) })
        func next() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) % 1000) / 1000
        }
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        let w = CGFloat(width), h = CGFloat(height)
        let sky = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
            CGColor(red: 0.45 + next() * 0.2, green: 0.65 + next() * 0.15, blue: 0.9, alpha: 1),
            CGColor(red: 0.85, green: 0.9, blue: 0.95, alpha: 1),
        ] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(sky, start: CGPoint(x: 0, y: h), end: CGPoint(x: 0, y: h * 0.4), options: [])
        ctx.setFillColor(CGColor(red: 0.35 + next() * 0.15, green: 0.45 + next() * 0.15, blue: 0.25, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h * 0.4))
        // A structure: a concrete box with a darker roof and a door, like a tank or a pump house.
        let bw = w * (0.35 + next() * 0.25), bh = h * (0.2 + next() * 0.2)
        let x = (w - bw) * (0.2 + next() * 0.6), y = h * 0.32
        ctx.setFillColor(CGColor(red: 0.72, green: 0.72, blue: 0.7, alpha: 1))
        ctx.fill(CGRect(x: x, y: y, width: bw, height: bh))
        ctx.setFillColor(CGColor(red: 0.3, green: 0.33, blue: 0.38, alpha: 1))
        ctx.fill(CGRect(x: x - 10, y: y + bh, width: bw + 20, height: h * 0.04))
        ctx.setFillColor(CGColor(red: 0.2, green: 0.35, blue: 0.55, alpha: 1))
        ctx.fill(CGRect(x: x + bw * 0.4, y: y, width: bw * 0.18, height: bh * 0.6))
        guard let image = ctx.makeImage() else { return nil }
        return Thumbnails.jpeg(image, quality: 0.85)
    }
}
