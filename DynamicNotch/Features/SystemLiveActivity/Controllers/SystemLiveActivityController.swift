internal import AppKit
import Combine
import Foundation

/// Shows the Live Activities macOS has in the menu bar in the notch instead, including those from an iPhone.
@MainActor
final class SystemLiveActivityController {
    private enum Interval {
        static let idle: Duration = .milliseconds(1500)
        static let active: Duration = .milliseconds(400)
        /// While the menu bar rearranges, so the cover keeps up with the originals.
        static let settling: Duration = .milliseconds(150)
        static let settlingTime: TimeInterval = 1.5
        static let background: TimeInterval = 2
    }

    /// How long an activity may be missing from the menu bar before it counts as over.
    ///
    /// macOS drops every activity while the menu bar is short of room, for example while a menu bar
    /// utility shows its hidden icons. The activity itself goes on and comes back afterwards.
    private enum Patience {
        /// Something else in the same place is visible, so there is room.
        static let withRoom: TimeInterval = 4
        /// Everything in that place is gone, including the system notice seen before.
        static let withoutRoom: TimeInterval = 60
        static let unknown: TimeInterval = 10
    }

    /// Failed pictures of a new activity before it is shown as text.
    private static let failedPicturesBeforeText = 3

    private static let didRequestReadingKey = "systemLiveActivity.didRequestAccessibility"
    private static let didRequestCaptureKey = "systemLiveActivity.didRequestScreenAccess"

    private let notchViewModel: NotchViewModel
    private let settings: ApplicationSettingsStore
    private let reader: any SystemLiveActivityReading
    private let capture: any SystemLiveActivityCapturing
    private let defaults: UserDefaults
    private let copyFrames: @MainActor (_ notchEdge: CGFloat, _ menuBar: CGRect) -> [CGRect]
    private let canPresent: @MainActor () -> Bool
    private let cover = SystemLiveActivityCoverWindow()

    private struct Entry {
        let item: SystemLiveActivityItem
        var missingSince: Date?
        var hasSeenNotice = false
        var failedPictures = 0
        var shownWidth: CGFloat?
    }

    private var entries: [String: Entry] = [:]
    private var task: Task<Void, Never>?
    private var background: (image: CGImage, menuBar: CGRect, date: Date)?
    private var menuBarColor: CGColor?
    private var lastLayout: [CGRect] = []
    private var lastLayoutChange = Date.distantPast
    private var cancellables = Set<AnyCancellable>()

    init(
        notchViewModel: NotchViewModel,
        settings: ApplicationSettingsStore,
        reader: any SystemLiveActivityReading,
        capture: any SystemLiveActivityCapturing,
        defaults: UserDefaults = .standard,
        copyFrames: @escaping @MainActor (_ notchEdge: CGFloat, _ menuBar: CGRect) -> [CGRect] = {
            MenuBarActivityCopies.currentFrames(notchEdge: $0, menuBar: $1)
        },
        canPresent: @escaping @MainActor () -> Bool = { true }
    ) {
        self.notchViewModel = notchViewModel
        self.settings = settings
        self.reader = reader
        self.capture = capture
        self.defaults = defaults
        self.copyFrames = copyFrames
        self.canPresent = canPresent
    }

    var mirroredItems: [SystemLiveActivityItem] { entries.values.map(\.item).sorted { $0.id < $1.id } }

    /// Follows the setting from now on.
    func activate() {
        settings.$isSystemLiveActivityEnabled
            .removeDuplicates()
            .sink { [weak self] isEnabled in
                if isEnabled { self?.start() } else { self?.stop() }
            }
            .store(in: &cancellables)

        let workspace = NSWorkspace.shared.notificationCenter
        Publishers.MergeMany(
            workspace.publisher(for: NSWorkspace.activeSpaceDidChangeNotification),
            workspace.publisher(for: NSWorkspace.didWakeNotification),
            workspace.publisher(for: NSWorkspace.didActivateApplicationNotification),
            NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
        )
        .sink { [weak self] _ in self?.background = nil }
        .store(in: &cancellables)
    }

    func deactivate() {
        cancellables.removeAll()
        stop()
    }

