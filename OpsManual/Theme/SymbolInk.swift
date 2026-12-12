import AppKit
import SwiftUI

// From the Design Ops Manual app (SwiftShelf), the shared part behind the Sidebar rule.
/// The empty space on the left of an SF Symbol's drawing, inside its own box. Every symbol
/// has a little, each a different amount, so a row of icons that share a left edge still
/// looks ragged by a point or two. Taking this space off puts the drawing itself on the line.
@MainActor
enum SymbolInk {
    private static var gaps: [String: CGFloat] = [:]

    static func leadingGap(_ name: String, pointSize: CGFloat, weight: NSFont.Weight) -> CGFloat {
        let key = "\(name)|\(pointSize)|\(weight.rawValue)"
        if let known = gaps[key] { return known }
        let gap = measure(name, pointSize: pointSize, weight: weight)
        gaps[key] = gap
        return gap
    }

    /// Draws the symbol large and finds the first column with any of it in.
    private static func measure(_ name: String, pointSize: CGFloat, weight: NSFont.Weight) -> CGFloat {
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
        guard let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration), image.size.width > 0, image.size.height > 0 else { return 0 }
        let scale = 8
        let wide = Int(image.size.width.rounded(.up)) * scale
        let high = Int(image.size.height.rounded(.up)) * scale
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: bitmap), let data = bitmap.bitmapData else { return 0 }
        // One bitmap pixel is one point here, and the symbol is drawn `scale` times larger,
        // so the answer does not depend on the screen's scale.
        bitmap.size = NSSize(width: wide, height: high)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: NSRect(x: 0, y: 0, width: image.size.width * CGFloat(scale), height: image.size.height * CGFloat(scale)))
        NSGraphicsContext.restoreGraphicsState()
        for x in 0..<wide {
            for y in 0..<high where data[y * bitmap.bytesPerRow + x * 4 + 3] > 96 {
                return max(0, CGFloat(x) / CGFloat(scale) - image.alignmentRect.minX)
            }
        }
        return 0
    }
}
