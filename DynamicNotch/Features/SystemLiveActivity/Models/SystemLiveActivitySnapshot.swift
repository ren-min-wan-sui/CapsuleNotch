import CoreGraphics
import Foundation

/// One Live Activity as macOS currently shows it in the menu bar, including activities coming from an iPhone.
///
/// Frames use the global, top-left based coordinates of the Accessibility API.
nonisolated struct SystemLiveActivitySnapshot: Equatable, Sendable, Identifiable {
    var id: String
    var appName: String
    var frame: CGRect
    var leadingFrame: CGRect?
    var trailingFrame: CGRect?
    var leadingText: String?
    var trailingText: String?
    /// `true` when part of the activity is neither text nor an image, for example a progress ring.
    var hasUnreadableContent = false

    /// Whether the picture can change without any readable text or frame changing.
    var changesContinuously: Bool {
        hasUnreadableContent
            || [leadingText, trailingText].contains { $0?.contains(where: \.isNumber) == true }
    }
}

/// What the menu bar shows at one moment.
nonisolated struct SystemLiveActivityMenuBarState: Equatable, Sendable {
    var activities: [SystemLiveActivitySnapshot] = []
    /// The system's own notice shares the place of the activities.
    /// While it is there, the menu bar has room and a missing activity is really over.
    var showsSystemNotice = false
}

nonisolated enum SystemLiveActivityFilter {
    private static let pillPrefix = "live-activity-pill-"

    /// macOS uses the same kind of pill for its own privacy notice about apps that override protections.
    /// It is a system warning rather than an activity, so it stays where macOS put it.
    private static let systemNoticeIdentifiers: Set<String> = [
        "live-activity-pill-com.apple.accessibility.AXVisualSupportAgent"
    ]

    static func isMirrorable(identifier: String) -> Bool {
        identifier.hasPrefix(pillPrefix) && !isSystemNotice(identifier: identifier)
    }

    static func isSystemNotice(identifier: String) -> Bool {
        systemNoticeIdentifiers.contains(identifier)
    }

    /// Every iPhone activity shares one pill identifier, so the app name and position are part of the identity.
    static func uniqueIDs(for pills: [(identifier: String, appName: String)]) -> [String] {
        var seen: [String: Int] = [:]
        return pills.map { pill in
            let base = "\(pill.identifier)#\(pill.appName)"
            let count = seen[base, default: 0]
            seen[base] = count + 1
            return count == 0 ? base : "\(base)#\(count + 1)"
        }
    }
}
