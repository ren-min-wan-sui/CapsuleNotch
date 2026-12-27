//
//  DownloadModel.swift
//  DynamicNotch
//
//  Created by Евгений Петрукович on 3/19/26.
//

import Foundation

struct DownloadModel: Equatable, Identifiable, Sendable {
    let url: URL
    let displayName: String
    let directoryName: String
    let byteCount: Int64
    let estimatedTotalByteCount: Int64
    let progress: Double
    let startedAt: Date
    let lastUpdatedAt: Date
    let isTemporaryFile: Bool
    let bytesPerSecond: Int64
    /// `false` when the server did not say how large the file is. `progress` means nothing then.
    var isProgressKnown = true

    var id: String {
        url.standardizedFileURL.path
    }

    var knownProgress: Double? {
        isProgressKnown ? min(max(progress, 0), 1) : nil
    }

    /// The percentage, or how much has arrived so far when the size of the file is unknown.
    var progressText: String {
        guard let knownProgress else { return Self.shortSize(byteCount) }
        // Rounded down, so 100% only shows for a complete file.
        return "\(Int(knownProgress * 100 + 0.000_001))%"
    }

    static func shortSize(_ byteCount: Int64) -> String {
        let kilobytes = Double(max(0, byteCount)) / 1_000
        let (value, unit) = switch kilobytes {
        case ..<999.5: (kilobytes, "KB")
        case ..<999_500: (kilobytes / 1_000, "MB")
        default: (kilobytes / 1_000_000, "GB")
        }
        let digits = unit == "KB" || value >= 9.95 ? 0 : 1
        return String(format: "%.\(digits)f", value) + unit
    }
}
