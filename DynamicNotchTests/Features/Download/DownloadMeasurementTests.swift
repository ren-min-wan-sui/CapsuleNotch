import XCTest
@testable import DynamicNotch

final class DownloadMeasurementTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000)

    private func published(_ completed: Int64, of total: Int64) -> PublishedFileProgress {
        PublishedFileProgress(completedUnits: completed, totalUnits: total, fraction: Double(completed) / Double(total))
    }

    func testUnknownSizeNeverBecomesAPercentage() {
        var measurement = DownloadMeasurement()
        for step in 1...20 {
            measurement.update(bytesOnDisk: Int64(step) * 5_000_000, at: start.addingTimeInterval(Double(step)))
            XCTAssertNil(measurement.fraction)
        }
        XCTAssertEqual(measurement.downloadedBytes, 100_000_000)
        XCTAssertEqual(measurement.bytesPerSecond, 5_000_000)
    }

    func testReportedSizeGivesTheExactFraction() throws {
        var measurement = DownloadMeasurement()
        measurement.update(bytesOnDisk: 15_000_000, published: published(15_000_000, of: 60_000_000), at: start)
        XCTAssertEqual(try XCTUnwrap(measurement.fraction), 0.25, accuracy: 0.000_1)
    }

    func testBytesOnDiskFillTheTimeBetweenTwoReports() throws {
        var measurement = DownloadMeasurement()
        measurement.update(bytesOnDisk: 30_600_000, published: published(30_000_000, of: 60_000_000), at: start)
        XCTAssertEqual(try XCTUnwrap(measurement.fraction), 0.51, accuracy: 0.000_1)
    }

    func testFileCreatedWithItsFullSizeDoesNotCountAsDownloaded() throws {
        var measurement = DownloadMeasurement()
        measurement.update(bytesOnDisk: 60_000_000, published: published(6_000_000, of: 60_000_000), at: start)
        XCTAssertEqual(try XCTUnwrap(measurement.fraction), 0.1, accuracy: 0.000_1)
    }

    func testSizeStaysKnownAfterTheReportEnds() throws {
        var measurement = DownloadMeasurement()
        measurement.update(bytesOnDisk: 59_000_000, published: published(59_000_000, of: 60_000_000), at: start)
        measurement.update(bytesOnDisk: 60_000_000, at: start.addingTimeInterval(0.25))
        XCTAssertEqual(try XCTUnwrap(measurement.fraction), 1, accuracy: 0.000_1)
    }

    func testProgressNeverRunsBackwardsUnlessTheFileStartsAgain() throws {
        var measurement = DownloadMeasurement()
        measurement.update(bytesOnDisk: 30_900_000, published: published(30_000_000, of: 60_000_000), at: start)
        measurement.update(bytesOnDisk: 34_000_000, published: published(30_000_000, of: 60_000_000), at: start.addingTimeInterval(0.25))
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(measurement.fraction), 0.515 - 0.000_1)

        measurement.update(bytesOnDisk: 600_000, published: published(600_000, of: 60_000_000), at: start.addingTimeInterval(1))
        XCTAssertEqual(try XCTUnwrap(measurement.fraction), 0.01, accuracy: 0.000_1)
    }

    func testReportWithoutBytesIsUsedAsAFraction() throws {
        var measurement = DownloadMeasurement()
        measurement.update(bytesOnDisk: 8_000_000, published: published(40, of: 100), at: start)
        XCTAssertEqual(try XCTUnwrap(measurement.fraction), 0.4, accuracy: 0.000_1)
    }

    func testSpeedCoversTheLastSeconds() {
        var measurement = DownloadMeasurement()
        for step in 0...40 {
            let speed: Int64 = step <= 20 ? 1_000_000 : 3_000_000
            let bytes = Int64(min(step, 20)) * 250_000 + Int64(max(0, step - 20)) * speed / 4
            measurement.update(bytesOnDisk: bytes, at: start.addingTimeInterval(Double(step) * 0.25))
        }
        XCTAssertEqual(measurement.bytesPerSecond, 3_000_000)
    }

    @MainActor
    func testTextShowsWholePercentAndSizeWhenThereIsNone() {
        func text(_ progress: Double, known: Bool = true, bytes: Int64 = 0) -> String {
            DownloadModel(
                url: URL(fileURLWithPath: "/tmp/a.zip"), displayName: "a.zip", directoryName: "tmp",
                byteCount: bytes, estimatedTotalByteCount: bytes, progress: progress, startedAt: .now,
                lastUpdatedAt: .now, isTemporaryFile: true, bytesPerSecond: 0, isProgressKnown: known
            ).progressText
        }
        XCTAssertEqual(text(0), "0%")
        XCTAssertEqual(text(0.29), "29%")
        XCTAssertEqual(text(0.996), "99%")
        XCTAssertEqual(text(1), "100%")
        XCTAssertEqual(text(0, known: false, bytes: 512_400), "512KB")
        XCTAssertEqual(text(0, known: false, bytes: 9_540_000), "9.5MB")
        XCTAssertEqual(text(0, known: false, bytes: 38_400_000), "38MB")
        XCTAssertEqual(text(0, known: false, bytes: 1_240_000_000), "1.2GB")
    }

    /// The whole way from another app's report to the published download.
    @MainActor
    func testMonitorFollowsTheProgressAnAppPublishes() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let latest = LatestDownloads()
        let monitor = FolderFileDownloadMonitor(
            monitoredDirectories: [folder],
            chromiumReader: ChromiumDownloadMetadataReader(explicitDatabaseURLs: [])
        )
        monitor.onSnapshotChange = { latest.set($0) }
        monitor.startMonitoring()
        defer { monitor.stopMonitoring() }

        let file = folder.appendingPathComponent("Unconfirmed 1.crdownload")
        try Data(count: 400_000).write(to: file)
        let progress = Progress(parent: nil, userInfo: [.fileURLKey: file])
        progress.kind = .file
        progress.fileOperationKind = .downloading
        progress.totalUnitCount = 1_000_000
        progress.completedUnitCount = 400_000
        progress.publish()

        await assertEventually { latest.first?.knownProgress == 0.4 }
        XCTAssertEqual(latest.first?.estimatedTotalByteCount, 1_000_000)

        try Data(count: 700_000).write(to: file)
        progress.completedUnitCount = 700_000
        await assertEventually { latest.first?.knownProgress == 0.7 }

        progress.unpublish()
        try Data(count: 1_000_000).write(to: file)
        await assertEventually { latest.first?.knownProgress == 1 }

        try FileManager.default.removeItem(at: file)
        await assertEventually { latest.isEmpty }
    }

    @MainActor
    func testDisplayedDownloadStaysWhileSeveralFilesGrow() {
        let monitor = FakeFileDownloadMonitor()
        let viewModel = DownloadViewModel(monitor: monitor)
        TestLifetime.retain(viewModel)

        func file(_ name: String, updated: TimeInterval) -> DownloadModel {
            DownloadModel(
                url: URL(fileURLWithPath: "/tmp/\(name)"), displayName: name, directoryName: "tmp",
                byteCount: 1, estimatedTotalByteCount: 2, progress: 0.5, startedAt: start,
                lastUpdatedAt: start.addingTimeInterval(updated), isTemporaryFile: true, bytesPerSecond: 0
            )
        }

        monitor.publish([file("a", updated: 1)])
        monitor.publish([file("a", updated: 1), file("b", updated: 2)])
        XCTAssertEqual(viewModel.primaryDownload?.displayName, "a")
        monitor.publish([file("a", updated: 1), file("b", updated: 5)])
        XCTAssertEqual(viewModel.primaryDownload?.displayName, "b", "a stalled download makes room")
        monitor.publish([file("a", updated: 5.2), file("b", updated: 5)])
        XCTAssertEqual(viewModel.primaryDownload?.displayName, "b")
        monitor.publish([file("a", updated: 5.2)])
        XCTAssertEqual(viewModel.primaryDownload?.displayName, "a")
    }
}

private final class LatestDownloads: @unchecked Sendable {
    private let lock = NSLock()
    private var downloads: [DownloadModel] = []

    func set(_ downloads: [DownloadModel]) { lock.withLock { self.downloads = downloads } }
    var first: DownloadModel? { lock.withLock { downloads.first } }
    var isEmpty: Bool { lock.withLock { downloads.isEmpty } }
}
