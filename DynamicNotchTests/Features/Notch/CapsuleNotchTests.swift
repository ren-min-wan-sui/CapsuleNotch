import XCTest
@testable import DynamicNotch

/// The capsule drawn around the physical notch of a built-in display.
@MainActor
final class CapsuleNotchTests: XCTestCase {
    private let notchSize = CGSize(width: 185, height: 32)

    private func makeViewModel(
        settings: TestNotchSettings = TestNotchSettings(),
        topInset: CGFloat = 32,
        notchSize: CGSize? = CGSize(width: 185, height: 32)
    ) -> NotchViewModel {
        let viewModel = NotchViewModel(
            settings: settings,
            hideDelay: 0.01,
            queueDelay: 0,
            screenMetricsProvider: { _ in
                (width: 1512, topInset: topInset, notchSize: notchSize)
            }
        )
        TestLifetime.retain(viewModel)
        return viewModel
    }

    private func show(_ content: TestNotchContent, on viewModel: NotchViewModel) async {
        viewModel.send(.showLiveActivity(content))
        await assertEventually {
            await MainActor.run {
                viewModel.notchModel.liveActivityContent?.id == content.id ||
                viewModel.notchModel.secondaryLiveActivityContent?.id == content.id
            }
        }
    }

    func testIdleNotchIsAFullCapsuleAroundThePhysicalNotch() {
        let viewModel = makeViewModel()

        XCTAssertTrue(viewModel.isDynamicIsland)
        XCTAssertTrue(viewModel.wrapsPhysicalNotch)
        XCTAssertFalse(viewModel.isFloatingIsland)
        XCTAssertEqual(viewModel.presentedNotchSize.width, 213, accuracy: 0.001)
        XCTAssertEqual(viewModel.presentedNotchSize.height, 32, accuracy: 0.001)
        XCTAssertEqual(viewModel.dynamicIslandCornerRadius, 16, accuracy: 0.001)
    }

    func testIdleCapsuleHidesTheRoundedBottomCornersOfThePhysicalNotch() {
        let height = notchSize.height
        let endRadius = height * 0.5
        let physicalCornerRadius: CGFloat = 10
        let arcCenter = CGPoint(
            x: NotchCapsuleMetrics.overhang + physicalCornerRadius,
            y: height - physicalCornerRadius
        )

        for step in 0...90 {
            let angle = CGFloat(step) * .pi / 180
            let point = CGPoint(
                x: arcCenter.x - physicalCornerRadius * cos(angle),
                y: arcCenter.y + physicalCornerRadius * sin(angle)
            )
            guard point.x < endRadius else { continue }
            let distance = hypot(point.x - endRadius, point.y - endRadius)
            XCTAssertLessThanOrEqual(distance, endRadius + 0.001, "exposed at \(step)°")
        }
    }

    func testTopAndBottomOfTheIdleCapsuleLookTheSame() {
        let endRadius = notchSize.height * 0.5
        let uncovered = endRadius - NotchCapsuleMetrics.overhang
        let exposedHeight = endRadius - sqrt(endRadius * endRadius - uncovered * uncovered)

        XCTAssertLessThan(exposedHeight, 0.25, "the notch's top corners must show less than half a pixel at 2x")
    }

    func testWidthAndHeightSettingsStillResizeTheCapsule() {
        let viewModel = makeViewModel(settings: TestNotchSettings(notchWidth: 12, notchHeight: 2))

        XCTAssertEqual(viewModel.notchModel.baseWidth, 225, accuracy: 0.001)
        XCTAssertEqual(viewModel.notchModel.baseHeight, 34, accuracy: 0.001)
    }

    func testNotchlessScreenKeepsTheFloatingIsland() {
        let viewModel = makeViewModel(topInset: 0, notchSize: nil)

        XCTAssertTrue(viewModel.isFloatingIsland)
        XCTAssertNil(viewModel.notchModel.wrappedNotchWidth)
    }

    func testCompactActivityIsMeasuredFromThePhysicalNotch() async {
        let viewModel = makeViewModel()
        await show(TestNotchContent(id: "single", priority: 10, collapsedWidthOffset: 56), on: viewModel)

        XCTAssertEqual(viewModel.notchModel.size.width, 241, accuracy: 0.001)
        XCTAssertEqual(viewModel.notchModel.size.height, 32, accuracy: 0.001)
        XCTAssertEqual(viewModel.dynamicIslandCornerRadius, 16, accuracy: 0.001)
        XCTAssertFalse(viewModel.notchModel.laysOutBelowPhysicalNotch)
    }

