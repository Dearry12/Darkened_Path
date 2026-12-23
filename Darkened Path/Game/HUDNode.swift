//
//  HUDNode.swift
//  Darkened Path — portrait combat HUD (GDD §12.2)
//
//  Top: an ornamental bar with HP (plus a damage trail) and depth; the boss
//  bar hangs beneath it. Bottom-left: weapon medallion and boon gems.
//  Bottom-right: the Lantern dial — the only active button in combat.
//

import Foundation
import SpriteKit
import UIKit

final class HUDNode: SKNode {
    private let size: CGSize
    private let insets: UIEdgeInsets
    private let weapon: WeaponDef

    private let hpWidth: CGFloat
    private let hpFill: SKShapeNode
    private let hpTrail: SKShapeNode
    private let hpShine: SKShapeNode
    private let hpLabel: SKLabelNode
    private let wardLabel: SKLabelNode
    private var trailFraction: CGFloat = 1

    private let roomLabel: SKLabelNode
    private let regionLabel: SKLabelNode

    private let bossNode = SKNode()
    private let bossWidth: CGFloat
    private let bossFill: SKShapeNode
    private let bossTrail: SKShapeNode
    private var bossTrailFraction: CGFloat = 1

    private let upgradeRow = SKNode()

    private let pulseNode = SKNode()
    private let pulseArc = SKShapeNode()
    private let pulseDial: SKSpriteNode
    private let pulseGlow: SKSpriteNode
    private let pulseCore: SKSpriteNode
    private let pulseLabel: SKLabelNode
    private let pulseRadius: CGFloat = 40
    private var lastEnergyStep = -1
    private var pulseHome = CGPoint.zero

    private let pauseNode = SKNode()
    private let passiveRow = SKNode()
    private var passivePips: [SKShapeNode] = []
    private let passiveLabel: SKLabelNode
    private let ultimateLabel: SKLabelNode
    private var lastPassive = -1
    private let objectiveLabel: SKLabelNode
    private let objectivePill = SKShapeNode()
    private var lastObjective = ""
    private let dangerVignette: SKSpriteNode

    private let bossTitle: String
    private let bossAccent: UIColor

