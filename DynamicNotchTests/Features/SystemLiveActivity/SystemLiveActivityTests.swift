import AppKit
import XCTest
@testable import DynamicNotch

/// Draws a menu bar pill the way macOS does: content over a translucent black capsule on a clear background.
private enum TestPill {
    static let area = CGRect(x: 97, y: 4, width: 74, height: 25)

    static func snapshot(text: String = "Preparing", dx: CGFloat = 0) -> SystemLiveActivitySnapshot {
        SystemLiveActivitySnapshot(
            id: "pill",
            appName: "Food",
            frame: CGRect(x: 100 + dx, y: 4.5, width: 68, height: 24),
            leadingFrame: CGRect(x: 103 + dx, y: 4.5, width: 19, height: 24),
            trailingFrame: CGRect(x: 132 + dx, y: 4.5, width: 33, height: 24),
            leadingText: nil,
            trailingText: text
        )
    }

    static func image(fill: CGColor = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.7), trailingWidth: CGFloat = 26) -> CGImage {
        let scale: CGFloat = 2
        let context = CGContext(
            data: nil,
            width: Int(area.width * scale),
            height: Int(area.height * scale),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.translateBy(x: 0, y: area.height * scale)
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -area.minX, y: -area.minY)
        context.setFillColor(fill)
        context.addPath(CGPath(
            roundedRect: CGRect(x: 100, y: 4.5, width: 68, height: 24),
            cornerWidth: 12, cornerHeight: 12, transform: nil
        ))
        context.fillPath()
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 105, y: 9, width: 15, height: 15))
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 135, y: 11, width: trailingWidth, height: 11))
        return context.makeImage()!
    }

    static func pixel(_ image: CGImage, x: Int, y: Int) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = CGContext(
            data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.draw(image, in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
        return bytes
    }
}

@MainActor
final class SystemLiveActivityPixelsTests: XCTestCase {
    func testCutsBothSidesAndRemovesTheFill() throws {
        let picture = try XCTUnwrap(
            SystemLiveActivityPixels.extract(from: TestPill.image(), area: TestPill.area, snapshot: TestPill.snapshot())
        )
        let leading = try XCTUnwrap(picture.leading)
        let trailing = try XCTUnwrap(picture.trailing)

        XCTAssertEqual(leading.width, 30)
        XCTAssertEqual(trailing.width, 52)
        XCTAssertEqual(leading.height, trailing.height)
        XCTAssertEqual(TestPill.pixel(leading, x: 15, y: 24), [255, 0, 0, 255])
        XCTAssertEqual(TestPill.pixel(trailing, x: 26, y: 24), [255, 255, 255, 255])
        // Above the content there was only the pill's fill.
        XCTAssertEqual(TestPill.pixel(leading, x: 15, y: 2), [0, 0, 0, 0])
        XCTAssertNil(picture.menuBarColor)
    }

    func testRemovesALightFillToo() throws {
        let light = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.3)
        let picture = try XCTUnwrap(
            SystemLiveActivityPixels.extract(from: TestPill.image(fill: light), area: TestPill.area, snapshot: TestPill.snapshot())
        )
        let leading = try XCTUnwrap(picture.leading)
        XCTAssertEqual(TestPill.pixel(leading, x: 15, y: 24), [255, 0, 0, 255])
        XCTAssertEqual(TestPill.pixel(leading, x: 15, y: 2), [0, 0, 0, 0])
    }

    func testRejectsAPictureTakenWhileThePillMoves() {
        for dx: CGFloat in [-20, -4, 4, 20] {
            XCTAssertNil(
                SystemLiveActivityPixels.extract(
                    from: TestPill.image(), area: TestPill.area, snapshot: TestPill.snapshot(dx: dx)
                ),
                "moved by \(dx)"
            )
        }
    }
}

@MainActor
final class SystemLiveActivityRulesTests: XCTestCase {
    func testOnlyActivitiesAreMirrored() {
        XCTAssertTrue(SystemLiveActivityFilter.isMirrorable(identifier: "live-activity-pill-com.apple.chrono.WidgetRenderer-Activities"))
        XCTAssertFalse(SystemLiveActivityFilter.isMirrorable(identifier: "live-activity-pill-com.apple.accessibility.AXVisualSupportAgent"))
        XCTAssertFalse(SystemLiveActivityFilter.isMirrorable(identifier: "av-module-pill-89AB5003"))
    }

