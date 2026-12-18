import Foundation

/// Use monotonic time so changing the system clock cannot prolong fast polling.
public struct CaptureSchedule {
    private var fastUntil: TimeInterval = 0

    public init() {}

    public mutating func didCapture(at uptime: TimeInterval) {
        fastUntil = uptime + 1.5
    }

    public func interval(at uptime: TimeInterval, collecting: Bool) -> TimeInterval {
        collecting || uptime < fastUntil ? 0.03 : 0.075
    }
}