    private func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.refresh()
                try? await Task.sleep(for: self.pause)
            }
        }
    }

    private var pause: Duration {
        guard !entries.isEmpty else { return Interval.idle }
        let isSettling = Date().timeIntervalSince(lastLayoutChange) < Interval.settlingTime
        return isSettling ? Interval.settling : Interval.active
    }

    private func stop() {
        task?.cancel()
        task = nil
        for id in Array(entries.keys) { remove(id) }
        cover.hide()
        background = nil
    }

    // MARK: - Refresh

    func refresh(at date: Date = Date()) async {
        guard canPresent(), !notchViewModel.isLocked else {
            cover.hide()
            return
        }
        if !reader.isAuthorized {
            requestOnce(Self.didRequestReadingKey, reader.requestAuthorization)
        }
        let state = await reader.readMenuBar()
        let snapshots = state.activities
        guard !Task.isCancelled else { return }

        let currentIDs = Set(snapshots.map(\.id))
        for id in Array(entries.keys) where !currentIDs.contains(id) {
            if isOver(id, state: state, at: date) { remove(id) }
        }

        guard !entries.isEmpty || !snapshots.isEmpty else {
            cover.hide()
            return
        }

        let isAuthorized = capture.isAuthorized
        if !isAuthorized, !snapshots.isEmpty {
            requestOnce(Self.didRequestCaptureKey, capture.requestAuthorization)
        }

        for snapshot in snapshots {
            var entry = entries[snapshot.id] ?? Entry(item: SystemLiveActivityItem(snapshot: snapshot))
            entry.missingSince = nil
            entry.hasSeenNotice = entry.hasSeenNotice || state.showsSystemNotice
            entries[snapshot.id] = entry

            // The new text and its picture are applied together, so the old and new one never mix.
            if isAuthorized, entry.item.needsPicture(of: snapshot, at: date) {
                let succeeded = await takePicture(of: snapshot, for: entry.item, at: date)
                guard !Task.isCancelled else { return }
                entries[snapshot.id]?.failedPictures = succeeded ? 0 : entry.failedPictures + 1
            }
            entry.item.update(snapshot)
            present(snapshot.id, isAuthorized: isAuthorized)
        }

        await hideOriginals(snapshots, isAuthorized: isAuthorized, at: date)
    }

    private func isOver(_ id: String, state: SystemLiveActivityMenuBarState, at date: Date) -> Bool {
        guard let entry = entries[id] else { return false }
        guard let missingSince = entry.missingSince else {
            entries[id]?.missingSince = date
            return false
        }
        let patience: TimeInterval
        if state.showsSystemNotice || !state.activities.isEmpty {
            patience = Patience.withRoom
        } else if !currentCopies().isEmpty {
            // Somebody still draws a copy, so the activity only lost its place in the menu bar.
            entries[id]?.missingSince = date
            return false
        } else {
            patience = entry.hasSeenNotice ? Patience.withoutRoom : Patience.unknown
        }
        return date.timeIntervalSince(missingSince) >= patience
    }

    private func takePicture(
        of snapshot: SystemLiveActivitySnapshot,
        for item: SystemLiveActivityItem,
        at date: Date
    ) async -> Bool {
        let area = snapshot.frame.insetBy(dx: -SystemLiveActivityPixels.margin, dy: 0).integral
        guard let image = await capture.captureMenuBar(area),
              let picture = await Self.extract(image, area: area, snapshot: snapshot) else { return false }

        menuBarColor = picture.menuBarColor
        item.update(picture, scale: CGFloat(image.width) / area.width, of: snapshot, at: date)
        return true
    }

    @concurrent
    private nonisolated static func extract(
        _ image: CGImage,
        area: CGRect,
        snapshot: SystemLiveActivitySnapshot
    ) async -> SystemLiveActivityPicture? {
        SystemLiveActivityPixels.extract(from: image, area: area, snapshot: snapshot)
    }

    private func present(_ id: String, isAuthorized: Bool) {
        guard let entry = entries[id] else { return }
        let isWaitingForPicture = isAuthorized
            && entry.item.picture == nil
            && entry.failedPictures < Self.failedPicturesBeforeText
        guard !isWaitingForPicture else { return }

        let content = SystemLiveActivityNotchContent(item: entry.item) { [reader] id in
            Task { await reader.openDetails(of: id) }
        }
        let width = content.wrappedCompactSize(notchWidth: 0, baseHeight: 0).width

        if let shownWidth = entry.shownWidth {
            // Sending an activity again also brings back one the user swiped away, so only resize a visible one.
            let model = notchViewModel.notchModel
            let visibleIDs = [model.liveActivityContent?.id].compactMap(\.self) + model.bubbleLiveActivityContents.map(\.id)
            guard shownWidth != width, visibleIDs.contains(content.id) else {
                return
            }
        }
        entries[id]?.shownWidth = width
        notchViewModel.send(.showLiveActivity(content))
    }

    private func remove(_ id: String) {
        guard let entry = entries.removeValue(forKey: id), entry.shownWidth != nil else { return }
        notchViewModel.send(.hideLiveActivity(id: SystemLiveActivityNotchContent.contentID(for: id)))
    }

    /// Later on the permissions page in the settings is the place to grant access.
    private func requestOnce(_ key: String, _ request: () -> Void) {
        guard !defaults.bool(forKey: key) else { return }
        defaults.set(true, forKey: key)
        request()
    }

    // MARK: - Hiding the originals

    private func hideOriginals(_ snapshots: [SystemLiveActivitySnapshot], isAuthorized: Bool, at date: Date) async {
        let screen = Self.menuBarScreen
        guard settings.isSystemLiveActivityOriginalHidden,
              isAuthorized,
              let screen,
              !SkyLightOperator.shared.isFullscreenSpaceActive(on: screen) else {
            updateCover(for: [], menuBar: .null)
            return
        }

        let menuBar = Self.menuBarFrame(on: screen)
        // Never hide an activity the notch is not showing.
        let shown = snapshots.filter { entries[$0.id]?.shownWidth != nil }
        guard menuBar.height > 0, entries.values.contains(where: { $0.shownWidth != nil }) else {
            updateCover(for: [], menuBar: menuBar)
            return
        }

        if background == nil
            || background?.menuBar != menuBar
            || date.timeIntervalSince(background?.date ?? .distantPast) >= Interval.background {
            guard let image = await capture.captureBehindMenuBar(menuBar), !Task.isCancelled else {
                updateCover(for: [], menuBar: menuBar)
                return
            }
            background = (image, menuBar, date)
        }

        var areas = shown.map {
            CGRect(x: $0.frame.minX, y: menuBar.minY, width: $0.frame.width, height: menuBar.height)
                .insetBy(dx: -4, dy: 0)
                .integral
        }
        areas += currentCopies()
        areas = SystemLiveActivityCoverWindow.merged(areas)
        if areas != lastLayout {
            lastLayout = areas
            lastLayoutChange = Date()
        }
        updateCover(for: areas, menuBar: menuBar)
    }

    /// The display with the menu bar.
    private static var menuBarScreen: NSScreen? { NSScreen.screens.first }

    /// Frame of the menu bar in global top-left based coordinates.
    private static func menuBarFrame(on screen: NSScreen) -> CGRect {
        let display = CGDisplayBounds(CGMainDisplayID())
        return CGRect(
            x: display.minX,
            y: display.minY,
            width: display.width,
            height: max(screen.frame.maxY - screen.visibleFrame.maxY, screen.safeAreaInsets.top)
        )
    }

    private func currentCopies() -> [CGRect] {
        guard let screen = Self.menuBarScreen, let notchEdge = screen.auxiliaryTopRightArea?.minX else { return [] }
        let menuBar = Self.menuBarFrame(on: screen)
        return copyFrames(notchEdge - screen.frame.minX + menuBar.minX, menuBar)
    }

    private func updateCover(for areas: [CGRect], menuBar: CGRect) {
        guard !areas.isEmpty, let background else {
            cover.hide()
            return
        }
        cover.show(areas: areas, background: background.image, menuBar: menuBar, tint: menuBarColor)
    }
}
