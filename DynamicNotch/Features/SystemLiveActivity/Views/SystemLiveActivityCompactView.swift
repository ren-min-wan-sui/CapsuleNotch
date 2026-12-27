import SwiftUI

/// Shows the pixels macOS drew for the activity, at their original size.
struct SystemLiveActivityCompactView: NotchCompactView {
    @ObservedObject var item: SystemLiveActivityItem

    var compactLeadingPadding: CGFloat? {
        SystemLiveActivityLayout.edgePadding(contentWidth: item.leadingWidth)
    }

    var compactTrailingPadding: CGFloat? {
        SystemLiveActivityLayout.edgePadding(contentWidth: item.trailingWidth)
    }

    var compactLeading: some View {
        icon
    }

    @ViewBuilder
    var compactTrailing: some View {
        if let image = item.trailingImage {
            picture(image)
        } else if item.trailingWidth > 0 {
            Text(verbatim: item.fallbackText)
                .font(Font(SystemLiveActivityLayout.fallbackFont))
                .foregroundStyle(.white)
                .lineLimit(1)
                .frame(maxWidth: SystemLiveActivityLayout.maximumFallbackWidth)
                .fixedSize()
        }
    }

    var minimal: some View {
        icon
    }

    var body: some View {
        compactBody
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                Text(verbatim: [item.snapshot.appName, item.snapshot.leadingText, item.snapshot.trailingText]
                    .compactMap { $0 }
                    .joined(separator: ", "))
            )
    }

    @ViewBuilder
    private var icon: some View {
        if let image = item.leadingImage {
            picture(image)
        } else {
            Image(systemName: "iphone")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: SystemLiveActivityLayout.fallbackIconWidth)
        }
    }

    private func picture(_ image: CGImage) -> some View {
        Image(decorative: image, scale: item.pictureScale)
    }
}
