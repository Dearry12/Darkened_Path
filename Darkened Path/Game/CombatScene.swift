//
//  CombatScene.swift
//  Darkened Path
//
//  Presentation only: collects touch input, advances the headless
//  CombatSimulation at a fixed 60 Hz step, mirrors its state into nodes and
//  turns its events into VFX, text and haptics.
//

import Foundation
import SpriteKit
import UIKit

final class CombatScene: SKScene {
    private enum Mode {
        case playing
        case paused
        case reward
        case transitioning
    }

    // Model
    private var expedition: RunState
    private var sim: CombatSimulation
    private var mode: Mode = .playing

    // Layers (drawn in insertion order; the view does not ignore sibling order)
    private let world = SKNode()
    private let floorLayer = SKNode()
    /// Cracks, ripples and light on the floor, under telegraphs and fighters.
    private let decalLayer = SKNode()
    private let hazardLayer = SKNode()
    private let entityLayer = SKNode()
    private let fxLayer = SKNode()
    /// Embers, mist and dripping water. Kept apart from `fxLayer`, which is emptied between rooms.
    private let ambientLayer = SKNode()
    private let effects: Effects
    private var hud: HUDNode?
    private let joystick = JoystickNode()

    // Nodes mirrored from the simulation
    private let playerNode: PlayerNode
    private let lanternLight = Art.glow(radius: 150, color: Palette.emberlight, alpha: 0.2)
    private let lanternWarmth = Art.glow(radius: 70, color: Palette.relic, alpha: 0.16)
    private let targetMarker = SKShapeNode()
    private var markerTargetID: Int?
    private var enemyNodes: [Int: EnemyNode] = [:]
    private var projectileNodes: [Int: ProjectileNode] = [:]
    private var hazardNodes: [Int: HazardNode] = [:]
    private var resolvedHazards = Set<Int>()
    private var trails: [Int: SKEmitterNode] = [:]
    /// Who fired each projectile; the simulation only says that one was fired.
    private var projectileOwners: [Int: EnemyKind] = [:]
    private var lastShooter: EnemyKind?
    private var wakeTimer = 0.0

    // Input
    private var moveTouch: UITouch?
    private var moveOrigin = CGPoint.zero
    private var moveVector = Vec2.zero
    private var pulseQueued = false

    // Timing & feel
    private var lastTime: TimeInterval?
    private var accumulator = 0.0
    private var clock: TimeInterval = 0
    private var shakeRemaining = 0.0
    private var shakeStrength: CGFloat = 0
    private var worldScale: CGFloat = 1
    /// Brief camera push on heavy blows.
    private var zoom = Spring(stiffness: 260, damping: 19)
    private var worldBase = CGPoint.zero
    private var didSetUp = false

    private var rewardOverlay: RewardOverlay?
    private var picksRemaining = 0
    private var fragmentOverlay: FragmentOverlay?
    private var pauseOverlay: PauseOverlay?
    private var lootOverlay: LootOverlay?
    private var guide: GuideOverlay?
    private var descendOverlay: DescendOverlay?

    // Attack range indicator: the swing (or aim) arc, the engage ring, the Shadowstep ring.
    private let rangeNode = SKNode()
    private let rangeArc = SKShapeNode()
    private let rangeEdge = SKShapeNode()
    private let rangeRing = SKShapeNode()
    private let stepRing = SKShapeNode()
    private var rangeKey = ""
    private var stepRadius: CGFloat = 0
    private var ultimateAura: SKNode?

    private let hapticLight = UIImpactFeedbackGenerator(style: .light)
    private let hapticMedium = UIImpactFeedbackGenerator(style: .medium)
    private let hapticHeavy = UIImpactFeedbackGenerator(style: .heavy)

    private var hitStop = 0.0
    private var activeBanner: SKNode?
    private var wasPulseReady = false
    private var dustTimer = 0.0
    private var stepToggle = false
    private var heartbeatTimer = 0.0
    private var region: Region { expedition.region }
    private var tutorial: TutorialGuide?
    private var arenaTopY: CGFloat = 0

    private static let fixedStep = 1.0 / 60.0
    private static let maxStepsPerFrame = 6
    private static let joystickRadius: CGFloat = 46
    private static let joystickDeadZone: CGFloat = 6
    private static let wallThickness: CGFloat = 14

