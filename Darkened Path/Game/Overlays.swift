//
//  Overlays.swift
//  Darkened Path — reward choice, pause and memory overlays (GDD §12.1:
//  rewards as clear cards; overlays for upgrade and pause)
//

import Foundation
import SpriteKit
import UIKit

private func dimLayer(size: CGSize, alpha: CGFloat) -> SKNode {
    let node = SKNode()
    let dim = SKShapeNode(rect: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
    dim.fillColor = UIColor(hex: 0x05050A, alpha: alpha)
    dim.strokeColor = .clear
    node.addChild(dim)
    node.addChild(Art.vignette(size: CGSize(width: size.width * 1.1, height: size.height * 1.1), alpha: 0.9))
    return node
}

final class RewardOverlay: SKNode {
    private struct Card {
        let node: SKNode
        let option: RewardOption
        let rect: CGRect
        let glow: SKSpriteNode
    }

    private var cards: [Card] = []
    private let onChoose: (RewardOption) -> Void
    private let onReroll: (() -> Void)?
    private var rerollButton: ButtonNode?
    private var locked = false

    init(size: CGSize, options: [RewardOption], hp: Double, maxHP: Double,
         title titleText: String = "CHOOSE A BOON",
         subtitle subtitleText: String = "The lantern hums. Take one, and descend.",
         dimAlpha: CGFloat = 0.8,
         onReroll: (() -> Void)? = nil,
         onChoose: @escaping (RewardOption) -> Void) {
        self.onChoose = onChoose
        self.onReroll = onReroll
        super.init()
        zPosition = 200
        addChild(dimLayer(size: size, alpha: dimAlpha))

        let cardWidth = min(size.width - 36, 344)
        let cardHeight: CGFloat = 112
        let spacing: CGFloat = 16
        let count = CGFloat(options.count)
        let totalHeight = count * cardHeight + max(0, count - 1) * spacing

        let heading = Ornament.heading(titleText, size: 24, color: Palette.relic, dividerWidth: 220,
                                       glow: Palette.relic, subtitle: subtitleText)
        heading.position = CGPoint(x: 0, y: totalHeight / 2 + 78)
        addChild(heading)
        Ornament.enter(heading, delay: 0)

        let vitals = Labels.make("HP \(Int(hp.rounded(.up))) / \(Int(maxHP.rounded()))", font: Fonts.title,
                                 size: 12, color: Palette.blood)
        vitals.position = CGPoint(x: 0, y: -totalHeight / 2 - 30)
        addChild(vitals)
        if onReroll != nil {
            let button = ButtonNode(title: "REROLL · 1 LEFT", size: CGSize(width: 190, height: 42), accent: Palette.mist)
            button.position = CGPoint(x: 0, y: -totalHeight / 2 - 72)
            addChild(button)
            rerollButton = button
        }

        let discovered = Set(SaveManager.shared.load().discoveredUpgrades)
        for (index, option) in options.enumerated() {
            let y = totalHeight / 2 - cardHeight / 2 - CGFloat(index) * (cardHeight + spacing)
            let (node, glow) = RewardOverlay.makeCard(option: option, size: CGSize(width: cardWidth, height: cardHeight),
                                                      discovered: discovered)
            node.position = CGPoint(x: 0, y: y)
            addChild(node)
            // Cards rise in one after another, then gently breathe.
            node.setScale(0.94)
            Ornament.enter(node, delay: 0.12 + 0.1 * Double(index), rise: 26)
            node.run(SKAction.sequence([SKAction.wait(forDuration: 0.12 + 0.1 * Double(index)),
                                        SKAction.scale(to: 1, duration: 0.45)]))
            cards.append(Card(node: node, option: option,
                              rect: CGRect(x: -cardWidth / 2, y: y - cardHeight / 2, width: cardWidth, height: cardHeight),
                              glow: glow))
        }

        alpha = 0
        run(SKAction.fadeIn(withDuration: 0.25))
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func makeCard(option: RewardOption, size: CGSize, discovered: Set<String>) -> (SKNode, SKSpriteNode) {
        var isNew = false
        let title: String
        let category: String
        let text: String
        let glyph: String
        let color: UIColor
        switch option {
        case .upgrade(let id):
            title = id.displayName
            if let owner = id.weaponID, let weapon = WeaponDef.named(owner) {
                category = "\(weapon.name.uppercased()) · MASTERY \(WeaponMastery.numeral(id.masteryRequired))"
            } else {
                category = id.category.label
            }
            isNew = !discovered.contains(id.rawValue)
            text = id.summary
            glyph = id.glyph
            color = Palette.color(for: id.category)
        case .mend(let amount):
            title = "Ember Mend"
            category = "RESTORATION"
            text = "Rest in the lantern's warmth. Restore \(Int(amount)) HP."
            glyph = "+"
            color = Palette.blood
        case .kindle:
            title = "Kindle the Lantern"
            category = "LANTERN"
            text = "Feed the flame instead of yourself. Begin the next fight with Pulse ready."
            glyph = "L"
            color = Palette.emberlight
        }

        let card = SKNode()
        let w = size.width
        let h = size.height
        let glow = Art.glow(radius: w * 0.62, color: color, alpha: 0.12)
        glow.yScale = h / w * 1.9
        card.addChild(glow)
        let breathe = SKAction.sequence([SKAction.fadeAlpha(to: 0.2, duration: 1.6), SKAction.fadeAlpha(to: 0.08, duration: 1.6)])
        breathe.timingMode = .easeInEaseOut
        glow.run(SKAction.repeatForever(breathe))

        card.addChild(Art.panel(size: size, tint: color))

        // Sigil medallion on the left
        let sigil = SKNode()
        sigil.position = CGPoint(x: -w / 2 + 40, y: 0)
        sigil.addChild(Art.glow(radius: 30, color: color, alpha: 0.3))
        sigil.addChild(Art.medallion(diameter: 46, tint: color))
        sigil.addChild(Labels.make(glyph, font: Fonts.title, size: 17, color: color))
        card.addChild(sigil)

        let textX = -w / 2 + 74
        let categoryLabel = Labels.make(category, font: Fonts.title, size: 9, color: color, h: .left)
        categoryLabel.position = CGPoint(x: textX, y: h / 2 - 22)
        card.addChild(categoryLabel)
        let titleLabel = Labels.make(title, font: Fonts.title, size: 17, color: Palette.bone, h: .left)
        titleLabel.position = CGPoint(x: textX, y: h / 2 - 42)
        card.addChild(titleLabel)
        let body = Labels.make(text, font: Fonts.body, size: 12, color: Palette.mist, h: .left, v: .top)
        body.numberOfLines = 0
        body.preferredMaxLayoutWidth = w - 74 - 18
        body.lineBreakMode = .byWordWrapping
        body.position = CGPoint(x: textX, y: h / 2 - 56)
        card.addChild(body)
        if isNew {
            let badge = SKNode()
            badge.position = CGPoint(x: w / 2 - 30, y: h / 2 - 18)
            let pill = SKShapeNode(rect: CGRect(x: -20, y: -8, width: 40, height: 16), cornerRadius: 8)
            pill.fillColor = Palette.emberlight.withAlphaComponent(0.2)
            pill.strokeColor = Palette.emberlight
            pill.lineWidth = 1
            badge.addChild(pill)
            badge.addChild(Labels.make("NEW", font: Fonts.title, size: 8.5, color: Palette.emberlight))
            card.addChild(badge)
            badge.run(SKAction.repeatForever(SKAction.sequence([SKAction.fadeAlpha(to: 0.55, duration: 0.7),
                                                                SKAction.fadeAlpha(to: 1, duration: 0.7)])))
        }
        return (card, glow)
    }

    /// `point` is in the overlay's coordinate space.
    func handleTap(at point: CGPoint) {
        guard !locked else { return }
        if let button = rerollButton, let reroll = onReroll, button.hitTest(point) {
            locked = true
            button.pressFeedback()
            run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.15),
                                   SKAction.run { reroll() },
                                   SKAction.removeFromParent()]))
            return
        }
        guard let card = cards.first(where: { $0.rect.contains(point) }) else { return }
        locked = true
        AudioManager.shared.play(card.option.pickSound)
        card.glow.removeAllActions()
        card.glow.run(SKAction.group([SKAction.fadeAlpha(to: 0.55, duration: 0.12), SKAction.scale(by: 1.15, duration: 0.3)]))
        card.node.run(SKAction.sequence([SKAction.scale(to: 1.06, duration: 0.1), SKAction.scale(to: 1.02, duration: 0.2)]))
        for other in cards where other.node !== card.node {
            let sink = SKAction.moveBy(x: 0, y: -12, duration: 0.25)
            sink.timingMode = .easeIn
            other.node.run(SKAction.group([SKAction.fadeAlpha(to: 0.0, duration: 0.25), sink]))
        }
        let option = card.option
        let choose = onChoose
        run(SKAction.sequence([SKAction.wait(forDuration: 0.45),
                               SKAction.fadeOut(withDuration: 0.15),
                               SKAction.run { choose(option) },
                               SKAction.removeFromParent()]))
    }
}

