//
//  MenuScenes.swift
//  Darkened Path — title screen, prepare expedition, expedition result,
//  and save persistence
//

import Foundation
import SpriteKit
import UIKit

// MARK: - Persistence

/// UserDefaults-backed save for the prototype (GDD §15.3). The data model and
/// its rules live in the core (`SaveData`); this type only stores bytes.
final class SaveManager {
    static let shared = SaveManager()

    private let key = "darkenedpath.save.v1"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> SaveData {
        guard let data = defaults.data(forKey: key),
              let save = try? JSONDecoder().decode(SaveData.self, from: data) else {
            return SaveData()
        }
        return save
    }

    func save(_ save: SaveData) {
        guard let data = try? JSONEncoder().encode(save) else { return }
        defaults.set(data, forKey: key)
    }
}

func formatDuration(_ seconds: Double) -> String {
    let total = Int(seconds.rounded())
    return String(format: "%d:%02d", total / 60, total % 60)
}

/// Shared scene setup for menu screens.
class MenuBaseScene: SKScene {
    override init(size: CGSize) {
        super.init(size: size)
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        scaleMode = .resizeFill
        backgroundColor = UIColor(hex: 0x0A0A10)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func safeTop(_ view: SKView) -> CGFloat { size.height / 2 - max(view.safeAreaInsets.top, 12) }
    func safeBottom(_ view: SKView) -> CGFloat { -size.height / 2 + max(view.safeAreaInsets.bottom, 12) }
}

// MARK: - Title

final class MenuScene: MenuBaseScene {
    private var didSetUp = false
    private var memoriesButton: ButtonNode?
    private var descendButton: ButtonNode?
    private var memoriesPanel: SKNode?
    private var guideButton: ButtonNode?
    private var guide: GuideOverlay?
    private var sanctumButton: ButtonNode?
    private var menuVessel: PlayerNode?
    private var menuClock: TimeInterval = 0

    override func didMove(to view: SKView) {
        guard !didSetUp else { return }
        didSetUp = true
        AudioManager.shared.playMusic(.catacombs)
        let save = SaveManager.shared.load()
        let h = size.height
        let top = safeTop(view)
        let bottom = safeBottom(view)

        addChild(Backdrop(size: size, accent: Palette.emberlight))

        // ── Title ───────────────────────────────────────────────
        let titleNode = SKNode()
        titleNode.position = CGPoint(x: 0, y: top - h * 0.13)
        let halo = Art.glow(radius: 190, color: Palette.void, alpha: 0.32)
        halo.yScale = 0.5
        titleNode.addChild(halo)
        let darkened = Labels.make("DARKENED", font: Fonts.logo, size: 46, color: Palette.bone)
        darkened.position = CGPoint(x: 0, y: 22)
        titleNode.addChild(darkened)
        let path = Labels.make("PATH", font: Fonts.logo, size: 26, color: Palette.relic)
        path.position = CGPoint(x: 0, y: -14)
        titleNode.addChild(path)
        for side in [-1.0, 1.0] {
            let wing = Art.divider(width: 96, tint: Palette.relic, alpha: 0.8)
            wing.position = CGPoint(x: CGFloat(side) * 100, y: -14)
            titleNode.addChild(wing)
        }
        let tagline = Labels.make("The deeper you descend, the less you remember.", font: Fonts.serifItalic,
                                  size: 15, color: Palette.mist)
        tagline.position = CGPoint(x: 0, y: -48)
        titleNode.addChild(tagline)
        addChild(titleNode)
        Ornament.enter(titleNode, delay: 0.15, rise: 20)

        // ── Actions, stacked up from the bottom so nothing ever overlaps ──
        var stats = "\(save.expeditions) EXPEDITIONS  ·  \(save.victories) VICTOR\(save.victories == 1 ? "Y" : "IES")"
        if save.deepestRegion > 0 { stats += "  ·  REGION \(Roman.numeral(save.deepestRegion + 1)) REACHED" }
        if let best = save.bestClearTime { stats += "  ·  BEST \(formatDuration(best))" }
        let statsLabel = Labels.make(stats, font: Fonts.display, size: 10.5, color: UIColor(hex: 0x7C7A96))
        statsLabel.position = CGPoint(x: 0, y: bottom + 14)
        addChild(statsLabel)

        let guideButton = ButtonNode(title: save.expeditions == 0 ? "HOW TO PLAY  ·  START HERE" : "HOW TO PLAY",
                                     size: CGSize(width: 200, height: 34), accent: Palette.mist,
                                     style: save.expeditions == 0 ? .secondary : .ghost)
        guideButton.position = CGPoint(x: 0, y: bottom + 46)
        if save.expeditions == 0 { guideButton.setBadge(true) }
        addChild(guideButton)
        self.guideButton = guideButton

        let half = min(150, (size.width - 52) / 2)
        let affordable = Talent.allCases.contains { talent in
            talent.cost(fromRank: save.talents.rank(talent)).map { $0 <= save.embers } ?? false
        }
        let sanctum = ButtonNode(title: "SANCTUM", size: CGSize(width: half, height: 54), accent: Palette.relic,
                                 subtitle: "\(save.embers) Embers")
        sanctum.position = CGPoint(x: -half / 2 - 6, y: bottom + 98)
        sanctum.setBadge(affordable)
        addChild(sanctum)
        sanctumButton = sanctum
        let memories = ButtonNode(title: "MEMORIES", size: CGSize(width: half, height: 54), accent: Palette.relic,
                                  subtitle: "\(save.unlockedFragments) of \(MemoryFragment.all.count) found")
        memories.position = CGPoint(x: half / 2 + 6, y: bottom + 98)
        addChild(memories)
        memoriesButton = memories

        let descend = ButtonNode(title: "DESCEND", size: CGSize(width: half * 2 + 12, height: 62), accent: Palette.emberlight)
        descend.position = CGPoint(x: 0, y: bottom + 170)
        descend.emphasize()
        addChild(descend)
        descendButton = descend

        Ornament.enter(descend, delay: 0.55, rise: 18)
        Ornament.enter(sanctum, delay: 0.68, rise: 14)
        Ornament.enter(memories, delay: 0.74, rise: 14)
        Ornament.enter(guideButton, delay: 0.84, rise: 10)
        Ornament.enter(statsLabel, delay: 0.92, rise: 6)

        // ── The Vessel, centred in the space between title and actions ──
        let titleBottom = titleNode.position.y - 64
        let actionsTop = descend.position.y + 40
        let figure = SKNode()
        figure.position = CGPoint(x: 0, y: (titleBottom + actionsTop) / 2 - 70)
        let pool = Art.glow(radius: 160, color: Palette.emberlight, alpha: 0.22)
        pool.position = CGPoint(x: 0, y: 70)
        figure.addChild(pool)
        pool.run(SKAction.repeatForever(SKAction.sequence([SKAction.fadeAlpha(to: 0.32, duration: 2.4),
                                                           SKAction.fadeAlpha(to: 0.18, duration: 2.4)])))
        let vessel = PlayerNode(weapon: WeaponDef.named(save.lastWeapon) ?? .oathbreaker, armed: false)
        let available = actionsTop - titleBottom - 30
        vessel.setScale(max(1.6, min(2.6, available / 72)))
        vessel.position = CGPoint(x: 0, y: 14 * vessel.xScale)
        figure.addChild(vessel)
        menuVessel = vessel
        let sparks = Particles.embers(area: CGSize(width: 60, height: 8), color: Palette.emberlight, birthRate: 5, speed: 22)
        sparks.position = CGPoint(x: 0, y: 60)
        sparks.particleLifetime = 3
        sparks.advanceSimulationTime(3)
        figure.addChild(sparks)
        addChild(figure)
        Ornament.enter(figure, delay: 0.35, rise: 10)
    }

