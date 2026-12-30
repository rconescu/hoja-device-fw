import Foundation

/// Mac arrival timing of the manufacturer USB configuration stream. This is
/// deliberately separate from device processing or console display latency.
public struct HojaUSBStreamTimingSummary: Equatable, Sendable {
    public let samples: Int
    public let minimumMs: Double
    public let medianMs: Double
    public let p95Ms: Double
    public let p99Ms: Double
    public let worstMs: Double
    public let gapsOver20Ms: Int
}

public struct HojaUSBStreamTiming {
    private static let capacity = 2048
    private var intervals = [Double](repeating: 0, count: capacity)
    private var next = 0
    private var count = 0
    private var lastArrival: TimeInterval?
    private var lastMode: UInt8?

    public init() {}

    /// Uptime is monotonic; the caller supplies the parsed report mode and
    /// timestamps only successfully decoded input packets. A mode switch
    /// discards its first interval because a control request preceded it.
    public mutating func note(arrivalUptime: TimeInterval, mode: UInt8) {
        guard arrivalUptime.isFinite && arrivalUptime >= 0 else { return }
        defer { lastArrival = arrivalUptime; lastMode = mode }
        guard let lastArrival, lastMode == mode,
              arrivalUptime > lastArrival else { return }
        let milliseconds = (arrivalUptime - lastArrival) * 1000
        guard milliseconds.isFinite else { return }
        intervals[next] = milliseconds
        next = (next + 1) % Self.capacity
        count = min(count + 1, Self.capacity)
    }

    public func summary() -> HojaUSBStreamTimingSummary? {
        guard count > 0 else { return nil }
        let ordered = intervals.prefix(count).sorted()
        func nearestRank(_ fraction: Double) -> Double {
            ordered[max(0, Int(ceil(fraction * Double(count))) - 1)]
        }
        return .init(samples: count, minimumMs: ordered[0],
                     medianMs: nearestRank(0.5), p95Ms: nearestRank(0.95),
                     p99Ms: nearestRank(0.99), worstMs: ordered[count - 1],
                     gapsOver20Ms: ordered.filter { $0 > 20 }.count)
    }
}
