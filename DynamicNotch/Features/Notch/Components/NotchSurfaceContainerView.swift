import SwiftUI

struct NotchSurfaceContainerView: View {
    @ObservedObject var notchViewModel: NotchViewModel
    @ObservedObject var settingsViewModel: SettingsViewModel
    
    var suppressesStroke: Bool = false
    
    var body: some View {
        notchSurface
            .overlay {
                contentOverlayWrapped
            }
            .overlay(alignment: .top) {
                if notchViewModel.isDynamicIsland,
                   notchViewModel.notchModel.baseWidth > 0,
                   notchViewModel.notchModel.baseHeight > 0 {
                    cameraAreaMask
                        .offset(x: -notchViewModel.splitLeadingOffsetX)
                        .allowsHitTesting(false)
                }
            }
    }
    
    /// Keeps content out of the area that the camera housing covers.
    @ViewBuilder
    private var cameraAreaMask: some View {
        let baseHeight = notchViewModel.notchModel.baseHeight
        if let wrappedNotchWidth = notchViewModel.notchModel.wrappedNotchWidth {
            Rectangle()
                .fill(.black)
                .frame(width: wrappedNotchWidth, height: baseHeight - 4)
                .offset(y: 2)
        } else {
            DynamicIslandShape(cornerRadius: baseHeight * 0.5)
                .fill(.black)
                .frame(width: notchViewModel.notchModel.baseWidth - 2, height: baseHeight - 2)
                .offset(y: 1)
        }
    }

    @ViewBuilder
    private var notchSurface: some View {
        let isDynamicIsland = notchViewModel.isDynamicIsland
        NotchBackgroundSurface(
            topCornerRadius: notchViewModel.interactiveCornerRadius.top,
            bottomCornerRadius: notchViewModel.interactiveCornerRadius.bottom,
            isDynamicIsland: isDynamicIsland,
            dynamicIslandCornerRadius: notchViewModel.dynamicIslandCornerRadius,
            strokeColor: shouldShowStroke ? visibleStrokeColor : .clear,
            height: notchViewModel.interactiveNotchSize.height,
            baseWidth: notchViewModel.notchModel.baseWidth,
            baseHeight: notchViewModel.notchModel.baseHeight
        )
        .shadow(
            color: (notchViewModel.presentedNotchSize.height >= notchViewModel.notchModel.baseHeight + 30)
            ? .black.opacity(0.3) : .clear, radius: 30
        )
        .scaleEffect(
            x: shouldApplyPressScale ? notchViewModel.pressScale : 1,
            y: shouldApplyPressScale ? notchViewModel.pressScale : 1,
            anchor: notchViewModel.surfaceScaleAnchor
        )
        .scaleEffect(
            notchViewModel.collapseScale,
            anchor: notchViewModel.surfaceScaleAnchor
        )
    }
    
    @ViewBuilder
    private var contentOverlayWrapped: some View {
        let presentedSize = notchViewModel.presentedNotchSize
        if notchViewModel.isDynamicIsland {
            contentOverlay
                .environment(\.isNotchlessScreen, true)
                .frame(width: presentedSize.width, height: presentedSize.height)
                .mask {
                    DynamicIslandShape(
                        cornerRadius: max(0, notchViewModel.dynamicIslandCornerRadius - 2)
                    )
                    .padding(.horizontal, 2)
                    .padding(.vertical, 2)
                    .scaleEffect(
                        x: shouldApplyPressScale ? notchViewModel.pressScale : 1,
                        y: shouldApplyPressScale ? notchViewModel.pressScale : 1,
                        anchor: notchViewModel.surfaceScaleAnchor
                    )
                    .scaleEffect(
                        notchViewModel.collapseScale,
                        anchor: notchViewModel.surfaceScaleAnchor
                    )
                }
        } else {
            contentOverlay
                .environment(\.isNotchlessScreen, false)
                .frame(width: presentedSize.width, height: presentedSize.height)
                .mask {
                    NotchShape(
                        topCornerRadius: max(0, notchViewModel.interactiveCornerRadius.top - 2),
                        bottomCornerRadius: max(0, notchViewModel.interactiveCornerRadius.bottom - 2)
                    )
                    .padding(.horizontal, 5)
                    .padding(.bottom, 3)
                    .scaleEffect(
                        x: shouldApplyPressScale ? notchViewModel.pressScale : 1,
                        y: shouldApplyPressScale ? notchViewModel.pressScale : 1,
                        anchor: notchViewModel.surfaceScaleAnchor
                    )
                    .scaleEffect(
                        notchViewModel.collapseScale,
                        anchor: notchViewModel.surfaceScaleAnchor
                    )
                }
        }
    }
    
