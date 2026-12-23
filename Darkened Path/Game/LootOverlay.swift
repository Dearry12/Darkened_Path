//
//  LootOverlay.swift
//  Darkened Path — weapon drops revealed with a rarity beam, compared with
//  the equipped weapon of the same family, then equipped or salvaged.
//

import Foundation
import SpriteKit
import UIKit

final class LootOverlay: SKNode {
    enum Mode {
        /// Mid-expedition: the drop is shown and kept for the end of the run.
        case preview
        /// End of expedition: equip (replacing the family's weapon) or salvage.
        case decide
    }

    private let size: CGSize
    private let items: [WeaponItem]
    private let mode: Mode
    private let equippedFor: (WeaponDef) -> WeaponItem
    private let isKnown: (WeaponDef) -> Bool
    private let onDecide: (WeaponItem, Bool) -> Void
    private let onFinish: () -> Void

    private var index = 0
    private var content: SKNode?
    private var primary: ButtonNode?
    private var secondary: ButtonNode?
    private var locked = true

    init(size: CGSize, items: [WeaponItem], mode: Mode,
         equippedFor: @escaping (WeaponDef) -> WeaponItem,
         isKnown: @escaping (WeaponDef) -> Bool = { _ in true },
         onDecide: @escaping (WeaponItem, Bool) -> Void = { _, _ in },
         onFinish: @escaping () -> Void) {
        self.size = size
        self.items = items
        self.mode = mode
        self.equippedFor = equippedFor
        self.isKnown = isKnown
        self.onDecide = onDecide
        self.onFinish = onFinish
        super.init()
        zPosition = 230
        let dim = SKShapeNode(rect: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
        dim.fillColor = UIColor(hex: 0x05050A, alpha: 0.86)
        dim.strokeColor = .clear
        addChild(dim)
        addChild(Art.vignette(size: CGSize(width: size.width * 1.1, height: size.height * 1.1), alpha: 0.9))
        alpha = 0
        run(SKAction.fadeIn(withDuration: 0.25))
        showItem()
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Layout

    private func showItem() {
        content?.removeFromParent()
        let item = items[index]
        let weapon = item.weapon
        let color = item.rarity.color
        let node = SKNode()
        let width = min(size.width - 32, 350)
        let legendary = item.rarity >= .epic

        // Rarity beam rising behind the weapon.
        let beam = Art.glow(radius: 150, color: color, alpha: legendary ? 0.7 : 0.45)
        beam.xScale = 0.32
        beam.yScale = 2.4
        beam.position = CGPoint(x: 0, y: 150)
        node.addChild(beam)
        beam.run(SKAction.repeatForever(SKAction.sequence([SKAction.fadeAlpha(to: legendary ? 0.9 : 0.6, duration: 0.9),
                                                           SKAction.fadeAlpha(to: legendary ? 0.55 : 0.3, duration: 0.9)])))
        let halo = Art.ring(radius: 62, color: color, alpha: 0.8)
        halo.position = CGPoint(x: 0, y: 150)
        node.addChild(halo)
        halo.run(SKAction.repeatForever(SKAction.rotate(byAngle: CGFloat.pi * 2, duration: 12)))
        let motes = Particles.embers(area: CGSize(width: 120, height: 10), color: color,
                                     birthRate: legendary ? 26 : 12, speed: 40)
        motes.position = CGPoint(x: 0, y: 90)
        node.addChild(motes)

        let glyph = WeaponGlyph.make(weapon, size: 108)
        glyph.position = CGPoint(x: 0, y: 150)
        node.addChild(glyph)
        let bob = SKAction.sequence([SKAction.moveBy(x: 0, y: 6, duration: 1.2), SKAction.moveBy(x: 0, y: -6, duration: 1.2)])
        bob.timingMode = .easeInEaseOut
        glyph.run(SKAction.repeatForever(bob))

        let count = items.count > 1 ? "  ·  \(index + 1) / \(items.count)" : ""
        let header = Labels.make((isKnown(weapon) ? "WEAPON FOUND" : "NEW WEAPON DISCOVERED") + count,
                                 font: Fonts.title, size: 10, color: Palette.mist)
        header.position = CGPoint(x: 0, y: 236)
        node.addChild(header)

        // The card
        let panel = Art.panel(size: CGSize(width: width, height: 250), tint: color)
        panel.position = CGPoint(x: 0, y: -40)
        node.addChild(panel)
        let rarity = Labels.make(item.rarity.label, font: Fonts.title, size: 11, color: color)
        rarity.position = CGPoint(x: 0, y: 64)
        node.addChild(rarity)
        let name = Labels.make(item.name, font: Fonts.title, size: 18, color: Palette.bone)
        name.position = CGPoint(x: 0, y: 42)
        node.addChild(name)
        let family = Labels.make("\(weapon.name)  ·  \(weapon.identity)", font: Fonts.serifItalic, size: 12, color: Palette.mist)
        family.position = CGPoint(x: 0, y: 22)
        node.addChild(family)
        let divider = Art.divider(width: width * 0.6, tint: color, alpha: 0.7)
        divider.position = CGPoint(x: 0, y: 8)
        node.addChild(divider)

        var lines = ["+\(Int(((item.power - 1) * 100).rounded()))% weapon damage"]
        lines += item.affixes.map { $0.text }
        for (row, text) in lines.enumerated() {
            let label = Labels.make(row == 0 ? text : "◆  " + text, font: Fonts.body, size: 13,
                                    color: row == 0 ? Palette.bone : color)
            label.position = CGPoint(x: 0, y: -12 - CGFloat(row) * 19)
            node.addChild(label)
        }

        // Comparison with the weapon of the same family.
        let current = equippedFor(weapon)
        let delta = item.score - current.score
        let arrow = delta > 0 ? "▲ +\(delta)" : (delta < 0 ? "▼ \(delta)" : "= 0")
        let compareColor = delta > 0 ? UIColor(hex: 0x7EE08A) : (delta < 0 ? Palette.blood : Palette.mist)
        let compare = Labels.make("Equipped: \(current.name) (\(current.score))", font: Fonts.serifItalic,
                                  size: 11, color: Palette.mist)
        compare.position = CGPoint(x: 0, y: -128)
        node.addChild(compare)
        let power = Labels.make("POWER \(item.score)   \(arrow)", font: Fonts.title, size: 12, color: compareColor)
        power.position = CGPoint(x: 0, y: -148)
        node.addChild(power)

        // Buttons
        primary = nil
        secondary = nil
        switch mode {
        case .preview:
            let note = Labels.make("Equip or salvage it when the expedition ends.", font: Fonts.serifItalic,
                                   size: 12, color: Palette.mist)
            note.position = CGPoint(x: 0, y: -190)
            node.addChild(note)
            let claim = ButtonNode(title: "CLAIM", size: CGSize(width: 200, height: 48), accent: color)
            claim.position = CGPoint(x: 0, y: -236)
            claim.emphasize()
            node.addChild(claim)
            primary = claim
        case .decide:
            let equip = ButtonNode(title: delta >= 0 ? "EQUIP" : "EQUIP ANYWAY",
                                   size: CGSize(width: 150, height: 48), accent: color)
            equip.position = CGPoint(x: -82, y: -206)
            if delta > 0 { equip.emphasize() }
            node.addChild(equip)
            let salvage = ButtonNode(title: "SALVAGE +\(item.salvageValue)", size: CGSize(width: 150, height: 48),
                                     accent: Palette.mist)
            salvage.position = CGPoint(x: 82, y: -206)
            node.addChild(salvage)
            let hint = Labels.make("Equipping replaces the \(weapon.name); the old one is salvaged into Embers.",
                                   font: Fonts.serifItalic, size: 10.5, color: Palette.mist, v: .top)
            hint.numberOfLines = 0
            hint.preferredMaxLayoutWidth = width
            hint.position = CGPoint(x: 0, y: -240)
            node.addChild(hint)
            primary = equip
            secondary = salvage
        }

        addChild(node)
        content = node
        node.alpha = 0
        node.setScale(0.9)
        locked = true
        node.run(SKAction.sequence([SKAction.group([SKAction.fadeIn(withDuration: 0.35),
                                                    SKAction.scale(to: 1, duration: 0.45)]),
                                    SKAction.run { [weak self] in self?.locked = false }]))
        AudioManager.shared.play(item.rarity.revealSound)
    }

    // MARK: - Input

    /// `point` is in the overlay's coordinate space.
    func handleTap(at point: CGPoint) {
        guard !locked, let content = content else { return }
        let local = convert(point, to: content)
        let item = items[index]
        if let button = primary, button.hitTest(local) {
            button.pressFeedback(mode == .decide ? .equip : nil)
            if mode == .decide { onDecide(item, true) }
            advance()
        } else if let button = secondary, button.hitTest(local) {
            button.pressFeedback()
            onDecide(item, false)
            advance()
        }
    }

    private func advance() {
        locked = true
        index += 1
        let finished = index >= items.count
        content?.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.2), SKAction.removeFromParent()]))
        if finished {
            let finish = onFinish
            run(SKAction.sequence([SKAction.wait(forDuration: 0.15),
                                   SKAction.fadeOut(withDuration: 0.2),
                                   SKAction.run { finish() },
                                   SKAction.removeFromParent()]))
        } else {
            run(SKAction.sequence([SKAction.wait(forDuration: 0.22),
                                   SKAction.run { [weak self] in self?.showItem() }]))
        }
    }
}