    /// Keeps the title Vessel breathing, its cloak stirring and its lantern alive.
    override func update(_ currentTime: TimeInterval) {
        guard let vessel = menuVessel else { return }
        let dt = menuClock == 0 ? 0 : min(0.1, currentTime - menuClock)
        menuClock = currentTime
        var idle = PlayerState(position: .zero, hp: 1, maxHP: 1)
        idle.facing = 0.3
        vessel.update(state: idle, energyFraction: 0.55 + 0.25 * sin(currentTime * 0.8), dt: dt, time: currentTime)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let point = touch.location(in: self)

        if let guide = guide {
            guide.handleTap(at: touch.location(in: guide))
            return
        }
        if let button = guideButton, button.hitTest(point) {
            button.pressFeedback()
            let overlay = GuideOverlay(size: size, pages: GuideContent.pages()) { [weak self] in self?.guide = nil }
            addChild(overlay)
            guide = overlay
            return
        }
        if let panel = memoriesPanel {
            memoriesPanel = nil
            panel.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.2), SKAction.removeFromParent()]))
            return
        }
        if let sanctum = sanctumButton, sanctum.hitTest(point) {
            sanctum.pressFeedback()
            view?.presentScene(SanctumScene(size: size), transition: SKTransition.fade(withDuration: 0.5))
            return
        }
        if let memories = memoriesButton, memories.hitTest(point) {
            memories.pressFeedback()
            showMemories()
            return
        }
        if let descend = descendButton, descend.hitTest(point) {
            descend.pressFeedback()
            guard let view = view else { return }
            view.presentScene(PrepareScene(size: size), transition: SKTransition.fade(withDuration: 0.5))
        }
    }

    private func showMemories() {
        let save = SaveManager.shared.load()
        let panel = SKNode()
        panel.zPosition = 200
        let dim = SKShapeNode(rect: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
        dim.fillColor = UIColor(hex: 0x05050A, alpha: 0.9)
        dim.strokeColor = .clear
        panel.addChild(dim)

        let rowHeight: CGFloat = 66
        let count = CGFloat(MemoryFragment.all.count)
        let listTop = rowHeight * count / 2
        let heading = Ornament.heading("MEMORY FRAGMENTS", size: 21, color: Palette.relic, dividerWidth: 220,
                                       glow: Palette.relic)
        heading.position = CGPoint(x: 0, y: listTop + 44)
        panel.addChild(heading)

        let width = min(size.width - 28, 360)
        for (index, fragment) in MemoryFragment.all.enumerated() {
            let y = listTop - rowHeight / 2 - CGFloat(index) * rowHeight
            let unlocked = index < save.unlockedFragments
            let row = SKNode()
            row.position = CGPoint(x: 0, y: y)
            row.addChild(Art.panel(size: CGSize(width: width, height: rowHeight - 6),
                                   tint: unlocked ? Palette.relic : Palette.slate, alpha: unlocked ? 1 : 0.7))
            let header = Labels.make(unlocked ? "\(Roman.numeral(fragment.number)) · \(fragment.title.uppercased())"
                                              : "\(Roman.numeral(fragment.number)) · ???",
                                     font: Fonts.title, size: 11, color: unlocked ? Palette.bone : Palette.mist, h: .left)
            header.position = CGPoint(x: -width / 2 + 16, y: 14)
            row.addChild(header)
            let quote = Labels.make(unlocked ? "\u{201C}\(fragment.quote)\u{201D}" : "Still lost somewhere in the dark.",
                                    font: Fonts.serifItalic, size: 11, color: Palette.mist, h: .left, v: .top)
            quote.numberOfLines = 0
            quote.preferredMaxLayoutWidth = width - 32
            quote.position = CGPoint(x: -width / 2 + 16, y: 4)
            row.addChild(quote)
            panel.addChild(row)
            Ornament.enter(row, delay: 0.04 * Double(index), rise: 8)
        }

        let close = Labels.make("TAP ANYWHERE TO CLOSE", font: Fonts.title, size: 9, color: Palette.mist)
        close.position = CGPoint(x: 0, y: -listTop - 24)
        panel.addChild(close)
        panel.alpha = 0
        addChild(panel)
        panel.run(SKAction.fadeIn(withDuration: 0.25))
        memoriesPanel = panel
    }
}

