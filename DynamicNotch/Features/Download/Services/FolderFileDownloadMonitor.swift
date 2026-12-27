import Darwin
import Foundation
import Dispatch
import CoreServices

nonisolated final class FolderFileDownloadMonitor: DownloadMonitoring, @unchecked Sendable {
    var onSnapshotChange: (@Sendable ([DownloadModel]) -> Void)?

    private struct ObservedFile {
        let url: URL
        let displayName: String
        let directoryName: String
        let byteCount: Int64
        let isTemporaryFile: Bool
        let publishedProgress: PublishedFileProgress?
        let attributeFraction: Double?
    }

    private struct TrackedFile {
        var url: URL
        var displayName: String
        var directoryName: String
        var byteCount: Int64
        var measurement: DownloadMeasurement
        var chromiumInfo: ChromiumDownloadInfo?
        var isTemporaryFile: Bool
        var firstSeenAt: Date
        var lastSeenAt: Date
        var lastGrowthAt: Date?
    }

    private enum Metrics {
        static let refreshInterval: TimeInterval = 0.25
        /// Only every so many refreshes look for new files.
        static let refreshesPerScan = 4
        static let activityTimeout: TimeInterval = 2.5
    }

    private let fileManager: FileManager
    private let monitoredDirectories: [URL]
    private let chromiumReader: ChromiumDownloadMetadataReader
    private let progressReader: any PublishedFileProgressReading
    private let callbackQueue = DispatchQueue(
        label: "com.dynamicnotch.download.monitor",
        qos: .default
    )

    private var timer: DispatchSourceTimer?
    private var refreshCount = 0
    private var directoryWatcher: DirectoryWatcher?
    private var trackedFiles: [String: TrackedFile] = [:]
    private var lastPublishedTransfers: [DownloadModel] = []
    private var isMonitoring = false

    init(
        fileManager: FileManager = .default,
        monitoredDirectories: [URL]? = nil,
        chromiumReader: ChromiumDownloadMetadataReader = ChromiumDownloadMetadataReader(),
        progressReader: any PublishedFileProgressReading = PublishedFileProgressObserver()
    ) {
        self.fileManager = fileManager
        self.monitoredDirectories = monitoredDirectories ?? Self.defaultDirectories(using: fileManager)
        self.chromiumReader = chromiumReader
        self.progressReader = progressReader
    }

    deinit {
        stopMonitoring()
    }

    func startMonitoring() {
        guard !isMonitoring else { return }
        isMonitoring = true

        callbackQueue.async { [weak self] in
            guard let self, self.isMonitoring else { return }
            self.setupDirectoryWatcher()
            self.primeBaseline()
            self.performScan()
            self.progressReader.start(directories: self.monitoredDirectories) { [weak self] in
                self?.callbackQueue.async { self?.performScan() }
            }
        }
    }

    func stopMonitoring() {
        guard isMonitoring || timer != nil || directoryWatcher != nil else { return }
        isMonitoring = false

        callbackQueue.async { [weak self] in
            guard let self else { return }
            self.directoryWatcher?.stop()
            self.directoryWatcher = nil
            self.progressReader.stop()
            self.stopTimer()
            self.trackedFiles.removeAll()
            self.lastPublishedTransfers.removeAll()
        }
    }
}

private extension FolderFileDownloadMonitor {
    static func defaultDirectories(using fileManager: FileManager) -> [URL] {
        let directories: [FileManager.SearchPathDirectory] = [
            .downloadsDirectory,
            .desktopDirectory,
            .documentDirectory,
            .moviesDirectory,
            .musicDirectory,
            .picturesDirectory
        ]

        return directories
            .compactMap { fileManager.urls(for: $0, in: .userDomainMask).first }
            .map { $0.standardizedFileURL }
            .removingDuplicatePaths()
    }

    private func setupDirectoryWatcher() {
        directoryWatcher?.stop()
        directoryWatcher = DirectoryWatcher(
            urls: monitoredDirectories,
            queue: callbackQueue
        ) { [weak self] in
            self?.performScan()
        }
    }

