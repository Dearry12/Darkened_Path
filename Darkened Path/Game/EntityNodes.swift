//
//  EntityNodes.swift
//  Darkened Path — the Vessel, enemies, telegraphs and projectiles.
//  Silhouettes and accent colours follow GDD §3.2 and §12.3.
//

import Foundation
import SpriteKit
import UIKit

// MARK: - The Vessel

/// The Vessel: rendered frames of the 3D model (see VesselSheet), one set per
/// weapon. Frames follow the simulation's timing, so a blow lands on the frame
/// where it lands on screen; springs add a little squash and recoil on top.
final class PlayerNode: SKNode {
    private let shadow: SKShapeNode
    private let body = SKNode()
    private let bodySprite = SKSpriteNode()
    private let flash = SKSpriteNode()
    private let lanternGlow: SKSpriteNode
    private let shieldRing: SKShapeNode
    private let staffOrb: SKSpriteNode
    private let kind: WeaponKind
    private let sheet: VesselSheet
    /// Points per sheet pixel.
    private let unit: CGFloat

    // What the Vessel is doing, in seconds since it started
    private var windupTime = 0.0
    private var followThrough: Double?
    private var hurtTime: Double?
    private var idleTime = 0.0
    private var runTime = 0.0
    private var isDefeated = false

    // Fluid motion state
    private var lastPosition: CGPoint?
    private var flip = Smoothed(1)
    private var lean = Smoothed(0)
    private var aim = Smoothed(0)
    private var squash = Spring(stiffness: 240, damping: 16)
    private var tilt = Spring(stiffness: 200, damping: 15)

    /// The Vessel stands this tall on screen.
    private static let spriteHeight: CGFloat = 42 * CharacterScale.regular
    /// Where the feet are relative to the node's centre.
    private static let feet: CGFloat = -14
    /// Ground covered by one full run cycle (two steps), in points.
    private static let runStride: CGFloat = 88

    static func aspectSize(_ texture: SKTexture, height: CGFloat) -> CGSize {
        let size = texture.size()
        let aspect = size.height > 0 ? size.width / size.height : 0.8
        return CGSize(width: height * aspect, height: height)
    }

