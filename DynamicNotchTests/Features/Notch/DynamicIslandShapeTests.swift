import SwiftUI
import XCTest
@testable import DynamicNotch

final class DynamicIslandShapeTests: XCTestCase {
    /// Points on the outline itself. `Path.contains` works with a simplified outline, which is too coarse here.
    private func outline(width: CGFloat, height: CGFloat, radius: CGFloat) -> [CGPoint] {
        let path = DynamicIslandShape(cornerRadius: radius)
            .path(in: CGRect(x: 0, y: 0, width: width, height: height))
        var points: [CGPoint] = []
        var current = CGPoint.zero

        path.forEach { element in
            switch element {
            case .move(let end):
                current = end
            case .line(let end):
                points += [current, end]
                current = end
            case .curve(let end, let control1, let control2):
                for step in 0...40 {
                    let t = CGFloat(step) / 40
                    let u = 1 - t
                    let weights = (u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t)
                    points.append(CGPoint(
                        x: weights.0 * current.x + weights.1 * control1.x + weights.2 * control2.x + weights.3 * end.x,
                        y: weights.0 * current.y + weights.1 * control1.y + weights.2 * control2.y + weights.3 * end.y
                    ))
                }
                current = end
            case .quadCurve(let end, _):
                current = end
            case .closeSubpath:
                break
            }
        }
        return points
    }

    func testABubbleIsAnExactCircle() {
        let points = outline(width: 32, height: 32, radius: 16)

        XCTAssertGreaterThan(points.count, 100)
        for point in points {
            XCTAssertEqual(hypot(point.x - 16, point.y - 16), 16, accuracy: 0.01)
        }
    }

    func testTheCapsuleEndsInHalfCircles() {
        let ends = outline(width: 213, height: 32, radius: 16).filter { $0.x < 16 || $0.x > 197 }

        XCTAssertGreaterThan(ends.count, 100)
        for point in ends {
            let center: CGFloat = point.x < 16 ? 16 : 197
            XCTAssertEqual(hypot(point.x - center, point.y - 16), 16, accuracy: 0.01)
        }
    }

    func testTheOutlineChangesWithoutAJumpWhileTheIslandGrows() throws {
        // Where the outline crosses the diagonal of the top right corner.
        func diagonalDistance(height: CGFloat) throws -> CGFloat {
            let corner = outline(width: 360, height: height, radius: min(height / 2, 44))
                .filter { $0.x > 180 && $0.y < height / 2 }
            let crossing = try XCTUnwrap(corner.min { abs(360 - $0.x - $0.y) < abs(360 - $1.x - $1.y) })
            return crossing.y
        }

        var previous = try diagonalDistance(height: 32)
        for height in stride(from: CGFloat(32.5), through: 200, by: 0.5) {
            let current = try diagonalDistance(height: height)
            XCTAssertLessThan(abs(current - previous), 0.2, "jump at \(height)")
            previous = current
        }
    }

    func testTheOutlineStaysInsideItsFrame() {
        for (height, radius) in [(32, 16), (60, 28), (190, 44), (190, 95), (190, 0)] as [(CGFloat, CGFloat)] {
            let bounds = DynamicIslandShape(cornerRadius: radius)
                .path(in: CGRect(x: 0, y: 0, width: 360, height: height))
                .boundingRect
            XCTAssertEqual(bounds.minX, 0, accuracy: 0.001)
            XCTAssertEqual(bounds.minY, 0, accuracy: 0.001)
            XCTAssertEqual(bounds.width, 360, accuracy: 0.001)
            XCTAssertEqual(bounds.height, height, accuracy: 0.001)
        }
    }
}
