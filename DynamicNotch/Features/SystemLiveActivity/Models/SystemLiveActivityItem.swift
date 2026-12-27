import Combine
import CoreGraphics
import SwiftUI

/// Live state of one mirrored activity. The view observes it, so a new picture does not replace the content.
@MainActor
final class SystemLiveActivityItem: ObservableObject, Identifiable {
    let id: String
    @Published private(set) var snapshot: SystemLiveActivitySnapshot
    @Published private(set) var picture: SystemLiveActivityPicture?

    /// Pixels per point of `picture`.
    private(set) var pictureScale: CGFloat = 2
    private(set) var lastPictureDate: Date?
    private var pictureSnapshot: SystemLiveActivitySnapshot?

    init(snapshot: SystemLiveActivitySnapshot) {
        id = snapshot.id
        self.snapshot = snapshot
    }

    func update(_ snapshot: SystemLiveActivitySnapshot) {
        guard snapshot != self.snapshot else { return }
        self.snapshot = snapshot
    }

    func update(_ picture: SystemLiveActivityPicture, scale: CGFloat, of snapshot: SystemLiveActivitySnapshot, at date: Date) {
        pictureScale = scale
        pictureSnapshot = snapshot
        lastPictureDate = date
        self.snapshot = snapshot
        self.picture = picture
    }

    func needsPicture(of snapshot: SystemLiveActivitySnapshot, at date: Date) -> Bool {
        guard let lastPictureDate, let pictureSnapshot, pictureSnapshot == snapshot else { return true }
        return snapshot.changesContinuously || date.timeIntervalSince(lastPictureDate) >= 2
    }

    // MARK: - What to show

    /// `nil` when there is no picture, or when it shows older text than the activity has now.
    var leadingImage: CGImage? {
        isCurrent(\.leadingText) ? picture?.leading : nil
    }

    var trailingImage: CGImage? {
        isCurrent(\.trailingText) ? picture?.trailing : nil
    }

    /// The menu bar does not always expose the text, so only two known, different texts make a picture old.
    private func isCurrent(_ text: KeyPath<SystemLiveActivitySnapshot, String?>) -> Bool {
        guard let old = pictureSnapshot?[keyPath: text], let new = snapshot[keyPath: text] else { return true }
        return old == new
    }

    /// Text for the trailing side while there is no picture of it.
    var fallbackText: String {
        snapshot.trailingText ?? snapshot.leadingText ?? snapshot.appName
    }

    var leadingWidth: CGFloat {
        leadingImage.map { CGFloat($0.width) / pictureScale } ?? SystemLiveActivityLayout.fallbackIconWidth
    }

    var trailingWidth: CGFloat {
        if let trailingImage { return CGFloat(trailingImage.width) / pictureScale }
        if picture != nil, snapshot.trailingFrame == nil { return 0 }
        return SystemLiveActivityLayout.width(ofFallbackText: fallbackText)
    }
}