    func testActivitiesSharingAnIdentifierStayApart() {
        let ids = SystemLiveActivityFilter.uniqueIDs(for: [("phone", "Food"), ("phone", "Taxi"), ("phone", "Food")])
        XCTAssertEqual(ids, ["phone#Food", "phone#Taxi", "phone#Food#2"])
    }

    func testBothSidesGetTheRoomOfTheWiderOne() {
        let text = SystemLiveActivityLayout.extraWidth(leading: 15, trailing: 44)
        XCTAssertEqual(text, (44 + 11 + SystemLiveActivityLayout.notchSpacing) * 2)
        XCTAssertEqual(text, SystemLiveActivityLayout.extraWidth(leading: 44, trailing: 15))
        XCTAssertLessThan(SystemLiveActivityLayout.extraWidth(leading: 15, trailing: 15), text)
    }

    func testTouchingAreasAreCoveredOnce() {
        let merged = SystemLiveActivityCoverWindow.merged([
            CGRect(x: 943, y: 0, width: 76, height: 33),
            CGRect(x: 850, y: 0, width: 158, height: 33),
            CGRect(x: 1200, y: 0, width: 40, height: 33)
        ])
        XCTAssertEqual(merged, [CGRect(x: 850, y: 0, width: 169, height: 33), CGRect(x: 1200, y: 0, width: 40, height: 33)])
    }

    func testOnlyTheCopyBesideTheNotchCounts() {
        let menuBar = CGRect(x: 0, y: 0, width: 1512, height: 33)
        func window(_ x: CGFloat, _ width: CGFloat, y: CGFloat = 0, height: CGFloat = 33, owner: pid_t = 7) -> MenuBarActivityCopies.Window {
            .init(ownerProcessIdentifier: owner, frame: CGRect(x: x, y: y, width: width, height: height))
        }
        let frames = MenuBarActivityCopies.frames(
            in: [
                window(850, 158),
                window(850, 158, owner: 8),
                window(1100, 158),
                window(850, 600),
                window(850, 158, y: 33),
                window(850, 158, height: 400)
            ],
            owners: [7],
            notchEdge: 848.5,
            menuBar: menuBar
        )
        XCTAssertEqual(frames, [CGRect(x: 850, y: 0, width: 158, height: 33)])
    }

    func testOwnPictureIsNotMistakenForARecording() async throws {
        let capture = OwnScreenCapture()
        XCTAssertFalse(capture.isRunningOrJustEnded)
        capture.begin()
        XCTAssertTrue(capture.isRunningOrJustEnded)
        capture.end()
        XCTAssertTrue(capture.isRunningOrJustEnded)
        try await Task.sleep(for: .milliseconds(600))
        XCTAssertFalse(capture.isRunningOrJustEnded)
    }
}

private final class FakeAccess: @unchecked Sendable {
    nonisolated(unsafe) var granted = true
    nonisolated(unsafe) var requests = 0
}

private actor FakeReader: SystemLiveActivityReading {
    var activities: [SystemLiveActivitySnapshot] = []
    var opened: [String] = []
    nonisolated let access = FakeAccess()
    nonisolated var isAuthorized: Bool { access.granted }
    nonisolated func requestAuthorization() { access.requests += 1 }
    var showsNotice = false
    func set(_ activities: [SystemLiveActivitySnapshot], notice: Bool = false) {
        self.activities = activities
        showsNotice = notice
    }
    func readMenuBar() async -> SystemLiveActivityMenuBarState {
        SystemLiveActivityMenuBarState(activities: activities, showsSystemNotice: showsNotice)
    }
    func openDetails(of id: String) async { opened.append(id) }
}

private final class FakeCapture: SystemLiveActivityCapturing, @unchecked Sendable {
    nonisolated(unsafe) var authorized = true
    nonisolated(unsafe) var image: CGImage?
    nonisolated(unsafe) var requests = 0
    nonisolated(unsafe) var pictures = 0
    nonisolated var isAuthorized: Bool { authorized }
    nonisolated func requestAuthorization() { requests += 1 }
    nonisolated func captureMenuBar(_ area: CGRect) async -> CGImage? { pictures += 1; return image }
    nonisolated func captureBehindMenuBar(_ area: CGRect) async -> CGImage? { nil }
}

