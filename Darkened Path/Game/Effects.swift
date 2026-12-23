//
//  Effects.swift
//  Darkened Path — combat effects: particle bursts, animated slashes, ground
//  marks, trails and light.
//
//  Textures come from Tools/Art/effects.py. White ones are tinted here. The
//  colour rules match the rest of the game: cyan and amber belong to the
//  Vessel, violet is always a threat, teal water belongs to Region II.
//  Purely visual: nothing here reads or changes the simulation.
//

import Foundation
import SpriteKit
import UIKit

/// What a body or a surface is made of, which decides what flies off it.
enum Matter {
    case bone
    case metal
    case curse
    case water

    init(_ kind: EnemyKind) {
        switch kind {
        case .hollowling, .boneLancer: self = .bone
        case .cursedSentinel, .graveWarden: self = .metal
        case .gloomCaster, .watcher: self = .curse
        case .drownedHusk, .lamprey, .drownedMatriarch: self = .water
        }
    }
}

/// One spray of particles. Sizes are in points.
struct Spray {
    var texture = "fx_spark"
    var color = UIColor.white
    var count = 10
    var speed: CGFloat = 120
    /// Direction in radians; `spread` is the full width of the cone.
    var angle: CGFloat = 0
    var spread: CGFloat = .pi * 2
    var life: CGFloat = 0.45
    var size: CGFloat = 10
    /// Fraction of the size gained (or lost) over the particle's life.
    var growth: CGFloat = -0.7
    var gravity: CGFloat = 0
    var spin: CGFloat = 0
    var area = CGSize.zero
    var alpha: CGFloat = 1
    var glows = true
    /// Seconds over which the particles appear; 0 is all at once.
    var duration: CGFloat = 0
}

final class Effects {
    static let foam = UIColor(hex: 0xD8FFF6)
    static let tide = UIColor(hex: 0x5FD8C8)
    static let dust = UIColor(hex: 0x8D8BA3)

    /// Above the fighters, and on the floor beneath them.
    let front: SKNode
    let ground: SKNode
    var isFlooded = false
    private var swingSide: CGFloat = 1

    /// Past this many live effects, decorative ones are skipped so crowded rooms stay smooth.
    private static let budget = 110

    init(front: SKNode, ground: SKNode) {
        self.front = front
        self.ground = ground
    }

    private var isCrowded: Bool { front.children.count > Effects.budget }

    // MARK: - Building blocks

    /// Natural width of each particle texture, used to turn point sizes into scales.
    private static func textureWidth(_ name: String) -> CGFloat {
        switch name {
        case "fx_spark": return 48
        case "fx_smoke": return 128
        case "fx_star": return 160
        case "fx_glow": return 256
        default: return 32  // fx_shard, fx_drop
        }
    }

    static func emitter(_ spray: Spray) -> SKEmitterNode {
        let emitter = SKEmitterNode()
        let scale = spray.size / textureWidth(spray.texture)
        emitter.particleTexture = Art.texture(spray.texture)
        emitter.particleLifetime = spray.life
        emitter.particleLifetimeRange = spray.life * 0.7
        emitter.particlePositionRange = CGVector(dx: spray.area.width, dy: spray.area.height)
        emitter.particleSpeed = spray.speed
        emitter.particleSpeedRange = spray.speed * 1.1
        emitter.emissionAngle = spray.angle
        emitter.emissionAngleRange = spray.spread
        emitter.yAcceleration = spray.gravity
        emitter.particleScale = scale
        emitter.particleScaleRange = scale * 0.9
        emitter.particleScaleSpeed = scale * spray.growth / max(0.1, spray.life)
        emitter.particleRotationRange = spray.spin == 0 ? 0 : .pi * 2
        emitter.particleRotationSpeed = spray.spin
        emitter.particleColor = spray.color
        emitter.particleColorBlendFactor = 1
        emitter.particleBlendMode = spray.glows ? .add : .alpha
        let peak = Double(spray.alpha)
        emitter.particleAlphaSequence = SKKeyframeSequence(keyframeValues: [peak, peak * 0.85, 0] as [NSNumber],
                                                           times: [0, 0.5, 1] as [NSNumber])
        return emitter
    }

    func spray(_ spray: Spray, at point: CGPoint, z: CGFloat = 13, on layer: SKNode? = nil) {
        guard spray.count > 0 else { return }
        let emitter = Effects.emitter(spray)
        emitter.numParticlesToEmit = spray.count
        emitter.particleBirthRate = spray.duration > 0 ? CGFloat(spray.count) / spray.duration : CGFloat(spray.count) * 40
        emitter.position = point
        emitter.zPosition = z
        (layer ?? front).addChild(emitter)
        let lifetime = Double(spray.duration + spray.life * 1.4) + 0.1
        emitter.run(SKAction.sequence([SKAction.wait(forDuration: lifetime), SKAction.removeFromParent()]))
    }

    /// A tinted sprite that scales and fades, then removes itself.
    @discardableResult
    func flare(_ texture: String, at point: CGPoint, size: CGSize, color: UIColor, alpha: CGFloat = 1,
               from: CGFloat = 0.3, to: CGFloat = 1, duration: Double = 0.3, hold: Double = 0, rotation: CGFloat = 0,
               turn: CGFloat = 0, glows: Bool = true, z: CGFloat = 12, on layer: SKNode? = nil) -> SKSpriteNode {
        let sprite = SKSpriteNode(texture: Art.texture(texture))
        sprite.size = size
        sprite.color = color
        sprite.colorBlendFactor = 1
        sprite.blendMode = glows ? .add : .alpha
        sprite.alpha = alpha
        sprite.position = point
        sprite.zRotation = rotation
        sprite.zPosition = z
        let targetX = sprite.xScale * to
        let targetY = sprite.yScale * to
        sprite.xScale *= from
        sprite.yScale *= from
        (layer ?? front).addChild(sprite)
        let grow = SKAction.scaleX(to: targetX, y: targetY, duration: duration)
        grow.timingMode = .easeOut
        var together = [grow, SKAction.sequence([SKAction.wait(forDuration: hold + duration * 0.25),
                                                 SKAction.fadeOut(withDuration: duration * 0.75)])]
        if turn != 0 { together.append(SKAction.rotate(byAngle: turn, duration: duration + hold)) }
        sprite.run(SKAction.sequence([SKAction.group(together), SKAction.removeFromParent()]))
        return sprite
    }

    private func square(_ side: CGFloat) -> CGSize { CGSize(width: side, height: side) }

    func light(at point: CGPoint, radius: CGFloat, color: UIColor, alpha: CGFloat = 0.8, duration: Double = 0.3) {
        flare("fx_glow", at: point, size: square(radius * 2), color: color, alpha: alpha, from: 0.6, duration: duration, z: 11)
    }

    func star(at point: CGPoint, size: CGFloat, color: UIColor, duration: Double = 0.22) {
        flare("fx_star", at: point, size: square(size), color: color, from: 0.35, duration: duration,
              rotation: CGFloat.random(in: -0.4...0.4), z: 17)
    }

    func shockwave(at point: CGPoint, radius: CGFloat, color: UIColor, alpha: CGFloat = 0.9, duration: Double = 0.4) {
        flare("fx_shockwave", at: point, size: square(radius * 2.08), color: color, alpha: alpha, from: 0.12,
              duration: duration, rotation: CGFloat.random(in: 0...6), z: 12)
    }

