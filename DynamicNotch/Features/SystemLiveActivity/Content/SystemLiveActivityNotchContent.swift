internal import AppKit
import SwiftUI

enum SystemLiveActivityLayout {
    static let fallbackIconWidth: CGFloat = 14
    static let fallbackFont = NSFont.systemFont(ofSize: 11, weight: .medium)
    static let maximumFallbackWidth: CGFloat = 90
    /// Space between the content and the physical notch.
    static let notchSpacing: CGFloat = 6

    static func width(ofFallbackText text: String) -> CGFloat {
        min(ceil((text as NSString).size(withAttributes: [.font: fallbackFont]).width) + 1, maximumFallbackWidth)
    }

    /// Distance to the round end of the capsule. An icon sits in the center of the end, text needs a little more room.
    static func edgePadding(contentWidth: CGFloat, height: CGFloat = 32) -> CGFloat {
        contentWidth <= 20 ? max(6, (height - contentWidth) / 2) : 11
    }

    /// Width added to the notch. Both sides are the same, because the capsule stays centered on the notch.
    static func extraWidth(leading: CGFloat, trailing: CGFloat) -> CGFloat {
        let sides = [leading, trailing].map { width in
            width > 0 ? width + edgePadding(contentWidth: width) + notchSpacing : 0
        }
        return ceil(sides.max() ?? 0) * 2
    }
}

struct SystemLiveActivityNotchContent: NotchContentProtocol, DynamicIslandCustomizable {
    let item: SystemLiveActivityItem
    let openDetails: @MainActor (String) -> Void

    static func contentID(for activityID: String) -> String {
        "\(NotchContentRegistry.SystemLiveActivity.active.id).\(activityID)"
    }

    var id: String { Self.contentID(for: item.id) }
    var priority: Int { NotchContentRegistry.SystemLiveActivity.active.priority }
    var supportsMinimalPresentation: Bool { true }

    var windowLink: (@MainActor () -> Void)? {
        { openDetails(item.id) }
    }

    private var extraWidth: CGFloat {
        SystemLiveActivityLayout.extraWidth(leading: item.leadingWidth, trailing: item.trailingWidth)
    }

    func compactSize(baseWidth: CGFloat, baseHeight: CGFloat) -> CGSize {
        CGSize(width: baseWidth + extraWidth, height: baseHeight)
    }

    func wrappedCompactSize(notchWidth: CGFloat, baseHeight: CGFloat) -> CGSize {
        CGSize(width: notchWidth + extraWidth, height: baseHeight)
    }

    @MainActor
    func compactView() -> AnyView {
        AnyView(SystemLiveActivityCompactView(item: item))
    }
}