    /// Menus show the Vessel unarmed.
    init(weapon: WeaponDef = .oathbreaker, armed: Bool = true) {
        kind = weapon.kind
        sheet = armed ? VesselSheet.armed(weapon.kind) : VesselSheet.unarmed()
        unit = PlayerNode.spriteHeight / sheet.bodyHeight
        shadow = SKShapeNode(ellipseOf: CGSize(width: 34, height: 11))
        lanternGlow = Art.glow(radius: 17, color: Palette.emberlight, alpha: 0.6)
        shieldRing = Shapes.circle(30, fill: Palette.emberlight.withAlphaComponent(0.08),
                                   stroke: Palette.emberlight, lineWidth: 1.5)
        staffOrb = Art.glow(radius: 11, color: Palette.emberlight, alpha: 0.8)
        super.init()
        staffOrb.isHidden = !armed || weapon.kind != .staff
        build()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Painted weapon image, used for icons and the Warden's blade.
    static func weaponTexture(_ kind: WeaponKind) -> String {
        switch kind {
        case .greatsword: return "wpn_greatsword"
        case .staff: return "wpn_staff"
        case .scythe: return "wpn_scythe"
        case .daggers: return "wpn_daggers"
        }
    }

    /// Seconds the swing takes to settle after the blow lands.
    private var recovery: Double {
        switch kind {
        case .greatsword: return 0.5
        case .staff: return 0.36
        case .scythe: return 0.46
        case .daggers: return 0.24
        }
    }

    private func build() {
        shadow.fillColor = UIColor.black.withAlphaComponent(0.4)
        shadow.strokeColor = .clear
        shadow.position = CGPoint(x: 0, y: PlayerNode.feet)
        addChild(shadow)

        body.position = CGPoint(x: 0, y: PlayerNode.feet)
        body.addChild(bodySprite)
        flash.blendMode = .add
        flash.alpha = 0
        body.addChild(flash)
        // The lantern is part of the art; its glow grows with the lantern's energy.
        body.addChild(lanternGlow)
        body.addChild(staffOrb)
        addChild(body)
        show(sheet[.idle].frames[0])

        shieldRing.isHidden = true
        addChild(shieldRing)
    }

    private func show(_ frame: VesselFrame) {
        let size = CGSize(width: frame.size.width * unit, height: frame.size.height * unit)
        for sprite in [bodySprite, flash] {
            // `size` is set unscaled, so squash has to be off while it changes.
            sprite.xScale = 1
            sprite.yScale = 1
            sprite.texture = frame.texture
            sprite.size = size
            sprite.anchorPoint = frame.anchorPoint
        }
        lanternGlow.position = CGPoint(x: frame.lantern.x * unit, y: frame.lantern.y * unit)
        staffOrb.position = CGPoint(x: frame.weaponTip.x * unit, y: frame.weaponTip.y * unit)
    }

    /// Advances the timers and picks the frame for what the Vessel is doing now.
    private func currentFrame(_ state: PlayerState, speed: CGFloat, dt: Double) -> VesselFrame {
        idleTime += dt
        if let t = hurtTime { hurtTime = t + dt }
        if let t = followThrough { followThrough = t + dt }

        if let ultimate = state.ultimate {
            followThrough = nil
            hurtTime = nil
            return ultimateFrame(ultimate)
        }
        let attack = sheet[.attack]
        if state.isWindingUp && sheet.has(.attack) {
            // Wind-up frames fill exactly the simulation's wind-up time.
            hurtTime = nil
            followThrough = nil
            windupTime += dt
            let total = max(0.01, windupTime + state.windupRemaining)
            return attack.frame(from: 0, to: attack.impact, progress: windupTime / total)
        }
        windupTime = 0
        if state.isMoving {
            followThrough = nil
            hurtTime = nil
            // Steps follow real speed, so feet never skate.
            let run = sheet[.run]
            let cycle = Double(run.frames.count) / run.fps
            runTime += Double(speed / PlayerNode.runStride) * cycle * dt
            return run.frame(at: runTime)
        }
        runTime = 0
        if let t = followThrough, sheet.has(.attack) {
            if t < recovery {
                return attack.frame(from: attack.impact, to: attack.frames.count - 1, progress: t / recovery)
            }
            followThrough = nil
        }
        if let t = hurtTime, sheet.has(.hit) {
            let hit = sheet[.hit]
            if t * hit.fps * 1.6 < Double(hit.frames.count) { return hit.frame(at: t * 1.6) }
            hurtTime = nil
        }
        return sheet[.idle].frame(at: idleTime)
    }

    private func ultimateFrame(_ ultimate: UltimateState) -> VesselFrame {
        let t = ultimate.elapsed
        let left = ultimate.duration - t
        switch ultimate.kind {
        case .greatsword:
            // Verdict: leap, then the blade comes down with the second ring of light.
            let clip = sheet[.ultimate]
            let land = 0.3
            if t < land { return clip.frame(from: 3, to: clip.impact, progress: t / land) }
            return clip.frame(from: clip.impact, to: clip.frames.count - 1, progress: (t - land) / max(0.1, ultimate.duration - land))
        case .scythe, .daggers:
            return sheet[.ultimate].frame(at: t)
        case .staff:
            // Starfall: staff raised to the sky while the stars fall, thrust forward at the end.
            let clip = sheet[.attack]
            let raised = max(0, clip.impact - 3)
            if t < 0.25 { return clip.frame(from: 0, to: raised, progress: t / 0.25) }
            if left < 0.25 { return clip.frame(from: raised, to: clip.impact + 3, progress: 1 - left / 0.25) }
            return clip.frames[min(raised, clip.frames.count - 1)]
        }
    }

    func update(state: PlayerState, energyFraction: Double, dt: Double, time: TimeInterval) {
        guard !isDefeated else { return }
        // Velocity from how far the node moved since last frame.
        let here = position
        var velocity = CGPoint.zero
        if let last = lastPosition, dt > 0 {
            velocity = CGPoint(x: (here.x - last.x) / CGFloat(dt), y: (here.y - last.y) / CGFloat(dt))
            if hypot(velocity.x, velocity.y) > 900 { velocity = .zero }  // teleports (Shadowstep) are not running
        }
        lastPosition = here

        show(currentFrame(state, speed: hypot(velocity.x, velocity.y), dt: dt))

        // Turning: the body swings through edge-on instead of snapping.
        let c = cos(state.facing)
        let wantRight: CGFloat = c < -0.15 ? -1 : (c > 0.15 ? 1 : (flip.value >= 0 ? 1 : -1))
        flip.follow(wantRight, rate: 20, dt: dt)
        let side: CGFloat = flip.value >= 0 ? 1 : -1
        body.xScale = side * max(0.12, abs(flip.value))

        squash.step(dt)
        tilt.step(dt)
        lean.follow(max(-1, min(1, velocity.x / 160)) * 0.05, rate: 9, dt: dt)
        // The frames strike sideways; tipping the body points the blow up or down.
        let attacking = state.isWindingUp || followThrough != nil
        aim.follow(attacking ? CGFloat(sin(state.facing)) * 0.3 : 0, rate: 16, dt: dt)
        body.zRotation = -lean.value + (tilt.value + aim.value) * side

        let sy = 1 + squash.value
        let sx = 1 - squash.value * 0.55
        for sprite in [bodySprite, flash] {
            sprite.xScale = sx
            sprite.yScale = sy
        }

        let orbTarget: CGFloat = state.isWindingUp ? 1.6 : 1 + CGFloat(sin(time * 3)) * 0.06
        staffOrb.setScale(staffOrb.xScale + (orbTarget - staffOrb.xScale) * min(1, CGFloat(dt) * 14))

        let e = CGFloat(energyFraction)
        let ready = energyFraction >= 1
        lanternGlow.setScale(0.6 + 0.9 * e + (ready ? CGFloat(sin(time * 6)) * 0.15 : 0))
        lanternGlow.alpha = 0.3 + 0.7 * e

        shieldRing.isHidden = !state.hasShield
        flash.alpha = max(0, flash.alpha - CGFloat(dt) * 5)
        if state.ultimate?.kind == .daggers {
            alpha = 0.6
        } else if state.invulnerable > 0 && state.ultimate == nil {
            alpha = Int(time * 20) % 2 == 0 ? 0.45 : 1
        } else {
            alpha = 1
        }
    }

    /// The blow lands: the follow-through plays from the impact frame.
    func playSwing() {
        followThrough = 0
        squash.kick(1.2)
        tilt.kick(-0.9)
    }

    /// Taking a hit: squash down and rock back.
    func playHurt() {
        flash.alpha = 0.9
        hurtTime = 0
        squash.kick(-2.0)
        tilt.kick(1.8)
    }

    /// A still copy of the current frame, for afterimages.
    func afterimage(at point: CGPoint) -> SKSpriteNode {
        let ghost = SKSpriteNode(texture: bodySprite.texture)
        ghost.size = CGSize(width: bodySprite.size.width / max(0.01, bodySprite.xScale),
                            height: bodySprite.size.height / max(0.01, bodySprite.yScale))
        ghost.anchorPoint = bodySprite.anchorPoint
        ghost.xScale = flip.value >= 0 ? 1 : -1
        ghost.position = CGPoint(x: point.x, y: point.y + PlayerNode.feet)
        return ghost
    }

    func resetPose() {
        removeAllActions()
        alpha = 1
        setScale(1)
        zRotation = 0
        isDefeated = false
        windupTime = 0
        followThrough = nil
        hurtTime = nil
        squash.reset()
        tilt.reset()
        lastPosition = nil
    }

    /// Falls to the ground. Runs as an action because the fight has stopped updating.
    func playDefeat() {
        isDefeated = true
        alpha = 1
        flash.alpha = 0
        body.zRotation = 0
        guard sheet.has(.death) else {
            run(SKAction.fadeOut(withDuration: 0.9))
            return
        }
        let clip = sheet[.death]
        let duration = 1.25
        run(SKAction.customAction(withDuration: duration) { [weak self] _, elapsed in
            guard let self = self else { return }
            self.show(clip.frame(from: 0, to: clip.frames.count - 1, progress: Double(elapsed) / duration))
            self.lanternGlow.alpha = max(0, 0.6 * (1 - elapsed / CGFloat(duration)))
        })
    }
}

// MARK: - Enemies

final class EnemyNode: SKNode {
    let enemyID: Int
    let kind: EnemyKind
    private let radius: CGFloat
    private let visual = SKNode()
    private let pivot = SKNode()
    private let sprite: SKSpriteNode
    private let flash: SKSpriteNode
    private let exposedRing: SKShapeNode
    private let wardRing: SKShapeNode
    private let bleedMark: SKLabelNode
    private var hpBar: SKNode?
    private var hpFill: SKShapeNode?
    private let phase: Double