    init(size: CGSize, insets: UIEdgeInsets, weapon: WeaponDef, bossName: String = "The Grave Warden",
         accent: UIColor = Palette.voidBright) {
        bossTitle = bossName.uppercased()
        bossAccent = accent
        self.size = size
        self.insets = insets
        self.weapon = weapon
        let hpWidth = min(size.width * 0.44, 180)
        self.hpWidth = hpWidth
        hpFill = SKShapeNode(rect: CGRect(x: 0, y: -4.5, width: hpWidth, height: 9))
        hpTrail = SKShapeNode(rect: CGRect(x: 0, y: -4.5, width: hpWidth, height: 9))
        hpShine = SKShapeNode(rect: CGRect(x: 0, y: 1.5, width: hpWidth, height: 2))
        hpLabel = Labels.make("", font: Fonts.heavy, size: 12, color: Palette.bone, h: .left)
        wardLabel = Labels.make("WARD", font: Fonts.title, size: 9, color: Palette.emberlight, h: .right)
        roomLabel = Labels.make("", font: Fonts.title, size: 13, color: Palette.bone, h: .right)
        regionLabel = Labels.make("", font: Fonts.serifItalic, size: 11, color: Palette.mist, h: .right)
        bossWidth = size.width - 64
        bossFill = SKShapeNode(rect: CGRect(x: 0, y: -3.5, width: size.width - 64, height: 7))
        bossTrail = SKShapeNode(rect: CGRect(x: 0, y: -3.5, width: size.width - 64, height: 7))
        pulseDial = Art.dial(diameter: 84, tint: Palette.relic)
        pulseGlow = Art.glow(radius: 70, color: Palette.emberlight, alpha: 0.2)
        pulseCore = Art.glow(radius: 26, color: Palette.emberlight, alpha: 0.5)
        pulseLabel = Labels.make("PULSE", font: Fonts.title, size: 10, color: Palette.mist)
        objectiveLabel = Labels.make("", font: Fonts.title, size: 11, color: Palette.bone)
        dangerVignette = Art.vignette(size: CGSize(width: size.width * 1.1, height: size.height * 1.1), alpha: 0)
        dangerVignette.color = Palette.blood
        dangerVignette.colorBlendFactor = 1
        passiveLabel = Labels.make(weapon.passiveName.uppercased(), font: Fonts.title, size: 7.5, color: Palette.mist)
        ultimateLabel = Labels.make(weapon.ultimateName, font: Fonts.serifItalic, size: 10, color: Palette.relic)
        super.init()
        zPosition = 100
        build()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var topY: CGFloat { size.height / 2 - max(insets.top, 12) - 26 }
    private var bottomY: CGFloat { -size.height / 2 + max(insets.bottom, 12) + 12 }
    private var left: CGFloat { -size.width / 2 + 14 }
    private var right: CGFloat { size.width / 2 - 14 }

    private func build() {
        // Top bar
        let bar = Art.panel(size: CGSize(width: size.width - 16, height: 56), tint: UIColor(hex: 0x6E7390), alpha: 0.95)
        bar.position = CGPoint(x: 0, y: topY)
        addChild(bar)

        let caption = Labels.make("THE VESSEL", font: Fonts.title, size: 9, color: Palette.relic, h: .left)
        caption.position = CGPoint(x: left + 12, y: topY + 12)
        addChild(caption)

        let hpBack = SKShapeNode(rect: CGRect(x: -1.5, y: -6, width: hpWidth + 3, height: 12), cornerRadius: 2)
        hpBack.fillColor = UIColor.black.withAlphaComponent(0.7)
        hpBack.strokeColor = Palette.relic.withAlphaComponent(0.5)
        hpBack.lineWidth = 1
        hpBack.position = CGPoint(x: left + 12, y: topY - 2)
        addChild(hpBack)
        hpTrail.fillColor = Palette.bone.withAlphaComponent(0.75)
        hpTrail.strokeColor = .clear
        hpTrail.position = hpBack.position
        addChild(hpTrail)
        hpFill.fillColor = Palette.blood
        hpFill.strokeColor = .clear
        hpFill.position = hpBack.position
        addChild(hpFill)
        hpShine.fillColor = UIColor.white.withAlphaComponent(0.18)
        hpShine.strokeColor = .clear
        hpShine.position = hpBack.position
        addChild(hpShine)
        hpLabel.position = CGPoint(x: left + 12, y: topY - 17)
        addChild(hpLabel)
        wardLabel.position = CGPoint(x: left + 12 + hpWidth, y: topY - 17)
        wardLabel.isHidden = true
        addChild(wardLabel)

        // Pause medallion
        pauseNode.position = CGPoint(x: right - 20, y: topY)
        pauseNode.addChild(Art.medallion(diameter: 34, tint: Palette.relic))
        for dx in [-3.5, 3.5] {
            let tick = SKShapeNode(rect: CGRect(x: CGFloat(dx) - 1.5, y: -6, width: 3, height: 12), cornerRadius: 1)
            tick.fillColor = Palette.bone
            tick.strokeColor = .clear
            pauseNode.addChild(tick)
        }
        addChild(pauseNode)

        // Low health: the screen's edges bleed red (most important state, seen without looking).
        dangerVignette.zPosition = -1
        addChild(dangerVignette)

        objectivePill.fillColor = UIColor.black.withAlphaComponent(0.55)
        objectivePill.strokeColor = Palette.relic.withAlphaComponent(0.35)
        objectivePill.lineWidth = 1
        objectivePill.position = CGPoint(x: 0, y: topY - 40)
        addChild(objectivePill)
        objectiveLabel.position = CGPoint(x: 0, y: topY - 40)
        addChild(objectiveLabel)

        roomLabel.position = CGPoint(x: right - 44, y: topY + 4)
        addChild(roomLabel)
        regionLabel.position = CGPoint(x: right - 44, y: topY - 13)
        addChild(regionLabel)

        // Boss bar
        bossNode.position = CGPoint(x: 0, y: topY - 50)
        let bossName = Labels.make(bossTitle, font: Fonts.title, size: 12, color: bossAccent)
        bossName.position = CGPoint(x: 0, y: 12)
        bossNode.addChild(bossName)
        for side in [-1.0, 1.0] {
            let wing = Art.divider(width: 90, tint: bossAccent, alpha: 0.6)
            wing.position = CGPoint(x: CGFloat(side) * 120, y: 16)
            bossNode.addChild(wing)
        }
        let bossBack = SKShapeNode(rect: CGRect(x: -bossWidth / 2 - 2, y: -5.5, width: bossWidth + 4, height: 11), cornerRadius: 2)
        bossBack.fillColor = UIColor.black.withAlphaComponent(0.75)
        bossBack.strokeColor = Palette.void
        bossBack.lineWidth = 1.2
        bossNode.addChild(bossBack)
        bossTrail.fillColor = Palette.bone.withAlphaComponent(0.7)
        bossTrail.strokeColor = .clear
        bossTrail.position = CGPoint(x: -bossWidth / 2, y: 0)
        bossNode.addChild(bossTrail)
        bossFill.fillColor = bossAccent.withAlphaComponent(0.85)
        bossFill.strokeColor = .clear
        bossFill.position = CGPoint(x: -bossWidth / 2, y: 0)
        bossNode.addChild(bossFill)
        let bossGlow = Art.glow(radius: bossWidth * 0.55, color: Palette.void, alpha: 0.25)
        bossGlow.yScale = 0.12
        bossNode.addChild(bossGlow)
        bossNode.isHidden = true
        addChild(bossNode)

        // Weapon medallion + boons
        let badge = SKNode()
        badge.position = CGPoint(x: left + 26, y: bottomY + 40)
        badge.addChild(Art.glow(radius: 40, color: Palette.relic, alpha: 0.12))
        badge.addChild(Art.medallion(diameter: 52, tint: Palette.relic))
        badge.addChild(WeaponGlyph.make(weapon))
        let weaponLabel = Labels.make(weapon.name.uppercased(), font: Fonts.title, size: 8.5, color: Palette.mist)
        weaponLabel.position = CGPoint(x: 0, y: -36)
        badge.addChild(weaponLabel)
        addChild(badge)

        // Passive charge pips above the medallion (Momentum, Resonance, Souls, Shadowstep).
        passiveRow.position = CGPoint(x: left + 26, y: bottomY + 80)
        passiveLabel.position = CGPoint(x: 0, y: 9)
        if weapon.passiveName.count > 14 {
            // Long names (Hemorrhage & Shadowstep) would run off the left edge if centred.
            passiveLabel.horizontalAlignmentMode = .left
            passiveLabel.position.x = -30
        }
        // A dark plate keeps the name legible where the arena's candles sit behind it.
        let plateWidth = max(58, passiveLabel.frame.width + 14)
        let plateX: CGFloat = weapon.passiveName.count > 14 ? -35 : -plateWidth / 2
        let plate = SKShapeNode(rect: CGRect(x: plateX, y: -8, width: plateWidth, height: 25), cornerRadius: 6)
        plate.fillColor = Palette.obsidian.withAlphaComponent(0.72)
        plate.strokeColor = .clear
        passiveRow.addChild(plate)
        passiveRow.addChild(passiveLabel)
        let count = max(1, weapon.passivePipCount)
        let spacing: CGFloat = 11
        for index in 0..<count {
            let pip = Shapes.node(Shapes.diamond(size: 4.2), fill: UIColor.black.withAlphaComponent(0.6),
                                  stroke: Palette.relic.withAlphaComponent(0.6), lineWidth: 1)
            pip.position = CGPoint(x: (CGFloat(index) - CGFloat(count - 1) / 2) * spacing, y: 0)
            passiveRow.addChild(pip)
            passivePips.append(pip)
        }
        addChild(passiveRow)

        upgradeRow.position = CGPoint(x: left + 66, y: bottomY + 40)
        addChild(upgradeRow)

        // Lantern dial
        pulseHome = CGPoint(x: right - pulseRadius - 4, y: bottomY + pulseRadius + 14)
        pulseNode.position = pulseHome
        pulseNode.addChild(pulseGlow)
        pulseNode.addChild(Shapes.circle(pulseRadius - 6, fill: UIColor(hex: 0x0C0D13, alpha: 0.92)))
        pulseArc.strokeColor = Palette.emberlight
        pulseArc.lineWidth = 4
        pulseArc.lineCap = .round
        pulseArc.fillColor = .clear
        pulseNode.addChild(pulseArc)
        pulseNode.addChild(pulseDial)
        pulseDial.run(SKAction.repeatForever(SKAction.rotate(byAngle: -CGFloat.pi * 2, duration: 40)))
        pulseNode.addChild(pulseCore)
        pulseNode.addChild(Shapes.circle(9, fill: Palette.obsidian, stroke: Palette.relic, lineWidth: 2))
        pulseNode.addChild(Shapes.circle(5, fill: Palette.emberlight))
        pulseLabel.position = CGPoint(x: 0, y: -pulseRadius - 12)
        pulseNode.addChild(pulseLabel)
        ultimateLabel.position = CGPoint(x: 0, y: -pulseRadius - 24)
        pulseNode.addChild(ultimateLabel)
        addChild(pulseNode)
    }

    private func arcPath(fraction: CGFloat) -> CGPath {
        let path = CGMutablePath()
        guard fraction > 0.001 else { return path }
        let start = CGFloat.pi / 2
        path.addArc(center: .zero, radius: pulseRadius - 10, startAngle: start,
                    endAngle: start - min(1, fraction) * 2 * CGFloat.pi, clockwise: true)
        return path
    }

    func setRoom(number: Int, total: Int, name: String, type: RoomType) {
        roomLabel.text = "FLOOR \(Roman.numeral(number)) / \(Roman.numeral(total))"
        regionLabel.text = type == .elite ? "Elite · \(name)" : name
        regionLabel.fontColor = type == .elite ? Palette.voidBright : Palette.mist
    }

    /// One short line under the top bar: what is left to do in this room.
    func setObjective(_ text: String) {
        guard text != lastObjective else { return }
        lastObjective = text
        objectiveLabel.text = text
        let width = max(80, objectiveLabel.frame.width + 26)
        objectivePill.path = CGPath(roundedRect: CGRect(x: -width / 2, y: -11, width: width, height: 22),
                                    cornerWidth: 11, cornerHeight: 11, transform: nil)
        objectivePill.isHidden = text.isEmpty
        objectivePill.removeAllActions()
        objectivePill.setScale(1.08)
        objectivePill.run(SKAction.scale(to: 1, duration: 0.18))
        objectiveLabel.removeAllActions()
        objectiveLabel.setScale(1.15)
        objectiveLabel.run(SKAction.scale(to: 1, duration: 0.15))
    }

    func setUpgrades(_ upgrades: [UpgradeID]) {
        upgradeRow.removeAllChildren()
        // Long builds shrink their icons so the row never reaches the weapon's name or the
        // screen's edge; past three rows the rest is counted instead of drawn.
        let crowded = upgrades.count > 12
        let columns = crowded ? 8 : 6
        let step: CGFloat = crowded ? 18 : 24
        let capacity = columns * 3
        let shown = upgrades.count > capacity ? capacity - 1 : upgrades.count
        if shown < upgrades.count {
            let more = Labels.make("+\(upgrades.count - shown)", font: Fonts.title, size: 10, color: Palette.mist)
            more.position = CGPoint(x: CGFloat(columns - 1) * step, y: -2 * step + 14)
            upgradeRow.addChild(more)
        }
        for (index, upgrade) in upgrades.prefix(shown).enumerated() {
            let icon = SKNode()
            let column = index % columns
            let row = index / columns
            icon.position = CGPoint(x: CGFloat(column) * step, y: CGFloat(row) * -step + (crowded ? 14 : 10))
            icon.setScale(crowded ? 0.74 : 1)
            let color = Palette.color(for: upgrade.category)
            icon.addChild(Art.glow(radius: 14, color: color, alpha: 0.25))
            icon.addChild(Shapes.node(Shapes.diamond(size: 9.5), fill: color.withAlphaComponent(0.25), stroke: color, lineWidth: 1.4))
            icon.addChild(Labels.make(upgrade.glyph, font: Fonts.title, size: 9, color: color))
            upgradeRow.addChild(icon)
        }
    }

    func update(hp: Double, maxHP: Double, energy: Double, hasShield: Bool,
                boss: EnemyState?, time: TimeInterval) {
        let fraction = CGFloat(max(0, min(1, hp / max(1, maxHP))))
        hpFill.xScale = max(0.001, fraction)
        hpShine.xScale = max(0.001, fraction)
        // The pale trail lingers, then drains down to the new value.
        trailFraction = trailFraction < fraction ? fraction : trailFraction + (fraction - trailFraction) * 0.06
        hpTrail.xScale = max(0.001, trailFraction)
        hpFill.alpha = fraction < 0.3 ? 0.7 + 0.3 * CGFloat(abs(sin(time * 6))) : 1
        hpLabel.text = "\(Int(hp.rounded(.up))) / \(Int(maxHP.rounded()))"
        wardLabel.isHidden = !hasShield

        let step = Int(energy * 100)
        if step != lastEnergyStep {
            lastEnergyStep = step
            pulseArc.path = arcPath(fraction: CGFloat(energy))
        }
        let ready = energy >= 1
        let breath = CGFloat(sin(time * 4))
        pulseGlow.alpha = ready ? 0.45 + 0.15 * breath : 0.08 + 0.12 * CGFloat(energy)
        pulseCore.alpha = ready ? 0.9 : 0.2 + 0.4 * CGFloat(energy)
        pulseCore.setScale(ready ? 1.1 + 0.08 * breath : 0.8 + 0.2 * CGFloat(energy))
        pulseDial.color = ready ? Palette.emberlight : Palette.relic
        pulseLabel.text = ready ? "PULSE READY" : "PULSE"
        pulseLabel.fontColor = ready ? Palette.emberlight : Palette.mist

        objectiveLabel.position.y = boss != nil ? topY - 74 : topY - 40
        objectivePill.position.y = objectiveLabel.position.y
        let danger = max(0, 0.35 - fraction) / 0.35
        dangerVignette.alpha = danger > 0 ? danger * (0.55 + 0.25 * CGFloat(sin(time * (4 + 4 * Double(danger))))) : 0
        hpLabel.fontColor = fraction < 0.3 ? Palette.blood : Palette.bone
        if let boss = boss {
            bossNode.isHidden = false
            let bf = CGFloat(max(0.001, boss.hp / boss.maxHP))
            bossFill.xScale = bf
            bossTrailFraction = bossTrailFraction < bf ? bf : bossTrailFraction + (bf - bossTrailFraction) * 0.05
            bossTrail.xScale = max(0.001, bossTrailFraction)
        } else {
            bossNode.isHidden = true
        }
    }

    /// Lights the passive pips; the full set glows in the weapon's passive colour.
    func setPassive(current: Int, max: Int, time: TimeInterval) {
        let full = current >= max
        let pulse = CGFloat(abs(sin(time * 5)))
        if current != lastPassive {
            lastPassive = current
            for (index, pip) in passivePips.enumerated() {
                let lit = index < current || (max == 1 && current >= 1)
                pip.fillColor = lit ? Palette.emberlight : UIColor.black.withAlphaComponent(0.6)
                pip.strokeColor = lit ? .white : Palette.relic.withAlphaComponent(0.6)
                if lit && index == current - 1 {
                    pip.removeAllActions()
                    pip.setScale(1.6)
                    pip.run(SKAction.scale(to: 1, duration: 0.18))
                }
            }
        }
        passiveLabel.fontColor = full ? Palette.emberlight : Palette.mist
        passiveRow.alpha = full ? 0.85 + 0.15 * pulse : 0.85
    }

    func setUltimateActive(_ active: Bool) {
        ultimateLabel.fontColor = active ? Palette.emberlight : Palette.relic
        ultimateLabel.setScale(active ? 1.15 : 1)
    }

    func isPulseButton(_ point: CGPoint) -> Bool {
        (point - pulseHome).length <= pulseRadius + 18
    }

    func isPauseButton(_ point: CGPoint) -> Bool {
        (point - pauseNode.position).length <= 28
    }

    func pulsePressed(ready: Bool) {
        pulseNode.removeAllActions()
        pulseNode.position = pulseHome
        pulseNode.setScale(1)
        if ready {
            pulseNode.run(SKAction.sequence([SKAction.scale(to: 0.86, duration: 0.06), SKAction.scale(to: 1, duration: 0.14)]))
        } else {
            let shake = SKAction.sequence([SKAction.moveBy(x: -4, y: 0, duration: 0.04),
                                           SKAction.moveBy(x: 8, y: 0, duration: 0.06),
                                           SKAction.moveBy(x: -4, y: 0, duration: 0.04)])
            pulseNode.run(shake)
        }
    }
}

enum Roman {
    static func numeral(_ value: Int) -> String {
        let table: [(Int, String)] = [(10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")]
        var n = max(0, value)
        var out = ""
        for (amount, glyph) in table {
            while n >= amount {
                out += glyph
                n -= amount
            }
        }
        return out
    }
}
