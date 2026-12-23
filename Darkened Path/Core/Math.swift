//
//  Math.swift
//  Darkened Path — Core (headless, no UI framework imports)
//

import Foundation

/// Minimal 2D vector for the simulation. Deliberately independent of
/// CoreGraphics so the core compiles and tests without any UI framework.
struct Vec2: Equatable, Codable {
    var x: Double
    var y: Double

    static let zero = Vec2(0, 0)

    init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    var length: Double { (x * x + y * y).squareRoot() }
    var lengthSquared: Double { x * x + y * y }
    var angle: Double { atan2(y, x) }

    var normalized: Vec2 {
        let l = length
        return l > 1e-9 ? Vec2(x / l, y / l) : .zero
    }

    /// Rotated +90°.
    var perpendicular: Vec2 { Vec2(-y, x) }

    static func fromAngle(_ radians: Double) -> Vec2 { Vec2(cos(radians), sin(radians)) }

    func dot(_ o: Vec2) -> Double { x * o.x + y * o.y }
    func distance(to o: Vec2) -> Double { (self - o).length }

    func rotated(by radians: Double) -> Vec2 {
        let c = cos(radians)
        let s = sin(radians)
        return Vec2(x * c - y * s, x * s + y * c)
    }

    static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x + b.x, a.y + b.y) }
    static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x - b.x, a.y - b.y) }
    static func * (a: Vec2, s: Double) -> Vec2 { Vec2(a.x * s, a.y * s) }
    static func / (a: Vec2, s: Double) -> Vec2 { Vec2(a.x / s, a.y / s) }
    static prefix func - (a: Vec2) -> Vec2 { Vec2(-a.x, -a.y) }
    static func += (a: inout Vec2, b: Vec2) { a = a + b }
    static func -= (a: inout Vec2, b: Vec2) { a = a - b }
}

enum Geometry {
    /// Wraps an angle into [-π, π].
    static func wrapAngle(_ a: Double) -> Double {
        var r = a.truncatingRemainder(dividingBy: 2 * Double.pi)
        if r > Double.pi { r -= 2 * Double.pi }
        if r < -Double.pi { r += 2 * Double.pi }
        return r
    }

    static func angleDifference(_ a: Double, _ b: Double) -> Double {
        wrapAngle(a - b)
    }

    static func distanceToSegment(_ p: Vec2, _ a: Vec2, _ b: Vec2) -> Double {
        let ab = b - a
        let lenSq = ab.lengthSquared
        guard lenSq > 1e-9 else { return p.distance(to: a) }
        let t = max(0, min(1, (p - a).dot(ab) / lenSq))
        return p.distance(to: a + ab * t)
    }

    /// True when a circle overlaps a circular sector (a cone).
    /// Uses an angular padding so circles grazing the edge still count.
    static func circleIntersectsSector(center: Vec2,
                                       radius: Double,
                                       origin: Vec2,
                                       facing: Double,
                                       halfAngle: Double,
                                       sectorRadius: Double) -> Bool {
        let offset = center - origin
        let dist = offset.length
        if dist > sectorRadius + radius { return false }
        if dist <= radius { return true }
        let angularPadding = asin(min(1, radius / dist))
        return abs(angleDifference(offset.angle, facing)) <= halfAngle + angularPadding
    }
}

/// The playable rectangle, centred on the origin, y pointing up.
struct Arena: Equatable {
    let halfWidth: Double
    let halfHeight: Double

    /// Portrait arena: 360 × 600 world units.
    static let standard = Arena(halfWidth: 180, halfHeight: 300)

    var width: Double { halfWidth * 2 }
    var height: Double { halfHeight * 2 }

    func clamp(_ p: Vec2, radius: Double) -> Vec2 {
        Vec2(min(max(p.x, -halfWidth + radius), halfWidth - radius),
             min(max(p.y, -halfHeight + radius), halfHeight - radius))
    }

    func contains(_ p: Vec2, margin: Double = 0) -> Bool {
        abs(p.x) <= halfWidth - margin && abs(p.y) <= halfHeight - margin
    }
}

/// SplitMix64 — tiny, fast, seedable. Every run is reproducible from its seed,
/// which makes bugs replayable and keeps tests deterministic.
struct SplitMix64 {
    private(set) var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform in [0, 1).
    mutating func nextUnit() -> Double {
        Double(next() >> 11) * (1.0 / 9_007_199_254_740_992.0)
    }

    mutating func range(_ lower: Double, _ upper: Double) -> Double {
        lower + (upper - lower) * nextUnit()
    }

    mutating func int(below upper: Int) -> Int {
        precondition(upper > 0, "upper must be positive")
        return Int(next() % UInt64(upper))
    }

    mutating func chance(_ probability: Double) -> Bool {
        nextUnit() < probability
    }

    mutating func shuffle<T>(_ array: inout [T]) {
        guard array.count > 1 else { return }
        for i in stride(from: array.count - 1, to: 0, by: -1) {
            let j = int(below: i + 1)
            array.swapAt(i, j)
        }
    }
}