// MARK: - Result

final class ResultScene: MenuBaseScene {
    private let summary: ExpeditionSummary
    private var didSetUp = false
    private var againButton: ButtonNode?
    private var menuButton: ButtonNode?
    private var lootOverlay: LootOverlay?

    init(size: CGSize, summary: ExpeditionSummary) {
        self.summary = summary
        super.init(size: size)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        guard !didSetUp else { return }
        didSetUp = true
        let victory = summary.victory
        let top = safeTop(view)
        let bottom = safeBottom(view)
        AudioManager.shared.playMusic(nil)
        if victory { AudioManager.shared.play(.victory) }
        if summary.record.embersEarned > 0 {
            run(SKAction.sequence([SKAction.wait(forDuration: victory ? 1.4 : 0.8),
                                   SKAction.run { AudioManager.shared.play(.embers) }]))
        }

        let accent = victory ? Palette.relic : Palette.voidBright
        addChild(Backdrop(size: size, accent: victory ? Palette.relic : Palette.void))

        let deep = summary.region != .catacombs
        let title: String
        let subtitle: String
        if victory {
            title = deep ? "THE MATRIARCH SINKS" : "THE WARDEN FALLS"
            subtitle = deep ? "The drowned choir is silent. The lantern burns brighter." : "Something in the lantern remembers."
        } else if deep {
            title = "THE DEPTHS CLAIM YOU"
            subtitle = "The Warden still lies broken above. What you found below is lost."
        } else {
            title = "THE DARKNESS CLAIMS YOU"
            subtitle = "You wake again, a little emptier."
        }
        let heading = Ornament.heading(title, size: title.count > 18 ? 21 : 25, color: accent, dividerWidth: 240, glow: accent,
                                       subtitle: subtitle)
        heading.position = CGPoint(x: 0, y: top - 60)
        addChild(heading)
        Ornament.enter(heading, delay: 0.15, rise: 18)

        // Stats panel
        let width = min(size.width - 32, 350)
        let stats: [(String, String)] = [
            ("WEAPON", summary.weapon.name.uppercased()),
            ("REACHED", "REGION \(summary.region.numeral) · FLOOR \(Roman.numeral(summary.roomsReached))"),
            ("HOLLOWED SLAIN", "\(summary.kills)"),
            ("TIME", formatDuration(summary.time)),
        ] + (victory && summary.bestTime != nil ? [("BEST CLEAR", formatDuration(summary.bestTime ?? 0))] : [])
        let rowHeight: CGFloat = 26
        let statsHeight = CGFloat(stats.count) * rowHeight + 24
        let statsPanel = SKNode()
        statsPanel.position = CGPoint(x: 0, y: top - 130 - statsHeight / 2)
        statsPanel.addChild(Art.panel(size: CGSize(width: width, height: statsHeight), tint: accent))
        for (index, stat) in stats.enumerated() {
            let y = statsHeight / 2 - 12 - rowHeight / 2 - CGFloat(index) * rowHeight
            let key = Labels.make(stat.0, font: Fonts.title, size: 10, color: Palette.mist, h: .left)
            key.position = CGPoint(x: -width / 2 + 20, y: y)
            statsPanel.addChild(key)
            let value = Labels.make(stat.1, font: Fonts.title, size: 13, color: Palette.bone, h: .right)
            value.position = CGPoint(x: width / 2 - 20, y: y)
            statsPanel.addChild(value)
        }
        addChild(statsPanel)
        Ornament.enter(statsPanel, delay: 0.35)
        var y = statsPanel.position.y - statsHeight / 2 - 26

        // Permanent progress (GDD §7.2)
        let record = summary.record
        var progress: [(String, UIColor)] = []
        if record.embersEarned > 0 {
            progress.append(("+\(record.embersEarned) EMBERS  ·  SPEND THEM IN THE SANCTUM", Palette.relic))
        }
        if record.masteryAfter > record.masteryBefore {
            progress.append(("\(summary.weapon.name.uppercased()) MASTERY \(WeaponMastery.numeral(record.masteryAfter))", Palette.emberlight))
            progress.append((WeaponMastery.unlock(level: record.masteryAfter, weapon: summary.weapon), Palette.mist))
        } else if let next = WeaponMastery.nextThreshold(forKills: record.weaponKillsAfter) {
            progress.append(("MASTERY \(WeaponMastery.numeral(record.masteryAfter))  ·  \(record.weaponKillsAfter) / \(next)", Palette.mist))
        }
        for weapon in record.newlyUnlockedWeapons {
            progress.append(("NEW WEAPON  ·  \(weapon.name.uppercased())", Palette.relic))
        }
        var delay = 0.55
        for (text, color) in progress {
            let label = Labels.make(text, font: Fonts.title, size: 11, color: color, v: .top)
            label.numberOfLines = 0
            label.preferredMaxLayoutWidth = size.width - 48
            label.position = CGPoint(x: 0, y: y + 8)
            addChild(label)
            Ornament.enter(label, delay: delay, rise: 8)
            delay += 0.1
            y -= 24
        }

        if !summary.upgrades.isEmpty {
            let gems = SKNode()
            let spacing: CGFloat = 26
            let startX = -CGFloat(summary.upgrades.count - 1) * spacing / 2
            for (index, upgrade) in summary.upgrades.enumerated() {
                let color = Palette.color(for: upgrade.category)
                let gem = SKNode()
                gem.position = CGPoint(x: startX + CGFloat(index) * spacing, y: 0)
                gem.addChild(Art.glow(radius: 15, color: color, alpha: 0.3))
                gem.addChild(Shapes.node(Shapes.diamond(size: 10), fill: color.withAlphaComponent(0.25), stroke: color, lineWidth: 1.4))
                gem.addChild(Labels.make(upgrade.glyph, font: Fonts.title, size: 9, color: color))
                gems.addChild(gem)
            }
            gems.position = CGPoint(x: 0, y: y - 12)
            addChild(gems)
            Ornament.enter(gems, delay: delay, rise: 8)
            y -= 46
        }

        if !summary.fragments.isEmpty {
            let header = Labels.make("MEMORIES RECOVERED", font: Fonts.title, size: 10, color: Palette.relic)
            header.position = CGPoint(x: 0, y: y)
            addChild(header)
            y -= 22
            for fragment in summary.fragments {
                let line = Labels.make("\(Roman.numeral(fragment.number)) · \(fragment.title)",
                                       font: Fonts.serifItalic, size: 15, color: Palette.bone)
                line.position = CGPoint(x: 0, y: y)
                addChild(line)
                Ornament.enter(line, delay: delay + 0.1, rise: 6)
                y -= 22
            }
        }

        let again = ButtonNode(title: "DESCEND AGAIN", size: CGSize(width: 236, height: 54), accent: Palette.emberlight)
        again.position = CGPoint(x: 0, y: bottom + 112)
        again.emphasize()
        addChild(again)
        againButton = again
        Ornament.enter(again, delay: 0.9)
        let menu = ButtonNode(title: "RETURN TO TITLE", size: CGSize(width: 236, height: 44), accent: Palette.mist, style: .ghost)
        menu.position = CGPoint(x: 0, y: bottom + 50)
        addChild(menu)
        menuButton = menu
        Ornament.enter(menu, delay: 1.0)

        if !summary.spoils.isEmpty {
            run(SKAction.sequence([SKAction.wait(forDuration: 1.3),
                                   SKAction.run { [weak self] in self?.presentSpoils() }]))
        }
    }

