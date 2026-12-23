//
//  GuideOverlay.swift
//  Darkened Path — the in-game guide: basics, the lantern, floors and rooms,
//  boons, mastery and loot, plus the current build during an expedition.
//

import Foundation
import SpriteKit
import UIKit

struct GuideEntry {
    var icon: SKNode?
    let heading: String
    let text: String
    var color: UIColor = Palette.relic
}

struct GuidePage {
    let tab: String
    let title: String
    let subtitle: String
    let entries: [GuideEntry]
}

enum GuideContent {
    static func pages(build: RunState? = nil) -> [GuidePage] {
        var pages = [basics, lantern, floors, boons, loot]
        if let run = build { pages.append(contentsOf: buildPages(run)) }
        return pages
    }

    static let basicsIndex = 0
    static let floorsIndex = 2

    static var basics: GuidePage {
        GuidePage(tab: "BASICS", title: "HOW TO FIGHT", subtitle: "Movement is defence. Stillness is attack.", entries: [
            GuideEntry(heading: "MOVE", text: "Drag anywhere to move. The joystick appears under your finger and vanishes when you let go."),
            GuideEntry(heading: "STOP TO STRIKE", text: "The Vessel attacks on its own whenever you stand still. Moving cancels a swing. A teal ring marks a target in reach."),
            GuideEntry(heading: "READ THE TELEGRAPH", text: "Purple shapes on the floor are attacks about to land. Step out before they fill.", color: Palette.voidBright),
            GuideEntry(heading: "PERFECT DODGE", text: "Leaving a telegraph at the very last moment grants a burst of lantern energy.", color: Palette.emberlight),
            GuideEntry(heading: "EXPOSED FOES", text: "Foes ringed in a gold dashed circle take 35% more damage. Your Pulse exposes them for a few seconds."),
        ])
    }

    static var lantern: GuidePage {
        GuidePage(tab: "LANTERN", title: "THE LANTERN", subtitle: "Your light is your only weapon against the curse.", entries: [
            GuideEntry(heading: "ENERGY", text: "Hits, kills and perfect dodges fill the lantern dial in the bottom corner.", color: Palette.emberlight),
            GuideEntry(heading: "PULSE", text: "Tap the dial when it glows: a blast of light damages and exposes everything around you and clears projectiles.", color: Palette.emberlight),
            GuideEntry(heading: "LANTERN ART", text: "Every Pulse also unleashes your weapon's ultimate: Verdict of Ruin, Starfall, Harvest Moon or Thousand Cuts. Its name sits under the dial."),
            GuideEntry(heading: "PASSIVE PIPS", text: "The pips above the weapon medallion show your passive charge: Momentum, Resonance, Souls or a ready Shadowstep."),
            GuideEntry(heading: "WARD", text: "A ward blocks one hit completely. WARD appears beside your health while it holds.", color: Palette.emberlight),
        ])
    }

    static var floors: GuidePage {
        let rooms: [(RoomType, String)] = [
            (.battle, "Waves of foes. Take 1 boon afterwards."),
            (.elite, "Tougher, sturdier foes. Take 2 boons; 40% chance of a weapon."),
            (.treasure, "No fight. A relic or enhancement; 30% weapon chance; may hold a memory."),
            (.shrine, "No fight. One blessing, or stronger curses. May hold a memory."),
            (.rest, "No fight. Heal 40% of your HP, or kindle the lantern full."),
            (.boss, "The region's master. Always drops a weapon, two in the Ossuary."),
        ]
        var entries = [GuideEntry(heading: "SIX FLOORS PER REGION",
                                  text: "Choose one room per floor on the map. After the Grave Warden you may descend into Region II, the Drowned Ossuary, or return with your spoils.")]
        for (type, text) in rooms {
            entries.append(GuideEntry(icon: RoomStyle.icon(type), heading: type.label, text: text, color: RoomStyle.color(type)))
        }
        return GuidePage(tab: "FLOORS", title: "FLOORS & ROOMS", subtitle: "The way down goes one direction.", entries: entries)
    }

    static var boons: GuidePage {
        GuidePage(tab: "BOONS", title: "BOONS", subtitle: "Every choice shapes the Vessel for this expedition.", entries: [
            GuideEntry(heading: "BLESSING", text: "A pure benefit: speed, health, faster attacks.", color: Palette.color(for: .blessing)),
            GuideEntry(heading: "CURSE", text: "Great power at a price. Shrines offer them freely.", color: Palette.color(for: .curse)),
            GuideEntry(heading: "RELIC", text: "Changes the rules: chain sparks, healing kills, thorned wards.", color: Palette.color(for: .relic)),
            GuideEntry(heading: "WEAPON ENHANCEMENT", text: "Six per weapon, reshaping its passive and Lantern Art. Higher mastery unlocks more of them.",
                       color: Palette.color(for: .enhancement)),
            GuideEntry(heading: "NEW & REROLL", text: "Boons you have never taken are marked NEW. From Mastery III you may reroll one choice per expedition."),
        ])
    }

