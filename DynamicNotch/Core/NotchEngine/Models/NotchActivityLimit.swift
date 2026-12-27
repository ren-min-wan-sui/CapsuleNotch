import Foundation

/// How many activities the notch shows at the same time.
enum NotchActivityLimit {
    static let range = 1...3
    static let defaultValue = 3

    static func clamped(_ value: Int) -> Int {
        min(range.upperBound, max(range.lowerBound, value))
    }
}

extension Notification.Name {
    static let notchActivityLimitDidChange = Notification.Name("DynamicNotch.notchActivityLimitDidChange")
}
