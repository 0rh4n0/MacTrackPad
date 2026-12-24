import Foundation

public enum Corner: String, CaseIterable, Codable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight
}

public enum Edge: String, Sendable { case left, right, top, bottom }

public enum Zone: Equatable, Sendable { case corner(Corner), edge(Edge), center }

public enum MediaTap: Equatable, Sendable { case previous, playPause, next }

public enum GestureEvent: Equatable, Sendable {
    case cornerDoubleTap(Corner)
    case mediaTap(MediaTap)
    /// Normalized change along the edge (right edge: up is positive, top edge: right is positive).
    case slide(Edge, delta: Double)
    case slideEnded(Edge)
}

public struct Touch: Equatable, Sendable {
    public var id: Int
    public var x: Double
    public var y: Double
    public init(id: Int, x: Double, y: Double) { self.id = id; self.x = x; self.y = y }
}

/// Coordinates are normalized 0...1 with y = 0 at the bottom (MultitouchSupport convention).
public func classify(x: Double, y: Double, edgeWidth w: Double) -> Zone {
    let left = x < w, right = x > 1 - w, bottom = y < w, top = y > 1 - w
    if top && left { return .corner(.topLeft) }
    if top && right { return .corner(.topRight) }
    if bottom && left { return .corner(.bottomLeft) }
    if bottom && right { return .corner(.bottomRight) }
    if left { return .edge(.left) }
    if right { return .edge(.right) }
    if top { return .edge(.top) }
    if bottom { return .edge(.bottom) }
    return .center
}

/// Single-finger state machine. Multi-finger contact belongs to the system and cancels
/// everything until all fingers lift.
public final class GestureEngine {
    public var edgeWidth = 0.12
    public var sensitivity = 0.5          // 0...1, scales slider gain
    public var doubleTapInterval = 0.35
    public var maxTapDuration = 0.25
    public var maxTapTravel = 0.03
    public var slideThreshold = 0.02

    private struct Track {
        var id: Int, zone: Zone, start: Touch, last: Touch, startTime: Double, sliding = false
    }
    private var track: Track?
    private var cancelled = false
    private var lastCornerTap: (corner: Corner, time: Double)?

    public init() {}

    public func process(_ touches: [Touch], time: Double) -> [GestureEvent] {
        if touches.count > 1 {
            defer { track = nil; cancelled = true }
            return endSlide()
        }
        guard let touch = touches.first else {
            defer { track = nil; cancelled = false }
            return cancelled ? [] : finish(time: time)
        }
        if cancelled { return [] }
        guard var t = track, t.id == touch.id else {
            track = Track(id: touch.id, zone: classify(x: touch.x, y: touch.y, edgeWidth: edgeWidth),
                          start: touch, last: touch, startTime: time)
            return []
        }
        defer { t.last = touch; track = t }
        guard case .edge(let edge) = t.zone, edge == .right || edge == .top else { return [] }
        let along = { (p: Touch) in edge == .right ? p.y : p.x }
        if !t.sliding, abs(along(touch) - along(t.start)) > slideThreshold { t.sliding = true }
        guard t.sliding else { return [] }
        return [.slide(edge, delta: (along(touch) - along(t.last)) * (0.5 + 1.5 * sensitivity))]
    }

    private func endSlide() -> [GestureEvent] {
        if let t = track, t.sliding, case .edge(let e) = t.zone { return [.slideEnded(e)] }
        return []
    }

    private func finish(time: Double) -> [GestureEvent] {
        guard let t = track else { return [] }
        if t.sliding { return endSlide() }
        let travel = hypot(t.last.x - t.start.x, t.last.y - t.start.y)
        guard time - t.startTime <= maxTapDuration, travel <= maxTapTravel else { return [] }
        switch t.zone {
        case .corner(let c):
            if let last = lastCornerTap, last.corner == c, time - last.time <= doubleTapInterval {
                lastCornerTap = nil
                return [.cornerDoubleTap(c)]
            }
            lastCornerTap = (c, time)
        case .edge(.bottom):
            return [.mediaTap(t.start.x < 1.0 / 3 ? .previous : t.start.x > 2.0 / 3 ? .next : .playPause)]
        default: break
        }
        return []
    }
}