    private func startTimerIfNeeded() {
        guard timer == nil, isMonitoring else { return }

        let timer = DispatchSource.makeTimerSource(queue: callbackQueue)
        timer.schedule(
            deadline: .now() + Metrics.refreshInterval,
            repeating: Metrics.refreshInterval,
            leeway: .milliseconds(25)
        )
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            self.refreshCount += 1
            if self.refreshCount.isMultiple(of: Metrics.refreshesPerScan) {
                self.performScan()
            } else {
                self.refreshActiveTransfers()
            }
        }
        refreshCount = 0
        self.timer = timer
        timer.resume()
    }

    private func stopTimer() {
        timer?.cancel()
        timer = nil
    }

    private func primeBaseline() {
        let now = Date()
        trackedFiles = observedFiles().reduce(into: [:]) { result, observed in
            result[observed.url.standardizedFileURL.path] = tracked(observed, previous: nil, now: now)
        }
    }

    private func performScan() {
        guard isMonitoring else { return }

        let now = Date()
        var currentFiles: [String: TrackedFile] = [:]
        for observed in observedFiles() {
            let path = observed.url.standardizedFileURL.path
            currentFiles[path] = tracked(observed, previous: trackedFiles[path], now: now)
        }
        trackedFiles = currentFiles
        publishActiveTransfers(now: now)
    }

    /// Updates the running downloads without going through the folders again.
    private func refreshActiveTransfers() {
        guard isMonitoring else { return }

        let now = Date()
        for (path, file) in trackedFiles where isTransferActive(file, now: now) {
            var url = file.url
            url.removeAllCachedResourceValues()
            guard let observed = observedFile(at: url, directoryName: file.directoryName, now: now) else {
                performScan()
                return
            }
            trackedFiles[path] = tracked(observed, previous: file, now: now, readsBrowserData: false)
        }
        publishActiveTransfers(now: now)
    }

    private func tracked(
        _ observed: ObservedFile,
        previous: TrackedFile?,
        now: Date,
        readsBrowserData: Bool = true
    ) -> TrackedFile {
        var file = previous ?? TrackedFile(
            url: observed.url,
            displayName: observed.displayName,
            directoryName: observed.directoryName,
            byteCount: observed.byteCount,
            measurement: DownloadMeasurement(),
            chromiumInfo: nil,
            isTemporaryFile: observed.isTemporaryFile,
            firstSeenAt: now,
            lastSeenAt: now,
            lastGrowthAt: observed.isTemporaryFile ? now : nil
        )

        if observed.byteCount > file.byteCount {
            file.lastGrowthAt = now
        }
        // The browser usually keeps its database locked, so this is only for downloads nobody reports.
        if readsBrowserData,
           file.chromiumInfo == nil,
           file.measurement.totalBytes == nil,
           observed.publishedProgress == nil,
           observed.attributeFraction == nil,
           observed.url.pathExtension.lowercased() == "crdownload" {
            file.chromiumInfo = chromiumReader.downloadInfo(for: observed.url)
        }

        file.url = observed.url
        file.displayName = file.chromiumInfo?.targetPath
            .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0).lastPathComponent } ?? observed.displayName
        file.directoryName = observed.directoryName
        file.byteCount = observed.byteCount
        file.isTemporaryFile = observed.isTemporaryFile
        file.lastSeenAt = now
        file.measurement.update(
            bytesOnDisk: observed.byteCount,
            published: observed.publishedProgress,
            attributeFraction: observed.attributeFraction,
            knownTotal: file.chromiumInfo?.totalBytes,
            at: now
        )
        return file
    }

    private func publishActiveTransfers(now: Date) {
        let activeTransfers = trackedFiles.values
            .filter { isTransferActive($0, now: now) }
            .map { file in
                let fraction = file.measurement.fraction
                return DownloadModel(
                    url: file.url,
                    displayName: file.displayName,
                    directoryName: file.directoryName,
                    byteCount: file.measurement.downloadedBytes,
                    estimatedTotalByteCount: file.measurement.totalBytes ?? file.measurement.downloadedBytes,
                    progress: fraction ?? 0,
                    startedAt: file.firstSeenAt,
                    lastUpdatedAt: file.lastGrowthAt ?? file.lastSeenAt,
                    isTemporaryFile: file.isTemporaryFile,
                    bytesPerSecond: file.measurement.bytesPerSecond,
                    isProgressKnown: fraction != nil
                )
            }
            .sorted {
                if $0.lastUpdatedAt != $1.lastUpdatedAt {
                    return $0.lastUpdatedAt > $1.lastUpdatedAt
                }

                return $0.byteCount > $1.byteCount
            }

        if activeTransfers.isEmpty {
            stopTimer()
        } else {
            startTimerIfNeeded()
        }

        guard activeTransfers != lastPublishedTransfers else { return }
        lastPublishedTransfers = activeTransfers
        publish(activeTransfers)
    }

    private func observedFiles() -> [ObservedFile] {
        monitoredDirectories.flatMap { directory in
            observedFiles(in: directory)
        }
    }

    private func observedFiles(in directory: URL) -> [ObservedFile] {
        guard
            let urls = try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [
                    .isRegularFileKey,
                    .isDirectoryKey,
                    .fileSizeKey,
                    .contentModificationDateKey
                ],
                options: [.skipsPackageDescendants]
            )
        else {
            return []
        }

        let now = Date()
        return urls.compactMap { observedFile(at: $0, directoryName: directory.lastPathComponent, now: now) }
    }

    private func observedFile(at url: URL, directoryName: String, now: Date) -> ObservedFile? {
        let fileName = url.lastPathComponent
        let isTemporaryFile = isTemporaryDownloadFile(named: fileName)

        guard
            let resourceValues = try? url.resourceValues(forKeys: [
                .isRegularFileKey,
                .isDirectoryKey,
                .fileSizeKey,
                .contentModificationDateKey
            ])
        else {
            return nil
        }

        let isRegular = resourceValues.isRegularFile == true
        let isDir = resourceValues.isDirectory == true

        // Optimization: Skip non-temporary regular files that have not been modified in the last 10 seconds.
        // This avoids processing thousands of static files and calling standardizedFileURL / getxattr on them.
        if !isTemporaryFile {
            guard isRegular else { return nil }
            if let modificationDate = resourceValues.contentModificationDate {
                if now.timeIntervalSince(modificationDate) > 10.0 {
                    return nil
                }
            } else {
                return nil
            }
        }

        guard isRegular || (isDir && isTemporaryFile) else { return nil }

        let standardizedURL = url.standardizedFileURL
        return ObservedFile(
            url: standardizedURL,
            displayName: displayName(for: fileName),
            directoryName: directoryName,
            byteCount: isRegular ? Int64(resourceValues.fileSize ?? 0) : recursiveByteCount(in: standardizedURL),
            isTemporaryFile: isTemporaryFile,
            publishedProgress: progressReader.progress(for: standardizedURL),
            attributeFraction: downloadProgressAttribute(for: standardizedURL)
        )
    }

    private func isTransferActive(_ tracked: TrackedFile, now: Date) -> Bool {
        guard now.timeIntervalSince(tracked.lastSeenAt) <= Metrics.activityTimeout else {
            return false
        }

        if tracked.isTemporaryFile {
            return true
        }

        guard let lastGrowthAt = tracked.lastGrowthAt else {
            return false
        }

        return now.timeIntervalSince(lastGrowthAt) <= Metrics.activityTimeout
    }

    /// Reads the `com.apple.progress.fractionCompleted` extended attribute that
    /// browsers (Safari/WebKit and others) write onto in-flight downloads. The
    /// value is stored as a string whose decimal separator follows the current
    /// locale, so both "." and "," are accepted.
    private func downloadProgressAttribute(for url: URL) -> Double? {
        let attributeName = "com.apple.progress.fractionCompleted"

        return url.withUnsafeFileSystemRepresentation { pathPointer -> Double? in
            guard let pathPointer else { return nil }

            let length = getxattr(pathPointer, attributeName, nil, 0, 0, 0)
            guard length > 0 else { return nil }

            var buffer = [UInt8](repeating: 0, count: length)
            let read = getxattr(pathPointer, attributeName, &buffer, length, 0, 0)
            guard read > 0 else { return nil }

            let rawString = String(decoding: buffer[0..<read], as: UTF8.self)
            let normalized = rawString
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: ",", with: ".")

            guard let value = Double(normalized), value.isFinite else { return nil }
            return min(max(value, 0), 1)
        }
    }

    private func recursiveByteCount(in directory: URL) -> Int64 {
        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [
                .isRegularFileKey,
                .fileSizeKey
            ],
            options: [.skipsPackageDescendants],
            errorHandler: nil
        ) else {
            return 0
        }

        var total: Int64 = 0

        for case let fileURL as URL in enumerator {
            guard
                let resourceValues = try? fileURL.resourceValues(forKeys: [
                    .isRegularFileKey,
                    .fileSizeKey
                ]),
                resourceValues.isRegularFile == true
            else {
                continue
            }

            total += Int64(resourceValues.fileSize ?? 0)
        }

        return total
    }

    private func publish(_ transfers: [DownloadModel]) {
        let handler = onSnapshotChange
        DispatchQueue.main.async {
            handler?(transfers)
        }
    }

    private func displayName(for fileName: String) -> String {
        var name = fileName

        while isTemporaryDownloadFile(named: name) {
            let url = URL(fileURLWithPath: name)
            let trimmedName = url.deletingPathExtension().lastPathComponent
            guard trimmedName != name else { break }
            name = trimmedName
        }

        return name
    }

    private func isTemporaryDownloadFile(named fileName: String) -> Bool {
        let lowercasedName = fileName.lowercased()
        return [
            ".download",
            ".crdownload",
            ".part",
            ".partial",
            ".tmp"
        ].contains { lowercasedName.hasSuffix($0) }
    }
}

