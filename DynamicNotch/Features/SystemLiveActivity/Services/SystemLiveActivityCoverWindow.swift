internal import AppKit
import QuartzCore

/// Hides the original activity in the menu bar by drawing the wallpaper over it.
///
/// Only the activities shown in the notch are covered. Clicks go through to the original.
@MainActor
final class SystemLiveActivityCoverWindow {
    /// Above the menu bar and menu bar utilities, below the notch.
    private static let level = NSWindow.Level(rawValue: OverlayWindowLevel.interactiveNotch.rawValue - 1)

    private var panel: OverlayPanelWindow?
    private var layers: [CALayer] = []

    private(set) var coveredAreas: [CGRect] = []

    /// - Parameters:
    ///   - areas: Parts of the menu bar to hide, in global top-left based coordinates.
    ///   - background: Picture of what is behind `menuBar`.
    ///   - menuBar: Frame of the whole menu bar in the same coordinates as `areas`.
    ///   - tint: Color the menu bar itself has over the wallpaper, if any.
    func show(areas: [CGRect], background: CGImage, menuBar: CGRect, tint: CGColor?) {
        guard !areas.isEmpty, menuBar.width > 0, let primary = NSScreen.screens.first else {
            hide()
            return
        }

        let panel = panel ?? makePanel()
        self.panel = panel
        let frame = NSRect(
            x: menuBar.minX,
            y: primary.frame.height - menuBar.maxY,
            width: menuBar.width,
            height: menuBar.height
        )
        if panel.frame != frame { panel.setFrame(frame, display: false) }
        guard let root = panel.contentView?.layer else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        while layers.count < areas.count {
            let layer = CALayer()
            let tintLayer = CALayer()
            tintLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
            layer.addSublayer(tintLayer)
            root.addSublayer(layer)
            layers.append(layer)
        }
        let scale = CGFloat(background.width) / menuBar.width
        for (index, layer) in layers.enumerated() {
            guard index < areas.count else {
                layer.isHidden = true
                continue
            }
            let area = areas[index].offsetBy(dx: -menuBar.minX, dy: -menuBar.minY)
            layer.isHidden = false
            layer.contentsScale = scale
            // The panel's own coordinates start at the bottom.
            layer.frame = CGRect(x: area.minX, y: menuBar.height - area.maxY, width: area.width, height: area.height)
            layer.contents = background.cropping(
                to: CGRect(
                    x: area.minX * scale,
                    y: area.minY * scale,
                    width: area.width * scale,
                    height: area.height * scale
                )
            )
            layer.sublayers?.first?.frame = layer.bounds
            layer.sublayers?.first?.backgroundColor = tint
        }
        CATransaction.commit()

        coveredAreas = areas
        if !panel.isVisible { panel.orderFrontRegardless() }
    }

    func hide() {
        coveredAreas = []
        panel?.orderOut(nil)
    }

    private func makePanel() -> OverlayPanelWindow {
        let panel = OverlayPanelFactory.makePanel(frame: .zero, level: Self.level, canBecomeKey: false)
        panel.collectionBehavior = OverlayPanelFactory.collectionBehavior(includesFullscreenAuxiliary: false)
        panel.ignoresMouseEvents = true
        panel.acceptsMouseMovedEvents = false
        let view = NSView()
        view.wantsLayer = true
        panel.contentView = view
        return panel
    }

    /// Joins areas that touch, so the same part is not drawn twice.
    nonisolated static func merged(_ areas: [CGRect]) -> [CGRect] {
        areas.sorted { $0.minX < $1.minX }.reduce(into: []) { result, area in
            if let last = result.last, area.minX <= last.maxX {
                result[result.count - 1] = last.union(area)
            } else {
                result.append(area)
            }
        }
    }
}

/// Copies of the system's activities drawn by other menu bar utilities.
nonisolated enum MenuBarActivityCopies {
    struct Window: Equatable {
        var ownerProcessIdentifier: pid_t
        var frame: CGRect
    }

    /// Dimble moves a copy of the activity next to the notch.
    private static let utilityBundleIdentifiers = ["app.fif7y.Pelmet"]

    /// Frames of the copies right beside the notch, in global top-left based coordinates.
    static func currentFrames(notchEdge: CGFloat, menuBar: CGRect) -> [CGRect] {
        let owners = Set(
            utilityBundleIdentifiers
                .flatMap(NSRunningApplication.runningApplications(withBundleIdentifier:))
                .map(\.processIdentifier)
        )
        guard !owners.isEmpty,
              let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        let windows = list.compactMap { info -> Window? in
            guard let owner = info[kCGWindowOwnerPID as String] as? pid_t,
                  let bounds = info[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return Window(ownerProcessIdentifier: owner, frame: frame)
        }
        return frames(in: windows, owners: owners, notchEdge: notchEdge, menuBar: menuBar)
    }

    static func frames(in windows: [Window], owners: Set<pid_t>, notchEdge: CGFloat, menuBar: CGRect) -> [CGRect] {
        windows
            .filter { owners.contains($0.ownerProcessIdentifier) }
            .map(\.frame)
            .filter { frame in
                abs(frame.minX - notchEdge) <= 12
                    && abs(frame.minY - menuBar.minY) <= 1
                    && frame.height <= menuBar.height + 1
                    && frame.width <= 260
            }
    }
}
