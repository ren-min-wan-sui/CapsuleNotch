//
//  DownloadProgressIndicatorView.swift
//  DynamicNotch
//
//  Created by Евгений Петрукович on 4/14/26.
//

import SwiftUI

struct DownloadProgressIndicatorView: View {
    let download: DownloadModel
    let indicatorStyle: DownloadProgressIndicatorStyle
    let barWidth: CGFloat
    let barHeight: CGFloat
    let circleSize: CGFloat
    let circleLineWidth: CGFloat
    let percentFontSize: CGFloat

    /// A ring needs a minimum to be visible at all.
    private var ringProgress: CGFloat {
        max(0.06, CGFloat(download.knownProgress ?? 0))
    }
    
    var body: some View {
        Group {
            switch indicatorStyle {
            case .percent:
                Text(download.progressText)
                    .font(.system(size: download.isProgressKnown ? percentFontSize : percentFontSize - 3))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .foregroundStyle(Color.accentColor.gradient)
                    // The text follows the download directly instead of fading from one number to the next.
                    .contentTransition(.identity)
                    .animation(nil, value: download.progressText)

            case .circle:
                if download.isProgressKnown {
                    ring
                } else {
                    Image(systemName: "arrow.down")
                        .font(.system(size: circleSize * 0.7, weight: .semibold))
                        .foregroundStyle(Color.accentColor.gradient)
                        .frame(width: circleSize, height: circleSize)
                }
            }
        }
    }

    private var ring: some View {
        CircleIndicatorView(
            progress: ringProgress,
            size: circleSize,
            lineWidth: circleLineWidth,
            trackStrokeColor: Color.accentColor.opacity(0.3),
            fillBackground: .clear,
            foregroundStyle: AngularGradient(
                colors: [
                    .accentColor.opacity(0.3),
                    .accentColor.opacity(0.9),
                    .accentColor
                ],
                center: .center
            )
        )
        .animation(.linear(duration: 0.25), value: ringProgress)
    }
}