    // Fluid motion state
    private var lastPosition: CGPoint?
    private var lastTime: TimeInterval?
    private var flip = Smoothed(1)
    private var lean = Smoothed(0)
    private var moveBlend = Smoothed(0)
    private var windup = Smoothed(0)
    private var aim = Smoothed(0)
    private var drag = Smoothed(0)
    private var stride: CGFloat = 0
    private var squash = Spring(stiffness: 200, damping: 13)
    private var tilt = Spring(stiffness: 170, damping: 12)
    private var wasTelegraphing = false
    private var lastHitFlash = 0.0
    private var presence: SKEmitterNode?

    private struct MotionProfile {
        var walker = true
        var stride: CGFloat = 0.13
        var bob: CGFloat = 2
        var sway: CGFloat = 0.02
        var leanAmount: CGFloat = 0.1
        var float: CGFloat = 0
        var breathRate: Double = 3.2
        var trail: CGFloat = 0.05
    }

    private var profile: MotionProfile {
        switch kind {
        case .hollowling: return MotionProfile(stride: 0.17, bob: 2.4, sway: 0.02, leanAmount: 0.16, breathRate: 4.0, trail: 0.05)
        case .gloomCaster: return MotionProfile(walker: false, sway: 0.045, leanAmount: 0.08, float: 2.2, breathRate: 2.2, trail: 0.09)
        case .cursedSentinel: return MotionProfile(stride: 0.09, bob: 2.0, sway: 0.012, leanAmount: 0.05, breathRate: 1.8, trail: 0.04)
        case .watcher: return MotionProfile(walker: false, sway: 0.06, leanAmount: 0.06, float: 3.0, breathRate: 1.6, trail: 0.1)
        case .graveWarden: return MotionProfile(stride: 0.06, bob: 2.8, sway: 0.03, leanAmount: 0.04, breathRate: 1.3, trail: 0.07)
        case .drownedHusk: return MotionProfile(stride: 0.1, bob: 2.2, sway: 0.025, leanAmount: 0.07, breathRate: 1.8, trail: 0.04)
        case .boneLancer: return MotionProfile(stride: 0.14, bob: 2.0, sway: 0.015, leanAmount: 0.1, breathRate: 3.0, trail: 0.04)
        case .lamprey: return MotionProfile(walker: false, sway: 0, leanAmount: 0.05, float: 0, breathRate: 6, trail: 0)
        case .drownedMatriarch: return MotionProfile(walker: false, sway: 0.04, leanAmount: 0.03, float: 2.5, breathRate: 1.2, trail: 0.06)
        }
    }

