import SwiftUI

/// A rounded rectangle with the smooth corners of Apple's hardware and software.
///
/// Smooth corners need more room along the edges than round ones. The closer the shape gets to a capsule,
/// the less room is left, so the smoothing fades out: a capsule ends in exact half circles, and the
/// outline changes without a jump while the island grows from a capsule into a large panel.
struct DynamicIslandShape: Shape {
    /// How far a smooth corner reaches beyond its radius, as a share of the radius.
    private static let maximumSmoothing: CGFloat = 0.6

    var cornerRadius: CGFloat
    var horizontalPadding: CGFloat = 0
    var verticalPadding: CGFloat = 0

    var animatableData: CGFloat {
        get { cornerRadius }
        set { cornerRadius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let insetRect = CGRect(
            x: rect.minX + horizontalPadding,
            y: rect.minY + verticalPadding,
            width: max(0, rect.width - horizontalPadding * 2),
            height: max(0, rect.height - verticalPadding * 2)
        )
        guard insetRect.width > 0, insetRect.height > 0 else { return Path() }

        let maxRadius = min(insetRect.width, insetRect.height) * 0.5
        let radius = max(0, min(cornerRadius, maxRadius))
        guard radius > 0 else { return Path(insetRect) }

        let corner = SmoothCorner(
            radius: radius,
            smoothing: max(0, min(Self.maximumSmoothing, maxRadius / radius - 1))
        )

        var path = Path()
        // Each corner is described at the top right and turned into place, clockwise.
        corner.add(to: &path, origin: CGPoint(x: insetRect.maxX, y: insetRect.minY), quarterTurns: 0)
        corner.add(to: &path, origin: CGPoint(x: insetRect.maxX, y: insetRect.maxY), quarterTurns: 1)
        corner.add(to: &path, origin: CGPoint(x: insetRect.minX, y: insetRect.maxY), quarterTurns: 2)
        corner.add(to: &path, origin: CGPoint(x: insetRect.minX, y: insetRect.minY), quarterTurns: 3)
        path.closeSubpath()
        return path
    }
}

/// One corner: a curve that bends in slowly, a round arc, and the same curve back out.
private struct SmoothCorner {
    let radius: CGFloat
    /// Distance from the corner at which the edge starts to bend.
    private let reach: CGFloat
    private let arcHalfAngle: CGFloat
    private let a: CGFloat
    private let b: CGFloat
    private let c: CGFloat
    private let d: CGFloat

    init(radius: CGFloat, smoothing: CGFloat) {
        self.radius = radius
        reach = (1 + smoothing) * radius
        arcHalfAngle = .pi / 4 * (1 - smoothing)

        let bend = .pi / 4 * smoothing
        let arcLength = sin(arcHalfAngle) * radius * 2.0.squareRoot()
        c = radius * tan(bend / 2) * cos(bend)
        d = c * tan(bend)
        b = (reach - arcLength - c - d) / 3
        a = 2 * b
    }

    func add(to path: inout Path, origin: CGPoint, quarterTurns: Int) {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            switch quarterTurns {
            case 0: CGPoint(x: origin.x + x, y: origin.y + y)
            case 1: CGPoint(x: origin.x - y, y: origin.y + x)
            case 2: CGPoint(x: origin.x - x, y: origin.y - y)
            default: CGPoint(x: origin.x + y, y: origin.y - x)
            }
        }

        let start = point(-reach, 0)
        if path.isEmpty {
            path.move(to: start)
        } else {
            path.addLine(to: start)
        }

        path.addCurve(
            to: point(-reach + a + b + c, d),
            control1: point(-reach + a, 0),
            control2: point(-reach + a + b, 0)
        )
        let middle = Double(quarterTurns) * .pi / 2 - .pi / 4
        path.addArc(
            center: point(-radius, radius),
            radius: radius,
            startAngle: .radians(middle - arcHalfAngle),
            endAngle: .radians(middle + arcHalfAngle),
            clockwise: false
        )
        path.addCurve(
            to: point(0, reach),
            control1: point(0, reach - a - b),
            control2: point(0, reach - a)
        )
    }
}