final class PauseOverlay: SKNode {
    let resumeButton: ButtonNode
    let abandonButton: ButtonNode
    let guideButton: ButtonNode
    private let soundButton: ButtonNode
    private let musicButton: ButtonNode
    private let hapticsButton: ButtonNode
    private let rangeButton: ButtonNode

    init(size: CGSize) {
        resumeButton = ButtonNode(title: "RESUME", size: CGSize(width: 230, height: 50), accent: Palette.emberlight)
        abandonButton = ButtonNode(title: "ABANDON EXPEDITION", size: CGSize(width: 230, height: 42), accent: Palette.blood)
        guideButton = ButtonNode(title: "BUILD & GUIDE", size: CGSize(width: 230, height: 44), accent: Palette.relic)
        let toggleSize = CGSize(width: 230, height: 38)
        soundButton = ButtonNode(title: "", size: toggleSize, accent: Palette.mist)
        musicButton = ButtonNode(title: "", size: toggleSize, accent: Palette.mist)
        hapticsButton = ButtonNode(title: "", size: toggleSize, accent: Palette.mist)
        rangeButton = ButtonNode(title: "", size: toggleSize, accent: Palette.mist)
        super.init()
        zPosition = 210
        addChild(dimLayer(size: size, alpha: 0.78))

        let panel = Art.panel(size: CGSize(width: 280, height: 512), tint: Palette.relic)
        panel.position = CGPoint(x: 0, y: -76)
        addChild(panel)

        let heading = Ornament.heading("PAUSED", size: 26, color: Palette.bone, dividerWidth: 180,
                                       glow: Palette.emberlight, subtitle: "The darkness waits.")
        heading.position = CGPoint(x: 0, y: 112)
        addChild(heading)
        resumeButton.position = CGPoint(x: 0, y: 34)
        resumeButton.emphasize()
        addChild(resumeButton)
        guideButton.position = CGPoint(x: 0, y: -22)
        addChild(guideButton)
        abandonButton.position = CGPoint(x: 0, y: -74)
        addChild(abandonButton)
        let settings = Labels.make("SETTINGS", font: Fonts.title, size: 10, color: Palette.mist)
        settings.position = CGPoint(x: 0, y: -116)
        addChild(settings)
        for (index, button) in [soundButton, musicButton, hapticsButton, rangeButton].enumerated() {
            button.position = CGPoint(x: 0, y: -146 - CGFloat(index) * 44)
            addChild(button)
        }
        refreshToggles()
        alpha = 0
        run(SKAction.fadeIn(withDuration: 0.2))
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func refreshToggles() {
        soundButton.setTitle("SOUND  ·  " + (Preferences.soundEnabled ? "ON" : "OFF"))
        musicButton.setTitle("MUSIC  ·  " + (Preferences.musicEnabled ? "ON" : "OFF"))
        hapticsButton.setTitle("HAPTICS  ·  " + (Preferences.hapticsEnabled ? "ON" : "OFF"))
        rangeButton.setTitle("ATTACK RANGE  ·  " + (Preferences.rangeIndicator ? "ON" : "OFF"))
    }

    /// `point` is in the overlay's coordinate space.
    func handleSettingsTap(_ point: CGPoint) {
        if soundButton.hitTest(point) {
            Preferences.soundEnabled.toggle()
            soundButton.pressFeedback(Preferences.soundEnabled ? .uiToggleOn : .uiToggleOff)
        } else if musicButton.hitTest(point) {
            Preferences.musicEnabled.toggle()
            AudioManager.shared.refreshMusic()
            musicButton.pressFeedback(Preferences.musicEnabled ? .uiToggleOn : .uiToggleOff)
        } else if hapticsButton.hitTest(point) {
            Preferences.hapticsEnabled.toggle()
            hapticsButton.pressFeedback(Preferences.hapticsEnabled ? .uiToggleOn : .uiToggleOff)
        } else if rangeButton.hitTest(point) {
            Preferences.rangeIndicator.toggle()
            rangeButton.pressFeedback(Preferences.rangeIndicator ? .uiToggleOn : .uiToggleOff)
        } else {
            return
        }
        refreshToggles()
    }
}

/// A memory fragment discovered during an expedition (GDD §10).
final class FragmentOverlay: SKNode {
    private let onClose: () -> Void
    private var closing = false
    private var readyToClose = false