    func testCompactActivityNeverGetsNarrowerThanTheIdleCapsule() async {
        let viewModel = makeViewModel()
        await show(TestNotchContent(id: "narrow", priority: 10, collapsedWidthOffset: 8), on: viewModel)

        XCTAssertEqual(viewModel.notchModel.size.width, 213, accuracy: 0.001)
    }

    func testSecondActivityShowsAsBubbleAndTheIslandStaysOverThePhysicalNotch() async {
        let viewModel = makeViewModel()
        await show(
            TestNotchContent(id: "second", priority: 10, collapsedWidthOffset: 56, supportsMinimalPresentation: true),
            on: viewModel
        )
        await show(
            TestNotchContent(id: "first", priority: 50, collapsedWidthOffset: 56, supportsMinimalPresentation: true),
            on: viewModel
        )

        await assertEventually {
            await MainActor.run { viewModel.displayedSecondaryLiveActivityContent?.id == "second" }
        }

        let width = viewModel.presentedNotchSize.width
        XCTAssertEqual(width, 227, accuracy: 0.001)

        let leftEdge = viewModel.splitLeadingOffsetX - width * 0.5
        let rightEdge = viewModel.splitLeadingOffsetX + width * 0.5
        XCTAssertEqual(leftEdge, -120.5, accuracy: 0.001, "the leading side must not move when the bubble appears")
        XCTAssertEqual(rightEdge, 106.5, accuracy: 0.001, "the trailing side shrinks back to the idle capsule")
    }

    private func showFour(on viewModel: NotchViewModel) async {
        for (id, priority) in [("d", 10), ("c", 20), ("b", 30), ("a", 40)] {
            viewModel.send(.showLiveActivity(
                TestNotchContent(
                    id: id,
                    priority: priority,
                    collapsedWidthOffset: 56,
                    isExpandable: true,
                    supportsMinimalPresentation: true,
                    expandedWidthOffset: 180,
                    expandedHeightOffset: 160
                )
            ))
        }
        await assertEventually {
            await MainActor.run { viewModel.displayedContent?.id == "a" && !viewModel.displayedBubbleContents.isEmpty }
        }
    }

    func testUpToThreeActivitiesShowAtTheSameTime() async {
        let viewModel = makeViewModel()
        await showFour(on: viewModel)
        XCTAssertEqual(viewModel.displayedBubbleContents.map(\.id), ["b", "c"])
        XCTAssertEqual(viewModel.presentedNotchSize.width, 227, accuracy: 0.001, "more circles must not resize the island")

        viewModel.send(.hideLiveActivity(id: "b"))
        XCTAssertEqual(viewModel.displayedBubbleContents.map(\.id), ["c", "d"], "the next activity moves up")

        viewModel.send(.hideLiveActivity(id: "a"))
        await assertEventually {
            await MainActor.run {
                viewModel.displayedContent?.id == "c" && viewModel.displayedBubbleContents.map(\.id) == ["d"]
            }
        }
    }

    func testThirdActivityOpensAndGoesBackToItsPlace() async {
        let viewModel = makeViewModel()
        await showFour(on: viewModel)

        viewModel.activateLiveActivity(id: "c", expand: true)
        await assertEventually {
            await MainActor.run { viewModel.displayedContent?.id == "c" && viewModel.isDisplayingExpandedLiveActivity }
        }
        XCTAssertTrue(viewModel.displayedBubbleContents.isEmpty)

        viewModel.handleOutsideClick()
        await assertEventually {
            await MainActor.run {
                viewModel.displayedContent?.id == "a" && viewModel.displayedBubbleContents.map(\.id) == ["b", "c"]
            }
        }
    }

    func testDismissedThirdActivityMakesRoomForTheNextOne() async {
        let viewModel = makeViewModel()
        await showFour(on: viewModel)

        viewModel.send(.dismissLiveActivity(id: "c"))
        await assertEventually {
            await MainActor.run {
                viewModel.displayedContent?.id == "a" && viewModel.displayedBubbleContents.map(\.id) == ["b", "d"]
            }
        }
    }

