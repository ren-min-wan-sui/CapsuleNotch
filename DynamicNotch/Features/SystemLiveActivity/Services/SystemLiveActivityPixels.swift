import CoreGraphics
import Foundation

/// The two sides of a Live Activity, cut out of a picture of the menu bar.
nonisolated struct SystemLiveActivityPicture: @unchecked Sendable {
    var leading: CGImage?
    var trailing: CGImage?
    /// Color the menu bar itself has next to the activity. Fully transparent in the usual menu bar.
    var menuBarColor: CGColor?
}

nonisolated enum SystemLiveActivityPixels {
    /// Space captured on both sides of the pill, used to check that the pill is where it is expected.
    static let margin: CGFloat = 3

    private struct Pixel: Hashable {
        var r: UInt8, g: UInt8, b: UInt8, a: UInt8

        func isClose(to other: Pixel) -> Bool {
            abs(Int(r) - Int(other.r)) <= 4 && abs(Int(g) - Int(other.g)) <= 4
                && abs(Int(b) - Int(other.b)) <= 4 && abs(Int(a) - Int(other.a)) <= 4
        }
    }

    private final class Bitmap {
        let width: Int
        let height: Int
        let colorSpace: CGColorSpace
        var bytes: [UInt8]

        init?(width: Int, height: Int, colorSpace: CGColorSpace) {
            guard width > 0, height > 0 else { return nil }
            self.width = width
            self.height = height
            self.colorSpace = colorSpace
            bytes = [UInt8](repeating: 0, count: width * height * 4)
        }

        convenience init?(_ image: CGImage) {
            let own = image.colorSpace.flatMap { $0.model == .rgb && $0.supportsOutput ? $0 : nil }
            guard let space = own ?? CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
            self.init(width: image.width, height: image.height, colorSpace: space)
            let drawn = withContext { $0.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height)) }
            guard drawn else { return nil }
        }

        subscript(x: Int, y: Int) -> Pixel {
            get {
                let i = (y * width + x) * 4
                return Pixel(r: bytes[i], g: bytes[i + 1], b: bytes[i + 2], a: bytes[i + 3])
            }
            set {
                let i = (y * width + x) * 4
                bytes[i] = newValue.r
                bytes[i + 1] = newValue.g
                bytes[i + 2] = newValue.b
                bytes[i + 3] = newValue.a
            }
        }

        @discardableResult
        func withContext(_ body: (CGContext) -> Void) -> Bool {
            bytes.withUnsafeMutableBytes { buffer in
                guard let context = CGContext(
                    data: buffer.baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width * 4,
                    space: colorSpace,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ) else { return false }
                body(context)
                return true
            }
        }

        func makeImage() -> CGImage? {
            var image: CGImage?
            withContext { image = $0.makeImage() }
            return image
        }
    }

    /// Cuts the leading and trailing content out of a picture of the pill and removes the pill's own fill.
    ///
    /// - Parameters:
    ///   - image: Picture of the menu bar layer alone, covering `area`.
    ///   - area: Part of the screen shown in `image`, in the coordinates of `snapshot`.
    /// - Returns: `nil` when the pill is not where `snapshot` says, for example while it is still moving.
    static func extract(
        from image: CGImage,
        area: CGRect,
        snapshot: SystemLiveActivitySnapshot
    ) -> SystemLiveActivityPicture? {
        guard area.width > 0, let bitmap = Bitmap(image) else { return nil }
        let scale = CGFloat(bitmap.width) / area.width

        func column(_ x: CGFloat) -> Int { Int(((x - area.minX) * scale).rounded()) }
        func row(_ y: CGFloat) -> Int { Int(((y - area.minY) * scale).rounded()) }

        let pill = snapshot.frame
        let columns = max(0, column(pill.minX))..<min(bitmap.width, column(pill.maxX))
        let rows = max(0, row(pill.minY))..<min(bitmap.height, row(pill.maxY))
        guard columns.count > 8, rows.count > 8 else { return nil }

        // The fill is the most common color inside the pill.
        var counts: [Pixel: Int] = [:]
        for y in rows { for x in columns { counts[bitmap[x, y], default: 0] += 1 } }
        guard let fill = counts.max(by: { $0.value < $1.value })?.key, fill.a > 0 else { return nil }

        // The pill must start and end where it was reported.
        let middle = (rows.lowerBound + rows.upperBound) / 2
        let edge = max(2, Int(2 * scale))
        let outside = [columns.lowerBound - edge, columns.upperBound + edge - 1]
            .filter { (0..<bitmap.width).contains($0) }
            .map { bitmap[$0, middle] }
        guard bitmap[columns.lowerBound + edge, middle].isClose(to: fill),
              bitmap[columns.upperBound - edge - 1, middle].isClose(to: fill),
              outside.allSatisfy({ !$0.isClose(to: fill) }) else { return nil }

        func cut(_ frame: CGRect?, limit: ClosedRange<CGFloat>) -> CGImage? {
            guard let frame else { return nil }
            let start = max(columns.lowerBound, column(max(limit.lowerBound, frame.minX - 2)))
            let end = min(columns.upperBound, column(min(limit.upperBound, frame.maxX + 2)))
            guard end > start else { return nil }
            return content(of: bitmap, columns: start..<end, rows: rows, fill: fill)
        }

        let split: CGFloat = {
            guard let leading = snapshot.leadingFrame, let trailing = snapshot.trailingFrame else { return pill.maxX }
            return (leading.maxX + trailing.minX) / 2
        }()
        let leading = cut(snapshot.leadingFrame, limit: pill.minX...max(pill.minX, split))
        let trailing = cut(snapshot.trailingFrame, limit: min(split, pill.maxX)...pill.maxX)
        guard leading != nil || trailing != nil else { return nil }

        return SystemLiveActivityPicture(
            leading: leading,
            trailing: trailing,
            menuBarColor: outside.first.flatMap { color($0, in: bitmap.colorSpace) }
        )
    }

    /// Undoes "content drawn over `fill`" and trims the empty columns at both ends.
    private static func content(
        of bitmap: Bitmap,
        columns: Range<Int>,
        rows: Range<Int>,
        fill: Pixel
    ) -> CGImage? {
        var used: ClosedRange<Int>?
        var cleaned: [Pixel] = []
        cleaned.reserveCapacity(columns.count * rows.count)
        for y in rows {
            for x in columns {
                let pixel = withoutFill(bitmap[x, y], fill: fill)
                cleaned.append(pixel)
                guard pixel.a > 24 else { continue }
                used = used.map { min($0.lowerBound, x)...max($0.upperBound, x) } ?? x...x
            }
        }
        guard let used,
              let result = Bitmap(width: used.count, height: rows.count, colorSpace: bitmap.colorSpace) else { return nil }

        for y in 0..<rows.count {
            for x in 0..<used.count {
                result[x, y] = cleaned[y * columns.count + used.lowerBound - columns.lowerBound + x]
            }
        }
        return result.makeImage()
    }

    private static func withoutFill(_ pixel: Pixel, fill: Pixel) -> Pixel {
        guard !pixel.isClose(to: fill) else { return Pixel(r: 0, g: 0, b: 0, a: 0) }

        let fillAlpha = Double(fill.a) / 255
        func value(_ channel: UInt8) -> Double { Double(channel) / 255 }

        let alpha: Double
        if fillAlpha < 0.98 {
            alpha = (value(pixel.a) - fillAlpha) / (1 - fillAlpha)
        } else {
            // Nothing shows through an opaque fill, so the brightest channel stands in for the coverage.
            alpha = max(
                abs(value(pixel.r) - value(fill.r)),
                abs(value(pixel.g) - value(fill.g)),
                abs(value(pixel.b) - value(fill.b))
            )
        }
        let coverage = min(max(alpha, 0), 1)

        func channel(_ pixel: UInt8, _ fill: UInt8) -> UInt8 {
            let own = value(pixel) - (1 - coverage) * value(fill)
            return UInt8((min(max(own, 0), coverage) * 255).rounded())
        }
        return Pixel(
            r: channel(pixel.r, fill.r),
            g: channel(pixel.g, fill.g),
            b: channel(pixel.b, fill.b),
            a: UInt8((coverage * 255).rounded())
        )
    }

    private static func color(_ pixel: Pixel, in space: CGColorSpace) -> CGColor? {
        guard pixel.a > 2 else { return nil }
        let alpha = CGFloat(pixel.a) / 255
        return CGColor(
            colorSpace: space,
            components: [pixel.r, pixel.g, pixel.b].map { min(CGFloat($0) / 255 / alpha, 1) } + [alpha]
        )
    }
}