    init(size: CGSize, fragment: MemoryFragment, onClose: @escaping () -> Void) {
        self.onClose = onClose
        super.init()
        zPosition = 220
        addChild(dimLayer(size: size, alpha: 0.88))

        let width = min(size.width - 36, 344)
        let glow = Art.glow(radius: width * 0.75, color: Palette.relic, alpha: 0.18)
        glow.yScale = 0.8
        addChild(glow)
        glow.run(SKAction.repeatForever(SKAction.sequence([SKAction.fadeAlpha(to: 0.28, duration: 1.8),
                                                           SKAction.fadeAlpha(to: 0.14, duration: 1.8)])))
        let motes = Particles.embers(area: CGSize(width: width, height: 20), color: Palette.relic, birthRate: 6, speed: 18)
        motes.position = CGPoint(x: 0, y: -120)
        addChild(motes)

        let card = Art.panel(size: CGSize(width: width, height: 250), tint: Palette.relic)
        addChild(card)
        let header = Labels.make("A MEMORY SURFACES", font: Fonts.title, size: 10, color: Palette.relic)
        header.position = CGPoint(x: 0, y: 96)
        addChild(header)
        let title = Labels.make("\(Roman.numeral(fragment.number)) · \(fragment.title.uppercased())",
                                font: Fonts.title, size: 16, color: Palette.bone)
        title.position = CGPoint(x: 0, y: 72)
        addChild(title)
        let divider = Art.divider(width: 200, tint: Palette.relic, alpha: 0.7)
        divider.position = CGPoint(x: 0, y: 56)
        addChild(divider)
        let quote = Labels.make("\u{201C}\(fragment.quote)\u{201D}", font: Fonts.serifItalic, size: 17,
                                color: Palette.bone, v: .top)
        quote.numberOfLines = 0
        quote.preferredMaxLayoutWidth = width - 48
        quote.position = CGPoint(x: 0, y: 40)
        addChild(quote)
        let note = Labels.make(fragment.note, font: Fonts.serifItalic, size: 12, color: Palette.mist)
        note.position = CGPoint(x: 0, y: -94)
        addChild(note)
        let hint = Labels.make("TAP TO CONTINUE", font: Fonts.title, size: 10, color: Palette.mist)
        hint.position = CGPoint(x: 0, y: -160)
        hint.alpha = 0
        addChild(hint)
        hint.run(SKAction.sequence([SKAction.wait(forDuration: 1.2),
                                    SKAction.repeatForever(SKAction.sequence([SKAction.fadeAlpha(to: 0.9, duration: 0.8),
                                                                              SKAction.fadeAlpha(to: 0.3, duration: 0.8)]))]))

        alpha = 0
        setScale(0.96)
        run(SKAction.sequence([SKAction.group([SKAction.fadeIn(withDuration: 0.5), SKAction.scale(to: 1, duration: 0.6)]),
                               SKAction.wait(forDuration: 0.5),
                               SKAction.run { [weak self] in self?.readyToClose = true }]))
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Ignores taps for a moment so the text isn't dismissed by accident.
    func handleTap() {
        guard readyToClose, !closing else { return }
        closing = true
        let close = onClose
        run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.3),
                               SKAction.run { close() },
                               SKAction.removeFromParent()]))
    }
}