    @ViewBuilder
    private var contentOverlay: some View {
        if let content = notchViewModel.displayedContent {
            renderedContentView(for: content)
                .scaleEffect(
                    x: shouldApplyPressScale ? notchViewModel.pressScale : 1,
                    y: shouldApplyPressScale ? notchViewModel.pressScale : 1,
                    anchor: notchViewModel.surfaceScaleAnchor
                )
                .scaleEffect(
                    notchViewModel.collapseScale,
                    anchor: notchViewModel.surfaceScaleAnchor
                )
            
                .resizeAwareBlur(
                    size: notchViewModel.interactiveNotchSize,
                    baseSize: notchViewModel.displayedBaseNotchSize,
                    baseHeight: notchViewModel.notchModel.baseHeight,
                    anchor: .center,
                    isResizeEffectEnabled: content.usesContentResizeEffect,
                    interactiveBlur: notchViewModel.contentResizeBlurRadius,
                    interactiveOpacity: notchViewModel.contentResizeOpacity,
                    swipeProgress: notchViewModel.easedSwipeStretchProgress,
                    swipeInteraction: notchViewModel.swipeInteraction
                )
                .id(notchViewModel.displayedPresentationID)
                .transition(
                    notchViewModel.contentTransition(
                        notchWidth: notchViewModel.presentedNotchSize.width,
                        notchHeight: notchViewModel.presentedNotchSize.height,
                        baseWidth: notchViewModel.notchModel.baseWidth,
                        baseHeight: notchViewModel.notchModel.baseHeight,
                        isExpandedPresentation: notchViewModel.isDisplayingExpandedLiveActivity
                    )
                )
        }
    }
    
    @MainActor
    @ViewBuilder
    private func renderedContentView(for content: NotchContentProtocol) -> some View {
        Group {
            if notchViewModel.isDisplayingExpandedLiveActivity {
                content.expandedView()
            } else {
                content.compactView()
            }
        }
        .id(content.id)
        .environment(
            \.notchCompactPresentationStyle,
             notchViewModel.isSplitMinimalLeadingActive ? .splitLeading : .compact
        )
        .environment(\.isNotchlessScreen, usesNotchlessLayout)
        .padding(.horizontal, -notchViewModel.displayedNotchModel.tallContentTrim)
        .environment(\.onScrubbingChanged) { [weak notchViewModel] isScrubbing in
            notchViewModel?.isScrubbingContent = isScrubbing
            notchViewModel?.isHoveringScrollableContent = isScrubbing
        }
    }
    
    /// Around the physical notch, only content beside the notch can use the notchless layout.
    /// Taller content keeps the notch layout, which starts below the camera housing.
    private var usesNotchlessLayout: Bool {
        notchViewModel.isDynamicIsland && !notchViewModel.displayedNotchModel.laysOutBelowPhysicalNotch
    }

    private var shouldApplyPressScale: Bool {
        notchViewModel.shouldApplyPressScale
    }
    
    private var visibleStrokeColor: Color {
        let strokeOpacity = settingsViewModel.application.notchStrokeOpacity
        let baseColor = notchViewModel.displayedContent?.strokeColor ?? notchViewModel.cachedStrokeColor
        return baseColor.opacity(strokeOpacity)
    }
    
    private var shouldShowStroke: Bool {
        guard !suppressesStroke else { return false }
        let isStrokeEnabled = settingsViewModel.application.isShowNotchStrokeEnabled || notchViewModel.displayedContent?.id == NotchContentRegistry.NotchSize.strokeOpacity.id
        return isStrokeEnabled && notchViewModel.shouldRenderStroke
    }
}