    init(id: Int, kind: EnemyKind, radius: Double) {
        let r = CGFloat(radius)
        self.enemyID = id
        self.kind = kind
        self.radius = r
        self.phase = Double(id) * 1.7
        let texture = Art.texture(EnemyNode.textureName(kind))
        sprite = SKSpriteNode(texture: texture)
        let scale = kind.isBossKind ? CharacterScale.boss : CharacterScale.regular
        sprite.size = PlayerNode.aspectSize(texture, height: EnemyNode.spriteSize(kind, radius: r).height * scale)
        flash = SKSpriteNode(texture: texture)
        flash.size = sprite.size
        exposedRing = Shapes.node(Shapes.dashedCircle(radius: r + 6, dash: 5, gap: 4),
                                  fill: .clear, stroke: Palette.relic, lineWidth: 1.8)
        wardRing = Shapes.circle(r + 4, fill: Palette.void.withAlphaComponent(0.18),
                                 stroke: Palette.voidBright, lineWidth: 1.5)
        bleedMark = Labels.make("", font: Fonts.heavy, size: 8, color: Palette.blood)
        super.init()
        build()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func textureName(_ kind: EnemyKind) -> String {
        switch kind {
        case .hollowling: return "char_hollowling"
        case .gloomCaster: return "char_caster"
        case .cursedSentinel: return "char_sentinel"
        case .watcher: return "char_watcher"
        case .graveWarden: return "char_warden"
        case .drownedHusk: return "char_husk"
        case .boneLancer: return "char_lancer"
        case .lamprey: return "char_lamprey"
        case .drownedMatriarch: return "char_matriarch"
        }
    }

    /// Where the feet sit in each texture (fraction of its height from the bottom).
    private static func footAnchor(_ kind: EnemyKind) -> CGFloat {
        switch kind {
        case .hollowling: return 0.1
        case .gloomCaster: return 0.06
        case .cursedSentinel: return 0.065
        case .watcher: return 0.08
        case .graveWarden: return 0.03
        case .drownedHusk: return 0.055
        case .boneLancer: return 0.06
        case .lamprey: return 0.12
        case .drownedMatriarch: return 0.03
        }
    }

    /// Sprite sizes keep each texture's aspect ratio and scale with the hit radius.
    private static func spriteSize(_ kind: EnemyKind, radius r: CGFloat) -> CGSize {
        switch kind {
        case .hollowling: return CGSize(width: r * 2.6, height: r * 2.6)
        case .gloomCaster: return CGSize(width: r * 2.6, height: r * 2.9)
        case .cursedSentinel: return CGSize(width: r * 2.5, height: r * 2.6)
        case .watcher: return CGSize(width: r * 2.6, height: r * 2.9)
        case .graveWarden: return CGSize(width: r * 2.9, height: r * 3.04)
        case .drownedHusk: return CGSize(width: r * 2.5, height: r * 2.64)
        case .boneLancer: return CGSize(width: r * 2.75, height: r * 3.24)
        case .lamprey: return CGSize(width: r * 4.2, height: r * 1.9)
        case .drownedMatriarch: return CGSize(width: r * 2.9, height: r * 3.03)
        }
    }

    private func build() {
        let shadow = SKShapeNode(ellipseOf: CGSize(width: radius * 2.7, height: radius * 0.9))
        shadow.fillColor = UIColor.black.withAlphaComponent(0.4)
        shadow.strokeColor = .clear
        shadow.position = CGPoint(x: 0, y: -radius * 0.9)
        addChild(shadow)

        switch kind {
        case .gloomCaster:
            visual.addChild(Art.glow(radius: radius * 2.2, color: Palette.void, alpha: 0.3))
        case .watcher:
            visual.addChild(Art.glow(radius: radius * 2.6, color: Palette.voidBright, alpha: 0.3))
        case .graveWarden:
            let aura = Art.glow(radius: radius * 2.6, color: Palette.void, alpha: 0.55)
            aura.run(SKAction.repeatForever(SKAction.sequence([SKAction.fadeAlpha(to: 0.75, duration: 1.2),
                                                               SKAction.fadeAlpha(to: 0.4, duration: 1.2)])))
            visual.addChild(aura)
        case .drownedMatriarch:
            let aura = Art.glow(radius: radius * 2.8, color: UIColor(hex: 0x2FA59F), alpha: 0.45)
            aura.run(SKAction.repeatForever(SKAction.sequence([SKAction.fadeAlpha(to: 0.65, duration: 1.6),
                                                               SKAction.fadeAlpha(to: 0.3, duration: 1.6)])))
            visual.addChild(aura)
        case .drownedHusk, .lamprey:
            // A sheen of water under them.
            let wet = Art.glow(radius: radius * 1.6, color: UIColor(hex: 0x42D6CF), alpha: 0.12)
            wet.yScale = 0.35
            wet.position = CGPoint(x: 0, y: -radius * 0.9)
            visual.addChild(wet)
        case .hollowling, .cursedSentinel, .boneLancer:
            break
        }

        // The sprite's feet sit at the bottom of the hit circle.
        sprite.anchorPoint = CGPoint(x: 0.5, y: EnemyNode.footAnchor(kind))
        flash.anchorPoint = sprite.anchorPoint
        sprite.subdivisionLevels = 2
        flash.subdivisionLevels = 2
        sprite.position = CGPoint(x: 0, y: -radius * 0.9)
        flash.position = sprite.position
        visual.addChild(sprite)
        flash.blendMode = .add
        flash.alpha = 0
        visual.addChild(flash)
        addChild(visual)
        if let presence = Effects.presence(kind, radius: radius, height: sprite.size.height) {
            presence.position = CGPoint(x: 0, y: kind.isBossKind ? 0 : -radius * 0.2)
            visual.addChild(presence)
            self.presence = presence
        }

        buildPivot()
        addChild(pivot)

        exposedRing.isHidden = true
        addChild(exposedRing)
        wardRing.isHidden = true
        addChild(wardRing)
        bleedMark.position = CGPoint(x: radius + 6, y: radius * 0.4)
        addChild(bleedMark)

        if !kind.isBossKind {
            let width = radius * 2 + 8
            let bar = SKNode()
            bar.position = CGPoint(x: -width / 2, y: sprite.size.height * 0.86 - radius * 0.9 + 4)
            let bg = SKShapeNode(rect: CGRect(x: -1, y: -2.4, width: width + 2, height: 4.8), cornerRadius: 1.5)
            bg.fillColor = UIColor.black.withAlphaComponent(0.7)
            bg.strokeColor = .clear
            bar.addChild(bg)
            let fill = SKShapeNode(rect: CGRect(x: 0, y: -1.6, width: width, height: 3.2), cornerRadius: 1)
            fill.fillColor = Palette.blood
            fill.strokeColor = .clear
            bar.addChild(fill)
            bar.isHidden = true
            addChild(bar)
            hpBar = bar
            hpFill = fill
        }
    }

    /// The part that turns toward the Vessel: claws, orb, halberd, blade, pupil.
    private func buildPivot() {
        let r = radius
        switch kind {
        case .hollowling, .gloomCaster:
            // Claws and the caster's orb are part of the painted art.
            break
        case .cursedSentinel:
            let haft = CGMutablePath()
            haft.move(to: CGPoint(x: r * 0.4, y: 0))
            haft.addLine(to: CGPoint(x: r * 2.0, y: 0))
            pivot.addChild(Shapes.node(haft, fill: .clear, stroke: UIColor(hex: 0x6B5A48), lineWidth: 2.6))
            let head = CGMutablePath()
            head.move(to: CGPoint(x: r * 1.8, y: -r * 0.4))
            head.addLine(to: CGPoint(x: r * 2.4, y: 0))
            head.addLine(to: CGPoint(x: r * 1.8, y: r * 0.4))
            head.closeSubpath()
            pivot.addChild(Shapes.node(head, fill: UIColor(hex: 0xD5D8E4), stroke: UIColor(hex: 0x3A3D50), lineWidth: 1))
        case .watcher:
            // The pupil looks at the Vessel from inside the painted eye.
            pivot.addChild(Art.glow(radius: r * 0.45, color: Palette.voidBright, alpha: 0.55))
            let pupil = Shapes.circle(r * 0.13, fill: UIColor(hex: 0x1A0F2A), stroke: Palette.voidBright, lineWidth: 0.8)
            pupil.position = CGPoint(x: r * 0.12, y: 0)
            pivot.addChild(pupil)
            pivot.position = watcherEye
        case .drownedHusk, .boneLancer, .lamprey, .drownedMatriarch:
            break
        case .graveWarden:
            let bladeTexture = Art.texture("wpn_greatsword")
            let blade = SKSpriteNode(texture: bladeTexture)
            let bladeAspect = bladeTexture.size().height / max(1, bladeTexture.size().width)
            blade.size = CGSize(width: r * 2.6, height: r * 2.6 * bladeAspect)
            blade.anchorPoint = CGPoint(x: 0, y: 0.633)
            blade.position = CGPoint(x: r * 0.4, y: 0)
            blade.color = UIColor(hex: 0xC9B6E8)
            blade.colorBlendFactor = 0.35
            pivot.addChild(blade)
        }
    }

    /// Where the eyeball sits in char_watcher.png (fraction of width, fraction from the top).
    private static let watcherEyeInArt = CGPoint(x: 0.649, y: 0.21)

    /// The eye's centre in node space, facing right.
    private var watcherEye: CGPoint {
        let size = sprite.size
        let bottom = sprite.position.y - sprite.anchorPoint.y * size.height
        return CGPoint(x: (EnemyNode.watcherEyeInArt.x - 0.5) * size.width,
                       y: bottom + (1 - EnemyNode.watcherEyeInArt.y) * size.height)
    }

    func update(state: EnemyState, time: TimeInterval, telegraphing: Bool = false) {
        let dt = lastTime.map { min(0.1, max(0, time - $0)) } ?? 0
        lastTime = time
        let p = profile

        let here = position
        var velocity = CGPoint.zero
        if let last = lastPosition, dt > 0 {
            velocity = CGPoint(x: (here.x - last.x) / CGFloat(dt), y: (here.y - last.y) / CGFloat(dt))
            if hypot(velocity.x, velocity.y) > 1200 { velocity = .zero }
        }
        lastPosition = here
        let speed = hypot(velocity.x, velocity.y)

        // Turning swings through edge-on rather than snapping.
        let c = cos(state.facing)
        let want: CGFloat = c < -0.2 ? -1 : (c > 0.2 ? 1 : (flip.value >= 0 ? 1 : -1))
        flip.follow(want, rate: 14, dt: dt)
        let side: CGFloat = flip.value >= 0 ? 1 : -1
        visual.xScale = side * max(0.12, abs(flip.value))
        aim.followAngle(CGFloat(state.facing), rate: 12, dt: dt)
        pivot.zRotation = aim.value

        // Hits: squash and rock away from the blow.
        if state.hitFlash > lastHitFlash + 0.01 {
            squash.kick(-3.4)
            tilt.kick(2.6)
        }
        lastHitFlash = state.hitFlash
        // Attacks: crouch while the telegraph is up, then lunge on release.
        if wasTelegraphing && !telegraphing {
            squash.kick(3.0)
            tilt.kick(-3.0)
        }
        wasTelegraphing = telegraphing
        windup.follow(telegraphing ? 1 : 0, rate: 8, dt: dt)
        squash.step(dt)
        tilt.step(dt)

        flash.alpha = state.hitFlash > 0 ? 0.8 : max(0, flash.alpha - 0.15)
        exposedRing.isHidden = state.exposed <= 0
        exposedRing.zRotation = CGFloat(time * 1.5)
        wardRing.isHidden = state.warded <= 0
        wardRing.alpha = 0.6 + 0.4 * CGFloat(abs(sin(time * 4)))
        bleedMark.text = state.bleedStacks > 0 ? String(repeating: "•", count: state.bleedStacks) : ""

        let t = time + phase
        moveBlend.follow(speed > 8 ? 1 : 0, rate: 8, dt: dt)
        drag.follow(min(1, speed / 120), rate: 6, dt: dt)
        lean.follow(max(-1, min(1, velocity.x / 140)) * p.leanAmount, rate: 8, dt: dt)
        let move = moveBlend.value

        var offset = CGPoint.zero
        var sy: CGFloat = 1
        var sx: CGFloat = 1
        let breath = CGFloat(sin(t * p.breathRate)) * 0.03 * (1 - move * 0.6)
        if p.walker {
            stride += speed * CGFloat(dt) * p.stride
            offset.y += abs(sin(stride)) * p.bob * move
            let step = cos(2 * stride) * 0.05 * move
            sy += step
            sx -= step * 0.5
        } else {
            offset.y += CGFloat(sin(t * 1.9)) * p.float
        }
        sy += breath + squash.value - windup.value * 0.08
        sx += -(breath + squash.value) * 0.55 + windup.value * 0.06

        if case .charging = state.mode {
            sx *= 1.12
            sy *= 0.92
        }
        var opacity: CGFloat = 1
        if case .recovering = state.mode {
            opacity = 0.75
            offset.x += CGFloat(sin(time * 9)) * 0.8
        }
        if state.stagger > 0 { offset.x += CGFloat(sin(time * 60)) * 1.8 }
        if state.spawnGrace > 0 {
            let g = 1 - state.spawnGrace / EnemyState.spawnGraceDuration
            opacity = min(opacity, CGFloat(max(0.15, g)))
            sy *= CGFloat(0.4 + 0.6 * g)
            sx *= CGFloat(1.3 - 0.3 * g)
        }

        visual.position = offset
        visual.zRotation = -lean.value + tilt.value * 0.08 * side - windup.value * 0.06 * side
        if kind == .watcher {
            let eye = watcherEye
            pivot.position = CGPoint(x: eye.x * visual.xScale + offset.x, y: eye.y + offset.y)
        }
        sprite.xScale = sx
        sprite.yScale = sy
        flash.xScale = sx
        flash.yScale = sy
        visual.alpha = opacity

        // Painted cloth and bodies bend: hems trail, robes sway, the eel ripples.
        let warp: SKWarpGeometryGrid
        if kind == .lamprey {
            warp = Warp.wave(amplitude: 0.07 + 0.05 * move, phase: CGFloat(t * 9) + stride * 2)
        } else {
            let sway = CGFloat(sin(t * 1.5)) * p.sway
            let trail = -drag.value * p.trail
            let flutter = CGFloat(sin(t * 10)) * 0.012 * move
            warp = Warp.cloth(top: -lean.value * 0.04 * side + sway * 0.3,
                              middle: trail * 0.4 + sway * 0.7,
                              hem: trail + sway + flutter,
                              hemLift: p.walker ? 0 : CGFloat(sin(t * 2.3)) * 0.01)
        }
        sprite.warpGeometry = warp
        flash.warpGeometry = warp

        if let fill = hpFill, let bar = hpBar {
            fill.xScale = CGFloat(max(0.001, state.hp / state.maxHP))
            bar.isHidden = state.hp >= state.maxHP
        }
    }

    /// A tinted copy of the enemy as it looks right now, for the trail of a charge.
    func afterimage() -> SKSpriteNode {
        let ghost = SKSpriteNode(texture: sprite.texture)
        ghost.size = CGSize(width: sprite.size.width / max(0.01, sprite.xScale), height: sprite.size.height / max(0.01, sprite.yScale))
        ghost.anchorPoint = sprite.anchorPoint
        ghost.position = CGPoint(x: position.x + sprite.position.x, y: position.y + sprite.position.y)
        ghost.xScale = flip.value >= 0 ? 1 : -1
        ghost.color = Palette.voidBright
        ghost.colorBlendFactor = 0.85
        ghost.alpha = 0.35
        return ghost
    }

    /// Second phase: the curse boils over.
    func enrage() {
        squash.kick(4)
        guard let presence = presence else { return }
        presence.particleBirthRate *= 2.4
        presence.particleSpeed *= 1.5
        let aura = Art.ring(radius: radius * 1.9, color: kind == .drownedMatriarch ? Effects.tide : Palette.voidBright, alpha: 0.5)
        aura.yScale *= 0.42
        aura.position = CGPoint(x: 0, y: -radius * 0.85)
        aura.zPosition = -1
        aura.run(SKAction.repeatForever(SKAction.sequence([SKAction.fadeAlpha(to: 0.85, duration: 0.45),
                                                           SKAction.fadeAlpha(to: 0.3, duration: 0.45)])))
        addChild(aura)
    }

    /// The body goes; what flies off it is drawn by `Effects.death`.
    func playDeath() {
        removeAllActions()
        presence?.particleBirthRate = 0
        hpBar?.isHidden = true
        flash.alpha = 1
        guard kind.isBossKind else {
            run(SKAction.sequence([SKAction.group([SKAction.scaleX(to: 1.3, y: 0.2, duration: 0.22),
                                                   SKAction.fadeOut(withDuration: 0.22)]),
                                   SKAction.removeFromParent()]))
            return
        }
        // A boss shudders while it breaks, then goes with the final burst.
        flash.run(SKAction.repeatForever(SKAction.sequence([SKAction.fadeAlpha(to: 0.1, duration: 0.12),
                                                            SKAction.fadeAlpha(to: 0.8, duration: 0.05)])))
        let tremor = SKAction.sequence([SKAction.moveBy(x: 3, y: 0, duration: 0.03), SKAction.moveBy(x: -6, y: 0, duration: 0.06),
                                        SKAction.moveBy(x: 3, y: 0, duration: 0.03)])
        run(SKAction.sequence([SKAction.repeat(tremor, count: 10),
                               SKAction.group([SKAction.scaleX(to: 0.5, y: 1.5, duration: 0.3), SKAction.fadeOut(withDuration: 0.3)]),
                               SKAction.removeFromParent()]))
    }
}

// MARK: - Telegraphs

final class HazardNode: SKNode {
    enum Style {
        case strike
        case aim
        case charge
        case summon
    }