    /// Weapons found this expedition: equip (replacing that family's weapon) or salvage.
    private func presentSpoils() {
        let overlay = LootOverlay(size: size, items: summary.spoils, mode: .decide,
                                  equippedFor: { weapon in SaveManager.shared.load().equipped(weapon) },
                                  isKnown: { _ in true },
                                  onDecide: { item, equip in
                                      var save = SaveManager.shared.load()
                                      if equip { _ = save.equip(item) } else { _ = save.salvage(item) }
                                      SaveManager.shared.save(save)
                                  }) { [weak self] in
            self?.lootOverlay = nil
        }
        addChild(overlay)
        lootOverlay = overlay
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let view = view else { return }
        if let overlay = lootOverlay {
            overlay.handleTap(at: touch.location(in: overlay))
            return
        }
        let point = touch.location(in: self)
        if let again = againButton, again.hitTest(point) {
            again.pressFeedback()
            view.presentScene(PrepareScene(size: size), transition: SKTransition.fade(withDuration: 0.6))
        } else if let menu = menuButton, menu.hitTest(point) {
            menu.pressFeedback()
            view.presentScene(MenuScene(size: size), transition: SKTransition.fade(withDuration: 0.6))
        }
    }
}

// MARK: - Armory / Prepare Expedition (GDD §4.2 step 1)

