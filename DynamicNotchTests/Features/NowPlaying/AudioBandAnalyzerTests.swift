import XCTest
@testable import DynamicNotch

final class AudioBandAnalyzerTests: XCTestCase {
    private let sampleRate = 48_000.0

    func testSilenceKeepsEveryBarDown() throws {
        let analyzer = try XCTUnwrap(AudioBandAnalyzer(sampleRate: sampleRate))
        analyzer.process(count: 48_000) { _ in 0 }
        XCTAssertEqual(analyzer.levels, [Float](repeating: 0, count: AudioBandAnalyzer.bandCount))
    }

    func testEachToneRaisesItsOwnBar() throws {
        for (band, frequency) in [80.0, 200, 500, 1_200, 3_000, 8_000].enumerated() {
            let analyzer = try XCTUnwrap(AudioBandAnalyzer(sampleRate: sampleRate))
            analyzer.process(count: 24_000, sample: tone(frequency, amplitude: 0.3))
            let loudest = analyzer.levels.indices.max { analyzer.levels[$0] < analyzer.levels[$1] }
            XCTAssertEqual(loudest, band, "\(frequency) Hz: \(analyzer.levels)")
            XCTAssertGreaterThan(analyzer.levels[band], 0.9)
        }
    }

    func testBarsFallQuicklyWhenTheSoundStops() throws {
        let analyzer = try XCTUnwrap(AudioBandAnalyzer(sampleRate: sampleRate))
        analyzer.process(count: 24_000, sample: tone(500, amplitude: 0.3))
        analyzer.process(count: 19_200) { _ in 0 }
        XCTAssertLessThan(try XCTUnwrap(analyzer.levels.max()), 0.05)
    }

    func testQuietPassageStaysLowerThanLoudPassage() throws {
        let analyzer = try XCTUnwrap(AudioBandAnalyzer(sampleRate: sampleRate))
        analyzer.process(count: 24_000, sample: tone(500, amplitude: 0.5))
        let loud = analyzer.levels[2]
        analyzer.process(count: 24_000, sample: tone(500, amplitude: 0.05))
        XCTAssertLessThan(analyzer.levels[2], loud - 0.3)
        XCTAssertGreaterThan(analyzer.levels[2], 0.1)
    }

    private func tone(_ frequency: Double, amplitude: Double) -> (Int) -> Float {
        { Float(sin(2 * .pi * frequency * Double($0) / self.sampleRate) * amplitude) }
    }
}