    /// Streaks of light thrown outward, each pointing the way it flies.
    func rays(at point: CGPoint, count: Int, length: CGFloat, reach: CGFloat, color: UIColor,
              angle: CGFloat = 0, spread: CGFloat = .pi * 2, duration: Double = 0.28) {
        for k in 0..<count {
            let even = (CGFloat(k) + 0.5) / CGFloat(count) - 0.5
            let a = angle + even * spread + CGFloat.random(in: -0.18...0.18)
            let l = length * CGFloat.random(in: 0.6...1.15)
            let ray = SKSpriteNode(texture: Art.texture("fx_streak"))
            ray.size = CGSize(width: l, height: max(3, l * 0.16))
            ray.color = color
            ray.colorBlendFactor = 1
            ray.blendMode = .add
            ray.zRotation = a
            ray.zPosition = 15
            ray.position = CGPoint(x: point.x + cos(a) * l * 0.4, y: point.y + sin(a) * l * 0.4)
            front.addChild(ray)
            let far = reach * CGFloat.random(in: 0.7...1.1)
            let fly = SKAction.moveBy(x: cos(a) * far, y: sin(a) * far, duration: duration)
            fly.timingMode = .easeOut
            ray.run(SKAction.sequence([SKAction.group([fly, SKAction.scaleX(to: ray.xScale * 0.25, duration: duration),
                                                       SKAction.sequence([SKAction.wait(forDuration: duration * 0.4),
                                                                          SKAction.fadeOut(withDuration: duration * 0.6)])]),
                                       SKAction.removeFromParent()]))
        }
    }

    func smoke(at point: CGPoint, color: UIColor = Effects.dust, count: Int = 5, size: CGFloat = 26, speed: CGFloat = 26,
               alpha: CGFloat = 0.4, life: CGFloat = 0.7, area: CGSize = .zero, rise: CGFloat = 14, z: CGFloat = 9) {
        spray(Spray(texture: "fx_smoke", color: color, count: count, speed: speed, life: life, size: size, growth: 0.9,
                    gravity: rise, spin: 0.8, area: area, alpha: alpha, glows: false), at: point, z: z)
    }

    /// Solid pieces that fly up and fall.
    func chips(at point: CGPoint, color: UIColor, count: Int, speed: CGFloat = 130, angle: CGFloat = .pi / 2,
               spread: CGFloat = 3.6, size: CGFloat = 6, life: CGFloat = 0.5) {
        spray(Spray(texture: "fx_shard", color: color, count: count, speed: speed, angle: angle, spread: spread, life: life,
                    size: size, growth: -0.35, gravity: -330, spin: 9, glows: false), at: point)
    }

    func drops(at point: CGPoint, color: UIColor = Effects.foam, count: Int, speed: CGFloat = 120, angle: CGFloat = .pi / 2,
               spread: CGFloat = 2.6, size: CGFloat = 5, life: CGFloat = 0.5, area: CGSize = .zero) {
        spray(Spray(texture: "fx_drop", color: color, count: count, speed: speed, angle: angle, spread: spread, life: life,
                    size: size, growth: -0.3, gravity: -360, area: area, alpha: 0.95, glows: false), at: point)
    }

    /// Slow lights that drift upward: souls, healing, embers.
    func wisps(at point: CGPoint, color: UIColor, count: Int, area: CGSize, size: CGFloat = 9, speed: CGFloat = 34,
               life: CGFloat = 0.9, over duration: CGFloat = 0.25) {
        spray(Spray(color: color, count: count, speed: speed, angle: .pi / 2, spread: 0.9, life: life, size: size,
                    growth: -0.6, gravity: 24, area: area, duration: duration), at: point, z: 14)
    }

    // MARK: - Animated sheets

    private static var sheets: [String: [SKTexture]] = [:]

    private static func frames(_ name: String, columns: Int, rows: Int) -> [SKTexture] {
        if let known = sheets[name] { return known }
        let sheet = Art.texture(name)
        var frames: [SKTexture] = []
        for row in 0..<rows {
            for column in 0..<columns {
                let rect = CGRect(x: CGFloat(column) / CGFloat(columns), y: 1 - CGFloat(row + 1) / CGFloat(rows),
                                  width: 1 / CGFloat(columns), height: 1 / CGFloat(rows))
                frames.append(SKTexture(rect: rect, in: sheet))
            }
        }
        sheets[name] = frames
        return frames
    }

    /// Loads everything a fight needs, so the first swing does not hitch.
    static func preload(weapon: WeaponKind) {
        for name in ["fx_smoke", "fx_shard", "fx_drop", "fx_star", "fx_streak", "fx_shockwave", "fx_crack", "fx_rune",
                     "fx_swirl", "fx_wave", "fx_beam", "fx_claw", "fx_impact", "fx_splash", "fx_slash_curse", slashSheet(weapon)] {
            Art.texture(name).preload {}
        }
    }

    private func play(_ frames: [SKTexture], at point: CGPoint, size: CGSize, anchor: CGPoint = CGPoint(x: 0.5, y: 0.5),
                      rotation: CGFloat = 0, color: UIColor? = nil, glows: Bool = false, frameTime: Double, z: CGFloat) -> SKSpriteNode {
        let sprite = SKSpriteNode(texture: frames[0])
        sprite.size = size
        sprite.anchorPoint = anchor
        sprite.position = point
        sprite.zRotation = rotation
        sprite.zPosition = z
        sprite.blendMode = glows ? .add : .alpha
        if let color = color {
            sprite.color = color
            sprite.colorBlendFactor = 1
        }
        front.addChild(sprite)
        sprite.run(SKAction.sequence([SKAction.animate(with: frames, timePerFrame: frameTime), SKAction.removeFromParent()]))
        return sprite
    }

    func impact(at point: CGPoint, size: CGFloat, color: UIColor) {
        _ = play(Effects.frames("fx_impact", columns: 6, rows: 1), at: point, size: square(size),
                 rotation: CGFloat.random(in: 0...6), color: color, glows: true, frameTime: 0.035, z: 16)
    }

    func splash(at point: CGPoint, width: CGFloat, color: UIColor = Effects.foam) {
        _ = play(Effects.frames("fx_splash", columns: 4, rows: 2), at: point,
                 size: CGSize(width: width, height: width * 0.8), anchor: CGPoint(x: 0.5, y: 0.125),
                 color: color, frameTime: 0.055, z: 12)
        ripple(at: point, radius: width * 0.6)
    }

    func ripple(at point: CGPoint, radius: CGFloat, alpha: CGFloat = 0.5) {
        flare("fx_ring", at: point, size: CGSize(width: radius * 2, height: radius * 0.95), color: Effects.foam, alpha: alpha,
              from: 0.2, duration: 0.7, z: 1, on: ground)
    }

    private static func slashSheet(_ weapon: WeaponKind) -> String {
        switch weapon {
        case .greatsword: return "fx_slash_greatsword"
        case .scythe, .staff: return "fx_slash_scythe"
        case .daggers: return "fx_slash_daggers"
        }
    }

    /// Half angle each slash sheet was drawn with.
    private static func drawnHalfAngle(_ sheet: String) -> CGFloat {
        switch sheet {
        case "fx_slash_greatsword": return 70 * .pi / 180
        case "fx_slash_curse": return 60 * .pi / 180
        case "fx_slash_daggers": return 40 * .pi / 180
        default: return 55 * .pi / 180
        }
    }