    func testNumberOfActivitiesFollowsTheSetting() async throws {
        let name = "CapsuleNotchTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = ApplicationSettingsStore(defaults: defaults)
        XCTAssertEqual(settings.maximumVisibleActivities, 3)

        let viewModel = NotchViewModel(
            settings: settings,
            hideDelay: 0.01,
            queueDelay: 0,
            screenMetricsProvider: { _ in (width: 1512, topInset: 32, notchSize: CGSize(width: 185, height: 32)) }
        )
        TestLifetime.retain(viewModel)
        await showFour(on: viewModel)

        for (limit, bubbles) in [(1, []), (2, ["b"]), (3, ["b", "c"])] {
            settings.maximumVisibleActivities = limit
            await assertEventually {
                await MainActor.run { viewModel.displayedBubbleContents.map(\.id) == bubbles }
            }
        }
        XCTAssertEqual(viewModel.presentedNotchSize.width, 227, accuracy: 0.001)
        settings.maximumVisibleActivities = 1
        await assertEventually { await MainActor.run { viewModel.presentedNotchSize.width == 241 } }

        settings.maximumVisibleActivities = 9
        XCTAssertEqual(settings.maximumVisibleActivities, 3)
        XCTAssertEqual(ApplicationSettingsStore(defaults: defaults).maximumVisibleActivities, 3)
        settings.maximumVisibleActivities = 0
        XCTAssertEqual(settings.maximumVisibleActivities, 1)
        XCTAssertEqual(ApplicationSettingsStore(defaults: defaults).maximumVisibleActivities, 1)
        settings.resetNotch()
        XCTAssertEqual(settings.maximumVisibleActivities, 3)
    }

    func testBubbleIsHiddenWhileTheMainActivityIsExpanded() async {
        let viewModel = makeViewModel()
        await show(
            TestNotchContent(id: "second", priority: 10, collapsedWidthOffset: 56, supportsMinimalPresentation: true),
            on: viewModel
        )
        await show(
            TestNotchContent(
                id: "first",
                priority: 50,
                collapsedWidthOffset: 56,
                isExpandable: true,
                supportsMinimalPresentation: true,
                expandedWidthOffset: 180,
                expandedHeightOffset: 160
            ),
            on: viewModel
        )
        viewModel.handleActiveContentTap()

        await assertEventually { await MainActor.run { viewModel.isDisplayingExpandedLiveActivity } }
        XCTAssertNil(viewModel.displayedSecondaryLiveActivityContent)
    }

    func testExpandedContentStartsBelowThePhysicalNotchAndDropsUnusedSidePadding() async {
        let viewModel = makeViewModel()
        await show(
            TestNotchContent(
                id: "expanded",
                priority: 10,
                collapsedWidthOffset: 56,
                isExpandable: true,
                expandedWidthOffset: 180,
                expandedHeightOffset: 160
            ),
            on: viewModel
        )
        viewModel.handleActiveContentTap()
        await assertEventually { await MainActor.run { viewModel.isDisplayingExpandedLiveActivity } }

        XCTAssertTrue(viewModel.notchModel.laysOutBelowPhysicalNotch)
        XCTAssertEqual(viewModel.notchModel.tallContentTrim, 20, accuracy: 0.001)
        XCTAssertEqual(viewModel.notchModel.size.width, 353, accuracy: 0.001)
        XCTAssertEqual(viewModel.notchModel.size.height, 192, accuracy: 0.001)
        XCTAssertEqual(viewModel.dynamicIslandCornerRadius, 192 * 0.2, accuracy: 0.001)
    }

    func testNarrowTallContentIsNotTrimmed() async {
        let viewModel = makeViewModel()
        await show(
            TestNotchContent(id: "alert", priority: 10, collapsedWidthOffset: 85, collapsedHeightOffset: 40),
            on: viewModel
        )

        XCTAssertTrue(viewModel.notchModel.laysOutBelowPhysicalNotch)
        XCTAssertEqual(viewModel.notchModel.tallContentTrim, 0, accuracy: 0.001)
        XCTAssertEqual(viewModel.dynamicIslandCornerRadius, 34, accuracy: 0.001)
        XCTAssertEqual(viewModel.notchModel.size.width, 298, accuracy: 0.001)
    }

    func testDismissSwipeStopsAtTheIdleCapsule() async {
        let viewModel = makeViewModel()
        await show(TestNotchContent(id: "swiped", priority: 10, collapsedWidthOffset: 30), on: viewModel)

        XCTAssertEqual(viewModel.notchModel.size.width, 215, accuracy: 0.001)
        viewModel.updateSwipeStretch(for: .horizontalDismiss, progress: 1.5)
        XCTAssertGreaterThanOrEqual(viewModel.interactiveNotchSize.width, 213)
    }
}
