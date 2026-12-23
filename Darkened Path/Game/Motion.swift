//
//  Motion.swift
//  Darkened Path — procedural animation helpers.
//
//  Characters are single painted images, so all motion is procedural:
//  frame-rate independent smoothing, damped springs for squash and stretch,
//  and a warp mesh that bends the image (cloak hems trailing, cloth swaying,
//  an eel's body rippling) instead of only moving and scaling it.
//

import CoreGraphics
import Foundation
import SpriteKit

/// How big characters are drawn relative to their hit circles.
enum CharacterScale {
    static let regular: CGFloat = 1.6
    static let boss: CGFloat = 1.3
}

/// Exponential smoothing toward a target, independent of frame rate.
struct Smoothed {
    var value: CGFloat

    init(_ value: CGFloat) { self.value = value }

    mutating func follow(_ target: CGFloat, rate: CGFloat, dt: Double) {
        let k = 1 - exp(-rate * CGFloat(max(0, dt)))
        value += (target - value) * k
    }

    /// Like `follow`, but takes the short way round for angles.
    mutating func followAngle(_ target: CGFloat, rate: CGFloat, dt: Double) {
        var delta = target - value
        while delta > .pi { delta -= 2 * .pi }
        while delta < -.pi { delta += 2 * .pi }
        let k = 1 - exp(-rate * CGFloat(max(0, dt)))
        value += delta * k
    }
}

/// A damped spring at rest at zero. Kick it for an impulse that settles naturally.
struct Spring {
    var value: CGFloat = 0
    var velocity: CGFloat = 0
    let stiffness: CGFloat
    let damping: CGFloat

    init(stiffness: CGFloat, damping: CGFloat) {
        self.stiffness = stiffness
        self.damping = damping
    }

    mutating func kick(_ impulse: CGFloat) { velocity += impulse }

    mutating func step(_ dt: Double, target: CGFloat = 0) {
        var remaining = CGFloat(min(dt, 0.1))
        while remaining > 0 {
            let h = min(remaining, 1.0 / 120.0)
            let accel = -stiffness * (value - target) - damping * velocity
            velocity += accel * h
            value += velocity * h
            remaining -= h
        }
    }

    mutating func reset() {
        value = 0
        velocity = 0
    }
}

/// Warp meshes for painted sprites. Offsets are fractions of the sprite's size.
enum Warp {
    private static func grid(columns: Int, rows: Int) -> [SIMD2<Float>] {
        var points: [SIMD2<Float>] = []
        for row in 0...rows {
            for column in 0...columns {
                points.append(SIMD2<Float>(Float(column) / Float(columns), Float(row) / Float(rows)))
            }
        }
        return points
    }

    private static let cloth3 = grid(columns: 2, rows: 2)
    private static var waveSources: [Int: [SIMD2<Float>]] = [:]

    /// Bends a standing figure. The feet (bottom centre) stay planted.
    /// - top: head offset; middle: waist offset; hem: how far the lower corners trail.
    static func cloth(top: CGFloat, middle: CGFloat, hem: CGFloat, hemLift: CGFloat = 0) -> SKWarpGeometryGrid {
        var dest = cloth3
        // Bottom row: corners only, so the hem flares or trails while the feet hold.
        dest[0].x += Float(hem)
        dest[0].y += Float(hemLift)
        dest[2].x += Float(hem)
        dest[2].y += Float(hemLift)
        dest[1].x += Float(hem * 0.25)
        for i in 3...5 { dest[i].x += Float(middle) }
        for i in 6...8 { dest[i].x += Float(top) }
        return SKWarpGeometryGrid(columns: 2, rows: 2, sourcePositions: cloth3, destinationPositions: dest)
    }

    /// A travelling wave along a horizontal body (tail at x = 0, head at x = 1).
    static func wave(amplitude: CGFloat, phase: CGFloat, columns: Int = 5) -> SKWarpGeometryGrid {
        let source = waveSources[columns] ?? grid(columns: columns, rows: 1)
        waveSources[columns] = source
        var dest = source
        for row in 0...1 {
            for column in 0...columns {
                let u = CGFloat(column) / CGFloat(columns)
                // Strongest at the tail, calm at the head.
                let falloff = 1 - u * 0.75
                dest[row * (columns + 1) + column].y += Float(sin(phase - u * 5) * amplitude * falloff)
            }
        }
        return SKWarpGeometryGrid(columns: columns, rows: 1, sourcePositions: source, destinationPositions: dest)
    }
}