/// The Armory: every weapon can be inspected, sealed or not — its passive,
/// its Lantern Art, its mastery enhancements and the item currently carried.
final class PrepareScene: MenuBaseScene {
    private var save = SaveData()
    private var didSetUp = false
    private var selected: WeaponDef = .oathbreaker
    private var tabs: [(weapon: WeaponDef, node: SKNode, ring: SKSpriteNode)] = []
    private var detail: SKNode?
    private var beginButton: ButtonNode?
    private var backButton: ButtonNode?
    private var temperButton: ButtonNode?
    private var embersLabel: SKLabelNode?
    private var panelTop: CGFloat = 0
    private var panelBottom: CGFloat = 0
    private var showEnhancements = false
    private var tabRects: [CGRect] = []

    override func didMove(to view: SKView) {
        guard !didSetUp else { return }
        didSetUp = true
        save = SaveManager.shared.load()
        AudioManager.shared.playMusic(.catacombs)
        if let last = WeaponDef.named(save.lastWeapon), save.isUnlocked(last) { selected = last }

        let top = safeTop(view)
        let bottom = safeBottom(view)
        addChild(Backdrop(size: size, accent: Palette.relic))

        let heading = Ornament.heading("THE ARMORY", size: 22, color: Palette.bone, dividerWidth: 200,
                                       glow: Palette.relic, subtitle: "Choose the weapon you carry into the dark.")
        heading.position = CGPoint(x: 0, y: top - 44)
        addChild(heading)
        Ornament.enter(heading, delay: 0.1)

        let embers = Labels.make("", font: Fonts.title, size: 11, color: Palette.relic, h: .right)
        embers.position = CGPoint(x: size.width / 2 - 16, y: top - 12)
        addChild(embers)
        embersLabel = embers

        // Weapon tabs
        let spacing = min(84, (size.width - 40) / 4)
        for (index, weapon) in WeaponDef.all.enumerated() {
            let node = SKNode()
            node.position = CGPoint(x: (CGFloat(index) - 1.5) * spacing, y: top - 118)
            let unlocked = save.isUnlocked(weapon)
            let ring = Art.glow(radius: 40, color: save.equipped(weapon).rarity.color, alpha: 0)
            node.addChild(ring)
            node.addChild(Art.medallion(diameter: 58, tint: unlocked ? Palette.relic : Palette.slate))
            let glyph = WeaponGlyph.make(weapon, size: 40)
            glyph.alpha = unlocked ? 1 : 0.35
            node.addChild(glyph)
            let label = Labels.make(unlocked ? weapon.name.uppercased() : "SEALED", font: Fonts.title, size: 7.5,
                                    color: unlocked ? Palette.mist : Palette.voidBright)
            label.position = CGPoint(x: 0, y: -40)
            node.addChild(label)
            addChild(node)
            Ornament.enter(node, delay: 0.2 + 0.06 * Double(index), rise: 10)
            tabs.append((weapon, node, ring))
        }

        panelTop = top - 172
        panelBottom = bottom + 146

        let begin = ButtonNode(title: "BEGIN DESCENT", size: CGSize(width: 236, height: 52), accent: Palette.emberlight)
        begin.position = CGPoint(x: 0, y: bottom + 104)
        begin.emphasize()
        addChild(begin)
        beginButton = begin
        Ornament.enter(begin, delay: 0.5)
        let back = ButtonNode(title: "BACK", size: CGSize(width: 236, height: 42), accent: Palette.mist, style: .ghost)
        back.position = CGPoint(x: 0, y: bottom + 48)
        addChild(back)
        backButton = back
        Ornament.enter(back, delay: 0.6)
        refresh(animated: false)
    }