/// After a region's boss: descend for rarer loot, or return with the spoils.
final class DescendOverlay: SKNode {
    private let descendButton: ButtonNode
    private let returnButton: ButtonNode
    private let onChoose: (Bool) -> Void
    private var locked = true

    init(size: CGSize, next: Region, spoils: Int, hp: Double, maxHP: Double, onChoose: @escaping (Bool) -> Void) {
        self.onChoose = onChoose
        descendButton = ButtonNode(title: "DESCEND", size: CGSize(width: 240, height: 54), accent: next.accent)
        returnButton = ButtonNode(title: spoils > 0 ? "RETURN WITH \(spoils) SPOIL\(spoils == 1 ? "" : "S")" : "RETURN TO THE SURFACE",
                                  size: CGSize(width: 240, height: 46), accent: Palette.relic)
        super.init()
        zPosition = 220
        addChild(dimLayer(size: size, alpha: 0.88))

        let width = min(size.width - 28, 350)
        let glow = Art.glow(radius: width * 0.8, color: next.accent, alpha: 0.2)
        glow.yScale = 0.9
        addChild(glow)
        glow.run(SKAction.repeatForever(SKAction.sequence([SKAction.fadeAlpha(to: 0.32, duration: 1.8),
                                                           SKAction.fadeAlpha(to: 0.16, duration: 1.8)])))
        let motes = Particles.embers(area: CGSize(width: width, height: 20), color: next.accent, birthRate: 8, speed: -22)
        motes.position = CGPoint(x: 0, y: 160)
        addChild(motes)

        let panel = Art.panel(size: CGSize(width: width, height: 300), tint: next.accent)
        panel.position = CGPoint(x: 0, y: 40)
        addChild(panel)
        let heading = Ornament.heading("THE WAY DOWN OPENS", size: 20, color: Palette.bone, dividerWidth: 220,
                                       glow: next.accent, subtitle: next.tagline)
        heading.position = CGPoint(x: 0, y: 150)
        addChild(heading)

        let lines: [(String, String, UIColor)] = [
            ("REGION \(next.numeral)", next.name, next.accent),
            ("DEEPER FOES", "Tougher enemies, new horrors, and \(next.bossName) at the bottom.", Palette.blood),
            ("RICHER LOOT", "Elites and treasure drop weapons more often; the boss always drops two.", Rarity.legendary.color),
            ("A MOMENT'S REST", "Restore 35% of your HP before you go (now \(Int(hp.rounded(.up))) / \(Int(maxHP.rounded())))." , Palette.emberlight),
            ("THE PRICE", "Fall down there and you lose what you found below. Everything so far is safe.", Palette.mist),
        ]
        var y: CGFloat = 92
        for (title, text, color) in lines {
            let head = Labels.make(title, font: Fonts.title, size: 10, color: color, h: .left)
            head.position = CGPoint(x: -width / 2 + 20, y: y)
            addChild(head)
            let body = Labels.make(text, font: Fonts.body, size: 11.5, color: Palette.mist, h: .left, v: .top)
            body.numberOfLines = 0
            body.preferredMaxLayoutWidth = width - 40
            body.position = CGPoint(x: -width / 2 + 20, y: y - 9)
            addChild(body)
            y -= 46
        }

        descendButton.position = CGPoint(x: 0, y: -150)
        descendButton.emphasize()
        addChild(descendButton)
        returnButton.position = CGPoint(x: 0, y: -210)
        addChild(returnButton)

        alpha = 0
        run(SKAction.sequence([SKAction.fadeIn(withDuration: 0.4), SKAction.wait(forDuration: 0.4),
                               SKAction.run { [weak self] in self?.locked = false }]))
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// `point` is in the overlay's coordinate space.
    func handleTap(at point: CGPoint) {
        guard !locked else { return }
        let descend: Bool
        if descendButton.hitTest(point) {
            descendButton.pressFeedback(.descend)
            descend = true
        } else if returnButton.hitTest(point) {
            returnButton.pressFeedback()
            descend = false
        } else {
            return
        }
        locked = true
        let choose = onChoose
        run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.3), SKAction.run { choose(descend) }, SKAction.removeFromParent()]))
    }
}
