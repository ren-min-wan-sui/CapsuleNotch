internal import AppKit
import ApplicationServices
import Foundation

nonisolated protocol SystemLiveActivityReading: Sendable {
    nonisolated var isAuthorized: Bool { get }
    nonisolated func requestAuthorization()
    nonisolated func readMenuBar() async -> SystemLiveActivityMenuBarState
    /// Opens the details macOS shows for an activity, the same as clicking it in the menu bar.
    nonisolated func openDetails(of id: String) async
}

/// Reads the Live Activities in the menu bar through the Accessibility API.
///
/// macOS has no public API for the activities of other apps or of a paired iPhone.
/// The process that draws the menu bar does describe them to assistive apps.
actor SystemLiveActivityReader: SystemLiveActivityReading {
    private nonisolated static let menuBarBundleIdentifier = "com.apple.MenuBarAgent"
    private var menuBar: (processIdentifier: pid_t, element: AXUIElement)?

    nonisolated var isAuthorized: Bool { AXIsProcessTrusted() }

    nonisolated func requestAuthorization() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
    }

    func readMenuBar() async -> SystemLiveActivityMenuBarState {
        let found = pills()
        return SystemLiveActivityMenuBarState(
            activities: found.activities.map(\.snapshot),
            showsSystemNotice: found.showsSystemNotice
        )
    }

    func openDetails(of id: String) async {
        guard let pill = pills().activities.first(where: { $0.snapshot.id == id }) else { return }
        AXUIElementPerformAction(pill.element, kAXPressAction as CFString)
    }

    private func menuBarElement() -> AXUIElement? {
        guard AXIsProcessTrusted() else { return nil }
        if let menuBar, kill(menuBar.processIdentifier, 0) == 0 || errno == EPERM {
            return menuBar.element
        }
        guard let app = NSRunningApplication
            .runningApplications(withBundleIdentifier: Self.menuBarBundleIdentifier).first else {
            menuBar = nil
            return nil
        }
        let element = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(element, 0.5)
        menuBar = (app.processIdentifier, element)
        return element
    }

    private func pills() -> (
        activities: [(snapshot: SystemLiveActivitySnapshot, element: AXUIElement)],
        showsSystemNotice: Bool
    ) {
        guard let menuBar = menuBarElement() else { return ([], false) }

        let mainDisplay = CGDisplayBounds(CGMainDisplayID())
        let windows = elements(menuBar, kAXWindowsAttribute)
        let window = windows.first { mainDisplay.contains(CGPoint(x: frame($0).midX, y: frame($0).midY)) }
            ?? windows.first
        guard let window else { return ([], false) }

        var showsSystemNotice = false

        let found = elements(window, kAXChildrenAttribute).compactMap { element -> (AXUIElement, String, String)? in
            guard string(element, kAXSubroleAttribute) == "AXLiveActivity",
                  let identifier = string(element, kAXIdentifierAttribute) else { return nil }
            if SystemLiveActivityFilter.isSystemNotice(identifier: identifier) { showsSystemNotice = true }
            guard SystemLiveActivityFilter.isMirrorable(identifier: identifier) else { return nil }
            return (element, identifier, string(element, kAXDescriptionAttribute) ?? "")
        }
        let ids = SystemLiveActivityFilter.uniqueIDs(for: found.map { (identifier: $0.1, appName: $0.2) })

        let activities = zip(found, ids).compactMap { pill, id -> (snapshot: SystemLiveActivitySnapshot, element: AXUIElement)? in
            let pillFrame = frame(pill.0)
            guard pillFrame.width > 0, pillFrame.height > 0 else { return nil }

            let groups = elements(pill.0, kAXChildrenAttribute)
                .filter { string($0, kAXRoleAttribute) == kAXGroupRole }
                .map { (element: $0, frame: frame($0)) }
                .filter { $0.frame.width > 0 }
                .sorted { $0.frame.minX < $1.frame.minX }
            let leading = groups.first
            let trailing = groups.count > 1 ? groups.last : nil
            let leadingContent = leading.map { content(of: $0.element) }
            let trailingContent = trailing.map { content(of: $0.element) }

            return (
                SystemLiveActivitySnapshot(
                    id: id,
                    appName: pill.2,
                    frame: pillFrame,
                    leadingFrame: leading?.frame,
                    trailingFrame: trailing?.frame,
                    leadingText: leadingContent?.text,
                    trailingText: trailingContent?.text,
                    hasUnreadableContent: leadingContent?.isReadable == false || trailingContent?.isReadable == false
                ),
                pill.0
            )
        }
        return (activities, showsSystemNotice)
    }

    private func content(of group: AXUIElement) -> (text: String?, isReadable: Bool) {
        var texts: [String] = []
        var hasImage = false
        var level = [group]
        for _ in 0..<5 where !level.isEmpty {
            for element in level {
                switch string(element, kAXRoleAttribute) {
                case kAXStaticTextRole:
                    if let value = string(element, kAXValueAttribute), !value.isEmpty { texts.append(value) }
                case kAXImageRole:
                    hasImage = true
                default:
                    break
                }
            }
            level = level.flatMap { elements($0, kAXChildrenAttribute) }
        }
        return (texts.isEmpty ? nil : texts.joined(separator: " "), !texts.isEmpty || hasImage)
    }

    private func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success ? value : nil
    }

    private func string(_ element: AXUIElement, _ attribute: String) -> String? {
        value(element, attribute) as? String
    }

    private func elements(_ element: AXUIElement, _ attribute: String) -> [AXUIElement] {
        value(element, attribute) as? [AXUIElement] ?? []
    }

    private func frame(_ element: AXUIElement) -> CGRect {
        guard let value = value(element, "AXFrame"), CFGetTypeID(value) == AXValueGetTypeID() else { return .zero }
        var rect = CGRect.zero
        AXValueGetValue(value as! AXValue, .cgRect, &rect)
        return rect
    }
}

struct InactiveSystemLiveActivityReader: SystemLiveActivityReading {
    nonisolated var isAuthorized: Bool { true }
    nonisolated func requestAuthorization() {}
    nonisolated func readMenuBar() async -> SystemLiveActivityMenuBarState { .init() }
    nonisolated func openDetails(of id: String) async {}
}