    // MARK: Detail

    private func refresh(animated: Bool) {
        embersLabel?.text = "EMBERS  \(save.embers)"
        for tab in tabs {
            let isSelected = tab.weapon == selected
            tab.ring.removeAllActions()
            tab.ring.alpha = isSelected ? 0.45 : 0
            tab.node.setScale(isSelected ? 1.1 : 0.92)
            if isSelected {
                tab.ring.run(SKAction.repeatForever(SKAction.sequence([SKAction.fadeAlpha(to: 0.6, duration: 1.2),
                                                                       SKAction.fadeAlpha(to: 0.3, duration: 1.2)])))
            }
        }
        let unlocked = save.isUnlocked(selected)
        beginButton?.setTitle(unlocked ? "BEGIN DESCENT" : "SEALED")
        beginButton?.alpha = unlocked ? 1 : 0.4

        detail?.removeFromParent()
        let node = buildDetail(selected)
        addChild(node)
        detail = node
        if animated {
            node.alpha = 0
            node.run(SKAction.fadeIn(withDuration: 0.2))
        } else {
            Ornament.enter(node, delay: 0.3, rise: 16)
        }
    }

    private func buildDetail(_ weapon: WeaponDef) -> SKNode {
        let node = SKNode()
        let width = min(size.width - 24, 366)
        let height = panelTop - panelBottom
        let left = -width / 2 + 16
        let textWidth = width - 32
        let unlocked = save.isUnlocked(weapon)
        let item = save.equipped(weapon)

        let panel = Art.panel(size: CGSize(width: width, height: height), tint: unlocked ? item.rarity.color : Palette.slate)
        panel.position = CGPoint(x: 0, y: (panelTop + panelBottom) / 2)
        node.addChild(panel)

        var y = panelTop - 22
        func add(_ text: String, font: String, size: CGFloat, color: UIColor, wrap: Bool = false, gap: CGFloat) {
            let label = Labels.make(text, font: font, size: size, color: color, h: .left, v: .top)
            if wrap {
                label.numberOfLines = 0
                label.preferredMaxLayoutWidth = textWidth
                label.lineBreakMode = .byWordWrapping
            }
            label.position = CGPoint(x: left, y: y + size * 0.55)
            node.addChild(label)
            y -= label.frame.height + gap
        }

        add(weapon.name.uppercased(), font: Fonts.title, size: 18, color: Palette.bone, gap: 2)
        add(weapon.identity, font: Fonts.serifItalic, size: 13, color: Palette.relic, gap: 6)
        let speed = String(format: "%.2fs", weapon.cooldown + weapon.windup)
        add("DMG \(Int(weapon.damage))   ·   SPEED \(speed)   ·   REACH \(Int(weapon.reach))",
            font: Fonts.title, size: 9.5, color: Palette.mist, gap: 8)

        // Section tabs
        let level = save.masteryLevel(for: weapon)
        let enhancements = UpgradeID.allCases.filter { $0.weaponID == weapon.id }
            .sorted { $0.masteryRequired < $1.masteryRequired }
        let openCount = unlocked ? enhancements.filter { level >= $0.masteryRequired }.count : 0
        tabRects = []
        let tabTitles = ["OVERVIEW", "ENHANCEMENTS \(openCount)/\(enhancements.count)"]
        let tabWidth = (width - 32) / 2
        for (i, title) in tabTitles.enumerated() {
            let active = (i == 1) == showEnhancements
            let x = -width / 2 + 16 + tabWidth * (CGFloat(i) + 0.5)
            let back = SKShapeNode(rect: CGRect(x: -tabWidth / 2 + 2, y: -13, width: tabWidth - 4, height: 26), cornerRadius: 4)
            back.fillColor = active ? Palette.emberlight.withAlphaComponent(0.16) : UIColor.black.withAlphaComponent(0.35)
            back.strokeColor = active ? Palette.emberlight : Palette.slate
            back.lineWidth = 1
            back.position = CGPoint(x: x, y: y - 6)
            node.addChild(back)
            let label = Labels.make(title, font: Fonts.title, size: 9, color: active ? Palette.emberlight : Palette.mist)
            label.position = back.position
            node.addChild(label)
            tabRects.append(CGRect(x: x - tabWidth / 2, y: y - 22, width: tabWidth, height: 32))
        }
        y -= 34

        temperButton = nil
        if showEnhancements {
            add("MASTERY \(WeaponMastery.numeral(level))  ·  \(save.kills(with: weapon)) KILLS",
                font: Fonts.title, size: 10, color: Palette.voidBright, gap: 6)
            for upgrade in enhancements {
                let open = unlocked && level >= upgrade.masteryRequired
                let tag = upgrade.masteryRequired == 1 ? "FROM THE START" : "MASTERY \(WeaponMastery.numeral(upgrade.masteryRequired))"
                add("\(open ? "◆" : "◇")  \(upgrade.displayName.uppercased())   ·   \(open ? "IN BOON POOL" : tag)",
                    font: Fonts.title, size: 9.5, color: open ? Palette.color(for: .enhancement) : UIColor(hex: 0x77758F), gap: 2)
                add(upgrade.summary, font: Fonts.body, size: 10.5, color: open ? Palette.mist : UIColor(hex: 0x6A6880),
                    wrap: true, gap: 7)
            }
            return node
        }

        add("PASSIVE  ·  " + weapon.passiveName.uppercased(), font: Fonts.title, size: 10, color: Palette.emberlight, gap: 3)
        add(weapon.passiveText, font: Fonts.body, size: 11.5, color: Palette.mist, wrap: true, gap: 9)
        add("LANTERN ART  ·  " + weapon.ultimateName.uppercased(), font: Fonts.title, size: 10, color: Palette.relic, gap: 3)
        add(weapon.ultimateText, font: Fonts.body, size: 11.5, color: Palette.mist, wrap: true, gap: 9)

        // The carried item.
        if unlocked {
            let stars = String(repeating: "★", count: item.temper) + String(repeating: "☆", count: Tuning.Loot.maxTemper - item.temper)
            add("CARRIED  ·  \(item.rarity.label)   \(stars)", font: Fonts.title, size: 9.5, color: item.rarity.color, gap: 2)
            add(item.name, font: Fonts.title, size: 14, color: Palette.bone, gap: 3)
            var lines = ["+\(Int(((item.power - 1) * 100).rounded()))% damage" +
                         (item.temper > 0 ? ", +\(item.temper * 6)% from temper" : "")]
            lines += item.affixes.map { $0.text }
            add(lines.joined(separator: "  ·  "), font: Fonts.body, size: 10.5, color: Palette.mist, wrap: true, gap: 6)

            let button = ButtonNode(title: item.temperCost.map { "TEMPER  ·  \($0) EMBERS" } ?? "FULLY TEMPERED",
                                    size: CGSize(width: 200, height: 36), accent: Palette.relic)
            button.position = CGPoint(x: 0, y: max(panelBottom + 26, y - 18))
            let affordable = item.temperCost.map { save.embers >= $0 } ?? false
            button.alpha = affordable ? 1 : 0.45
            node.addChild(button)
            temperButton = button
        } else {
            add("SEALED", font: Fonts.title, size: 11, color: Palette.voidBright, gap: 3)
            add(SaveData.unlockHint(for: weapon), font: Fonts.serifItalic, size: 13, color: Palette.mist, wrap: true, gap: 4)
        }
        return node
    }