    /// A sweeping blade that covers exactly the arc the simulation used.
    private func sweep(_ sheet: String, origin: CGPoint, facing: CGFloat, radius: CGFloat, halfAngle: CGFloat,
                       side: CGFloat, frameTime: Double, light: UIColor) {
        let drawn = Effects.drawnHalfAngle(sheet)
        if halfAngle > drawn * 1.3 {
            // Boons can widen a swing far past the drawn arc: two blades side by side cover it.
            let half = max(drawn, halfAngle / 2)
            let shift = halfAngle - half
            for k in [-side, side] {
                sweep(sheet, origin: origin, facing: facing + k * shift, radius: radius, halfAngle: half, side: side,
                      frameTime: frameTime, light: light)
            }
            return
        }
        // Frame geometry from effects.py: origin 0.15 reach from the left, 1.30 by 2.24 reaches.
        let frames = Effects.frames(sheet, columns: 4, rows: 2)
        let widen = sin(min(halfAngle, .pi / 2)) / sin(drawn)
        let size = CGSize(width: radius * 1.30, height: radius * 2.24 * max(0.7, min(1.35, widen)))
        let blade = play(frames, at: origin, size: size, anchor: CGPoint(x: 0.15 / 1.30, y: 0.5), rotation: facing,
                         frameTime: frameTime, z: 14)
        blade.yScale *= side
        // Thrown light: the same sweep again, additive and tinted.
        let bloom = play(frames, at: origin, size: size, anchor: blade.anchorPoint, rotation: facing, color: light,
                         glows: true, frameTime: frameTime, z: 14.5)
        bloom.yScale *= side
        bloom.alpha = 0.55
    }

    // MARK: - The Vessel

    static func accent(_ weapon: WeaponKind) -> UIColor {
        switch weapon {
        case .greatsword: return UIColor(hex: 0xFFD9A0)
        case .staff: return Palette.emberlight
        case .scythe: return UIColor(hex: 0xA9F2F0)
        case .daggers: return UIColor(hex: 0xC8FFFB)
        }
    }

    func slash(_ weapon: WeaponKind, origin: CGPoint, facing: CGFloat, radius: CGFloat, halfAngle: CGFloat) {
        swingSide = -swingSide
        let heavy = weapon == .greatsword
        let accent = Effects.accent(weapon)
        sweep(Effects.slashSheet(weapon), origin: origin, facing: facing, radius: radius, halfAngle: halfAngle,
              side: swingSide, frameTime: weapon == .daggers ? 0.024 : (heavy ? 0.036 : 0.032), light: accent)
        guard !isCrowded else { return }
        // Sparks shed where the blade ends its sweep.
        let end = facing + swingSide * halfAngle * 0.7
        let tip = CGPoint(x: origin.x + cos(end) * radius * 0.88, y: origin.y + sin(end) * radius * 0.88)
        spray(Spray(color: accent, count: weapon == .daggers ? 5 : 9, speed: heavy ? 110 : 90,
                    angle: end + swingSide * 1.2, spread: 1.1, life: 0.32, size: 9, gravity: -60), at: tip)
        if heavy { smoke(at: tip, count: 3, size: 20, speed: 30, alpha: 0.3) }
    }

    func cast(at point: CGPoint, facing: CGFloat) {
        star(at: point, size: 54, color: Palette.emberlight, duration: 0.18)
        rays(at: point, count: 4, length: 20, reach: 26, color: Effects.accent(.staff), angle: facing, spread: 1.3, duration: 0.2)
        flare("fx_ring", at: point, size: CGSize(width: 14, height: 34), color: Palette.emberlight, rotation: facing, z: 12)
    }

    /// The enemy flinches and sheds what it is made of, away from the blow.
    func hit(_ kind: EnemyKind, at point: CGPoint, away: CGFloat, weapon: WeaponKind, critical: Bool) {
        let accent = critical ? Palette.relic : Effects.accent(weapon)
        impact(at: point, size: critical ? 84 : 52, color: accent)
        if critical {
            star(at: point, size: 96, color: .white)
            rays(at: point, count: 7, length: 34, reach: 48, color: Palette.relic, angle: away, spread: 2.2)
            light(at: point, radius: 46, color: Palette.relic, alpha: 0.6, duration: 0.2)
        }
        guard !isCrowded || critical else { return }
        let n = critical ? 11 : 6
        switch Matter(kind) {
        case .bone:
            chips(at: point, color: UIColor(hex: 0xD9D1BD), count: n, angle: away, spread: 1.7)
        case .metal:
            spray(Spray(color: UIColor(hex: 0xFFC777), count: n + 3, speed: 190, angle: away, spread: 1.5, life: 0.3,
                        size: 7, gravity: -260), at: point)
            chips(at: point, color: UIColor(hex: 0x7C809C), count: n / 2, angle: away, spread: 1.6, size: 5)
        case .curse:
            spray(Spray(color: Palette.voidBright, count: n + 2, speed: 95, angle: away, spread: 1.9, life: 0.45, size: 11,
                        gravity: 40), at: point)
        case .water:
            drops(at: point, count: n + 3, speed: 135, angle: away, spread: 1.8)
        }
    }

    func bleed(at point: CGPoint) {
        guard !isCrowded else { return }
        drops(at: point, color: Palette.blood, count: 4, speed: 55, size: 4.5, life: 0.4)
    }

    func verdict(origin: CGPoint, facing: CGFloat, radius: CGFloat, halfAngle: CGFloat) {
        sweep("fx_slash_greatsword", origin: origin, facing: facing, radius: radius * 1.12, halfAngle: halfAngle * 1.2,
              side: swingSide, frameTime: 0.05, light: Palette.relic)
        let mark = CGPoint(x: origin.x + cos(facing) * radius * 0.7, y: origin.y + sin(facing) * radius * 0.7)
        crack(at: mark, size: radius * 1.5, glow: Palette.relic)
        column(at: mark, width: 46, height: 150, color: Palette.relic)
        chips(at: mark, color: UIColor(hex: 0x6D7089), count: 14, speed: 170, size: 7, life: 0.6)
        smoke(at: mark, count: 7, size: 34, speed: 60, alpha: 0.4)
        rays(at: mark, count: 9, length: 40, reach: 60, color: Palette.relic, angle: facing, spread: 2.6)
    }

    func resonance(at point: CGPoint, radius: CGFloat) {
        shockwave(at: point, radius: radius, color: Palette.emberlight, duration: 0.35)
        star(at: point, size: radius * 1.8, color: .white, duration: 0.26)
        light(at: point, radius: radius * 1.2, color: Palette.emberlight, alpha: 0.7)
        rays(at: point, count: 10, length: 26, reach: radius * 0.7, color: Palette.emberlight)
        spray(Spray(color: Palette.relic, count: 12, speed: 120, life: 0.45, size: 8), at: point)
    }

    func crimson(at point: CGPoint, radius: CGFloat) {
        shockwave(at: point, radius: radius, color: Palette.blood, duration: 0.32)
        light(at: point, radius: radius, color: Palette.blood, alpha: 0.6)
        drops(at: point, color: UIColor(hex: 0xB03048), count: 20, speed: 170, spread: .pi * 2, size: 6)
        smoke(at: point, color: UIColor(hex: 0x7A2233), count: 5, size: 30, speed: 40, alpha: 0.45)
    }