    static var loot: GuidePage {
        GuidePage(tab: "LOOT", title: "MASTERY & LOOT", subtitle: "What you carry out of the dark is yours to keep.", entries: [
            GuideEntry(heading: "MASTERY", text: "Kills with a weapon raise its mastery: II at 40, III at 120, IV at 250. Each level opens new enhancements."),
            GuideEntry(heading: "RARITY", text: "Common, Rare, Epic, Legendary: more damage and up to three affixes.", color: Rarity.legendary.color),
            GuideEntry(heading: "DROPS", text: "Bosses always drop a weapon, elites 40%, treasure 30%, with better odds in Region II. You decide at the end of the expedition, win or lose."),
            GuideEntry(heading: "EQUIP OR SALVAGE", text: "Equipping replaces the weapon of that type; the old one melts into Embers.", color: Rarity.rare.color),
            GuideEntry(heading: "EMBERS & THE SANCTUM", text: "Every expedition earns Embers, more the deeper you go. Spend them on permanent talents in the Sanctum, or temper weapons in the Armory.", color: Palette.relic),
        ])
    }

    static func buildPages(_ run: RunState) -> [GuidePage] {
        let weapon = run.weapon
        var entries = [
            GuideEntry(icon: WeaponGlyph.make(weapon, size: 26), heading: "PASSIVE · " + weapon.passiveName.uppercased(),
                       text: weapon.passiveText, color: Palette.emberlight),
            GuideEntry(heading: "LANTERN ART · " + weapon.ultimateName.uppercased(), text: weapon.ultimateText),
        ]
        if run.upgrades.isEmpty {
            entries.append(GuideEntry(heading: "NO BOONS YET", text: "Clear a room to choose your first boon.", color: Palette.mist))
        }
        var pages: [GuidePage] = []
        var boons = run.upgrades.map { upgrade -> GuideEntry in
            let color = Palette.color(for: upgrade.category)
            let icon = SKNode()
            icon.addChild(Shapes.node(Shapes.diamond(size: 9.5), fill: color.withAlphaComponent(0.25), stroke: color, lineWidth: 1.4))
            icon.addChild(Labels.make(upgrade.glyph, font: Fonts.title, size: 9, color: color))
            return GuideEntry(icon: icon, heading: upgrade.displayName.uppercased(), text: upgrade.summary, color: color)
        }
        // First page: weapon plus up to three boons; then five boons per page.
        let firstCount = min(3, boons.count)
        entries += boons.prefix(firstCount)
        boons.removeFirst(firstCount)
        let subtitle = "Floor \(Roman.numeral(run.roomNumber)) of \(Roman.numeral(run.totalRooms))  ·  \(run.upgrades.count) boons"
        pages.append(GuidePage(tab: "BUILD", title: "YOUR BUILD", subtitle: subtitle, entries: entries))
        var part = 2
        while !boons.isEmpty {
            let chunk = Array(boons.prefix(5))
            boons.removeFirst(chunk.count)
            pages.append(GuidePage(tab: "BUILD \(Roman.numeral(part))", title: "YOUR BUILD", subtitle: subtitle, entries: chunk))
            part += 1
        }
        return pages
    }
}

final class GuideOverlay: SKNode {
    private let size: CGSize
    private let pages: [GuidePage]
    private var index: Int
    private let onClose: () -> Void
    private var content: SKNode?
    private var tabs: [(node: SKNode, rect: CGRect)] = []
    private let prevButton: ButtonNode
    private let nextButton: ButtonNode
    private let closeButton: ButtonNode
    private var closing = false
    private let panelHeight: CGFloat
    private let panelWidth: CGFloat