@MainActor
final class SystemLiveActivityControllerTests: XCTestCase {
    private let contentID = SystemLiveActivityNotchContent.contentID(for: "pill")

    private var copies: [CGRect] = []

    private func makeController() -> (SystemLiveActivityController, NotchViewModel, FakeReader, FakeCapture) {
        let suite = "SystemLiveActivityControllerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        addTeardownBlock { defaults.removePersistentDomain(forName: suite) }
        let viewModel = NotchViewModel(
            settings: TestNotchSettings(),
            hideDelay: 0.01,
            queueDelay: 0,
            screenMetricsProvider: { _ in (width: 1512, topInset: 32, notchSize: CGSize(width: 185, height: 32)) }
        )
        TestLifetime.retain(viewModel)
        let reader = FakeReader(), capture = FakeCapture()
        capture.image = TestPill.image()
        let controller = SystemLiveActivityController(
            notchViewModel: viewModel,
            settings: ApplicationSettingsStore(defaults: defaults),
            reader: reader,
            capture: capture,
            defaults: defaults,
            copyFrames: { [weak self] _, _ in self?.copies ?? [] }
        )
        return (controller, viewModel, reader, capture)
    }

    private func waitForContent(_ id: String?, on viewModel: NotchViewModel) async {
        await assertEventually { await MainActor.run { viewModel.notchModel.liveActivityContent?.id == id } }
    }

    func testShowsUpdatesAndRemovesAnActivity() async throws {
        let (controller, viewModel, reader, capture) = makeController()
        await reader.set([TestPill.snapshot()])
        await controller.refresh()
        await waitForContent(contentID, on: viewModel)

        let item = try XCTUnwrap(controller.mirroredItems.first)
        XCTAssertEqual(item.leadingWidth, 15)
        XCTAssertEqual(item.trailingWidth, 26)
        let firstWidth = viewModel.notchModel.size.width
        XCTAssertEqual(firstWidth, 185 + SystemLiveActivityLayout.extraWidth(leading: 15, trailing: 26))

        capture.image = TestPill.image(trailingWidth: 12)
        await reader.set([TestPill.snapshot(text: "Now")])
        await controller.refresh()
        XCTAssertEqual(item.trailingWidth, 12)
        XCTAssertLessThan(viewModel.notchModel.size.width, firstWidth)

        let end = Date()
        await reader.set([])
        await controller.refresh(at: end)
        await controller.refresh(at: end.addingTimeInterval(9))
        XCTAssertEqual(viewModel.notchModel.liveActivityContent?.id, contentID, "a short gap must not remove it")
        await controller.refresh(at: end.addingTimeInterval(10))
        await waitForContent(nil, on: viewModel)
    }

    /// How long the activity stays after it left the menu bar, checked once per second.
    private func secondsUntilRemoval(noticeStays: Bool) async -> Int? {
        let (controller, _, reader, _) = makeController()
        await reader.set([TestPill.snapshot()], notice: true)
        let start = Date()
        await controller.refresh(at: start)
        await reader.set([], notice: noticeStays)
        for second in 0...120 {
            await controller.refresh(at: start.addingTimeInterval(TimeInterval(second)))
            if controller.mirroredItems.isEmpty { return second }
        }
        return nil
    }

    func testEndedActivityLeavesSoonWhileTheMenuBarHasRoom() async {
        let seconds = await secondsUntilRemoval(noticeStays: true)
        XCTAssertEqual(seconds, 4)
    }

    func testActivityStaysWhileTheMenuBarIsShortOfRoom() async {
        let seconds = await secondsUntilRemoval(noticeStays: false)
        XCTAssertEqual(seconds, 60)
    }

    func testActivityStaysAsLongAsAUtilityShowsACopy() async throws {
        try XCTSkipIf(NSScreen.screens.first?.auxiliaryTopRightArea == nil, "needs a display with a notch")
        copies = [CGRect(x: 850, y: 0, width: 158, height: 33)]
        let withCopy = await secondsUntilRemoval(noticeStays: false)
        XCTAssertNil(withCopy)
        let withRoom = await secondsUntilRemoval(noticeStays: true)
        XCTAssertEqual(withRoom, 4)
    }