    func soulBurst(at point: CGPoint, radius: CGFloat) {
        flare("fx_swirl", at: point, size: square(radius * 2), color: Palette.voidBright, alpha: 0.9, from: 0.25,
              duration: 0.5, turn: -2.6, z: 11)
        shockwave(at: point, radius: radius, color: UIColor(hex: 0xA9F2F0), duration: 0.42)
        light(at: point, radius: radius, color: Palette.void, alpha: 0.7, duration: 0.4)
        wisps(at: point, color: UIColor(hex: 0xD9C6FF), count: 18, area: CGSize(width: radius * 1.3, height: radius), size: 12, life: 0.9)
        rays(at: point, count: 12, length: 34, reach: radius * 0.8, color: UIColor(hex: 0xA9F2F0))
    }

    func shadowstep(from: CGPoint, to: CGPoint) {
        let delta = to - from
        let angle = atan2(delta.y, delta.x)
        let violet = UIColor(hex: 0x6A4C9C)
        smoke(at: from, color: violet, count: 6, size: 26, speed: 34, alpha: 0.55, life: 0.55)
        smoke(at: to, color: violet, count: 4, size: 22, speed: 40, alpha: 0.45, life: 0.45)
        let dash = SKSpriteNode(texture: Art.texture("fx_streak"))
        dash.size = CGSize(width: max(24, delta.length), height: 20)
        dash.anchorPoint = CGPoint(x: 0, y: 0.5)
        dash.position = from
        dash.zRotation = angle
        dash.color = Effects.accent(.daggers)
        dash.colorBlendFactor = 1
        dash.blendMode = .add
        dash.zPosition = 14
        front.addChild(dash)
        dash.run(SKAction.sequence([SKAction.group([SKAction.scaleY(to: dash.yScale * 0.1, duration: 0.22),
                                                    SKAction.fadeOut(withDuration: 0.22)]), SKAction.removeFromParent()]))
        star(at: to, size: 46, color: Effects.accent(.daggers), duration: 0.18)
    }

    func pulse(at point: CGPoint, radius: CGFloat, echo: Bool) {
        shockwave(at: point, radius: radius, color: Palette.emberlight, alpha: echo ? 0.55 : 1, duration: echo ? 0.4 : 0.5)
        light(at: point, radius: radius * 1.1, color: Palette.emberlight, alpha: echo ? 0.3 : 0.65, duration: 0.5)
        guard !echo else { return }
        flare("fx_rune", at: point, size: CGSize(width: radius * 1.25, height: radius * 1.25), color: Palette.emberlight,
              alpha: 0.8, from: 0.5, duration: 0.7, turn: 0.7, z: 2, on: ground)
        flare("fx_shockwave", at: point, size: square(radius * 1.2), color: Palette.relic, alpha: 0.7, from: 0.1, duration: 0.55, z: 12)
        column(at: point, width: 70, height: 230, color: Palette.emberlight)
        rays(at: point, count: 16, length: 44, reach: radius * 0.85, color: UIColor(hex: 0xBFFFFB), duration: 0.36)
        spray(Spray(color: Palette.emberlight, count: 34, speed: radius * 1.7, life: 0.65, size: 12), at: point)
        spray(Spray(color: Palette.relic, count: 14, speed: radius, life: 0.8, size: 9, gravity: 50), at: point)
        // The blast pushes the dust (or the water) of the floor outward.
        if isFlooded {
            for k in 0..<6 {
                let a = CGFloat(k) / 6 * 2 * .pi
                drops(at: CGPoint(x: point.x + cos(a) * radius * 0.6, y: point.y + sin(a) * radius * 0.6), count: 4, angle: a, spread: 1.4)
            }
            ripple(at: point, radius: radius * 1.1)
        } else {
            smoke(at: point, count: 12, size: 40, speed: radius * 0.9, alpha: 0.3, life: 0.7)
        }
    }

    func heal(at point: CGPoint) {
        wisps(at: CGPoint(x: point.x, y: point.y - 6), color: UIColor(hex: 0x7EE08A), count: 7, area: CGSize(width: 30, height: 14), size: 9)
    }

    func soulGained(at point: CGPoint) {
        wisps(at: point, color: Palette.voidBright, count: 6, area: CGSize(width: 26, height: 20), size: 11, life: 0.7)
    }

    func thorns(at point: CGPoint, radius: CGFloat) {
        shockwave(at: point, radius: radius, color: Palette.blood, duration: 0.32)
        rays(at: point, count: 14, length: 30, reach: radius * 0.75, color: UIColor(hex: 0xFF7F92))
    }

    func wardBroken(at point: CGPoint) {
        spray(Spray(texture: "fx_shard", color: UIColor(hex: 0x9FF5F0), count: 16, speed: 150, life: 0.5, size: 8,
                    growth: -0.5, gravity: -200, spin: 8), at: point)
        shockwave(at: point, radius: 42, color: Palette.emberlight, duration: 0.3)
        star(at: point, size: 70, color: Palette.emberlight)
    }

    func wardGained(at point: CGPoint) {
        flare("fx_shockwave", at: point, size: square(74), color: Palette.emberlight, alpha: 0.9, from: 1.5, to: 0.85, duration: 0.35)
        wisps(at: point, color: Palette.emberlight, count: 6, area: CGSize(width: 44, height: 20))
    }

    func perfectDodge(at point: CGPoint) {
        star(at: point, size: 84, color: Palette.emberlight, duration: 0.3)
        shockwave(at: point, radius: 34, color: Palette.emberlight, alpha: 0.7, duration: 0.3)
        spray(Spray(color: Palette.emberlight, count: 10, speed: 100, life: 0.4, size: 8), at: point)
    }

    func vesselHurt(at point: CGPoint) {
        impact(at: point, size: 74, color: UIColor(hex: 0xFF8A9A))
        drops(at: point, color: Palette.blood, count: 10, speed: 130, spread: 4, size: 5)
        spray(Spray(color: Palette.voidBright, count: 8, speed: 90, life: 0.4, size: 10), at: point)
    }

    func secondWind(at point: CGPoint) {
        column(at: point, width: 110, height: 330, color: Palette.relic, duration: 0.9)
        column(at: point, width: 60, height: 330, color: Palette.emberlight, duration: 1.1)
        flare("fx_rune", at: point, size: square(150), color: Palette.relic, from: 0.3, duration: 1.1, turn: 1.4, z: 2, on: ground)
        shockwave(at: point, radius: 110, color: Palette.emberlight, duration: 0.6)
        wisps(at: point, color: Palette.relic, count: 26, area: CGSize(width: 80, height: 30), size: 11, speed: 70, life: 1.2, over: 0.6)
    }

    func chain(from: CGPoint, to: CGPoint) {
        impact(at: to, size: 44, color: Palette.emberlight)
        light(at: from, radius: 18, color: Palette.emberlight, duration: 0.18)
        spray(Spray(color: Palette.emberlight, count: 6, speed: 110, life: 0.3, size: 7), at: to)
    }

    // MARK: - Lantern Arts