    let hazardID: Int
    let style: Style
    let shape: HazardShape
    /// nil for the room itself (reinforcements, brine left by the dead).
    let owner: EnemyKind?
    private let base: SKShapeNode
    private let fill: SKShapeNode
    private let isLine: Bool
    /// A turning sigil or whirlpool inside the larger circles.
    private var sigil: SKSpriteNode?

    init(hazard: Hazard, owner: EnemyKind?) {
        hazardID = hazard.id
        shape = hazard.shape
        self.owner = owner
        switch hazard.effect {
        case .damage: style = .strike
        case .projectile: style = .aim
        case .charge: style = .charge
        case .summon: style = .summon
        case .ward: style = .summon
        }

        let path: CGPath
        var placement = CGPoint.zero
        var rotation: CGFloat = 0
        var line = false
        switch hazard.shape {
        case let .circle(center, radius):
            path = Shapes.circlePath(radius: CGFloat(radius))
            placement = center.point
        case let .sector(origin, facing, halfAngle, radius):
            path = Shapes.sectorPath(radius: CGFloat(radius), halfAngle: CGFloat(halfAngle))
            placement = origin.point
            rotation = CGFloat(facing)
        case let .line(origin, angle, length, halfWidth):
            path = Shapes.rectPath(length: CGFloat(length), halfWidth: CGFloat(halfWidth))
            placement = origin.point
            rotation = CGFloat(angle)
            line = true
        }
        base = SKShapeNode(path: path)
        fill = SKShapeNode(path: path)
        isLine = line
        super.init()
        position = placement
        zRotation = rotation

        switch style {
        case .strike, .charge:
            base.fillColor = Palette.void.withAlphaComponent(0.14)
            base.strokeColor = Palette.voidBright.withAlphaComponent(0.85)
            base.lineWidth = 1.5
            fill.fillColor = Palette.void.withAlphaComponent(0.45)
        case .aim:
            base.fillColor = .clear
            base.strokeColor = Palette.voidBright.withAlphaComponent(0.35)
            base.lineWidth = 1
            fill.fillColor = Palette.voidBright.withAlphaComponent(0.5)
        case .summon:
            base.fillColor = Palette.void.withAlphaComponent(0.1)
            base.strokeColor = Palette.voidBright.withAlphaComponent(0.6)
            base.lineWidth = 1.2
            fill.fillColor = Palette.void.withAlphaComponent(0.4)
        }
        fill.strokeColor = .clear
        addChild(base)
        addChild(fill)
        if case let .circle(_, radius) = hazard.shape { addSigil(radius: CGFloat(radius)) }
        update(progress: 0, time: 0)
    }

