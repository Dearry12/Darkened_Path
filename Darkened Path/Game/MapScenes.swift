//
//  MapScenes.swift
//  Darkened Path — branching dungeon map (GDD §8.1) and the non-combat rooms
//  (Treasure, Shrine, Rest).
//

import Foundation
import SpriteKit
import UIKit

enum RoomStyle {
    static func color(_ type: RoomType) -> UIColor {
        switch type {
        case .battle: return Palette.bone
        case .elite: return Palette.voidBright
        case .treasure: return Palette.relic
        case .shrine: return Palette.emberlight
        case .rest: return UIColor(hex: 0xE8875A)
        case .boss: return Palette.blood
        }
    }

    /// Small vector icon for a room type, centred on the origin (~24 pt).
    static func icon(_ type: RoomType) -> SKNode {
        let node = SKNode()
        let color = color(type)
        switch type {
        case .battle:
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -8, y: -8))
            path.addLine(to: CGPoint(x: 8, y: 8))
            path.move(to: CGPoint(x: 8, y: -8))
            path.addLine(to: CGPoint(x: -8, y: 8))
            let swords = Shapes.node(path, fill: .clear, stroke: color, lineWidth: 2.5)
            swords.lineCap = .round
            node.addChild(swords)
        case .elite:
            node.addChild(Shapes.node(Shapes.diamond(size: 9), fill: color.withAlphaComponent(0.85)))
            let eye = Shapes.circle(2.5, fill: Palette.obsidian)
            node.addChild(eye)
        case .treasure:
            let chest = SKShapeNode(rect: CGRect(x: -9, y: -7, width: 18, height: 12), cornerRadius: 2)
            chest.fillColor = color.withAlphaComponent(0.3)
            chest.strokeColor = color
            chest.lineWidth = 1.8
            node.addChild(chest)
            let lid = CGMutablePath()
            lid.move(to: CGPoint(x: -9, y: 0))
            lid.addLine(to: CGPoint(x: 9, y: 0))
            node.addChild(Shapes.node(lid, fill: .clear, stroke: color, lineWidth: 1.5))
            let lock = Shapes.circle(1.8, fill: color)
            node.addChild(lock)
        case .shrine:
            let flame = CGMutablePath()
            flame.move(to: CGPoint(x: 0, y: 10))
            flame.addQuadCurve(to: CGPoint(x: 0, y: -6), control: CGPoint(x: 10, y: -2))
            flame.addQuadCurve(to: CGPoint(x: 0, y: 10), control: CGPoint(x: -10, y: -2))
            node.addChild(Shapes.node(flame, fill: color.withAlphaComponent(0.35), stroke: color, lineWidth: 1.8))
            let base = SKShapeNode(rect: CGRect(x: -7, y: -10, width: 14, height: 3))
            base.fillColor = color
            base.strokeColor = .clear
            node.addChild(base)
        case .rest:
            let fire = CGMutablePath()
            fire.move(to: CGPoint(x: 0, y: 8))
            fire.addQuadCurve(to: CGPoint(x: 0, y: -4), control: CGPoint(x: 8, y: 0))
            fire.addQuadCurve(to: CGPoint(x: 0, y: 8), control: CGPoint(x: -8, y: 0))
            node.addChild(Shapes.node(fire, fill: color.withAlphaComponent(0.5), stroke: color, lineWidth: 1.5))
            let logs = CGMutablePath()
            logs.move(to: CGPoint(x: -9, y: -9))
            logs.addLine(to: CGPoint(x: 9, y: -4))
            logs.move(to: CGPoint(x: 9, y: -9))
            logs.addLine(to: CGPoint(x: -9, y: -4))
            node.addChild(Shapes.node(logs, fill: .clear, stroke: UIColor(hex: 0x8A6A52), lineWidth: 2.5))
        case .boss:
            let crown = CGMutablePath()
            crown.move(to: CGPoint(x: -10, y: -7))
            crown.addLine(to: CGPoint(x: -10, y: 5))
            crown.addLine(to: CGPoint(x: -5, y: 0))
            crown.addLine(to: CGPoint(x: 0, y: 8))
            crown.addLine(to: CGPoint(x: 5, y: 0))
            crown.addLine(to: CGPoint(x: 10, y: 5))
            crown.addLine(to: CGPoint(x: 10, y: -7))
            crown.closeSubpath()
            node.addChild(Shapes.node(crown, fill: color.withAlphaComponent(0.4), stroke: color, lineWidth: 1.8))
        }
        return node
    }
}