    // MARK: Input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let view = view else { return }
        let point = touch.location(in: self)
        if let begin = beginButton, begin.hitTest(point), save.isUnlocked(selected) {
            begin.pressFeedback()
            let expedition = save.makeRun(seed: UInt64.random(in: UInt64.min...UInt64.max), weapon: selected)
            view.presentScene(CombatScene(size: size, expedition: expedition), transition: SKTransition.fade(withDuration: 0.7))
            return
        }
        if let back = backButton, back.hitTest(point) {
            back.pressFeedback()
            view.presentScene(MenuScene(size: size), transition: SKTransition.fade(withDuration: 0.5))
            return
        }
        if let temper = temperButton, let detail = detail, temper.hitTest(convert(point, to: detail)) {
            if save.temper(selected) {
                temper.pressFeedback(.temper)
                SaveManager.shared.save(save)
                refresh(animated: true)
            }
            return
        }
        if let detail = detail {
            let local = convert(point, to: detail)
            if let hit = tabRects.firstIndex(where: { $0.contains(local) }), (hit == 1) != showEnhancements {
                AudioManager.shared.play(.uiPage)
                showEnhancements = hit == 1
                refresh(animated: true)
                return
            }
        }
        for tab in tabs where (point - tab.node.position).length < 36 {
            AudioManager.shared.play(.equip)
            selected = tab.weapon
            refresh(animated: true)
            return
        }
    }
}

// MARK: - The Sanctum (permanent talents)

final class SanctumScene: MenuBaseScene {
    private var save = SaveData()
    private var didSetUp = false
    private var rows: [(talent: Talent, node: SKNode, button: ButtonNode)] = []
    private var embersLabel: SKLabelNode?
    private var backButton: ButtonNode?
    private var listNode = SKNode()
    private var top: CGFloat = 0