    private func addSigil(radius: CGFloat) {
        let whirlpool = style == .strike && owner == .drownedMatriarch
        guard whirlpool || style == .summon || radius > 34 else { return }
        let sprite = SKSpriteNode(texture: Art.texture(whirlpool ? "fx_swirl" : "fx_rune"))
        sprite.size = CGSize(width: radius * 2, height: radius * 2)
        sprite.color = Palette.voidBright
        sprite.colorBlendFactor = 1
        sprite.blendMode = .add
        sprite.run(SKAction.repeatForever(SKAction.rotate(byAngle: whirlpool ? -.pi * 2 : .pi, duration: whirlpool ? 1.6 : 2.4)))
        addChild(sprite)
        sigil = sprite
        if style == .summon {
            // The dark leaks upward before something climbs out.
            let leak = Effects.emitter(Spray(color: Palette.voidBright, speed: 34, angle: .pi / 2, spread: 0.5, life: 0.7, size: 8,
                                             area: CGSize(width: radius * 1.4, height: radius)))
            leak.particleBirthRate = 12
            addChild(leak)
        }
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The inner fill grows until it reaches the outline: that is the moment
    /// the attack lands.
    func update(progress: CGFloat, time: TimeInterval) {
        let p = max(0.001, min(1, progress))
        if isLine {
            fill.xScale = p
        } else {
            fill.setScale(p)
        }
        sigil?.alpha = 0.12 + 0.36 * p
        if (style == .strike || style == .charge) && progress > 0.8 {
            base.strokeColor = Int(time * 24) % 2 == 0 ? UIColor.white : Palette.voidBright
        }
    }

    func playResolve() {
        removeAllActions()
        switch style {
        case .strike, .charge:
            sigil?.isHidden = true
            if isLine { fill.xScale = 1 } else { fill.setScale(1) }
            fill.fillColor = UIColor(hex: 0xE6D6FF, alpha: 0.45)
            base.strokeColor = .white
            run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.22), SKAction.removeFromParent()]))
        case .aim, .summon:
            run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.1), SKAction.removeFromParent()]))
        }
    }

    func playCancel() {
        removeAllActions()
        run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.18), SKAction.removeFromParent()]))
    }
}