    init(size: CGSize, expedition: RunState) {
        var state = expedition
        let combat = state.makeCombat()
        self.expedition = state
        self.sim = combat
        self.playerNode = PlayerNode(weapon: state.weapon)
        self.effects = Effects(front: fxLayer, ground: decalLayer)
        super.init(size: size)
        effects.isFlooded = state.region != .catacombs
        Effects.preload(weapon: state.weapon.kind)
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        scaleMode = .resizeFill
        backgroundColor = Palette.obsidian
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Setup

    override func didMove(to view: SKView) {
        guard !didSetUp else { return }
        didSetUp = true
        view.isMultipleTouchEnabled = true
        let insets = view.safeAreaInsets

        layoutWorld(insets: insets)
        addChild(world)
        world.addChild(floorLayer)
        world.addChild(decalLayer)
        world.addChild(hazardLayer)
        world.addChild(entityLayer)
        world.addChild(fxLayer)
        world.addChild(ambientLayer)
        // Explicit layer depths. Entities get a small y-sort offset (±0.3), so
        // each layer needs its own band or anything in the upper half of the
        // arena would sink below the floor.
        floorLayer.zPosition = 0
        decalLayer.zPosition = 2.5
        hazardLayer.zPosition = 10
        entityLayer.zPosition = 20
        fxLayer.zPosition = 30
        ambientLayer.zPosition = 85
        buildArena()

        floorLayer.addChild(lanternLight)
        floorLayer.addChild(lanternWarmth)
        buildRangeIndicator()
        targetMarker.lineWidth = 1.5
        targetMarker.fillColor = .clear
        targetMarker.isHidden = true
        floorLayer.addChild(targetMarker)
        entityLayer.addChild(playerNode)

        let region = expedition.region
        let hud = HUDNode(size: size, insets: insets, weapon: expedition.weapon,
                          bossName: region.bossName, accent: region.accent)
        addChild(hud)
        self.hud = hud
        addChild(joystick)

        // Screen-space vignette between the world and the HUD.
        let screenVignette = Art.vignette(size: CGSize(width: size.width * 1.05, height: size.height * 1.05), alpha: 0.85)
        screenVignette.zPosition = 80
        addChild(screenVignette)

        hapticLight.prepare()
        hapticMedium.prepare()
        beginRoom()
    }

    private func layoutWorld(insets: UIEdgeInsets) {
        let wall = CombatScene.wallThickness
        let worldWidth = CGFloat(sim.arena.width) + wall * 2
        let worldHeight = CGFloat(sim.arena.height) + wall * 2
        let top = max(insets.top, 12) + 78
        let bottom = max(insets.bottom, 12) + 104
        let availableWidth = size.width - 12
        let availableHeight = size.height - top - bottom
        let scale = max(0.4, min(availableWidth / worldWidth, availableHeight / worldHeight))
        world.setScale(scale)
        worldScale = scale
        worldBase = CGPoint(x: 0, y: -size.height / 2 + bottom + availableHeight / 2)
        world.position = worldBase
        arenaTopY = worldBase.y + worldHeight * scale / 2
    }

    private func buildArena() {
        let w = CGFloat(sim.arena.width)
        let h = CGFloat(sim.arena.height)
        let frameWall: CGFloat = 28

        // Flagstone floor and carved wall frame (Tools/Art/generate.py).
        let region = expedition.region
        let deep = region != .catacombs
        let floor = SKSpriteNode(texture: Art.texture(region.floorTexture))
        floor.size = CGSize(width: w, height: h)
        floorLayer.addChild(floor)

        // Drifting fog low over the stones.
        let fog = SKSpriteNode(texture: Art.texture("fx_fog"))
        fog.size = CGSize(width: w * 1.6, height: w * 1.6)
        fog.alpha = 0.1
        fog.color = deep ? UIColor(hex: 0x6FB8B0) : Palette.mist
        fog.colorBlendFactor = 1
        let crop = SKCropNode()
        let mask = SKSpriteNode(color: .white, size: CGSize(width: w, height: h))
        crop.maskNode = mask
        crop.addChild(fog)
        floorLayer.addChild(crop)
        let drift = SKAction.sequence([SKAction.moveBy(x: 80, y: 40, duration: 16), SKAction.moveBy(x: -80, y: -40, duration: 16)])
        drift.timingMode = .easeInEaseOut
        fog.run(SKAction.repeatForever(drift))

        // Darkness pooling in the corners, in world space.
        let shade = Art.vignette(size: CGSize(width: w * 1.25, height: h * 1.15), alpha: 0.75)
        floorLayer.addChild(shade)

        let frame = SKSpriteNode(texture: Art.texture("arena_frame"))
        frame.size = CGSize(width: w + frameWall * 2, height: h + frameWall * 2)
        frame.zPosition = 5
        if deep {
            // Same carved stone, stained by centuries of water.
            frame.color = UIColor(hex: 0x7FA8A4)
            frame.colorBlendFactor = 0.55
        }
        floorLayer.addChild(frame)

        // Candle flames on the six pillars, each flickering on its own rhythm.
        let pillars: [CGPoint] = [CGPoint(x: -w / 2, y: h / 2), CGPoint(x: w / 2, y: h / 2),
                                  CGPoint(x: -w / 2, y: -h / 2), CGPoint(x: w / 2, y: -h / 2),
                                  CGPoint(x: -w / 2, y: 0), CGPoint(x: w / 2, y: 0)]
        for (index, spot) in pillars.enumerated() {
            let light = Art.glow(radius: 70, color: deep ? UIColor(hex: 0x5FD8C8) : Palette.relic, alpha: 0.2)
            light.position = spot
            light.zPosition = 6
            floorLayer.addChild(light)
            let flame = Art.glow(radius: 7, color: deep ? UIColor(hex: 0xC8FFF6) : UIColor(hex: 0xFFD08A), alpha: 0.95)
            flame.position = spot
            flame.zPosition = 7
            floorLayer.addChild(flame)
            let base = 0.11 + Double(index) * 0.017
            let flicker = SKAction.sequence([
                SKAction.group([SKAction.fadeAlpha(to: 0.26, duration: base), SKAction.scale(to: 1.06, duration: base)]),
                SKAction.group([SKAction.fadeAlpha(to: 0.15, duration: base * 1.7), SKAction.scale(to: 0.95, duration: base * 1.7)]),
                SKAction.group([SKAction.fadeAlpha(to: 0.22, duration: base * 0.8), SKAction.scale(to: 1.02, duration: base * 0.8)]),
                SKAction.group([SKAction.fadeAlpha(to: 0.18, duration: base * 1.3), SKAction.scale(to: 0.98, duration: base * 1.3)]),
            ])
            light.run(SKAction.repeatForever(flicker))
            flame.run(SKAction.repeatForever(SKAction.sequence([SKAction.scale(to: 1.25, duration: base),
                                                                SKAction.scale(to: 0.85, duration: base * 1.4)])))
        }

        // The sealed way down glows faintly with the First Flame.
        let door = Art.glow(radius: 60, color: Palette.relic, alpha: 0.25)
        door.yScale = 0.4
        door.position = CGPoint(x: 0, y: h / 2 + 8)
        door.zPosition = 6
        floorLayer.addChild(door)

        if deep {
            // Ripples spreading in the standing water.
            for k in 0..<5 {
                let ripple = Art.ring(radius: 26, color: UIColor(hex: 0x8FF0E0), alpha: 0.18)
                ripple.position = CGPoint(x: CGFloat.random(in: -w * 0.4...w * 0.4), y: CGFloat.random(in: -h * 0.4...h * 0.4))
                // Seen at an angle, like every circle on this floor.
                let full = ripple.xScale
                let flatten: (CGFloat) -> SKAction = { SKAction.scaleX(to: full * $0, y: full * $0 * 0.45, duration: 2.6) }
                ripple.xScale = full * 0.2
                ripple.yScale = full * 0.09
                ripple.zPosition = 2
                floorLayer.addChild(ripple)
                let grow = SKAction.group([flatten(1.4), SKAction.fadeOut(withDuration: 2.6)])
                let reset = SKAction.run { [weak ripple] in
                    ripple?.xScale = full * 0.2
                    ripple?.yScale = full * 0.09
                    ripple?.alpha = 0.35
                    ripple?.position = CGPoint(x: CGFloat.random(in: -w * 0.4...w * 0.4), y: CGFloat.random(in: -h * 0.4...h * 0.4))
                }
                ripple.run(SKAction.sequence([SKAction.wait(forDuration: Double(k) * 0.9),
                                              SKAction.repeatForever(SKAction.sequence([grow, reset]))]))
            }
        }

        let motes = Particles.motes(area: CGSize(width: w, height: h), color: deep ? UIColor(hex: 0x9FE8E0) : Palette.bone)
        motes.advanceSimulationTime(8)
        ambientLayer.addChild(motes)
        ambientLayer.addChild(Effects.ambience(size: CGSize(width: w, height: h), flooded: deep, candles: pillars))
    }

    // MARK: - Room flow

    private func beginRoom() {
        clearEntityNodes()
        playerNode.resetPose()
        playerNode.position = sim.player.position.point
        // The Warden's tomb is called by its proper name; every other room by its own.
        let tomb = sim.encounter.isBoss && expedition.region == .catacombs
        hud?.setRoom(number: expedition.roomNumber, total: expedition.totalRooms, name: tomb ? "The Royal Tomb" : sim.encounter.name,
                     type: expedition.currentNode.type)
        hud?.setUpgrades(expedition.upgrades)

        let encounter = sim.encounter
        let region = expedition.region
        if expedition.roomNumber == 1 && !encounter.isBoss {
            showRegionCard(region)
        } else if encounter.isBoss {
            showBanner(title: region.bossName.uppercased(), subtitle: region.bossTitle, color: region.accent)
        } else {
            let elite = expedition.currentNode.type == .elite
            showBanner(title: encounter.name.uppercased(),
                       subtitle: elite ? "Elite · Floor \(expedition.roomNumber) of \(expedition.totalRooms)"
                                       : "Floor \(expedition.roomNumber) of \(expedition.totalRooms)",
                       color: elite ? Palette.voidBright : Palette.bone)
        }
        if expedition.roomNumber == 1 && region == .catacombs {
            if Preferences.tutorialDone {
                showHint("Drag to move  ·  Stop to strike  ·  Tap the lantern to Pulse")
            } else {
                let guide = TutorialGuide(width: min(size.width - 32, 340))
                guide.position = CGPoint(x: 0, y: arenaTopY - 48)
                addChild(guide)
                tutorial = guide
            }
        }
        AudioManager.shared.playMusic(encounter.isBoss ? region.bossMusic : region.explorationMusic)
        if encounter.isBoss { AudioManager.shared.play(region.bossRoarSound, volume: 0.7) }
        wasPulseReady = sim.canPulse
        accumulator = 0
        mode = .playing
    }

    private func clearEntityNodes() {
        for node in enemyNodes.values { node.removeFromParent() }
        for node in projectileNodes.values { node.removeFromParent() }
        for node in hazardNodes.values { node.removeFromParent() }
        enemyNodes.removeAll()
        projectileNodes.removeAll()
        hazardNodes.removeAll()
        resolvedHazards.removeAll()
        markerTargetID = nil
        targetMarker.isHidden = true
        trails.removeAll()
        projectileOwners.removeAll()
        fxLayer.removeAllChildren()
        decalLayer.removeAllChildren()
    }

    private func finishRoom() {
        mode = .transitioning
        releaseMovement()
        expedition.absorb(sim)
        // The room can end mid-Art; the simulation stops there and never reports its end.
        fadeUltimateAura()

        switch sim.outcome {
        case .cleared:
            if !expedition.isFinalRoom {
                effects.roomCleared(area: CGSize(width: CGFloat(sim.arena.width), height: CGFloat(sim.arena.height)))
            }
            if expedition.isFinalRoom {
                let fallen = expedition.region == .catacombs
                    ? ("THE WARDEN FALLS", "The tomb is silent once more.")
                    : ("THE MATRIARCH SINKS", "The choir below falls silent.")
                showBanner(title: fallen.0, subtitle: fallen.1, color: Palette.relic)
                _ = expedition.rollLoot()
                let fragment = expedition.searchForFragment()
                run(SKAction.sequence([SKAction.wait(forDuration: 2.0),
                                       SKAction.run { [weak self] in self?.revealThenEnd(fragment) }]))
            } else {
                showBanner(title: "ROOM CLEARED", subtitle: "", color: Palette.emberlight)
                AudioManager.shared.play(.roomClear)
                picksRemaining = expedition.rewardPicks
                let loot = expedition.currentNode.type == .elite ? expedition.rollLoot() : []
                run(SKAction.sequence([SKAction.wait(forDuration: 1.0),
                                       SKAction.run { [weak self] in
                                           if loot.isEmpty { self?.presentRewards() } else { self?.presentLoot(loot) }
                                       }]))
            }
        case .defeated:
            playerNode.playDefeat()
            AudioManager.shared.playMusic(nil)
            AudioManager.shared.play(.defeat)
            haptic(hapticHeavy)
            run(SKAction.sequence([SKAction.wait(forDuration: 1.5),
                                   SKAction.run { [weak self] in self?.endExpedition(victory: false) }]))
        case .ongoing:
            mode = .playing
        }
    }

    private func revealThenEnd(_ fragment: MemoryFragment?) {
        guard let fragment = fragment else {
            afterBoss()
            return
        }
        let overlay = FragmentOverlay(size: size, fragment: fragment) { [weak self] in
            self?.fragmentOverlay = nil
            self?.afterBoss()
        }
        addChild(overlay)
        fragmentOverlay = overlay
        AudioManager.shared.play(.fragment)
    }

    /// After a region's boss: go deeper, or carry the spoils home.
    private func afterBoss() {
        guard expedition.canDescend, let next = expedition.region.next else {
            endExpedition(victory: true)
            return
        }
        let overlay = DescendOverlay(size: size, next: next, spoils: expedition.spoils.count,
                                     hp: expedition.hp, maxHP: expedition.maxHP) { [weak self] descend in
            self?.descendOverlay = nil
            if descend { self?.descend() } else { self?.endExpedition(victory: true) }
        }
        addChild(overlay)
        descendOverlay = overlay
    }

    private func descend() {
        expedition.descend()
        guard let view = view else { return }
        view.presentScene(CombatScene(size: size, expedition: expedition), transition: SKTransition.fade(withDuration: 1.2))
    }

    /// A title card the first time the Vessel sets foot in a region.
    private func showRegionCard(_ region: Region) {
        let card = SKNode()
        card.zPosition = 160
        card.position = CGPoint(x: 0, y: worldBase.y + 40)
        let band = SKSpriteNode(color: UIColor.black.withAlphaComponent(0.55), size: CGSize(width: size.width, height: 150))
        card.addChild(band)
        let glow = Art.glow(radius: 200, color: region.accent, alpha: 0.25)
        glow.yScale = 0.35
        card.addChild(glow)
        let number = Labels.make("REGION \(region.numeral)", font: Fonts.title, size: 11, color: region.accent)
        number.position = CGPoint(x: 0, y: 42)
        card.addChild(number)
        let title = Ornament.heading(region.name.uppercased(), size: 22, color: Palette.bone, dividerWidth: 240,
                                     glow: region.accent, subtitle: region.tagline)
        title.position = CGPoint(x: 0, y: 6)
        card.addChild(title)
        card.alpha = 0
        addChild(card)
        card.run(SKAction.sequence([SKAction.fadeIn(withDuration: 0.6),
                                    SKAction.wait(forDuration: 2.2),
                                    SKAction.fadeOut(withDuration: 0.8),
                                    SKAction.removeFromParent()]))
    }

    private func presentRewards() {
        guard picksRemaining > 0 else {
            returnToMap()
            return
        }
        let options = expedition.rollRewards()
        let canReroll = expedition.rerollsRemaining > 0
            && options.contains { if case .upgrade = $0 { return true } else { return false } }
        let subtitle = picksRemaining > 1
            ? "The elite falls. Take two, one at a time."
            : "The lantern hums. Take one, and descend."
        let overlay = RewardOverlay(size: size, options: options, hp: expedition.hp, maxHP: expedition.maxHP,
                                    title: "CHOOSE A BOON", subtitle: subtitle,
                                    onReroll: canReroll ? { [weak self] in self?.reroll() } : nil) { [weak self] option in
            self?.choose(option)
        }
        addChild(overlay)
        rewardOverlay = overlay
        mode = .reward
    }

    /// An elite dropped a weapon: reveal it now, decide at the end of the run.
    private func presentLoot(_ items: [WeaponItem]) {
        let save = SaveManager.shared.load()
        let overlay = LootOverlay(size: size, items: items, mode: .preview,
                                  equippedFor: { save.equipped($0) },
                                  isKnown: { save.isUnlocked($0) }) { [weak self] in
            self?.lootOverlay = nil
            self?.presentRewards()
        }
        addChild(overlay)
        lootOverlay = overlay
        mode = .reward
    }

    private func reroll() {
        rewardOverlay = nil
        _ = expedition.useReroll()
        presentRewards()
    }

    private func choose(_ option: RewardOption) {
        rewardOverlay = nil
        expedition.choose(option)
        hud?.setUpgrades(expedition.upgrades)
        picksRemaining -= 1
        presentRewards()
    }

    private func returnToMap() {
        mode = .transitioning
        guard let view = view else { return }
        view.presentScene(DungeonMapScene(size: size, expedition: expedition),
                          transition: SKTransition.fade(withDuration: 0.5))
    }

    private func endExpedition(victory: Bool) {
        if !victory { expedition.forfeitDeepSpoils() }
        var save = SaveManager.shared.load()
        let record = save.record(expedition, victory: victory || expedition.bossDefeated)
        SaveManager.shared.save(save)
        let summary = ExpeditionSummary(victory: victory,
                                        roomsReached: expedition.roomNumber,
                                        totalRooms: expedition.totalRooms,
                                        kills: expedition.kills,
                                        time: expedition.elapsed,
                                        upgrades: expedition.upgrades,
                                        weapon: expedition.weapon,
                                        fragments: expedition.foundFragments,
                                        record: record,
                                        bestTime: save.bestClearTime,
                                        spoils: expedition.spoils,
                                        region: expedition.region)
        guard let view = view else { return }
        view.presentScene(ResultScene(size: size, summary: summary), transition: SKTransition.fade(withDuration: 0.8))
    }

    private func pauseCombat() {
        guard mode == .playing else { return }
        mode = .paused
        releaseMovement()
        let overlay = PauseOverlay(size: size)
        addChild(overlay)
        pauseOverlay = overlay
        AudioManager.shared.play(.uiOpen)
    }

    private func resumeCombat() {
        pauseOverlay?.removeFromParent()
        pauseOverlay = nil
        mode = .playing
    }

    private func abandon() {
        AudioManager.shared.stopEffects()
        AudioManager.shared.playMusic(nil)
        pauseOverlay?.removeFromParent()
        pauseOverlay = nil
        mode = .transitioning
        expedition.absorb(sim)
        endExpedition(victory: false)
    }

    // MARK: - Frame loop

    override func update(_ currentTime: TimeInterval) {
        guard let last = lastTime else {
            lastTime = currentTime
            return
        }
        let frameDelta = min(currentTime - last, 0.1)
        lastTime = currentTime
        guard mode == .playing else { return }

        clock += frameDelta
        if hitStop > 0 {
            // A few frames of freeze on heavy hits sell the impact.
            hitStop -= frameDelta
            render(frameDelta: frameDelta)
            return
        }
        accumulator += frameDelta
        var steps = 0
        while accumulator >= CombatScene.fixedStep && steps < CombatScene.maxStepsPerFrame {
            let input = CombatInput(move: moveVector, pulse: pulseQueued)
            pulseQueued = false
            let events = sim.step(input, dt: CombatScene.fixedStep)
            handle(events)
            if hitStop > 0 {
                accumulator = 0
                break
            }
            accumulator -= CombatScene.fixedStep
            steps += 1
            if sim.outcome != .ongoing { break }
        }
        if steps == CombatScene.maxStepsPerFrame { accumulator = 0 }

        render(frameDelta: frameDelta)
        tutorial?.update(dt: frameDelta, sim: sim)
        if tutorial?.isFinished == true { tutorial = nil }

        let ready = sim.canPulse
        if ready && !wasPulseReady { AudioManager.shared.play(.pulseReady) }
        wasPulseReady = ready

        // Below 30% health the Vessel's heartbeat creeps in, faster as it falls.
        let health = sim.player.hp / max(1, sim.player.maxHP)
        if sim.outcome == .ongoing, health > 0, health < 0.3 {
            heartbeatTimer -= frameDelta
            if heartbeatTimer <= 0 {
                AudioManager.shared.play(.heartbeat, volume: Float(0.55 + (0.3 - health)))
                heartbeatTimer = 0.62 + health * 1.6
            }
        } else {
            heartbeatTimer = 0
        }

        if sim.outcome != .ongoing { finishRoom() }
    }

    private func zOrder(for position: Vec2) -> CGFloat {
        CGFloat(-position.y / 1000)
    }

    private func render(frameDelta: Double) {
        let player = sim.player
        playerNode.position = player.position.point
        playerNode.zPosition = zOrder(for: player.position)
        playerNode.update(state: player, energyFraction: sim.energyFraction, dt: frameDelta, time: clock)
        lanternLight.position = playerNode.position
        lanternWarmth.position = playerNode.position
        let flicker = CGFloat(sin(clock * 9) * 0.02 + sin(clock * 23) * 0.015)
        lanternLight.setScale(0.85 + CGFloat(sim.energyFraction) * 0.35 + flicker)
        lanternLight.alpha = 0.16 + CGFloat(sim.energyFraction) * 0.14
        lanternWarmth.setScale(1 + flicker * 2)
        if player.isMoving {
            dustTimer -= frameDelta
            if dustTimer <= 0 {
                dustTimer = 0.18
                spawnDust(at: player.position + Vec2(0, -12))
                stepToggle.toggle()
                if stepToggle { AudioManager.shared.play(.step) }
            }
        }

        // Fast movers leave dust or spray behind them.
        wakeTimer -= frameDelta
        let leavesWake = wakeTimer <= 0
        if leavesWake { wakeTimer = 0.07 }

        // Enemies (those whose telegraph is up crouch into their attack)
        let busy = Set(sim.hazards.compactMap { $0.ownerID })
        var seenEnemies = Set<Int>()
        for enemy in sim.enemies where enemy.isAlive {
            seenEnemies.insert(enemy.id)
            let node: EnemyNode
            if let existing = enemyNodes[enemy.id] {
                node = existing
            } else {
                node = EnemyNode(id: enemy.id, kind: enemy.kind, radius: enemy.radius)
                enemyNodes[enemy.id] = node
                entityLayer.addChild(node)
            }
            node.position = enemy.position.point
            node.zPosition = zOrder(for: enemy.position)
            node.update(state: enemy, time: clock, telegraphing: busy.contains(enemy.id))
            if leavesWake, case let .charging(direction, _, _, _, _) = enemy.mode {
                effects.wake(at: CGPoint(x: node.position.x, y: node.position.y - CGFloat(enemy.radius) * 0.8), direction: CGFloat(direction.angle))
                leaveAfterimage(of: node)
            }
        }
        for (id, node) in enemyNodes where !seenEnemies.contains(id) {
            node.removeFromParent()
            enemyNodes[id] = nil
        }

        // Projectiles
        var seenProjectiles = Set<Int>()
        for projectile in sim.projectiles {
            seenProjectiles.insert(projectile.id)
            let node: ProjectileNode
            if let existing = projectileNodes[projectile.id] {
                node = existing
            } else {
                node = ProjectileNode(projectile: projectile, owner: projectileOwners[projectile.id])
                node.zPosition = 2
                projectileNodes[projectile.id] = node
                entityLayer.addChild(node)
                trails[projectile.id] = effects.makeTrail(hostile: projectile.hostile, kind: projectileOwners[projectile.id],
                                                          heavy: projectile.burstRadius > 0)
            }
            node.position = projectile.position.point
            trails[projectile.id]?.particlePosition = node.position
        }
        for (id, node) in projectileNodes where !seenProjectiles.contains(id) {
            node.run(SKAction.sequence([SKAction.group([SKAction.fadeOut(withDuration: 0.1),
                                                        SKAction.scale(to: 1.6, duration: 0.1)]),
                                        SKAction.removeFromParent()]))
            effects.projectileEnded(at: node.position, hostile: node.hostile, kind: projectileOwners[id])
            if let trail = trails.removeValue(forKey: id) { effects.endTrail(trail) }
            projectileOwners[id] = nil
            projectileNodes[id] = nil
        }

        // Telegraphs
        var seenHazards = Set<Int>()
        for hazard in sim.hazards {
            seenHazards.insert(hazard.id)
            let node: HazardNode
            if let existing = hazardNodes[hazard.id] {
                node = existing
            } else {
                let owner = sim.enemies.first { $0.id == hazard.ownerID }?.kind
                node = HazardNode(hazard: hazard, owner: owner)
                hazardNodes[hazard.id] = node
                hazardLayer.addChild(node)
            }
            node.update(progress: CGFloat(hazard.progress), time: clock)
        }
        for (id, node) in hazardNodes where !seenHazards.contains(id) {
            if resolvedHazards.contains(id) { node.playResolve() } else { node.playCancel() }
            hazardNodes[id] = nil
            resolvedHazards.remove(id)
        }

        renderTargetMarker()
        renderRange(player)

        hud?.update(hp: player.hp, maxHP: player.maxHP, energy: sim.energyFraction,
                    hasShield: player.hasShield, boss: sim.boss, time: clock)
        hud?.setObjective(objectiveText())
        let charge = sim.passiveCharge
        hud?.setPassive(current: charge.current, max: charge.max, time: clock)
        ultimateAura?.position = playerNode.position

        zoom.step(frameDelta)
        world.setScale(worldScale * (1 + zoom.value))
        if shakeRemaining > 0 {
            shakeRemaining -= frameDelta
            let s = shakeStrength * CGFloat(max(0, min(1, shakeRemaining / 0.25)))
            world.position = CGPoint(x: worldBase.x + CGFloat.random(in: -s...s),
                                     y: worldBase.y + CGFloat.random(in: -s...s))
        } else {
            world.position = worldBase
        }
    }

    private func buildRangeIndicator() {
        rangeNode.zPosition = 4
        rangeArc.fillColor = Palette.emberlight.withAlphaComponent(0.07)
        rangeArc.strokeColor = .clear
        rangeArc.blendMode = .add
        rangeNode.addChild(rangeArc)
        rangeEdge.fillColor = .clear
        rangeEdge.strokeColor = Palette.emberlight.withAlphaComponent(0.75)
        rangeEdge.lineWidth = 1.6
        rangeEdge.lineCap = .round
        rangeEdge.blendMode = .add
        rangeNode.addChild(rangeEdge)
        rangeRing.fillColor = .clear
        rangeRing.lineWidth = 1.2
        rangeNode.addChild(rangeRing)
        stepRing.fillColor = .clear
        stepRing.strokeColor = Palette.voidBright.withAlphaComponent(0.6)
        stepRing.lineWidth = 1.4
        stepRing.isHidden = true
        rangeNode.addChild(stepRing)
        floorLayer.addChild(rangeNode)
    }

    /// The arc shows exactly what a swing covers; the dashed ring is how close a foe must
    /// be before the Vessel engages it (reach plus the lunge). Bolts show an aim line instead.
    private func renderRange(_ player: PlayerState) {
        guard Preferences.rangeIndicator, sim.outcome == .ongoing else {
            rangeNode.isHidden = true
            return
        }
        rangeNode.isHidden = false
        rangeNode.position = player.position.point

        let reach = CGFloat(sim.reach)
        let half = CGFloat(sim.arcHalfAngle)
        let engage = CGFloat(sim.acquireRange)
        let bolt = sim.weapon.style == .bolt
        let key = "\(Int(reach))-\(Int(half * 100))-\(Int(engage))"
        if key != rangeKey {
            rangeKey = key
            if bolt {
                let aim = CGMutablePath()
                aim.move(to: CGPoint(x: 18, y: 0))
                aim.addLine(to: CGPoint(x: reach, y: 0))
                rangeArc.path = nil
                rangeEdge.path = aim.copy(dashingWithPhase: 0, lengths: [8, 6])
            } else {
                rangeArc.path = Shapes.sectorPath(radius: reach, halfAngle: half)
                let edge = CGMutablePath()
                edge.addArc(center: .zero, radius: reach, startAngle: -half, endAngle: half, clockwise: false)
                edge.move(to: .zero)
                edge.addLine(to: CGPoint(x: cos(half) * reach, y: sin(half) * reach))
                edge.move(to: .zero)
                edge.addLine(to: CGPoint(x: cos(-half) * reach, y: sin(-half) * reach))
                rangeEdge.path = edge
            }
            rangeRing.path = Shapes.dashedCircle(radius: engage, dash: 6, gap: 7)
        }
        rangeArc.zRotation = CGFloat(player.facing)
        rangeEdge.zRotation = CGFloat(player.facing)

        // Faint while moving, clear when standing still, bright while a swing winds up.
        let alpha: CGFloat = player.isWindingUp ? 1 : (player.isMoving ? 0.22 : 0.6)
        rangeArc.alpha = alpha
        rangeEdge.alpha = alpha
        rangeArc.fillColor = Palette.emberlight.withAlphaComponent(player.isWindingUp ? 0.16 : 0.07)
        let engaged = sim.targetInfo?.inRange == true
        rangeRing.strokeColor = (engaged ? Palette.relic : Palette.mist).withAlphaComponent(engaged ? 0.55 : 0.28)
        rangeRing.alpha = player.isMoving ? 0.6 : 1

        if sim.weapon.kind == .daggers {
            let radius = CGFloat(Tuning.Passives.shadowstepRange * sim.modifiers.shadowstepMultiplier)
            if stepRadius != radius {
                stepRadius = radius
                stepRing.path = Shapes.dashedCircle(radius: radius, dash: 3, gap: 6)
            }
            // Dim while moving (where a Shadowstep would reach), bright when it is ready.
            stepRing.isHidden = false
            stepRing.alpha = player.freshStop ? 0.6 + 0.35 * CGFloat(abs(sin(clock * 8))) : 0.22
        } else {
            stepRing.isHidden = true
        }
    }

    /// Shows which enemy the Vessel will strike, and whether it is in reach —
    /// GDD §16.3: "Pemain memahami kapan karakter menyerang".
    private func renderTargetMarker() {
        guard let info = sim.targetInfo, let target = sim.enemies.first(where: { $0.id == info.id }) else {
            targetMarker.isHidden = true
            markerTargetID = nil
            return
        }
        if markerTargetID != info.id {
            markerTargetID = info.id
            targetMarker.path = Shapes.dashedCircle(radius: CGFloat(target.radius) + 7, dash: 6, gap: 5)
        }
        targetMarker.isHidden = false
        targetMarker.position = target.position.point
        targetMarker.zRotation = CGFloat(-clock * 2)
        targetMarker.strokeColor = info.inRange
            ? Palette.emberlight.withAlphaComponent(0.9)
            : Palette.mist.withAlphaComponent(0.3)
    }

    // MARK: - Events → feedback

    private func handle(_ events: [CombatEvent]) {
        for event in events {
            tutorial?.observe(event)
            switch event {
            case let .playerCast(origin, facing):
                playerNode.playSwing()
                AudioManager.shared.play(.cast)
                effects.cast(at: (origin + Vec2.fromAngle(facing) * 30).point, facing: CGFloat(facing))

            case let .playerSlash(origin, facing, radius, halfAngle):
                playerNode.playSwing()
                AudioManager.shared.play(sim.weapon.kind.swingSound)
                effects.slash(sim.weapon.kind, origin: origin.point, facing: CGFloat(facing), radius: CGFloat(radius), halfAngle: CGFloat(halfAngle))

            case let .enemyHit(id, amount, position, exposed, critical):
                let text = critical ? "\(Int(amount.rounded()))!" : "\(Int(amount.rounded()))"
                let color = critical ? Palette.relic : (exposed ? Palette.relic : Palette.bone)
                floatingText(text, at: position + Vec2(0, critical ? 20 : 16), color: color,
                             size: critical ? 18 : (exposed ? 15 : 12), font: Fonts.heavy)
                AudioManager.shared.play(critical ? .crit : sim.weapon.kind.hitSound)
                if critical {
                    hitStop = max(hitStop, 0.035)
                    zoom.kick(0.35)
                }
                // Killing blows remove the enemy first, so its node may be the only record of its kind.
                if let kind = sim.enemies.first(where: { $0.id == id })?.kind ?? enemyNodes[id]?.kind {
                    effects.hit(kind, at: (position + Vec2(0, 4)).point, away: CGFloat((position - sim.player.position).angle),
                                weapon: sim.weapon.kind, critical: critical)
                }

            case let .weaponSpecial(kind, origin, facing, radius):
                spawnWeaponSpecial(kind, origin: origin, facing: facing, radius: radius)
                AudioManager.shared.play(kind.sound)

            case let .shadowstep(from, to):
                spawnShadowstep(from: from, to: to)
                effects.shadowstep(from: from.point, to: to.point)

            case let .enemyBleed(_, amount, position):
                floatingText("\(Int(amount.rounded()))", at: position + Vec2(Double.random(in: -8...8), 12),
                             color: Palette.blood, size: 10, font: Fonts.heavy)
                effects.bleed(at: position.point)

            case let .chainSpark(from, to):
                spawnBolt(from: from, to: to, color: Palette.emberlight, width: 2)
                effects.chain(from: from.point, to: to.point)

            case let .playerHealed(amount, position):
                if amount >= 1 {
                    floatingText("+\(Int(amount.rounded()))", at: position + Vec2(0, 34),
                                 color: UIColor(hex: 0x7EE08A), size: 12, font: Fonts.heavy)
                    effects.heal(at: position.point)
                }

            case .soulGained:
                let wisp = Art.glow(radius: 10, color: Palette.voidBright, alpha: 0.9)
                wisp.position = (sim.player.position + Vec2(0, 30)).point
                wisp.zPosition = 40
                fxLayer.addChild(wisp)
                wisp.run(SKAction.sequence([SKAction.group([SKAction.moveBy(x: 0, y: 18, duration: 0.4),
                                                            SKAction.fadeOut(withDuration: 0.4)]),
                                            SKAction.removeFromParent()]))

            case let .thornBurst(origin, radius):
                effects.thorns(at: origin.point, radius: CGFloat(radius))
                shake(strength: 3, duration: 0.12)

            case let .ultimateStarted(kind):
                startUltimateVisuals(kind)
                AudioManager.shared.play(kind.ultimateSound)

            case let .ultimateMarker(position, radius, delay):
                spawnStarMarker(at: position, radius: CGFloat(radius), delay: delay)

            case let .ultimateStrike(shape):
                spawnUltimateStrike(shape)

            case .ultimateEnded:
                hud?.setUltimateActive(false)
                fadeUltimateAura()

            case let .enemiesWarded(origin, radius, ids):
                effects.shockwave(at: origin.point, radius: CGFloat(radius), color: Palette.voidBright, duration: 0.45)
                effects.warded(at: ids.compactMap { enemyNodes[$0]?.position })
                if !ids.isEmpty {
                    floatingText("WARDED", at: origin + Vec2(0, 30), color: Palette.voidBright, size: 12, font: Fonts.heavy)
                }

            case let .enemyKilled(id, kind, position):
                if let node = enemyNodes.removeValue(forKey: id) { node.playDeath() }
                effects.death(kind, at: position.point, radius: CGFloat(EnemyStats.of(kind).radius), lantern: playerNode.position)
                AudioManager.shared.play(kind.deathSound)
                hitStop = max(hitStop, kind.isBossKind ? 0.3 : 0.045)
                if kind.isBossKind {
                    shake(strength: 12, duration: 1.4)
                    zoom.kick(1.1)
                    haptic(hapticHeavy)
                }

            case let .enemyInterrupted(_, position):
                floatingText("BROKEN", at: position + Vec2(0, 30), color: Palette.relic, size: 12, font: Fonts.heavy)
                effects.star(at: position.point, size: 60, color: Palette.relic)

            case let .hazardResolved(id):
                resolvedHazards.insert(id)
                if let node = hazardNodes[id] {
                    lastShooter = node.owner
                    switch node.style {
                    case .strike: effects.strike(node.shape, by: node.owner)
                    case .aim: effects.muzzle(at: node.position, angle: node.zRotation, by: node.owner)
                    case .charge, .summon: break
                    }
                }
                if sim.encounter.isBoss, let node = hazardNodes[id], node.style == .strike {
                    shake(strength: 3, duration: 0.12)
                }

            case let .playerHit(amount, position):
                playerNode.playHurt()
                floatingText("-\(Int(amount.rounded()))", at: position + Vec2(0, 26), color: Palette.blood,
                             size: 16, font: Fonts.heavy)
                damageFlash()
                effects.vesselHurt(at: (position + Vec2(0, 8)).point)
                shake(strength: 6, duration: 0.2)
                zoom.kick(-0.3)
                AudioManager.shared.play(.hurt)
                haptic(hapticMedium)

            case let .shieldBlocked(position):
                AudioManager.shared.play(.wardBlock)
                effects.wardBroken(at: position.point)
                floatingText("WARDED", at: position + Vec2(0, 28), color: Palette.emberlight, size: 13, font: Fonts.heavy)
                haptic(hapticLight)

            case let .secondWind(position):
                showBanner(title: "SECOND WIND", subtitle: "The lantern refuses to go out.", color: Palette.emberlight,
                               midFight: true)
                effects.secondWind(at: position.point)
                haptic(hapticHeavy)
                AudioManager.shared.play(.perfect)

            case .shieldGained:
                floatingText("WARD", at: sim.player.position + Vec2(0, 42), color: Palette.emberlight, size: 11, font: Fonts.heavy)
                effects.wardGained(at: sim.player.position.point)

            case let .perfectDodge(position):
                AudioManager.shared.play(.perfect)
                floatingText("PERFECT", at: position + Vec2(0, 30), color: Palette.emberlight, size: 13, font: Fonts.heavy)
                effects.perfectDodge(at: position.point)
                haptic(hapticLight)

            case let .pulse(origin, radius, kind):
                effects.pulse(at: origin.point, radius: CGFloat(radius), echo: kind == .echo)
                if kind != .echo { zoom.kick(0.8) }
                AudioManager.shared.play(.pulse, volume: kind == .echo ? 0.5 : 1)
                shake(strength: kind == .echo ? 3 : 7, duration: 0.25)
                haptic(hapticHeavy)
                if kind == .lastSpark {
                    floatingText("LAST SPARK", at: origin + Vec2(0, 44), color: Palette.relic, size: 14, font: Fonts.heavy)
                }

            case .bossPhaseChanged:
                AudioManager.shared.play(region.bossRoarSound)
                if region == .ossuary {
                    showBanner(title: "THE MATRIARCH RISES", subtitle: "The tide answers her.", color: Palette.voidBright, midFight: true)
                } else {
                    showBanner(title: "THE WARDEN STIRS", subtitle: "Its curse deepens.", color: Palette.voidBright, midFight: true)
                }
                if let boss = sim.boss {
                    effects.bossEnraged(boss.kind, at: boss.position.point)
                    enemyNodes[boss.id]?.enrage()
                }
                zoom.kick(0.9)
                shake(strength: 8, duration: 0.6)
                haptic(hapticHeavy)

            case let .waveStarted(index, total):
                if index > 0 {
                    floatingText("WAVE \(index + 1) / \(total)", at: Vec2(0, 0), color: Palette.mist, size: 14, font: Fonts.heavy)
                }

            case let .enemyChargeStarted(id):
                shake(strength: 2, duration: 0.1)
                let charger = sim.enemies.first { $0.id == id }?.kind ?? .cursedSentinel
                AudioManager.shared.play(charger.chargeSound, volume: 0.8)

            case let .enemySpawned(_, kind, position):
                effects.arrival(at: position.point, radius: CGFloat(EnemyStats.of(kind).radius))
                if !kind.isBossKind { AudioManager.shared.play(region.spawnSound) }

            case let .enemyChargeEnded(id):
                if let node = enemyNodes[id] { effects.chargeEnded(at: node.position) }

            case let .projectileFired(id, hostile):
                if hostile { projectileOwners[id] = lastShooter }
                if hostile { AudioManager.shared.play(region.enemyShotSound) }

            case let .hazardCreated(id):
                // Audio cue for the heavy, slow telegraphs only (GDD §14: helps, never replaces visuals).
                if let hazard = sim.hazards.first(where: { $0.id == id }), hazard.isDamaging, hazard.total >= 0.8 {
                    AudioManager.shared.play(region.telegraphSound)
                }

            default:
                break
            }
        }
    }

    private func haptic(_ generator: UIImpactFeedbackGenerator) {
        guard Preferences.hapticsEnabled else { return }
        generator.impactOccurred()
    }

    private func spawnDust(at position: Vec2) {
        effects.smoke(at: position.point, color: effects.isFlooded ? Effects.tide : Effects.dust, count: 2, size: 15, speed: 14,
                      alpha: 0.32, life: 0.45, z: -1)
        if effects.isFlooded { effects.ripple(at: position.point, radius: 13, alpha: 0.35) }
    }

    /// Ghosts trailing behind a charging enemy.
    private func leaveAfterimage(of node: EnemyNode) {
        let ghost = node.afterimage()
        ghost.zPosition = -2
        fxLayer.addChild(ghost)
        ghost.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.28), SKAction.removeFromParent()]))
    }

    private func shake(strength: CGFloat, duration: Double) {
        shakeStrength = max(shakeStrength * CGFloat(shakeRemaining > 0 ? 1 : 0), strength)
        shakeRemaining = max(shakeRemaining, duration)
    }

    private func floatingText(_ text: String, at position: Vec2, color: UIColor, size: CGFloat, font: String) {
        let label = Labels.make(text, font: font, size: size, color: color)
        label.position = position.point
        label.zPosition = 50
        label.setScale(1.5)
        fxLayer.addChild(label)
        let rise = SKAction.moveBy(x: CGFloat.random(in: -7...7), y: 26, duration: 0.6)
        rise.timingMode = .easeOut
        let settle = SKAction.scale(to: 1, duration: 0.12)
        settle.timingMode = .easeOut
        label.run(SKAction.sequence([SKAction.group([rise, settle,
                                                     SKAction.sequence([SKAction.wait(forDuration: 0.3),
                                                                        SKAction.fadeOut(withDuration: 0.3)])]),
                                     SKAction.removeFromParent()]))
    }

    private func objectiveText() -> String {
        let foes = sim.enemies.filter { $0.isAlive }.count
        let waves = sim.encounter.waves.count
        let wave = max(1, sim.waveIndex + 1)
        if sim.encounter.isBoss {
            if sim.outcome == .cleared { return "THE WAY IS OPEN" }
            let goal = region == .ossuary ? "SLAY THE MATRIARCH" : "SLAY THE WARDEN"
            return foes > 1 ? goal + "  ·  \(foes - 1) SUMMONED" : goal
        }
        if sim.waveIndex < 0 { return "THE DARK STIRS..." }
        let waveText = waves > 1 ? "WAVE \(wave) / \(waves)  ·  " : ""
        if foes == 0 { return sim.outcome == .ongoing ? waveText + "MORE ARE COMING" : waveText + "ROOM CLEAR" }
        return waveText + "\(foes) FOE\(foes == 1 ? "" : "S") LEFT"
    }

    // MARK: - Weapon VFX

    private func spawnWeaponSpecial(_ kind: WeaponSpecial, origin: Vec2, facing: Double, radius: Double) {
        let r = CGFloat(radius)
        switch kind {
        case .verdict:
            effects.verdict(origin: origin.point, facing: CGFloat(facing), radius: r, halfAngle: CGFloat(sim.arcHalfAngle))
            floatingText("VERDICT", at: origin + Vec2(0, 40), color: Palette.relic, size: 14, font: Fonts.heavy)
            shake(strength: 5, duration: 0.15)
            zoom.kick(0.6)
            hitStop = max(hitStop, 0.05)
        case .resonanceBurst:
            effects.resonance(at: origin.point, radius: r)
            shake(strength: 3, duration: 0.1)
        case .crimsonBurst:
            effects.crimson(at: origin.point, radius: r)
            shake(strength: 3, duration: 0.1)
        case .soulBurst:
            effects.soulBurst(at: origin.point, radius: r)
            floatingText("SOUL BURST", at: origin + Vec2(0, 44), color: Palette.voidBright, size: 14, font: Fonts.heavy)
            shake(strength: 6, duration: 0.2)
            zoom.kick(0.6)
            hitStop = max(hitStop, 0.06)
            haptic(hapticMedium)
        }
    }

    private func spawnShadowstep(from: Vec2, to: Vec2) {
        // Afterimages along the path, then a violet puff at both ends.
        let steps = 5
        for k in 0..<steps {
            let t = Double(k) / Double(steps)
            let ghost = playerNode.afterimage(at: (from + (to - from) * t).point)
            ghost.color = Palette.voidBright
            ghost.colorBlendFactor = 1
            ghost.blendMode = .add
            ghost.alpha = 0.15 + 0.12 * CGFloat(k)
            ghost.zPosition = 15
            fxLayer.addChild(ghost)
            ghost.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.3), SKAction.removeFromParent()]))
        }
        AudioManager.shared.play(.perfect, volume: 0.5)
    }

    /// A jagged lightning line between two points.
    private func spawnBolt(from: Vec2, to: Vec2, color: UIColor, width: CGFloat) {
        let path = CGMutablePath()
        path.move(to: from.point)
        let delta = to - from
        let normal = Vec2(-delta.y, delta.x).normalized
        for k in 1..<6 {
            let t = Double(k) / 6
            let jitter = Double.random(in: -8...8)
            path.addLine(to: (from + delta * t + normal * jitter).point)
        }
        path.addLine(to: to.point)
        let bolt = Shapes.node(path, fill: .clear, stroke: color, lineWidth: width)
        bolt.blendMode = .add
        bolt.zPosition = 16
        fxLayer.addChild(bolt)
        bolt.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.18), SKAction.removeFromParent()]))
    }

    private func startUltimateVisuals(_ kind: WeaponKind) {
        hud?.setUltimateActive(true)
        let weapon = sim.weapon
        let banner = Labels.make(weapon.ultimateName.uppercased(), font: Fonts.title, size: 22, color: Palette.emberlight)
        // Named just under the HUD, so the art itself stays in full view.
        clearBanner()
        banner.position = CGPoint(x: 0, y: arenaTopY - 44)
        banner.zPosition = 160
        activeBanner = banner
        banner.alpha = 0
        banner.setScale(1.4)
        addChild(banner)
        banner.run(SKAction.sequence([SKAction.group([SKAction.fadeIn(withDuration: 0.12), SKAction.scale(to: 1, duration: 0.2)]),
                                      SKAction.wait(forDuration: 0.7),
                                      SKAction.fadeOut(withDuration: 0.3),
                                      SKAction.removeFromParent()]))
        AudioManager.shared.play(.bossRoar, volume: 0.35)
        haptic(hapticHeavy)

        ultimateAura?.removeFromParent()
        let aura = SKNode()
        aura.zPosition = 9
        switch kind {
        case .scythe:
            aura.addChild(Effects.moonAura(radius: CGFloat(sim.moonRadius)))
        case .daggers:
            aura.addChild(Art.glow(radius: 60, color: Palette.voidBright, alpha: 0.35))
        case .greatsword:
            aura.addChild(Art.glow(radius: 70, color: Palette.relic, alpha: 0.4))
        case .staff:
            aura.addChild(Art.glow(radius: 80, color: Palette.emberlight, alpha: 0.4))
            let ring = Art.ring(radius: 46, color: Palette.emberlight, alpha: 0.8)
            ring.run(SKAction.repeatForever(SKAction.rotate(byAngle: CGFloat.pi * 2, duration: 1.5)))
            aura.addChild(ring)
        }
        aura.position = playerNode.position
        aura.alpha = 0
        aura.run(SKAction.fadeIn(withDuration: 0.2))
        fxLayer.addChild(aura)
        ultimateAura = aura
        effects.column(at: playerNode.position, width: 90, height: 300, color: Effects.accent(kind), duration: 0.6)
        effects.shockwave(at: playerNode.position, radius: 90, color: Effects.accent(kind))
        zoom.kick(0.8)
    }

    private func fadeUltimateAura() {
        guard let aura = ultimateAura else { return }
        aura.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.3), SKAction.removeFromParent()]))
        ultimateAura = nil
    }

    /// Starfall telegraph: a falling-star marker that lands after `delay`.
    private func spawnStarMarker(at position: Vec2, radius: CGFloat, delay: Double) {
        let marker = SKNode()
        marker.position = position.point
        marker.zPosition = 8
        let ring = Shapes.node(Shapes.dashedCircle(radius: radius, dash: 6, gap: 4),
                               fill: Palette.emberlight.withAlphaComponent(0.08), stroke: Palette.emberlight, lineWidth: 1.5)
        marker.addChild(ring)
        ring.run(SKAction.repeatForever(SKAction.rotate(byAngle: CGFloat.pi, duration: 0.8)))
        let star = Art.glow(radius: 14, color: .white, alpha: 1)
        star.position = CGPoint(x: 40, y: 260)
        marker.addChild(star)
        let tail = SKSpriteNode(texture: Art.texture("fx_streak"))
        tail.size = CGSize(width: 90, height: 16)
        tail.anchorPoint = CGPoint(x: 1, y: 0.5)
        tail.position = star.position
        tail.zRotation = atan2(-star.position.y, -star.position.x)
        tail.color = Palette.emberlight
        tail.colorBlendFactor = 1
        tail.blendMode = .add
        marker.addChild(tail)
        let fall = SKAction.move(to: .zero, duration: delay)
        fall.timingMode = .easeIn
        star.run(fall)
        tail.run(fall)
        fxLayer.addChild(marker)
        marker.run(SKAction.sequence([SKAction.wait(forDuration: delay), SKAction.removeFromParent()]))
    }

    private func spawnUltimateStrike(_ shape: HazardShape) {
        switch shape {
        case let .circle(center, radius):
            switch sim.weapon.kind {
            case .staff:
                effects.starfall(at: center.point, radius: CGFloat(radius))
                shake(strength: 4, duration: 0.1)
                AudioManager.shared.play(.starImpact)
            case .daggers:
                effects.cuts(at: center.point, radius: CGFloat(radius))
                AudioManager.shared.play(.swingQuick, volume: 0.8)
            case .scythe, .greatsword:
                // The Harvest Moon vortex is already turning; each tick only ripples outward.
                effects.shockwave(at: center.point, radius: CGFloat(radius), color: Palette.voidBright, alpha: 0.35, duration: 0.25)
            }
        case let .line(origin, angle, length, halfWidth):
            effects.ruin(from: origin.point, angle: CGFloat(angle), length: CGFloat(length), halfWidth: CGFloat(halfWidth))
            shake(strength: 9, duration: 0.25)
            zoom.kick(0.7)
            hitStop = max(hitStop, 0.06)
            haptic(hapticHeavy)
            AudioManager.shared.play(.specialVerdict)
        case let .sector(origin, facing, halfAngle, radius):
            effects.slash(sim.weapon.kind, origin: origin.point, facing: CGFloat(facing), radius: CGFloat(radius), halfAngle: CGFloat(halfAngle))
        }
    }

    private func damageFlash() {
        let flash = SKShapeNode(rect: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
        flash.fillColor = Palette.blood.withAlphaComponent(0.22)
        flash.strokeColor = .clear
        flash.zPosition = 95
        addChild(flash)
        flash.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.25), SKAction.removeFromParent()]))
    }

    /// Only one headline at a time: a new one sends the last away quickly.
    private func clearBanner() {
        guard let old = activeBanner else { return }
        old.removeAllActions()
        old.run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.12), SKAction.removeFromParent()]))
        activeBanner = nil
    }

    /// `midFight` headlines sit high and small, clear of the fighters.
    private func showBanner(title: String, subtitle: String, color: UIColor, midFight: Bool = false) {
        clearBanner()
        let banner = Ornament.heading(title, size: midFight ? 19 : 24, color: color, dividerWidth: midFight ? 180 : 230,
                                      glow: color, subtitle: subtitle)
        // A soft shadow behind the words keeps them legible over bright effects.
        let shade = Art.glow(radius: 150, color: .black, alpha: 0.75)
        shade.blendMode = .alpha
        shade.yScale = 0.34
        shade.position = CGPoint(x: 0, y: -14)
        shade.zPosition = -1
        banner.addChild(shade)
        activeBanner = banner
        banner.position = CGPoint(x: 0, y: midFight ? arenaTopY - 46 : worldBase.y + 70)
        banner.zPosition = 150
        banner.alpha = 0
        banner.setScale(1.12)
        addChild(banner)
        let settle = SKAction.scale(to: 1, duration: 0.5)
        settle.timingMode = .easeOut
        banner.run(SKAction.sequence([SKAction.group([SKAction.fadeIn(withDuration: 0.3), settle]),
                                      SKAction.wait(forDuration: 1.2),
                                      SKAction.group([SKAction.fadeOut(withDuration: 0.5),
                                                      SKAction.moveBy(x: 0, y: 10, duration: 0.5)]),
                                      SKAction.removeFromParent()]))
    }

    private func showHint(_ text: String) {
        let hint = Labels.make(text, font: Fonts.bold, size: 12, color: Palette.bone)
        hint.position = CGPoint(x: 0, y: worldBase.y - 120)
        hint.zPosition = 150
        hint.alpha = 0
        addChild(hint)
        hint.run(SKAction.sequence([SKAction.wait(forDuration: 1.6),
                                    SKAction.fadeAlpha(to: 0.9, duration: 0.3),
                                    SKAction.wait(forDuration: 4),
                                    SKAction.fadeOut(withDuration: 0.6),
                                    SKAction.removeFromParent()]))
    }

    // MARK: - Touch input

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            let point = touch.location(in: self)
            switch mode {
            case .reward:
                if let overlay = lootOverlay {
                    overlay.handleTap(at: touch.location(in: overlay))
                } else if let overlay = rewardOverlay {
                    overlay.handleTap(at: touch.location(in: overlay))
                }
            case .paused:
                if let guide = guide {
                    guide.handleTap(at: touch.location(in: guide))
                    continue
                }
                guard let overlay = pauseOverlay else { continue }
                let local = touch.location(in: overlay)
                if overlay.guideButton.hitTest(local) {
                    overlay.guideButton.pressFeedback(.uiOpen)
                    let current = expedition
                    let pages = GuideContent.pages(build: current)
                    let start = pages.count - GuideContent.buildPages(current).count
                    let guideOverlay = GuideOverlay(size: size, pages: pages, start: start) { [weak self] in self?.guide = nil }
                    addChild(guideOverlay)
                    guide = guideOverlay
                } else if overlay.resumeButton.hitTest(local) {
                    overlay.resumeButton.pressFeedback(.uiClose)
                    resumeCombat()
                } else if overlay.abandonButton.hitTest(local) {
                    overlay.abandonButton.pressFeedback()
                    abandon()
                } else {
                    overlay.handleSettingsTap(local)
                }
            case .transitioning:
                if let overlay = descendOverlay {
                    overlay.handleTap(at: touch.location(in: overlay))
                } else {
                    fragmentOverlay?.handleTap()
                }
            case .playing:
                if let hud = hud, hud.isPulseButton(point) {
                    pulseQueued = true
                    hud.pulsePressed(ready: sim.canPulse)
                    continue
                }
                if let hud = hud, hud.isPauseButton(point) {
                    pauseCombat()
                    return
                }
                if moveTouch == nil {
                    moveTouch = touch
                    moveOrigin = point
                    moveVector = .zero
                    joystick.show(at: point)
                }
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard mode == .playing, let active = moveTouch, touches.contains(active) else { return }
        let point = active.location(in: self)
        var delta = point - moveOrigin
        var length = delta.length
        let radius = CombatScene.joystickRadius

        // The joystick base follows the finger if it drifts too far.
        if length > radius * 1.4 {
            let excess = length - radius * 1.4
            moveOrigin = moveOrigin + delta * (excess / length)
            delta = point - moveOrigin
            length = delta.length
        }

        if length < CombatScene.joystickDeadZone {
            moveVector = .zero
        } else {
            let magnitude = min(1, (length - CombatScene.joystickDeadZone) / (radius - CombatScene.joystickDeadZone))
            moveVector = Vec2(Double(delta.x / length * magnitude), Double(delta.y / length * magnitude))
        }
        let knob = length > radius ? delta * (radius / length) : delta
        joystick.update(origin: moveOrigin, knobOffset: knob)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let active = moveTouch, touches.contains(active) { releaseMovement() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let active = moveTouch, touches.contains(active) { releaseMovement() }
    }

    private func releaseMovement() {
        moveTouch = nil
        moveVector = .zero
        joystick.hide()
    }
}