// MARK: - Map

final class DungeonMapScene: MenuBaseScene {
    private var expedition: RunState
    private var didSetUp = false
    private var nodePositions: [Int: CGPoint] = [:]
    private var selectedID: Int?
    private let infoPanel = SKNode()
    private let infoTitle = Labels.make("", font: Fonts.title, size: 17, color: Palette.bone)
    private let infoHint = Labels.make("", font: Fonts.body, size: 12, color: Palette.mist)
    private let infoName = Labels.make("", font: Fonts.serifItalic, size: 14, color: Palette.mist)
    private let infoFloor = Labels.make("", font: Fonts.title, size: 9, color: Palette.relic)
    private let infoReward = Labels.make("", font: Fonts.body, size: 11, color: Palette.relic)
    private let infoFoes = Labels.make("", font: Fonts.body, size: 10.5, color: Palette.mist)
    private let helpNode = SKNode()
    private var boonsRect = CGRect.zero
    private var guide: GuideOverlay?
    private var infoFrame: SKSpriteNode?
    private var enterButton: ButtonNode?
    private let selectionRing = SKShapeNode()
    private let selectionGlow = Art.glow(radius: 46, color: Palette.emberlight, alpha: 0.4)
    private var leaving = false

    private static let nodeDiameter: CGFloat = 50