// MARK: - Projectiles

final class ProjectileNode: SKNode {
    let hostile: Bool

    init(projectile: Projectile, owner: EnemyKind? = nil) {
        hostile = projectile.hostile
        super.init()
        let r = CGFloat(projectile.radius)
        if projectile.hostile && owner == .boneLancer {
            // A thrown bone spear in a violet haze: the curse colour still says "dodge".
            let haze = Art.glow(radius: r * 3, color: Palette.voidBright, alpha: 0.6)
            haze.xScale *= 1.7
            addChild(haze)
            let spear = SKSpriteNode(texture: Art.texture("fx_bonespear"))
            spear.size = CGSize(width: 52, height: 52 * 36 / 192)
            // The tip leads; the hit circle sits just behind it.
            spear.anchorPoint = CGPoint(x: 0.82, y: 0.5)
            addChild(spear)
            zRotation = CGFloat(projectile.velocity.angle)
        } else if projectile.hostile {
            // Enemy projectiles: violet orbs with a pale core.
            addChild(Art.glow(radius: r * 3.2, color: Palette.voidBright, alpha: 0.55))
            addChild(Shapes.circle(r, fill: Palette.void, stroke: Palette.voidBright, lineWidth: 1.2))
            addChild(Shapes.circle(r * 0.45, fill: UIColor(hex: 0xF0E6FF)))
        } else if projectile.burstRadius > 0 {
            // Resonant Orb: a heavy, pulsing sphere of lantern light.
            addChild(Art.glow(radius: r * 3.4, color: Palette.emberlight, alpha: 0.85))
            let ring = Art.ring(radius: r * 1.7, color: Palette.relic, alpha: 0.9)
            ring.run(SKAction.repeatForever(SKAction.sequence([SKAction.scale(to: 1.2, duration: 0.15),
                                                               SKAction.scale(to: 0.9, duration: 0.15)])))
            addChild(ring)
            addChild(Shapes.circle(r * 0.8, fill: UIColor(hex: 0xE8FFFE), stroke: Palette.emberlight, lineWidth: 1.5))
        } else if projectile.fromWeapon {
            // Staff bolt: a bright cyan dart with an amber core.
            let trail = CGMutablePath()
            trail.move(to: CGPoint(x: -r * 3, y: 0))
            trail.addLine(to: .zero)
            let streak = Shapes.node(trail, fill: .clear, stroke: Palette.emberlight.withAlphaComponent(0.6), lineWidth: r * 1.2)
            streak.lineCap = .round
            streak.blendMode = .add
            addChild(streak)
            addChild(Art.glow(radius: r * 3.5, color: Palette.emberlight, alpha: 0.7))
            addChild(Shapes.circle(r, fill: Palette.emberlight, stroke: .white, lineWidth: 1))
            addChild(Shapes.circle(r * 0.4, fill: Palette.relic))
            zRotation = CGFloat(projectile.velocity.angle)
        } else {
            // Player shockwave: a cyan crescent, clearly not an enemy shot.
            let arc = CGMutablePath()
            arc.addArc(center: CGPoint(x: -r * 0.6, y: 0), radius: r * 1.2,
                       startAngle: -1.1, endAngle: 1.1, clockwise: false)
            let outer = Shapes.node(arc, fill: .clear, stroke: Palette.emberlight, lineWidth: 4)
            outer.lineCap = .round
            outer.blendMode = .add
            addChild(outer)
            let inner = Shapes.node(arc, fill: .clear, stroke: UIColor.white.withAlphaComponent(0.85), lineWidth: 1.5)
            inner.lineCap = .round
            addChild(inner)
            zRotation = CGFloat(projectile.velocity.angle)
        }
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}