    /// Verdict of Ruin: the floor splits along the line of the blow.
    func ruin(from origin: CGPoint, angle: CGFloat, length: CGFloat, halfWidth: CGFloat) {
        let blade = SKSpriteNode(texture: Art.texture("fx_beam"))
        blade.size = CGSize(width: halfWidth * 4.6, height: length * 1.05)
        blade.anchorPoint = CGPoint(x: 0.5, y: 0.03)
        blade.position = origin
        blade.zRotation = angle - .pi / 2
        blade.zPosition = 14
        blade.color = Palette.relic
        blade.colorBlendFactor = 1
        blade.blendMode = .add
        front.addChild(blade)
        let thin = SKAction.scaleX(to: blade.xScale * 0.15, duration: 0.42)
        thin.timingMode = .easeIn
        blade.run(SKAction.sequence([SKAction.group([thin, SKAction.sequence([SKAction.wait(forDuration: 0.15),
                                                                              SKAction.fadeOut(withDuration: 0.27)])]),
                                     SKAction.removeFromParent()]))
        let steps = 5
        for k in 0..<steps {
            let d = length * (CGFloat(k) + 0.7) / CGFloat(steps)
            let spot = CGPoint(x: origin.x + cos(angle) * d, y: origin.y + sin(angle) * d)
            after(Double(k) * 0.035) { [weak self] in
                guard let self = self else { return }
                self.crack(at: spot, size: halfWidth * 4.2, glow: Palette.relic)
                guard !self.isCrowded || k % 2 == 0 else { return }
                self.chips(at: spot, color: UIColor(hex: 0x6D7089), count: 6, speed: 180, size: 7, life: 0.6)
                self.spray(Spray(color: Palette.relic, count: 6, speed: 130, life: 0.5, size: 10), at: spot)
                self.smoke(at: spot, count: 2, size: 34, speed: 40, alpha: 0.35)
            }
        }
    }

    /// Starfall: one star lands.
    func starfall(at point: CGPoint, radius: CGFloat) {
        column(at: point, width: 40, height: 260, color: UIColor(hex: 0xBFFFFB), duration: 0.32)
        light(at: point, radius: radius * 1.4, color: Palette.emberlight, alpha: 0.85, duration: 0.35)
        shockwave(at: point, radius: radius, color: Palette.emberlight, duration: 0.36)
        star(at: point, size: radius * 2.6, color: .white, duration: 0.24)
        crack(at: point, size: radius * 1.7, glow: Palette.emberlight)
        spray(Spray(color: Palette.relic, count: 10, speed: 170, life: 0.5, size: 10, gravity: -120), at: point)
        chips(at: point, color: UIColor(hex: 0x6D7089), count: 5, speed: 150)
    }

    /// Thousand Cuts: crossed blades of light on one target.
    func cuts(at point: CGPoint, radius: CGFloat) {
        for base in [CGFloat(0.7), -0.7] {
            let cut = SKSpriteNode(texture: Art.texture("fx_streak"))
            let a = base + CGFloat.random(in: -0.3...0.3) + (Bool.random() ? CGFloat.pi : 0)
            cut.size = CGSize(width: radius * 3.4, height: 13)
            cut.position = point
            cut.zRotation = a
            cut.zPosition = 16
            cut.color = UIColor(hex: 0xDFFFFD)
            cut.colorBlendFactor = 1
            cut.blendMode = .add
            front.addChild(cut)
            let full = cut.xScale
            cut.xScale = full * 0.2
            cut.run(SKAction.sequence([SKAction.scaleX(to: full, duration: 0.05),
                                       SKAction.group([SKAction.scaleY(to: cut.yScale * 0.1, duration: 0.17),
                                                       SKAction.fadeOut(withDuration: 0.17)]),
                                       SKAction.removeFromParent()]))
        }
        impact(at: point, size: 60, color: .white)
        drops(at: point, color: Palette.blood, count: 7, speed: 140, spread: .pi * 2)
    }

    /// Harvest Moon: a vortex that follows the Vessel for as long as the Art lasts.
    static func moonAura(radius: CGFloat) -> SKNode {
        let aura = SKNode()
        // The vortex turns on the floor, under the fighters; only the blades pass over them.
        let vortex = SKNode()
        vortex.zPosition = -27
        aura.addChild(vortex)
        vortex.addChild(Art.glow(radius: radius * 1.1, color: Palette.void, alpha: 0.4))
        for (scale, color, alpha, period) in [(CGFloat(2.05), Palette.void, CGFloat(0.6), 1.5),
                                              (1.35, UIColor(hex: 0xA9F2F0), 0.32, 0.9)] {
            let swirl = SKSpriteNode(texture: Art.texture("fx_swirl"))
            swirl.size = CGSize(width: radius * scale, height: radius * scale)
            swirl.color = color
            swirl.colorBlendFactor = 1
            swirl.alpha = alpha
            swirl.blendMode = .add
            swirl.run(SKAction.repeatForever(SKAction.rotate(byAngle: -.pi * 2, duration: period)))
            vortex.addChild(swirl)
        }
        // Two spectral blades circling at the edge.
        let blades = SKNode()
        for k in 0..<2 {
            let blade = SKSpriteNode(texture: frames("fx_slash_scythe", columns: 4, rows: 2)[2])
            blade.size = CGSize(width: radius * 1.30, height: radius * 2.24)
            blade.anchorPoint = CGPoint(x: 0.15 / 1.30, y: 0.5)
            blade.zRotation = CGFloat(k) * .pi
            blade.alpha = 0.85
            blades.addChild(blade)
        }
        blades.run(SKAction.repeatForever(SKAction.rotate(byAngle: -.pi * 2, duration: 0.55)))
        aura.addChild(blades)
        // Lights drawn in toward the lantern.
        let pull = emitter(Spray(color: Palette.voidBright, speed: 30, angle: .pi / 2, spread: 1, life: 0.7, size: 12,
                                 area: CGSize(width: radius * 1.6, height: radius * 1.6)))
        pull.particleBirthRate = 26
        aura.addChild(pull)
        return aura
    }

    // MARK: - Enemy attacks

    /// The moment a telegraph becomes a blow.
    func strike(_ shape: HazardShape, by kind: EnemyKind?) {
        let boss = kind?.isBossKind == true
        switch shape {
        case let .sector(origin, facing, halfAngle, radius):
            let r = CGFloat(radius), f = CGFloat(facing)
            if boss || kind == .cursedSentinel {
                sweep("fx_slash_curse", origin: origin.point, facing: f, radius: r, halfAngle: CGFloat(halfAngle), side: 1,
                      frameTime: 0.035, light: Palette.voidBright)
                let mark = CGPoint(x: origin.point.x + cos(f) * r * 0.75, y: origin.point.y + sin(f) * r * 0.75)
                smoke(at: mark, count: 6, size: 36, speed: 55, alpha: 0.4)
                chips(at: mark, color: UIColor(hex: 0x5B5E78), count: 9, speed: 160)
            } else {
                claw(at: CGPoint(x: origin.point.x + cos(f) * r * 0.6, y: origin.point.y + sin(f) * r * 0.6), size: r * 1.1, facing: f)
            }

        case let .circle(center, radius):
            let r = CGFloat(radius)
            switch kind {
            case .drownedMatriarch:
                maelstrom(at: center.point, radius: r)
            case .graveWarden:
                eruption(at: center.point, radius: r)
            case .cursedSentinel:
                shockwave(at: center.point, radius: r, color: Palette.voidBright, duration: 0.32)
                crack(at: center.point, size: r * 1.6, glow: Palette.voidBright)
                smoke(at: center.point, count: 8, size: 32, speed: r * 0.9, alpha: 0.4)
                chips(at: center.point, color: UIColor(hex: 0x5B5E78), count: 8, speed: 170)
            case .drownedHusk, .none:
                if r > 34 { brine(at: center.point, radius: r) } else { claw(at: center.point, size: r * 1.7, facing: -0.4) }
            default:
                claw(at: center.point, size: r * 1.8, facing: CGFloat.random(in: -0.6...0.6))
            }

        case let .line(origin, angle, length, halfWidth):
            if kind == .drownedMatriarch {
                tide(from: origin.point, angle: CGFloat(angle), length: CGFloat(length), halfWidth: CGFloat(halfWidth))
            } else {
                rupture(from: origin.point, angle: CGFloat(angle), length: CGFloat(length), halfWidth: CGFloat(halfWidth))
            }
        }
    }