    func testReturningActivityStartsWaitingAnew() async {
        let (controller, _, reader, _) = makeController()
        let start = Date()
        for gap in 0..<4 {
            let time = start.addingTimeInterval(TimeInterval(gap) * 10)
            await reader.set([TestPill.snapshot()], notice: true)
            await controller.refresh(at: time)
            await reader.set([], notice: true)
            await controller.refresh(at: time.addingTimeInterval(1))
            await controller.refresh(at: time.addingTimeInterval(4))
            XCTAssertEqual(controller.mirroredItems.count, 1)
        }
    }

    func testAnUnchangedActivityIsNotPhotographedEveryTime() async {
        let (controller, _, reader, capture) = makeController()
        await reader.set([TestPill.snapshot()])
        let now = Date()
        await controller.refresh(at: now)
        await controller.refresh(at: now.addingTimeInterval(0.4))
        XCTAssertEqual(capture.pictures, 1)
        await reader.set([TestPill.snapshot(text: "4:59")])
        await controller.refresh(at: now.addingTimeInterval(0.8))
        await controller.refresh(at: now.addingTimeInterval(1.2))
        XCTAssertEqual(capture.pictures, 3, "a countdown changes all the time")
    }

    func testWithoutPermissionItAsksOnceAndShowsText() async throws {
        let (controller, viewModel, reader, capture) = makeController()
        capture.authorized = false
        await reader.set([TestPill.snapshot()])
        await controller.refresh()
        await controller.refresh()
        await waitForContent(contentID, on: viewModel)

        XCTAssertEqual(capture.requests, 1)
        XCTAssertEqual(capture.pictures, 0)
        let item = try XCTUnwrap(controller.mirroredItems.first)
        XCTAssertNil(item.trailingImage)
        XCTAssertEqual(item.fallbackText, "Preparing")
    }

    func testAsksOnceForAccessibilityBeforeAnythingCanBeRead() async {
        let (controller, _, reader, capture) = makeController()
        reader.access.granted = false
        await controller.refresh()
        await controller.refresh()
        XCTAssertEqual(reader.access.requests, 1)
        XCTAssertEqual(capture.requests, 0, "the screen is only needed once there is an activity")
    }

    func testOldPictureIsNotShownForNewText() async throws {
        let (controller, _, reader, capture) = makeController()
        await reader.set([TestPill.snapshot()])
        await controller.refresh()
        let item = try XCTUnwrap(controller.mirroredItems.first)
        XCTAssertNotNil(item.trailingImage)

        capture.image = nil
        await reader.set([TestPill.snapshot(text: "On the way")])
        await controller.refresh()
        XCTAssertNil(item.trailingImage)
        XCTAssertEqual(item.fallbackText, "On the way")
        XCTAssertNotNil(item.leadingImage, "the icon did not change")
    }

    func testPictureStaysWhenTheMenuBarHidesTheText() async throws {
        let (controller, _, reader, capture) = makeController()
        await reader.set([TestPill.snapshot()])
        await controller.refresh()
        let item = try XCTUnwrap(controller.mirroredItems.first)

        capture.image = nil
        var unreadable = TestPill.snapshot()
        unreadable.trailingText = nil
        unreadable.hasUnreadableContent = true
        await reader.set([unreadable])
        await controller.refresh()
        XCTAssertNil(item.snapshot.trailingText)
        XCTAssertNotNil(item.trailingImage)
        XCTAssertEqual(item.trailingWidth, 26)
    }

    func testSwipedAwayActivityStaysAwayWhenItsWidthChanges() async {
        let (controller, viewModel, reader, capture) = makeController()
        await reader.set([TestPill.snapshot()])
        await controller.refresh()
        await waitForContent(contentID, on: viewModel)
        viewModel.dismissActiveContent()
        await waitForContent(nil, on: viewModel)

        capture.image = TestPill.image(trailingWidth: 12)
        await reader.set([TestPill.snapshot(text: "Now")])
        await controller.refresh()
        try? await Task.sleep(for: .milliseconds(200))
        XCTAssertNil(viewModel.notchModel.liveActivityContent)
    }

    func testTappingOpensTheSystemDetails() async throws {
        let (controller, viewModel, reader, _) = makeController()
        await reader.set([TestPill.snapshot()])
        await controller.refresh()
        await waitForContent(contentID, on: viewModel)
        viewModel.openActiveWindowLink()
        await assertEventually { await reader.opened == ["pill"] }
    }
}
