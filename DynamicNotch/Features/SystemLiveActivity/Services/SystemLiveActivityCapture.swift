import CoreGraphics
import Foundation
import ScreenCaptureKit

nonisolated protocol SystemLiveActivityCapturing: Sendable {
    nonisolated var isAuthorized: Bool { get }
    nonisolated func requestAuthorization()
    /// Picture of the menu bar layer alone, without the wallpaper or anything drawn over it.
    nonisolated func captureMenuBar(_ area: CGRect) async -> CGImage?
    /// Picture of what is behind the menu bar.
    nonisolated func captureBehindMenuBar(_ area: CGRect) async -> CGImage?
}

/// Marks the moments this app itself takes a picture of the screen,
/// so its own picture is not reported as somebody recording the screen.
nonisolated final class OwnScreenCapture: @unchecked Sendable {
    static let shared = OwnScreenCapture()

    private let lock = NSLock()
    private var running = 0
    private var lastEnd: ContinuousClock.Instant?

    /// The system reports a capture for a short moment after it ended.
    private let settleTime: Duration = .milliseconds(400)

    var isRunningOrJustEnded: Bool {
        lock.withLock {
            running > 0 || lastEnd.map { ContinuousClock.now - $0 < settleTime } == true
        }
    }

    func begin() { lock.withLock { running += 1 } }

    func end() {
        lock.withLock {
            running -= 1
            lastEnd = .now
        }
    }
}

actor SystemLiveActivityCapture: SystemLiveActivityCapturing {
    /// Window layer of the menu bar. Everything at or above it is drawn over the wallpaper and app windows.
    private nonisolated static let menuBarLayer = Int(CGWindowLevelForKey(.mainMenuWindow))
    private var menuBarWindow: SCWindow?

    nonisolated var isAuthorized: Bool { CGPreflightScreenCaptureAccess() }

    nonisolated func requestAuthorization() { _ = CGRequestScreenCaptureAccess() }

    func captureMenuBar(_ area: CGRect) async -> CGImage? {
        for attempt in 0..<2 {
            if menuBarWindow == nil || attempt > 0 {
                menuBarWindow = await windows()?.windows.first {
                    $0.windowLayer == Self.menuBarLayer && $0.title == "Menubar" && $0.frame.intersects(area)
                }
            }
            guard let window = menuBarWindow else { return nil }

            let inWindow = area.offsetBy(dx: -window.frame.minX, dy: -window.frame.minY)
            if let image = await capture(SCContentFilter(desktopIndependentWindow: window), area: inWindow) {
                return image
            }
        }
        return nil
    }

    func captureBehindMenuBar(_ area: CGRect) async -> CGImage? {
        if let image = WindowListImage.capture(area, belowLayer: Self.menuBarLayer) { return image }

        guard let content = await windows(),
              let display = content.displays.first(where: { $0.frame.intersects(area) }) else { return nil }

        let filter = SCContentFilter(
            display: display,
            excludingWindows: content.windows.filter { $0.windowLayer >= Self.menuBarLayer }
        )
        return await capture(filter, area: area.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY))
    }

    private func windows() async -> SCShareableContent? {
        try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    }

    private func capture(_ filter: SCContentFilter, area: CGRect) async -> CGImage? {
        let scale = CGFloat(filter.pointPixelScale)
        let configuration = SCStreamConfiguration()
        configuration.sourceRect = area
        configuration.width = Int((area.width * scale).rounded())
        configuration.height = Int((area.height * scale).rounded())
        configuration.showsCursor = false
        configuration.captureResolution = .best
        configuration.backgroundColor = .clear
        configuration.shouldBeOpaque = false

        OwnScreenCapture.shared.begin()
        defer { OwnScreenCapture.shared.end() }
        return try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
    }
}

/// Draws a set of windows the way they are on screen, including the shadows they cast.
///
/// ScreenCaptureKit leaves window shadows out of a picture of the display. The shadow of a window
/// right below the menu bar reaches into the menu bar, so without it the covered part would stand out.
/// The function is still in macOS but no longer in the SDK, which is why it is looked up by name.
nonisolated private enum WindowListImage {
    private typealias CreateImage = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?

    private static let createImage: CreateImage? = {
        let anyImage = UnsafeMutableRawPointer(bitPattern: -2)
        return dlsym(anyImage, "CGWindowListCreateImageFromArray").map { unsafeBitCast($0, to: CreateImage.self) }
    }()

    static func capture(_ area: CGRect, belowLayer layer: Int) -> CGImage? {
        guard let createImage,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]],
              let windows = CFArrayCreateMutable(nil, 0, nil) else { return nil }

        for info in list {
            guard let windowLayer = info[kCGWindowLayer as String] as? Int, windowLayer < layer,
                  let number = info[kCGWindowNumber as String] as? Int else { continue }
            CFArrayAppendValue(windows, UnsafeRawPointer(bitPattern: number))
        }
        guard CFArrayGetCount(windows) > 0 else { return nil }

        OwnScreenCapture.shared.begin()
        defer { OwnScreenCapture.shared.end() }
        return createImage(area, windows, CGWindowImageOption.bestResolution.rawValue)?.takeRetainedValue()
    }
}

struct InactiveSystemLiveActivityCapture: SystemLiveActivityCapturing {
    nonisolated var isAuthorized: Bool { false }
    nonisolated func requestAuthorization() {}
    nonisolated func captureMenuBar(_ area: CGRect) async -> CGImage? { nil }
    nonisolated func captureBehindMenuBar(_ area: CGRect) async -> CGImage? { nil }
}
