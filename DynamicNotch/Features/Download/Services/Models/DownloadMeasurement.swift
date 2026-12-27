import Foundation

/// How far a download is, from the numbers that are really known. It never guesses a total size.
nonisolated struct DownloadMeasurement: Equatable, Sendable {
    private(set) var downloadedBytes: Int64 = 0
    private(set) var totalBytes: Int64?
    private(set) var bytesPerSecond: Int64 = 0
    /// Progress of a download that reports a fraction but no size.
    private var reportedFraction: Double?
    private var bytesOnDisk: Int64 = 0
    private var samples: [Sample] = []

    private struct Sample: Equatable, Sendable {
        let date: Date
        let bytes: Int64
    }

    private enum Metrics {
        static let speedWindow: TimeInterval = 3
        static let minimumSpeedInterval: TimeInterval = 0.4
        static let minimumLead: Int64 = 1_000_000
    }

    /// `nil` while the total size is unknown.
    var fraction: Double? {
        if let totalBytes, totalBytes > 0 {
            return min(max(Double(downloadedBytes) / Double(totalBytes), 0), 1)
        }
        return reportedFraction
    }

    mutating func update(
        bytesOnDisk: Int64,
        published: PublishedFileProgress? = nil,
        attributeFraction: Double? = nil,
        knownTotal: Int64? = nil,
        at date: Date
    ) {
        let hasRestarted = bytesOnDisk < self.bytesOnDisk
        self.bytesOnDisk = bytesOnDisk
        if hasRestarted {
            downloadedBytes = 0
            samples = []
        }

        let bytes: Int64
        if let published, published.totalUnits >= bytesOnDisk || published.completedUnits >= bytesOnDisk {
            totalBytes = published.totalUnits
            reportedFraction = nil
            bytes = published.completedUnits + lead(of: bytesOnDisk, over: published.completedUnits)
        } else if let fraction = published?.fraction ?? attributeFraction {
            totalBytes = nil
            reportedFraction = max(fraction, hasRestarted ? 0 : reportedFraction ?? 0)
            bytes = bytesOnDisk
        } else {
            // A finished download stops being reported before the file gets its final name,
            // so a size that was known once stays known.
            totalBytes = knownTotal ?? totalBytes
            bytes = bytesOnDisk
        }

        downloadedBytes = max(downloadedBytes, bytes)
        if let totalBytes { downloadedBytes = min(downloadedBytes, totalBytes) }
        updateSpeed(at: date)
    }

    /// Apps report about twice per second, while the file grows all the time.
    /// A larger lead means that the file was given its full size in advance.
    private func lead(of bytesOnDisk: Int64, over reported: Int64) -> Int64 {
        let lead = bytesOnDisk - reported
        return (0...max(bytesPerSecond, Metrics.minimumLead)).contains(lead) ? lead : 0
    }

    private mutating func updateSpeed(at date: Date) {
        samples.append(Sample(date: date, bytes: downloadedBytes))
        while samples.count > 2, date.timeIntervalSince(samples[1].date) >= Metrics.speedWindow {
            samples.removeFirst()
        }
        guard let first = samples.first else { return }
        let interval = date.timeIntervalSince(first.date)
        guard interval >= Metrics.minimumSpeedInterval else { return }
        bytesPerSecond = Int64(Double(downloadedBytes - first.bytes) / interval)
    }
}
