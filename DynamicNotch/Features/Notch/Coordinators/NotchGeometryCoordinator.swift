//
//  NotchGeometryCoordinator.swift
//  DynamicNotch
//
//  Created by Евгений Петрукович on 11/10/26.
//

import SwiftUI
import Combine

/// Geometry of the capsule that is drawn around the physical notch.
enum NotchCapsuleMetrics {
    /// How far the resting capsule reaches past each side of the physical notch.
    ///
    /// The capsule's ends are round, so a smaller overhang exposes more of the notch's square top corners,
    /// which makes the top of the capsule look squarer than the bottom. 10 pt exposes 1.2 pt of height,
    /// 14 pt exposes 0.1 pt, which is less than a pixel.
    static let overhang: CGFloat = 14

    /// Extra height above which content is laid out below the physical notch instead of beside it.
    static let tallContentThreshold: CGFloat = 20

    /// Corner radius limit for content laid out below the physical notch. Such content sits low in its shape,
    /// so in a full capsule the top would look empty and the bottom crowded.
    static let tallContentCornerRadius: CGFloat = 34

    /// Horizontal padding that notch layouts reserve for the flared notch corners, which a capsule does not have.
    static let maximumTallContentTrim: CGFloat = 20

    /// Width that tall content keeps on each side of the resting capsule before any trimming.
    static let minimumTallContentShoulder: CGFloat = 50
}

struct CalculatedNotchGeometry {
    let width: CGFloat
    let height: CGFloat
    let scale: CGFloat
    let topInset: CGFloat
    let isDynamicIsland: Bool
    /// Width of the physical notch when the capsule is drawn around it, otherwise `nil`.
    let wrappedNotchWidth: CGFloat?
}

@MainActor
final class NotchGeometryCoordinator: ObservableObject {
    @Published var stagedNotchHeight: CGFloat
    @Published var topInset: CGFloat = 0
    @Published var collapseHeightBoost: CGFloat = 0
    @Published var collapseScale: CGFloat = 1.0
    @Published var horizontalShakeOffset: CGFloat = 0

    var isClosingHeightStaged = false
    var wrapsPhysicalNotch = false

    var isDynamicIsland: Bool {
        topInset == 0 || wrapsPhysicalNotch
    }

    private var collapseTransitionResetWorkItem: DispatchWorkItem?
    private var shakeWorkItems: [DispatchWorkItem] = []

    init(initialBaseHeight: CGFloat? = nil) {
        self.stagedNotchHeight = initialBaseHeight ?? NotchModel().baseHeight
    }