    private func claw(at point: CGPoint, size: CGFloat, facing: CGFloat) {
        let mark = flare("fx_claw", at: point, size: square(size), color: UIColor(hex: 0xE4CFFF), from: 0.75, duration: 0.24,
                         rotation: facing, z: 15)
        mark.yScale *= Bool.random() ? 1 : -1
        spray(Spray(color: Palette.voidBright, count: 5, speed: 80, angle: facing, spread: 1.4, life: 0.3, size: 8), at: point)
    }

    private func eruption(at point: CGPoint, radius: CGFloat) {
        crack(at: point, size: radius * 2.1, glow: Palette.voidBright)
        column(at: point, width: radius * 1.1, height: radius * 2.6, color: Palette.void)
        shockwave(at: point, radius: radius, color: Palette.voidBright, duration: 0.35)
        chips(at: point, color: UIColor(hex: 0x5B5E78), count: 12, speed: 210, size: 8, life: 0.65)
        smoke(at: point, count: 7, size: radius, speed: radius * 0.8, alpha: 0.42)
        wisps(at: point, color: Palette.voidBright, count: 8, area: square(radius), size: 11)
    }

    /// Stone bursting upward along a line, from the caster outward.
    private func rupture(from origin: CGPoint, angle: CGFloat, length: CGFloat, halfWidth: CGFloat) {
        let steps = max(3, Int(length / 55))
        for k in 0..<steps {
            let d = length * (CGFloat(k) + 0.6) / CGFloat(steps)
            let spot = CGPoint(x: origin.x + cos(angle) * d, y: origin.y + sin(angle) * d)
            after(Double(k) * 0.03) { [weak self] in
                guard let self = self else { return }
                self.crack(at: spot, size: halfWidth * 4, glow: Palette.voidBright)
                self.column(at: spot, width: halfWidth * 2, height: halfWidth * 4.5, color: Palette.void, duration: 0.3)
                self.chips(at: spot, color: UIColor(hex: 0x5B5E78), count: 6, speed: 180, size: 7)
                self.smoke(at: spot, count: 2, size: 34, speed: 34, alpha: 0.4)
            }
        }
    }