    init(size: CGSize, expedition: RunState) {
        self.expedition = expedition
        super.init(size: size)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMove(to view: SKView) {
        guard !didSetUp else { return }
        didSetUp = true
        AudioManager.shared.playMusic(expedition.region.explorationMusic)
        let topY = safeTop(view)
        let bottomY = safeBottom(view)
        addChild(Backdrop(size: size, accent: expedition.region == .catacombs ? Palette.emberlight : expedition.region.accent,
                          embers: true))

        // Header
        let cleared = expedition.roomNumber
        let heading = Ornament.heading("FLOOR \(Roman.numeral(cleared)) CLEARED", size: 17, color: Palette.bone, dividerWidth: 230,
                                       glow: Palette.emberlight,
                                       subtitle: "Region \(expedition.region.numeral) · \(expedition.region.name) · choose floor \(Roman.numeral(cleared + 1))")
        heading.position = CGPoint(x: 0, y: topY - 30)
        addChild(heading)
        Ornament.enter(heading, delay: 0.05)
        let status = Labels.make(
            "HP \(Int(expedition.hp.rounded(.up))) / \(Int(expedition.maxHP.rounded()))    LANTERN \(Int(expedition.energy))%    SLAIN \(expedition.kills)",
            font: Fonts.title, size: 9.5, color: Palette.mist)
        status.position = CGPoint(x: 0, y: topY - 84)
        addChild(status)

        // Help medallion: opens the guide on the floors page, with the current build.
        helpNode.position = CGPoint(x: size.width / 2 - 30, y: topY - 24)
        helpNode.addChild(Art.medallion(diameter: 36, tint: Palette.relic))
        helpNode.addChild(Labels.make("?", font: Fonts.heavy, size: 17, color: Palette.bone))
        addChild(helpNode)
        let floorCaption = Labels.make("FLOOR", font: Fonts.title, size: 7, color: UIColor(hex: 0x6C6A84))
        floorCaption.position = CGPoint(x: -size.width / 2 + 24, y: topY - 106)
        addChild(floorCaption)

        // Map area: entrance at the top, the boss at the bottom (descending).
        let mapTop = topY - 122
        let mapBottom = bottomY + 280
        let width = min(size.width - 100, 290)
        let layers = expedition.map.layerCount
        for layer in 0..<layers {
            let nodes = expedition.map.layer(layer)
            let y = layers > 1 ? mapTop - CGFloat(layer) * (mapTop - mapBottom) / CGFloat(layers - 1) : mapTop
            for node in nodes {
                let x = (CGFloat(node.slot) + 0.5) / CGFloat(nodes.count) * width - width / 2
                nodePositions[node.id] = CGPoint(x: x, y: y)
            }
            // Depth numeral in the margin
            let numeral = Labels.make(Roman.numeral(layer + 1), font: Fonts.title, size: 11,
                                      color: layer == expedition.currentNode.layer ? Palette.relic : UIColor(hex: 0x4A4E66))
            numeral.position = CGPoint(x: -size.width / 2 + 24, y: y)
            addChild(numeral)
        }

        drawLinks()
        drawNodes()
        drawBoons(at: bottomY + 216)
        buildInfoPanel(bottomY: bottomY)

        selectionGlow.isHidden = true
        addChild(selectionGlow)
        selectionRing.path = Shapes.dashedCircle(radius: DungeonMapScene.nodeDiameter / 2 + 8, dash: 6, gap: 4)
        selectionRing.strokeColor = Palette.emberlight
        selectionRing.lineWidth = 2
        selectionRing.isHidden = true
        selectionRing.run(SKAction.repeatForever(SKAction.rotate(byAngle: CGFloat.pi, duration: 2.4)))
        addChild(selectionRing)

        if let first = expedition.nextChoices.first { selectNode(first.id) }
    }

    private func drawLinks() {
        let path = expedition.path
        let available = Set(expedition.currentNode.next)
        for node in expedition.map.nodes {
            guard let from = nodePositions[node.id] else { continue }
            for nextID in node.next {
                guard let to = nodePositions[nextID] else { continue }
                let line = CGMutablePath()
                line.move(to: from)
                line.addLine(to: to)
                let travelled = path.firstIndex(of: node.id).map { $0 + 1 < path.count && path[$0 + 1] == nextID } ?? false
                let open = node.id == expedition.currentNodeID && available.contains(nextID)
                if travelled {
                    let glow = Shapes.node(line, fill: .clear, stroke: Palette.relic.withAlphaComponent(0.25), lineWidth: 9)
                    glow.blendMode = .add
                    addChild(glow)
                    addChild(Shapes.node(line, fill: .clear, stroke: Palette.relic, lineWidth: 2.5))
                } else if open {
                    let dashed = line.copy(dashingWithPhase: 0, lengths: [6, 6])
                    let glow = Shapes.node(line, fill: .clear, stroke: Palette.emberlight.withAlphaComponent(0.18), lineWidth: 8)
                    glow.blendMode = .add
                    addChild(glow)
                    let dash = Shapes.node(dashed, fill: .clear, stroke: Palette.emberlight, lineWidth: 2)
                    dash.run(SKAction.repeatForever(SKAction.sequence([SKAction.fadeAlpha(to: 0.5, duration: 0.8),
                                                                       SKAction.fadeAlpha(to: 1, duration: 0.8)])))
                    addChild(dash)
                } else {
                    let dotted = line.copy(dashingWithPhase: 0, lengths: [2, 7])
                    addChild(Shapes.node(dotted, fill: .clear, stroke: UIColor(hex: 0x4A4E66, alpha: 0.8), lineWidth: 1.5))
                }
            }
        }
    }

    private func drawNodes() {
        let visited = Set(expedition.path)
        let available = Set(expedition.currentNode.next)
        let currentLayer = expedition.currentNode.layer
        let d = DungeonMapScene.nodeDiameter
        for node in expedition.map.nodes {
            guard let point = nodePositions[node.id] else { continue }
            let color = RoomStyle.color(node.type)
            let container = SKNode()
            container.position = point
            let isCurrent = node.id == expedition.currentNodeID
            let isOpen = available.contains(node.id)
            if isCurrent || isOpen || node.type == .boss {
                let glow = Art.glow(radius: d * (node.type == .boss ? 1.1 : 0.9), color: color, alpha: isOpen ? 0.35 : 0.25)
                container.addChild(glow)
                glow.run(SKAction.repeatForever(SKAction.sequence([SKAction.fadeAlpha(to: 0.5, duration: 1.1),
                                                                   SKAction.fadeAlpha(to: 0.2, duration: 1.1)])))
            }
            let medal = Art.medallion(diameter: node.type == .boss ? d * 1.2 : d, tint: color)
            container.addChild(medal)
            let icon = RoomStyle.icon(node.type)
            if node.type == .boss { icon.setScale(1.2) }
            container.addChild(icon)
            let label = Labels.make(node.type.label, font: Fonts.title, size: 8.5, color: color)
            label.position = CGPoint(x: 0, y: -d / 2 - (node.type == .boss ? 16 : 11))
            container.addChild(label)

            if isCurrent {
                let lantern = Art.glow(radius: 22, color: Palette.relic, alpha: 0.9)
                lantern.position = CGPoint(x: d / 2 + 4, y: d / 2 - 4)
                container.addChild(lantern)
                let core = Shapes.circle(3.5, fill: Palette.emberlight, stroke: Palette.relic, lineWidth: 1.5)
                core.position = lantern.position
                container.addChild(core)
            } else if visited.contains(node.id) {
                container.alpha = 0.5
            } else if isOpen {
                let breathe = SKAction.sequence([SKAction.scale(to: 1.07, duration: 0.8), SKAction.scale(to: 1, duration: 0.8)])
                breathe.timingMode = .easeInEaseOut
                container.run(SKAction.repeatForever(breathe))
            } else if node.layer <= currentLayer {
                container.alpha = 0.18
            } else {
                container.alpha = 0.4
            }
            addChild(container)
            Ornament.enter(container, delay: 0.1 + 0.06 * Double(node.layer), rise: 8)
        }
    }

    private func drawBoons(at y: CGFloat) {
        let upgrades = expedition.upgrades
        guard !upgrades.isEmpty else { return }
        // Long builds sit closer together instead of running off the screen.
        let spacing = min(26, (size.width - 60) / CGFloat(max(1, upgrades.count)))
        let span = CGFloat(upgrades.count) * spacing
        boonsRect = CGRect(x: -span / 2 - 10, y: y - 18, width: span + 20, height: 36)
        let startX = -CGFloat(upgrades.count - 1) * spacing / 2
        for (index, upgrade) in upgrades.enumerated() {
            let color = Palette.color(for: upgrade.category)
            let icon = SKNode()
            icon.position = CGPoint(x: startX + CGFloat(index) * spacing, y: y)
            icon.setScale(min(1, spacing / 24))
            icon.addChild(Art.glow(radius: 15, color: color, alpha: 0.3))
            icon.addChild(Shapes.node(Shapes.diamond(size: 10), fill: color.withAlphaComponent(0.25), stroke: color, lineWidth: 1.4))
            icon.addChild(Labels.make(upgrade.glyph, font: Fonts.title, size: 9, color: color))
            addChild(icon)
        }
    }

    private func buildInfoPanel(bottomY: CGFloat) {
        let width = min(size.width - 28, 360)
        infoPanel.position = CGPoint(x: 0, y: bottomY + 104)
        let frame = Art.panel(size: CGSize(width: width, height: 188), tint: Palette.emberlight)
        infoPanel.addChild(frame)
        infoFrame = frame
        infoFloor.position = CGPoint(x: 0, y: 74)
        infoPanel.addChild(infoFloor)
        infoTitle.position = CGPoint(x: 0, y: 56)
        infoPanel.addChild(infoTitle)
        infoName.position = CGPoint(x: 0, y: 36)
        infoPanel.addChild(infoName)
        infoHint.position = CGPoint(x: 0, y: 16)
        infoPanel.addChild(infoHint)
        infoReward.position = CGPoint(x: 0, y: -2)
        infoPanel.addChild(infoReward)
        infoFoes.position = CGPoint(x: 0, y: -19)
        infoPanel.addChild(infoFoes)
        let button = ButtonNode(title: "ENTER", size: CGSize(width: 190, height: 44), accent: Palette.emberlight)
        button.position = CGPoint(x: 0, y: -58)
        button.emphasize()
        infoPanel.addChild(button)
        enterButton = button
        addChild(infoPanel)
        Ornament.enter(infoPanel, delay: 0.35, rise: 16)
    }

    private func selectNode(_ id: Int) {
        selectedID = id
        let node = expedition.map.node(id)
        let color = RoomStyle.color(node.type)
        infoTitle.text = node.type.label
        infoTitle.fontColor = color
        infoFrame?.color = color
        infoName.text = node.encounter?.name ?? ""
        infoHint.text = node.type == .boss ? expedition.region.bossName + "." : node.type.hint
        infoFloor.text = "FLOOR \(Roman.numeral(node.layer + 1)) OF \(Roman.numeral(expedition.totalRooms))"
        infoReward.text = node.type.rewardText
        infoReward.fontColor = color
        if let encounter = node.encounter {
            var counts: [(EnemyKind, Int)] = []
            for kind in encounter.waves.flatMap({ $0 }) {
                if let i = counts.firstIndex(where: { $0.0 == kind }) { counts[i].1 += 1 } else { counts.append((kind, 1)) }
            }
            let foes = counts.map { "\($0.0.displayName) ×\($0.1)" }.joined(separator: "  ·  ")
            let waves = encounter.waves.count
            infoFoes.text = "\(waves) wave\(waves == 1 ? "" : "s"):  " + foes
        } else {
            infoFoes.text = "No foes. A moment to breathe."
        }
        if let point = nodePositions[id] {
            selectionRing.position = point
            selectionRing.strokeColor = color
            selectionRing.isHidden = false
            selectionGlow.position = point
            selectionGlow.color = color
            selectionGlow.isHidden = false
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !leaving, let touch = touches.first else { return }
        let point = touch.location(in: self)
        if let guide = guide {
            guide.handleTap(at: touch.location(in: guide))
            return
        }
        if (point - helpNode.position).length < 26 || boonsRect.contains(point) {
            AudioManager.shared.play(.uiOpen)
            let pages = GuideContent.pages(build: expedition)
            let start = boonsRect.contains(point) ? pages.count - GuideContent.buildPages(expedition).count : GuideContent.floorsIndex
            let overlay = GuideOverlay(size: size, pages: pages, start: start) { [weak self] in self?.guide = nil }
            addChild(overlay)
            guide = overlay
            return
        }

        if let button = enterButton, button.hitTest(touch.location(in: infoPanel)), let id = selectedID {
            button.pressFeedback(.mapSelect)
            enter(id)
            return
        }
        let available = expedition.currentNode.next
        for id in available {
            guard let position = nodePositions[id] else { continue }
            if (point - position).length <= DungeonMapScene.nodeDiameter / 2 + 16 {
                if selectedID == id {
                    enter(id)
                } else {
                    AudioManager.shared.play(.ui)
                    selectNode(id)
                }
                return
            }
        }
    }

    private func enter(_ id: Int) {
        guard expedition.travel(to: id), let view = view else { return }
        leaving = true
        AudioManager.shared.play(.mapSelect)
        let next: SKScene = expedition.currentNode.type.isCombat
            ? CombatScene(size: size, expedition: expedition)
            : RoomEventScene(size: size, expedition: expedition)
        view.presentScene(next, transition: SKTransition.fade(withDuration: 0.6))
    }
}

// MARK: - Treasure / Shrine / Rest

final class RoomEventScene: MenuBaseScene {
    private var expedition: RunState
    private var didSetUp = false
    private var overlay: RewardOverlay?
    private var fragmentOverlay: FragmentOverlay?
    private var lootOverlay: LootOverlay?
    private var heading: SKNode?
    private var picksRemaining = 0
    private var pendingLoot: [WeaponItem] = []

    init(size: CGSize, expedition: RunState) {
        self.expedition = expedition
        super.init(size: size)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var roomText: (title: String, flavor: String, prompt: String, subtitle: String) {
        switch expedition.currentNode.type {
        case .treasure:
            return ("A SEALED RELIQUARY", "Something old still hums inside.", "CLAIM A RELIC", "Only one will answer your lantern.")
        case .shrine:
            return ("SHRINE OF THE FIRST FLAME", "Kneel, and be changed.", "ACCEPT A GIFT", "Every gift here has a price.")
        case .rest:
            return ("A QUIET ALCOVE", "For a moment, nothing hunts you.", "REST", "Tend to yourself, or to the flame.")
        case .battle, .elite, .boss:
            return ("", "", "CHOOSE A BOON", "")
        }
    }

    override func didMove(to view: SKView) {
        guard !didSetUp else { return }
        didSetUp = true
        let type = expedition.currentNode.type
        let color = RoomStyle.color(type)
        addChild(Backdrop(size: size, accent: color))

        let shrine = SKNode()
        shrine.position = CGPoint(x: 0, y: size.height * 0.06)
        let halo = Art.glow(radius: 150, color: color, alpha: 0.3)
        halo.run(SKAction.repeatForever(SKAction.sequence([SKAction.fadeAlpha(to: 0.42, duration: 1.6),
                                                           SKAction.fadeAlpha(to: 0.22, duration: 1.6)])))
        shrine.addChild(halo)
        let ring = Art.dial(diameter: 190, tint: color)
        ring.alpha = 0.55
        ring.run(SKAction.repeatForever(SKAction.rotate(byAngle: CGFloat.pi * 2, duration: 30)))
        shrine.addChild(ring)
        let medal = Art.medallion(diameter: 130, tint: color)
        shrine.addChild(medal)
        let icon = RoomStyle.icon(type)
        icon.setScale(4)
        shrine.addChild(icon)
        let motes = Particles.embers(area: CGSize(width: 120, height: 10), color: color, birthRate: 8, speed: 30)
        motes.position = CGPoint(x: 0, y: -60)
        motes.advanceSimulationTime(2)
        shrine.addChild(motes)
        addChild(shrine)
        Ornament.enter(shrine, delay: 0.1, rise: 12)

        let text = roomText
        let heading = Ornament.heading(text.title, size: 20, color: color, dividerWidth: 230, glow: color, subtitle: text.flavor)
        heading.position = CGPoint(x: 0, y: size.height * 0.31)
        addChild(heading)
        Ornament.enter(heading, delay: 0.25)
        self.heading = heading

        picksRemaining = expedition.rewardPicks
        pendingLoot = expedition.rollLoot()
        let fragment = expedition.searchForFragment()
        run(SKAction.sequence([SKAction.wait(forDuration: 1.1),
                               SKAction.run { [weak self] in self?.reveal(fragment) }]))
    }

    private func reveal(_ fragment: MemoryFragment?) {
        guard let fragment = fragment else {
            presentChoices()
            return
        }
        let overlay = FragmentOverlay(size: size, fragment: fragment) { [weak self] in
            self?.fragmentOverlay = nil
            self?.presentChoices()
        }
        addChild(overlay)
        fragmentOverlay = overlay
        AudioManager.shared.play(.fragment)
    }

    private func presentChoices() {
        // The room title steps aside so it never collides with the overlay's own heading.
        if let heading = heading {
            heading.removeAllActions()
            heading.run(SKAction.fadeOut(withDuration: 0.2))
        }
        if !pendingLoot.isEmpty {
            let items = pendingLoot
            pendingLoot = []
            let save = SaveManager.shared.load()
            let overlay = LootOverlay(size: size, items: items, mode: .preview,
                                      equippedFor: { save.equipped($0) },
                                      isKnown: { save.isUnlocked($0) }) { [weak self] in
                self?.lootOverlay = nil
                self?.presentChoices()
            }
            addChild(overlay)
            lootOverlay = overlay
            return
        }
        guard picksRemaining > 0 else {
            returnToMap()
            return
        }
        let text = roomText
        let options = expedition.rollRewards()
        let canReroll = expedition.rerollsRemaining > 0
            && options.contains { if case .upgrade = $0 { return true } else { return false } }
        let overlay = RewardOverlay(size: size, options: options, hp: expedition.hp, maxHP: expedition.maxHP,
                                    title: text.prompt, subtitle: text.subtitle, dimAlpha: 0.6,
                                    onReroll: canReroll ? { [weak self] in self?.reroll() } : nil) { [weak self] option in
            self?.choose(option)
        }
        addChild(overlay)
        self.overlay = overlay
    }

    private func reroll() {
        overlay = nil
        _ = expedition.useReroll()
        presentChoices()
    }

    private func choose(_ option: RewardOption) {
        overlay = nil
        expedition.choose(option)
        picksRemaining -= 1
        presentChoices()
    }

    private func returnToMap() {
        guard let view = view else { return }
        view.presentScene(DungeonMapScene(size: size, expedition: expedition),
                          transition: SKTransition.fade(withDuration: 0.5))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        if let fragmentOverlay = fragmentOverlay {
            fragmentOverlay.handleTap()
        } else if let lootOverlay = lootOverlay {
            lootOverlay.handleTap(at: touch.location(in: lootOverlay))
        } else if let overlay = overlay {
            overlay.handleTap(at: touch.location(in: overlay))
        }
    }
}

extension RoomType {
    /// What the room pays out, shown on the map before entering.
    var rewardText: String {
        switch self {
        case .battle: return "Reward: 1 boon"
        case .elite: return "Reward: 2 boons  ·  40% weapon drop"
        case .treasure: return "Reward: relic or enhancement  ·  30% weapon  ·  memory?"
        case .shrine: return "Reward: blessing or curse  ·  memory?"
        case .rest: return "Reward: heal 40% HP or a full lantern"
        case .boss: return "Reward: guaranteed weapon  ·  a memory"
        }
    }
}
