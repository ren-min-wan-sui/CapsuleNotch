import Foundation

/// What the app writing a file reports about it.
nonisolated struct PublishedFileProgress: Equatable, Sendable {
    let completedUnits: Int64
    let totalUnits: Int64
    let fraction: Double
}

nonisolated protocol PublishedFileProgressReading: AnyObject, Sendable {
    /// Calls `onChange` when an app starts or stops reporting progress for a file in one of the folders.
    func start(directories: [URL], onChange: @escaping @Sendable () -> Void)
    func stop()
    func progress(for fileURL: URL) -> PublishedFileProgress?
}

/// Reads the file progress that browsers and other apps publish for the Finder and the Dock.
///
/// It carries the real size of the download, which the partial file itself does not reveal.
nonisolated final class PublishedFileProgressObserver: PublishedFileProgressReading, @unchecked Sendable {
    private let lock = NSLock()
    private var published: [ObjectIdentifier: Progress] = [:]
    private var subscribers: [Any] = []
    private var generation = 0

    func start(directories: [URL], onChange: @escaping @Sendable () -> Void) {
        let current = lock.withLock {
            generation += 1
            return generation
        }
        // Progress delivers to the main thread.
        DispatchQueue.main.async { [weak self] in
            for directory in directories {
                guard let self, self.isCurrent(current) else { return }
                let subscriber = Progress.addSubscriber(forFileURL: directory) { [weak self] progress in
                    self?.add(progress, generation: current)
                    onChange()
                    return {
                        self?.remove(progress)
                        onChange()
                    }
                }
                self.lock.withLock { self.subscribers.append(subscriber) }
            }
        }
    }

    func stop() {
        let finished = lock.withLock {
            generation += 1
            defer {
                subscribers = []
                published = [:]
            }
            return subscribers
        }
        finished.forEach(Progress.removeSubscriber)
    }

    func progress(for fileURL: URL) -> PublishedFileProgress? {
        let path = fileURL.standardizedFileURL.path
        let match = lock.withLock { published.values.first { Self.path(of: $0) == path } }
        guard let match, !match.isCancelled, match.totalUnitCount > 0 else { return nil }

        return PublishedFileProgress(
            completedUnits: max(0, match.completedUnitCount),
            totalUnits: match.totalUnitCount,
            fraction: min(max(match.fractionCompleted, 0), 1)
        )
    }

    private static func path(of progress: Progress) -> String? {
        let url = progress.userInfo[.fileURLKey] as? URL ?? progress.fileURL
        return url?.standardizedFileURL.path
    }

    private func isCurrent(_ value: Int) -> Bool {
        lock.withLock { generation == value }
    }

    private func add(_ progress: Progress, generation value: Int) {
        lock.withLock {
            guard generation == value else { return }
            published[ObjectIdentifier(progress)] = progress
        }
    }

    private func remove(_ progress: Progress) {
        lock.withLock { published[ObjectIdentifier(progress)] = nil }
    }
}