    /// Tidal sweep: a breaking wave runs down the lane.
    private func tide(from origin: CGPoint, angle: CGFloat, length: CGFloat, halfWidth: CGFloat) {
        let duration = 0.42
        let wave = SKSpriteNode(texture: Art.texture("fx_wave"))
        wave.size = CGSize(width: halfWidth * 4.6, height: halfWidth * 2.8)
        wave.position = origin
        wave.zRotation = angle
        wave.zPosition = 13
        wave.color = Effects.foam
        wave.colorBlendFactor = 1
        front.addChild(wave)
        let glow = Art.glow(radius: halfWidth * 2.6, color: Effects.tide, alpha: 0.35)
        glow.yScale *= 0.5
        glow.position = CGPoint(x: -halfWidth * 0.6, y: 0)
        wave.addChild(glow)
        let run = SKAction.moveBy(x: cos(angle) * length, y: sin(angle) * length, duration: duration)
        run.timingMode = .easeOut
        wave.run(SKAction.sequence([SKAction.group([run, SKAction.sequence([SKAction.wait(forDuration: duration * 0.7),
                                                                            SKAction.fadeOut(withDuration: duration * 0.45)])]),
                                    SKAction.removeFromParent()]))
        // Water left behind on the lane, then spray along it.
        let sheen = SKSpriteNode(texture: Art.texture("fx_streak"))
        sheen.size = CGSize(width: length, height: halfWidth * 2.6)
        sheen.anchorPoint = CGPoint(x: 0, y: 0.5)
        sheen.position = origin
        sheen.zRotation = angle
        sheen.zPosition = 1
        sheen.color = Effects.tide
        sheen.colorBlendFactor = 1
        sheen.blendMode = .add
        sheen.alpha = 0.55
        ground.addChild(sheen)
        sheen.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.9), SKAction.removeFromParent()]))
        let steps = 6
        for k in 0..<steps {
            // Matches the ease-out of the wave, so the spray stays on its crest.
            let part = (CGFloat(k) + 0.5) / CGFloat(steps)
            let spot = CGPoint(x: origin.x + cos(angle) * length * part, y: origin.y + sin(angle) * length * part)
            after(duration * Double(1 - sqrt(1 - part))) { [weak self] in
                self?.drops(at: spot, count: 5, speed: 130, spread: 3, area: CGSize(width: halfWidth, height: halfWidth))
                if k % 2 == 1 { self?.ripple(at: spot, radius: halfWidth * 1.3) }
            }
        }
    }

    private func maelstrom(at point: CGPoint, radius: CGFloat) {
        flare("fx_swirl", at: point, size: square(radius * 2), color: Effects.foam, alpha: 0.95, from: 1, to: 0.35,
              duration: 0.45, turn: -3.2, z: 9, on: ground)
        shockwave(at: point, radius: radius * 1.05, color: Effects.tide, duration: 0.42)
        splash(at: CGPoint(x: point.x, y: point.y - radius * 0.2), width: radius * 1.7)
        drops(at: point, count: 24, speed: 230, spread: 3, size: 7, life: 0.7)
        light(at: point, radius: radius, color: Effects.tide, alpha: 0.6, duration: 0.4)
    }

    private func brine(at point: CGPoint, radius: CGFloat) {
        splash(at: CGPoint(x: point.x, y: point.y - radius * 0.2), width: radius * 1.8, color: UIColor(hex: 0xBFEFD8))
        shockwave(at: point, radius: radius, color: Effects.tide, alpha: 0.7, duration: 0.35)
        drops(at: point, color: UIColor(hex: 0xBFEFD8), count: 14, speed: 170, spread: 3, size: 6, life: 0.6)
    }

    /// An enemy lets a projectile go.
    func muzzle(at point: CGPoint, angle: CGFloat, by kind: EnemyKind?) {
        let spot = CGPoint(x: point.x + cos(angle) * 16, y: point.y + sin(angle) * 16)
        if kind == .boneLancer {
            rays(at: spot, count: 3, length: 24, reach: 20, color: UIColor(hex: 0xEADFFF), angle: angle, spread: 0.7, duration: 0.18)
        } else {
            star(at: spot, size: 42, color: Palette.voidBright, duration: 0.2)
        }
    }

    func projectileEnded(at point: CGPoint, hostile: Bool, kind: EnemyKind?) {
        if kind == .boneLancer {
            chips(at: point, color: UIColor(hex: 0xD9D1BD), count: 5, speed: 90)
        }
        impact(at: point, size: 34, color: hostile ? Palette.voidBright : Palette.emberlight)
        spray(Spray(color: hostile ? Palette.voidBright : Palette.emberlight, count: 5, speed: 80, life: 0.3, size: 7), at: point)
    }

    /// Dust or spray kicked up behind something moving fast, once per call.
    func wake(at point: CGPoint, direction: CGFloat) {
        if isFlooded {
            drops(at: point, count: 3, speed: 90, angle: direction + .pi, spread: 1.6, size: 5, life: 0.4)
            ripple(at: point, radius: 14, alpha: 0.4)
        } else {
            smoke(at: point, count: 2, size: 24, speed: 24, alpha: 0.4, life: 0.5)
        }
    }

    func chargeEnded(at point: CGPoint) {
        smoke(at: point, count: 7, size: 32, speed: 70, alpha: 0.4)
        shockwave(at: point, radius: 34, color: isFlooded ? Effects.tide : Palette.mist, alpha: 0.6, duration: 0.3)
        if !isFlooded { chips(at: point, color: UIColor(hex: 0x5B5E78), count: 6) }
    }

    func arrival(at point: CGPoint, radius: CGFloat) {
        if isFlooded {
            splash(at: CGPoint(x: point.x, y: point.y - radius), width: radius * 4)
        } else {
            column(at: CGPoint(x: point.x, y: point.y - radius), width: radius * 2.6, height: radius * 6, color: Palette.void, duration: 0.45)
            smoke(at: point, color: UIColor(hex: 0x5D4A80), count: 5, size: radius * 2.4, speed: 30, alpha: 0.5)
        }
        wisps(at: point, color: Palette.voidBright, count: 6, area: square(radius * 1.6))
    }

    func warded(at points: [CGPoint]) {
        for point in points {
            flare("fx_rune", at: point, size: square(56), color: Palette.voidBright, from: 1.3, to: 0.7, duration: 0.5, turn: 0.8)
        }
    }

    // MARK: - Ends

    /// Each kind falls apart in its own way, and its light drifts to the lantern.
    func death(_ kind: EnemyKind, at point: CGPoint, radius: CGFloat, lantern: CGPoint) {
        switch Matter(kind) {
        case .bone:
            chips(at: point, color: UIColor(hex: 0xD9D1BD), count: kind == .boneLancer ? 20 : 13, speed: 175, size: 8, life: 0.65)
            smoke(at: point, color: UIColor(hex: 0x9C98B4), count: 6, size: 30, speed: 32, alpha: 0.45)
        case .metal:
            chips(at: point, color: UIColor(hex: 0x7C809C), count: 18, speed: 190, size: 9, life: 0.7)
            spray(Spray(color: UIColor(hex: 0xFFC777), count: 16, speed: 210, life: 0.4, size: 8, gravity: -260), at: point)
            crack(at: CGPoint(x: point.x, y: point.y - radius * 0.7), size: radius * 4, glow: Palette.voidBright)
            smoke(at: point, count: 7, size: 36, speed: 45, alpha: 0.45)
        case .curse:
            flare("fx_swirl", at: point, size: square(radius * 6), color: Palette.voidBright, from: 1, to: 0.1, duration: 0.42, turn: -4)
            spray(Spray(color: Palette.voidBright, count: 20, speed: 120, life: 0.6, size: 13), at: point)
            smoke(at: point, color: UIColor(hex: 0x5D4A80), count: 7, size: 32, speed: 34, alpha: 0.55)
        case .water:
            splash(at: CGPoint(x: point.x, y: point.y - radius * 0.7), width: radius * (kind == .lamprey ? 6 : 5.4))
            drops(at: point, count: kind == .lamprey ? 11 : 18, speed: 185, spread: 3.2, size: 6, life: 0.65)
        }
        light(at: point, radius: radius * 2.6, color: Palette.voidBright, alpha: 0.5, duration: 0.3)
        soul(from: point, to: lantern)
        if kind.isBossKind { fall(of: kind, at: point) }
    }

    /// A freed soul drifts up, then flies to the lantern.
    private func soul(from point: CGPoint, to lantern: CGPoint) {
        let soul = Art.glow(radius: 11, color: UIColor(hex: 0xD9C6FF), alpha: 0.95)
        soul.position = point
        soul.zPosition = 18
        front.addChild(soul)
        let rise = SKAction.moveBy(x: CGFloat.random(in: -14...14), y: 26, duration: 0.28)
        rise.timingMode = .easeOut
        let fly = SKAction.move(to: lantern, duration: 0.32)
        fly.timingMode = .easeIn
        soul.run(SKAction.sequence([rise, SKAction.group([fly, SKAction.scale(to: soul.xScale * 0.45, duration: 0.32)]),
                                    SKAction.removeFromParent()]))
    }

    /// A region boss comes apart over a second and a half.
    private func fall(of kind: EnemyKind, at point: CGPoint) {
        let sea = kind == .drownedMatriarch
        let hue = sea ? Effects.tide : Palette.voidBright
        shockwave(at: point, radius: 190, color: hue, duration: 0.8)
        for k in 0..<7 {
            after(Double(k) * 0.17) { [weak self] in
                guard let self = self else { return }
                let spot = CGPoint(x: point.x + CGFloat.random(in: -46...46), y: point.y + CGFloat.random(in: -30...60))
                self.impact(at: spot, size: 90, color: .white)
                self.star(at: spot, size: 80, color: hue)
                if sea {
                    self.drops(at: spot, count: 12, speed: 200, spread: 3.4, size: 7, life: 0.7)
                } else {
                    self.chips(at: spot, color: UIColor(hex: 0x7C809C), count: 9, speed: 200, size: 9, life: 0.7)
                }
            }
        }
        after(1.2) { [weak self] in
            guard let self = self else { return }
            self.column(at: CGPoint(x: point.x, y: point.y - 30), width: 170, height: 420, color: hue, duration: 1.1)
            self.column(at: CGPoint(x: point.x, y: point.y - 30), width: 70, height: 420, color: .white, duration: 0.8)
            self.shockwave(at: point, radius: 240, color: .white, alpha: 0.8, duration: 0.7)
            if sea {
                self.splash(at: CGPoint(x: point.x, y: point.y - 30), width: 230)
                self.ripple(at: point, radius: 170)
            } else {
                self.crack(at: point, size: 260, glow: Palette.voidBright, linger: 2.5)
                self.smoke(at: point, count: 14, size: 80, speed: 80, alpha: 0.45, life: 1.2)
            }
            self.wisps(at: point, color: UIColor(hex: 0xD9C6FF), count: 40, area: CGSize(width: 130, height: 90), size: 14,
                       speed: 90, life: 1.5, over: 0.8)
        }
    }

    func bossEnraged(_ kind: EnemyKind, at point: CGPoint) {
        let sea = kind == .drownedMatriarch
        let hue = sea ? Effects.tide : Palette.voidBright
        shockwave(at: point, radius: 210, color: hue, duration: 0.7)
        shockwave(at: point, radius: 130, color: .white, alpha: 0.6, duration: 0.5)
        column(at: CGPoint(x: point.x, y: point.y - 26), width: 150, height: 340, color: hue, duration: 0.9)
        crack(at: point, size: 220, glow: hue, linger: 1.6)
        if sea {
            splash(at: CGPoint(x: point.x, y: point.y - 26), width: 190)
            drops(at: point, count: 30, speed: 260, spread: 3, size: 7, life: 0.8)
        } else {
            chips(at: point, color: UIColor(hex: 0x5B5E78), count: 24, speed: 260, size: 9, life: 0.8)
            smoke(at: point, count: 12, size: 70, speed: 110, alpha: 0.4, life: 1)
        }
    }

    func roomCleared(area: CGSize) {
        wisps(at: CGPoint(x: 0, y: -area.height * 0.15), color: Palette.emberlight, count: 46,
              area: CGSize(width: area.width * 0.9, height: area.height * 0.6), size: 9, speed: 60, life: 1.6, over: 0.7)
        wisps(at: CGPoint(x: 0, y: -area.height * 0.15), color: Palette.relic, count: 18,
              area: CGSize(width: area.width * 0.9, height: area.height * 0.6), size: 8, speed: 50, life: 1.8, over: 0.7)
    }

    // MARK: - Floor and light

    /// Broken flagstones: glows for a moment, then stays dark before fading.
    func crack(at point: CGPoint, size: CGFloat, glow: UIColor, linger: Double = 1.1) {
        let turn = CGFloat.random(in: 0...6)
        flare("fx_crack", at: point, size: square(size), color: UIColor(hex: 0x05060A), alpha: 0.85, from: 0.7, duration: 0.6,
              hold: linger, rotation: turn, glows: false, z: 0, on: ground)
        flare("fx_crack", at: point, size: square(size), color: glow, from: 0.7, duration: 0.6, rotation: turn, z: 0.5, on: ground)
    }

    /// A pillar of light standing on `point`.
    func column(at point: CGPoint, width: CGFloat, height: CGFloat, color: UIColor, duration: Double = 0.45) {
        let beam = SKSpriteNode(texture: Art.texture("fx_beam"))
        beam.size = CGSize(width: width, height: height)
        beam.anchorPoint = CGPoint(x: 0.5, y: 0.02)
        beam.position = point
        beam.zPosition = 11
        beam.color = color
        beam.colorBlendFactor = 1
        beam.blendMode = .add
        beam.alpha = 0.6
        let fullX = beam.xScale, fullY = beam.yScale
        beam.xScale = fullX * 0.4
        beam.yScale = fullY * 0.3
        front.addChild(beam)
        let up = SKAction.scaleX(to: fullX, y: fullY, duration: duration * 0.3)
        up.timingMode = .easeOut
        beam.run(SKAction.sequence([up, SKAction.group([SKAction.scaleX(to: fullX * 0.1, duration: duration * 0.7),
                                                        SKAction.fadeOut(withDuration: duration * 0.7)]),
                                    SKAction.removeFromParent()]))
    }

    /// Runs `action` later; dies with the layer, so nothing fires after the room is gone.
    func after(_ delay: Double, _ action: @escaping () -> Void) {
        guard delay > 0 else {
            action()
            return
        }
        let timer = SKNode()
        front.addChild(timer)
        timer.run(SKAction.sequence([SKAction.wait(forDuration: delay), SKAction.run(action), SKAction.removeFromParent()]))
    }

    // MARK: - Trails

    /// A trail lives in the front layer and is fed positions, so its particles stay where they were born.
    func makeTrail(hostile: Bool, kind: EnemyKind?, heavy: Bool) -> SKEmitterNode {
        var spray = Spray(color: hostile ? Palette.voidBright : Palette.emberlight, speed: 12, life: 0.34, size: heavy ? 18 : 12, growth: -0.9)
        if kind == .drownedMatriarch {
            spray = Spray(texture: "fx_drop", color: Effects.foam, speed: 26, angle: .pi / 2, spread: 3, life: 0.4, size: 5,
                          growth: -0.6, gravity: -160, glows: false)
        }
        spray.area = CGSize(width: 5, height: 5)
        let trail = Effects.emitter(spray)
        trail.particleBirthRate = heavy ? 70 : 42
        trail.zPosition = 3
        front.addChild(trail)
        return trail
    }

    func endTrail(_ trail: SKEmitterNode) {
        trail.particleBirthRate = 0
        trail.run(SKAction.sequence([SKAction.wait(forDuration: 0.6), SKAction.removeFromParent()]))
    }

    // MARK: - Ambience

    /// Standing atmosphere for a room: candle embers, drifting curse light or dripping water.
    static func ambience(size: CGSize, flooded: Bool, candles: [CGPoint]) -> SKNode {
        let node = SKNode()
        for spot in candles {
            let embers = emitter(Spray(color: flooded ? UIColor(hex: 0x9FF5E6) : UIColor(hex: 0xFFB45E), speed: 20, angle: .pi / 2,
                                       spread: 0.7, life: 1.5, size: 5, gravity: 10, area: CGSize(width: 8, height: 4)))
            embers.particleBirthRate = 3
            embers.position = spot
            embers.advanceSimulationTime(2)
            node.addChild(embers)
        }
        let area = CGSize(width: size.width * 0.9, height: size.height * 0.9)
        if flooded {
            // Drops falling from the vault, and pale bubbles rising through the water.
            let rain = emitter(Spray(texture: "fx_drop", color: tide, speed: 150, angle: -.pi / 2, spread: 0.05, life: 0.55,
                                     size: 3.5, growth: 0, gravity: -220, area: area, alpha: 0.5, glows: false))
            rain.particleBirthRate = 3
            node.addChild(rain)
        }
        let wisps = emitter(Spray(color: flooded ? tide : Palette.voidBright, speed: 9, angle: .pi / 2, spread: 2, life: 4,
                                  size: 6, growth: -0.3, area: area, alpha: 0.5))
        wisps.particleBirthRate = 3
        wisps.particleAlphaSequence = SKKeyframeSequence(keyframeValues: [0, 0.55, 0] as [NSNumber], times: [0, 0.5, 1] as [NSNumber])
        wisps.advanceSimulationTime(4)
        node.addChild(wisps)
        return node
    }

    /// What clings to an enemy while it lives. Low rates: a full room has a dozen of these.
    static func presence(_ kind: EnemyKind, radius r: CGFloat, height: CGFloat) -> SKEmitterNode? {
        let spray: Spray
        let rate: CGFloat
        switch kind {
        case .hollowling, .cursedSentinel, .boneLancer:
            return nil
        case .gloomCaster, .watcher:
            spray = Spray(color: Palette.voidBright, speed: 16, angle: .pi / 2, spread: 1.4, life: 0.8, size: 7,
                          area: CGSize(width: r * 2, height: r), alpha: 0.8)
            rate = 7
        case .graveWarden:
            spray = Spray(color: Palette.voidBright, speed: 34, angle: .pi / 2, spread: 0.8, life: 1.2, size: 9, gravity: 14,
                          area: CGSize(width: r * 2.6, height: r))
            rate = 14
        case .drownedHusk, .lamprey:
            spray = Spray(texture: "fx_drop", color: foam, speed: 8, angle: -.pi / 2, spread: 1, life: 0.42, size: 3.5, growth: 0,
                          gravity: -170, area: CGSize(width: r * 2, height: height * 0.3), alpha: 0.7, glows: false)
            rate = kind == .lamprey ? 4 : 6
        case .drownedMatriarch:
            spray = Spray(texture: "fx_drop", color: foam, speed: 10, angle: -.pi / 2, spread: 1, life: 0.7, size: 4, growth: 0,
                          gravity: -190, area: CGSize(width: r * 3, height: height * 0.4), alpha: 0.75, glows: false)
            rate = 16
        }
        let emitter = Effects.emitter(spray)
        emitter.particleBirthRate = rate
        return emitter
    }
}