    init(size: CGSize, pages: [GuidePage], start: Int = 0, onClose: @escaping () -> Void) {
        self.size = size
        self.pages = pages
        self.index = max(0, min(start, pages.count - 1))
        self.onClose = onClose
        panelWidth = min(size.width - 20, 370)
        panelHeight = min(size.height - 210, 560)
        prevButton = ButtonNode(title: "PREV", size: CGSize(width: 96, height: 40), accent: Palette.mist)
        nextButton = ButtonNode(title: "NEXT", size: CGSize(width: 96, height: 40), accent: Palette.mist)
        closeButton = ButtonNode(title: "CLOSE", size: CGSize(width: 120, height: 40), accent: Palette.emberlight)
        super.init()
        zPosition = 240

        let dim = SKShapeNode(rect: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
        dim.fillColor = UIColor(hex: 0x05050A, alpha: 0.9)
        dim.strokeColor = .clear
        addChild(dim)
        addChild(Art.vignette(size: CGSize(width: size.width * 1.1, height: size.height * 1.1), alpha: 0.9))

        let panel = Art.panel(size: CGSize(width: panelWidth, height: panelHeight), tint: Palette.relic)
        panel.position = CGPoint(x: 0, y: -6)
        addChild(panel)

        // Tabs above the panel
        let tabWidth = (panelWidth - 8) / CGFloat(pages.count)
        let tabY = panelHeight / 2 + 22
        for (i, page) in pages.enumerated() {
            let node = SKNode()
            node.position = CGPoint(x: -panelWidth / 2 + 4 + tabWidth * (CGFloat(i) + 0.5), y: tabY)
            let label = Labels.make(page.tab, font: Fonts.title, size: pages.count > 6 ? 7 : 8, color: Palette.mist)
            label.name = "label"
            node.addChild(label)
            let underline = SKShapeNode(rect: CGRect(x: -tabWidth / 2 + 6, y: -11, width: tabWidth - 12, height: 2), cornerRadius: 1)
            underline.fillColor = Palette.emberlight
            underline.strokeColor = .clear
            underline.name = "underline"
            node.addChild(underline)
            addChild(node)
            tabs.append((node, CGRect(x: node.position.x - tabWidth / 2, y: tabY - 18, width: tabWidth, height: 36)))
        }

        let buttonY = -panelHeight / 2 - 36
        prevButton.position = CGPoint(x: -panelWidth / 2 + 52, y: buttonY)
        nextButton.position = CGPoint(x: panelWidth / 2 - 52, y: buttonY)
        closeButton.position = CGPoint(x: 0, y: buttonY)
        addChild(prevButton)
        addChild(nextButton)
        addChild(closeButton)

        alpha = 0
        run(SKAction.fadeIn(withDuration: 0.22))
        showPage(animated: false)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func showPage(animated: Bool) {
        content?.removeFromParent()
        let page = pages[index]
        for (i, tab) in tabs.enumerated() {
            let active = i == index
            (tab.node.childNode(withName: "label") as? SKLabelNode)?.fontColor = active ? Palette.emberlight : Palette.mist
            tab.node.childNode(withName: "underline")?.isHidden = !active
        }
        prevButton.alpha = index > 0 ? 1 : 0.3
        nextButton.alpha = index < pages.count - 1 ? 1 : 0.3

        let node = SKNode()
        let top = panelHeight / 2 - 6
        let heading = Ornament.heading(page.title, size: 18, color: Palette.bone, dividerWidth: 180,
                                       glow: Palette.relic, subtitle: page.subtitle)
        heading.position = CGPoint(x: 0, y: top - 28)
        node.addChild(heading)

        let left = -panelWidth / 2 + 18
        let iconColumn: CGFloat = page.entries.contains { $0.icon != nil } ? 34 : 0
        let textWidth = panelWidth - 36 - iconColumn
        var y = top - 82
        let compact = page.entries.count > 6
        for entry in page.entries {
            let headingLabel = Labels.make(entry.heading, font: Fonts.title, size: compact ? 9.5 : 10.5, color: entry.color,
                                           h: .left, v: .top)
            headingLabel.position = CGPoint(x: left + iconColumn, y: y)
            node.addChild(headingLabel)
            let body = Labels.make(entry.text, font: Fonts.body, size: compact ? 10.5 : 11.5, color: Palette.mist, h: .left, v: .top)
            body.numberOfLines = 0
            body.preferredMaxLayoutWidth = textWidth
            body.lineBreakMode = .byWordWrapping
            let headingHeight = max(headingLabel.frame.height, compact ? 11 : 13)
            body.position = CGPoint(x: left + iconColumn, y: y - headingHeight - 3)
            node.addChild(body)
            if let icon = entry.icon {
                icon.position = CGPoint(x: left + 12, y: y - 12)
                node.addChild(icon)
            }
            let bodyHeight = max(body.frame.height, 14)
            y -= headingHeight + 3 + bodyHeight + (compact ? 9 : 13)
        }

        addChild(node)
        content = node
        if animated {
            node.alpha = 0
            node.run(SKAction.fadeIn(withDuration: 0.18))
        }
    }

    /// `point` is in the overlay's coordinate space.
    func handleTap(at point: CGPoint) {
        guard !closing else { return }
        if closeButton.hitTest(point) {
            closeButton.pressFeedback()
            close()
            return
        }
        if prevButton.hitTest(point), index > 0 {
            prevButton.pressFeedback()
            index -= 1
            showPage(animated: true)
            return
        }
        if nextButton.hitTest(point), index < pages.count - 1 {
            nextButton.pressFeedback(.uiPage)
            index += 1
            showPage(animated: true)
            return
        }
        if let hit = tabs.firstIndex(where: { $0.rect.contains(point) }), hit != index {
            AudioManager.shared.play(.uiPage)
            index = hit
            showPage(animated: true)
        }
    }

    private func close() {
        closing = true
        let done = onClose
        run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.18), SKAction.run { done() }, SKAction.removeFromParent()]))
    }
}