private nonisolated final class DirectoryWatcher {
    private var stream: FSEventStreamRef?
    private let onChange: () -> Void

    init?(urls: [URL], queue: DispatchQueue, onChange: @escaping () -> Void) {
        guard !urls.isEmpty else { return nil }
        self.onChange = onChange

        let paths = urls.map { $0.path } as CFArray
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        let callback: FSEventStreamCallback = { _, clientCallBackInfo, _, _, _, _ in
            guard let clientCallBackInfo else { return }
            let watcher = Unmanaged<DirectoryWatcher>.fromOpaque(clientCallBackInfo).takeUnretainedValue()
            watcher.onChange()
        }

        let flags = UInt32(kFSEventStreamCreateFlagFileEvents)

        guard let stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            callback,
            &context,
            paths,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            1.0,
            flags
        ) else {
            return nil
        }

        self.stream = stream
        FSEventStreamSetDispatchQueue(stream, queue)
        FSEventStreamStart(stream)
    }

    func stop() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }

    deinit {
        stop()
    }
}

private extension Array where Element == URL {
    nonisolated func removingDuplicatePaths() -> [URL] {
        var seenPaths = Set<String>()

        return filter { url in
            let path = url.standardizedFileURL.path
            return seenPaths.insert(path).inserted
        }
    }
}