    override func didMove(to view: SKView) {
        guard !didSetUp else { return }
        didSetUp = true
        save = SaveManager.shared.load()
        top = safeTop(view)
        let bottom = safeBottom(view)
        addChild(Backdrop(size: size, accent: Palette.relic))

        let heading = Ornament.heading("THE SANCTUM", size: 22, color: Palette.bone, dividerWidth: 200,
                                       glow: Palette.relic, subtitle: "What the lantern remembers, it keeps.")
        heading.position = CGPoint(x: 0, y: top - 44)
        addChild(heading)
        Ornament.enter(heading, delay: 0.05)

        let embers = Labels.make("", font: Fonts.title, size: 13, color: Palette.relic)
        embers.position = CGPoint(x: 0, y: top - 96)
        addChild(embers)
        embersLabel = embers

        addChild(listNode)
        let back = ButtonNode(title: "BACK", size: CGSize(width: 236, height: 44), accent: Palette.mist, style: .ghost)
        back.position = CGPoint(x: 0, y: bottom + 42)
        addChild(back)
        backButton = back
        rebuild(animated: true)
    }

    private func rebuild(animated: Bool) {
        listNode.removeAllChildren()
        rows.removeAll()
        embersLabel?.text = "EMBERS  \(save.embers)"
        let width = min(size.width - 20, 370)
        let rowHeight: CGFloat = 58
        let firstY = top - 134
        for (index, talent) in Talent.allCases.enumerated() {
            let rank = save.talents.rank(talent)
            let cost = talent.cost(fromRank: rank)
            let affordable = cost.map { save.embers >= $0 } ?? false
            let node = SKNode()
            node.position = CGPoint(x: 0, y: firstY - CGFloat(index) * (rowHeight + 4))
            let tint = rank > 0 ? Palette.relic : Palette.slate
            node.addChild(Art.panel(size: CGSize(width: width, height: rowHeight), tint: tint, alpha: rank > 0 ? 1 : 0.85))

            let medal = SKNode()
            medal.position = CGPoint(x: -width / 2 + 30, y: 0)
            medal.addChild(Art.glow(radius: 24, color: Palette.relic, alpha: rank > 0 ? 0.35 : 0.08))
            medal.addChild(Art.medallion(diameter: 38, tint: tint))
            medal.addChild(Labels.make(talent.glyph, font: Fonts.heavy, size: 15, color: rank > 0 ? Palette.relic : Palette.mist))
            node.addChild(medal)

            let name = Labels.make(talent.name.uppercased(), font: Fonts.title, size: 11.5, color: Palette.bone, h: .left)
            name.position = CGPoint(x: -width / 2 + 58, y: 12)
            node.addChild(name)
            for pip in 0..<talent.maxRank {
                let lit = pip < rank
                let p = Shapes.node(Shapes.diamond(size: 3.6), fill: lit ? Palette.relic : UIColor.black.withAlphaComponent(0.6),
                                    stroke: Palette.relic.withAlphaComponent(0.7), lineWidth: 1)
                p.position = CGPoint(x: -width / 2 + 62 + name.frame.width + 8 + CGFloat(pip) * 10, y: 12)
                node.addChild(p)
            }
            let shown = cost == nil ? rank : rank + 1
            let prefix = cost == nil ? "" : (rank == 0 ? "" : "Next: ")
            let text = Labels.make(prefix + talent.text(rank: shown), font: Fonts.body, size: 10.5, color: Palette.mist, h: .left, v: .top)
            text.numberOfLines = 2
            text.preferredMaxLayoutWidth = width - 58 - 106
            text.position = CGPoint(x: -width / 2 + 58, y: 3)
            node.addChild(text)

            let button = ButtonNode(title: cost.map { "\($0) EMBERS" } ?? "MAXED",
                                    size: CGSize(width: 96, height: 34), accent: affordable ? Palette.relic : Palette.mist)
            button.position = CGPoint(x: width / 2 - 56, y: 0)
            button.alpha = cost == nil ? 0.5 : (affordable ? 1 : 0.55)
            if affordable { button.emphasize() }
            node.addChild(button)
            listNode.addChild(node)
            if animated { Ornament.enter(node, delay: 0.1 + 0.04 * Double(index), rise: 8) }
            rows.append((talent, node, button))
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first, let view = view else { return }
        let point = touch.location(in: self)
        if let back = backButton, back.hitTest(point) {
            back.pressFeedback()
            view.presentScene(MenuScene(size: size), transition: SKTransition.fade(withDuration: 0.5))
            return
        }
        for row in rows {
            let local = touch.location(in: row.node)
            guard row.button.hitTest(local) else { continue }
            if save.buy(row.talent) {
                row.button.pressFeedback(.talentBuy)
                SaveManager.shared.save(save)
                rebuild(animated: false)
                if let node = rows.first(where: { $0.talent == row.talent })?.node {
                    node.run(SKAction.sequence([SKAction.scale(to: 1.04, duration: 0.08), SKAction.scale(to: 1, duration: 0.15)]))
                }
            } else {
                AudioManager.shared.play(.uiDeny)
                row.node.run(SKAction.sequence([SKAction.moveBy(x: -5, y: 0, duration: 0.04),
                                                SKAction.moveBy(x: 10, y: 0, duration: 0.06),
                                                SKAction.moveBy(x: -5, y: 0, duration: 0.04)]))
            }
            return
        }
    }
}