    func triggerHorizontalShake(amplitude: CGFloat, stepDuration: TimeInterval) {
        shakeWorkItems.forEach { $0.cancel() }
        shakeWorkItems.removeAll()

        let offsets: [CGFloat] = [
            -amplitude,
            amplitude * 0.72,
            -amplitude * 0.45,
            amplitude * 0.2,
            0
        ]
        
        let intervalWeights: [Double] = [0.7, 0.85, 1.15, 1.45]

        var accumulatedDelay: TimeInterval = 0

        for (index, targetOffset) in offsets.enumerated() {
            let isLastStep = index == offsets.count - 1
            let weight = index > 0 ? intervalWeights[min(index - 1, intervalWeights.count - 1)] : 0
            if index > 0 {
                accumulatedDelay += stepDuration * weight
            }

            let currentStepDuration = isLastStep
                ? stepDuration * 1.45
                : stepDuration * max(0.75, weight)

            let stepAnimation: Animation = isLastStep
                ? .timingCurve(0.15, 0.9, 0.25, 1.0, duration: currentStepDuration)
                : .easeOut(duration: currentStepDuration)

            let item = DispatchWorkItem { [weak self] in
                guard let self else { return }
                withAnimation(stepAnimation) {
                    self.horizontalShakeOffset = targetOffset
                }
            }
            shakeWorkItems.append(item)

            if accumulatedDelay == 0 {
                DispatchQueue.main.async(execute: item)
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + accumulatedDelay, execute: item)
            }
        }
    }

    func calculateGeometry(
        screenMetrics: NotchScreenMetrics,
        notchWidthSetting: Double,
        notchHeightSetting: Double
    ) -> CalculatedNotchGeometry {
        let topInset = screenMetrics.topInset
        let screenWidth = screenMetrics.width
        let baseScreenWidth: CGFloat = 1440.0
        let scale = max(0.35, screenWidth / baseScreenWidth)
        let widthScale = scale > 1.0 ? 1.0 + (scale - 1.0) * 0.35 : scale

        if topInset > 0, let notchSize = screenMetrics.notchSize {
            return CalculatedNotchGeometry(
                width: notchSize.width + NotchCapsuleMetrics.overhang * 2 + CGFloat(notchWidthSetting),
                height: notchSize.height + CGFloat(notchHeightSetting),
                scale: scale,
                topInset: topInset,
                isDynamicIsland: true,
                wrappedNotchWidth: notchSize.width
            )
        }

        let isDynamicIsland = topInset == 0
        let widthOffset = CGFloat(notchWidthSetting) + 2
        let heightOffset = CGFloat(notchHeightSetting)
        let baseHeightAdjustment: CGFloat = isDynamicIsland ? 6 : 0

        let finalWidth: CGFloat
        let finalHeight: CGFloat

        if let notchSize = screenMetrics.notchSize {
            let baseWidth = notchSize.width + 14.scaled(by: widthScale) + widthOffset
            finalWidth = isDynamicIsland ? baseWidth * 0.85 : baseWidth
            finalHeight = notchSize.height + heightOffset + baseHeightAdjustment
        } else {
            let baseWidthValue: CGFloat = isDynamicIsland ? 90 : 190
            let baseWidth = (baseWidthValue * widthScale) + widthOffset
            finalWidth = isDynamicIsland ? baseWidth * 0.85 : baseWidth
            finalHeight = 26 + heightOffset + baseHeightAdjustment
        }

        return CalculatedNotchGeometry(
            width: finalWidth,
            height: finalHeight,
            scale: scale,
            topInset: topInset,
            isDynamicIsland: isDynamicIsland,
            wrappedNotchWidth: nil
        )
    }

    func handleCollapseTransition(
        wasExpanded: Bool,
        isNowExpanded: Bool,
        hasContentAfterTransition: Bool,
        expandedHeight: CGFloat,
        baseHeight: CGFloat,
        heightBoost: CGFloat? = nil,
        targetScale: CGFloat = 1.2,
        resetAfter delay: TimeInterval,
        animation: Animation?
    ) {
        guard wasExpanded, !isNowExpanded, hasContentAfterTransition else {
            return
        }

        let resolvedBoost = heightBoost ?? calculatedCollapseHeightBoost(
            expandedHeight: expandedHeight,
            baseHeight: baseHeight
        )

        collapseTransitionResetWorkItem?.cancel()

        withAnimation(animation) {
            self.collapseHeightBoost = resolvedBoost
            self.collapseScale = isDynamicIsland ? targetScale : 1.0
        }

        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            withAnimation(animation) {
                self.collapseHeightBoost = 0
                self.collapseScale = 1.0
            }
        }
        collapseTransitionResetWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    func calculatedCollapseHeightBoost(
        expandedHeight: CGFloat,
        baseHeight: CGFloat
    ) -> CGFloat {
        let extraHeight = max(0, expandedHeight - baseHeight)
        guard extraHeight > 0 else { return 0 }

        if isDynamicIsland {
            let boost = pow(extraHeight / 60.0, 1.5)
            return min(max(boost, 0.5), 8.0)
        } else {
            let anchorAtSixty: CGFloat = 2.1 * pow(60.0 / 50.0, 1.15)
            let boost = anchorAtSixty * pow(extraHeight / 60.0, 1.55)
            return min(max(boost, 0.5), 7.5)
        }
    }

    func scheduleStagedHeightUpdate(
        to targetHeight: CGFloat,
        isSwipeInteractionActive: Bool,
        animation: Animation?
    ) {
        guard !isSwipeInteractionActive else {
            isClosingHeightStaged = false
            stagedNotchHeight = targetHeight
            return
        }

        let currentHeight = stagedNotchHeight

        guard abs(currentHeight - targetHeight) > 0.5 else {
            isClosingHeightStaged = false
            stagedNotchHeight = targetHeight
            return
        }

        guard targetHeight < currentHeight else {
            isClosingHeightStaged = false
            stagedNotchHeight = targetHeight
            return
        }

        isClosingHeightStaged = false
        applyStagedHeight(targetHeight, animation: animation)
    }

    func applyStagedHeight(_ targetHeight: CGFloat, animation: Animation?) {
        guard let animation else {
            stagedNotchHeight = targetHeight
            return
        }

        withAnimation(animation) {
            stagedNotchHeight = targetHeight
        }
    }

    func interactiveCornerRadius(
        baseCornerRadius: (top: CGFloat, bottom: CGFloat),
        focusCloseStretchHeight: CGFloat,
        notchPulseHeight: CGFloat
    ) -> (top: CGFloat, bottom: CGFloat) {
        let radiusOffset = (focusCloseStretchHeight + notchPulseHeight) * 0.3
        return (
            top: baseCornerRadius.top + radiusOffset,
            bottom: baseCornerRadius.bottom + radiusOffset
        )
    }

    func dynamicIslandCornerRadius(
        height: CGFloat,
        isDisplayingExpandedLiveActivity: Bool,
        displayedContent: NotchContentProtocol?,
        laysOutBelowPhysicalNotch: Bool = false,
        gestureExpansion: CGFloat
    ) -> CGFloat {
        var baseRadius: CGFloat
        if isDisplayingExpandedLiveActivity {
            if let customizable = displayedContent {
                baseRadius = customizable.expandedDynamicIslandCornerRadius(baseHeight: height)
            } else {
                baseRadius = height * 0.2
            }
        } else {
            if let customizable = displayedContent {
                baseRadius = customizable.dynamicIslandCornerRadius(baseHeight: height)
            } else {
                baseRadius = height * 0.5
            }
        }
        if laysOutBelowPhysicalNotch {
            baseRadius = min(baseRadius, max(NotchCapsuleMetrics.tallContentCornerRadius, height * 0.2))
        }
        return baseRadius + gestureExpansion
    }
}
