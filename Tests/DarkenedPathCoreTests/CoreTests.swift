import XCTest
@testable import DarkenedPathCore

final class GeometryTests: XCTestCase {
    func testSectorContainsPointInFront() {
        XCTAssertTrue(Geometry.circleIntersectsSector(center: Vec2(50, 0), radius: 5, origin: .zero,
                                                      facing: 0, halfAngle: 0.5, sectorRadius: 60))
    }

    func testSectorRejectsPointBehind() {
        XCTAssertFalse(Geometry.circleIntersectsSector(center: Vec2(-50, 0), radius: 5, origin: .zero,
                                                       facing: 0, halfAngle: 0.5, sectorRadius: 60))
    }

    func testLineHazardHitsCircleNearSegment() {
        let line = HazardShape.line(origin: .zero, angle: 0, length: 100, halfWidth: 5)
        XCTAssertTrue(line.intersects(circleAt: Vec2(50, 12), radius: 8))
        XCTAssertFalse(line.intersects(circleAt: Vec2(50, 20), radius: 8))
        XCTAssertFalse(line.intersects(circleAt: Vec2(130, 0), radius: 8))
    }

    func testWrapAngle() {
        XCTAssertEqual(Geometry.wrapAngle(2.5 * Double.pi), 0.5 * Double.pi, accuracy: 1e-9)
        XCTAssertEqual(Geometry.angleDifference(0.1, -0.1), 0.2, accuracy: 1e-9)
    }
}

final class RNGTests: XCTestCase {
    func testSameSeedSameSequence() {
        var a = SplitMix64(seed: 42)
        var b = SplitMix64(seed: 42)
        for _ in 0..<100 { XCTAssertEqual(a.next(), b.next()) }
    }

    func testUnitRange() {
        var rng = SplitMix64(seed: 7)
        for _ in 0..<1000 {
            let v = rng.nextUnit()
            XCTAssertGreaterThanOrEqual(v, 0)
            XCTAssertLessThan(v, 1)
        }
    }
}

final class CombatTests: XCTestCase {
    private func makeSim(encounter: EncounterDef = Expedition.battleTiers[0][0],
                         upgrades: [UpgradeID] = [],
                         energy: Double = 0,
                         seed: UInt64 = 1) -> CombatSimulation {
        let mods = Modifiers(upgrades: upgrades)
        let maxHP = Tuning.Player.baseMaxHP * mods.maxHPMultiplier
        return CombatSimulation(encounter: encounter, weapon: .oathbreaker, modifiers: mods,
                                playerHP: maxHP, maxHP: maxHP, energy: energy, seed: seed)
    }

    func testPulseNeedsFullEnergy() {
        var sim = makeSim(energy: 50)
        let events = sim.step(CombatInput(pulse: true), dt: 1.0 / 60)
        XCTAssertFalse(events.contains { if case .pulse = $0 { return true } else { return false } })
        XCTAssertEqual(sim.energy, 50, accuracy: 1e-9)
    }

    func testPulseConsumesEnergy() {
        var sim = makeSim(energy: Tuning.Lantern.maxEnergy)
        let events = sim.step(CombatInput(pulse: true), dt: 1.0 / 60)
        XCTAssertTrue(events.contains { if case .pulse = $0 { return true } else { return false } })
        XCTAssertEqual(sim.energy, 0, accuracy: 1e-9)
    }

    func testWavesSpawnThroughTelegraphs() {
        var sim = makeSim()
        var sawSummonHazard = false
        var sawSpawn = false
        for _ in 0..<180 {
            let events = sim.step(CombatInput(), dt: 1.0 / 60)
            if sim.hazards.contains(where: { $0.isSummon }) { sawSummonHazard = true }
            if events.contains(where: { if case .enemySpawned = $0 { return true } else { return false } }) { sawSpawn = true }
        }
        XCTAssertTrue(sawSummonHazard, "Enemies must be announced before they appear")
        XCTAssertTrue(sawSpawn)
        for enemy in sim.enemies {
            XCTAssertGreaterThan(enemy.position.distance(to: sim.player.position), 60)
        }
    }

    func testStandingStillAutoAttacks() {
        var sim = makeSim()
        var slashes = 0
        for _ in 0..<(60 * 30) {
            let events = sim.step(CombatInput(), dt: 1.0 / 60)
            slashes += events.filter { if case .playerSlash = $0 { return true } else { return false } }.count
            if sim.outcome != .ongoing { break }
        }
        XCTAssertGreaterThan(slashes, 0)
        XCTAssertGreaterThan(sim.kills, 0)
    }

    func testMovingNeverAttacks() {
        var sim = makeSim()
        var slashes = 0
        for frame in 0..<(60 * 10) {
            // Circle the arena constantly.
            let angle = Double(frame) / 60.0
            let events = sim.step(CombatInput(move: Vec2.fromAngle(angle)), dt: 1.0 / 60)
            slashes += events.filter { if case .playerSlash = $0 { return true } else { return false } }.count
            if sim.outcome != .ongoing { break }
        }
        XCTAssertEqual(slashes, 0, "The Vessel only strikes when it stops moving")
    }

    func testSameSeedSameFight() {
        var a = makeSim(seed: 99)
        var b = makeSim(seed: 99)
        for frame in 0..<(60 * 20) {
            let move = frame % 120 < 60 ? Vec2(1, 0) : Vec2.zero
            _ = a.step(CombatInput(move: move), dt: 1.0 / 60)
            _ = b.step(CombatInput(move: move), dt: 1.0 / 60)
        }
        XCTAssertEqual(a.player, b.player)
        XCTAssertEqual(a.enemies, b.enemies)
        XCTAssertEqual(a.kills, b.kills)
    }

    func testBossRoomCanBeFoughtHeadless() {
        var sim = makeSim(encounter: Expedition.boss, seed: 3)
        var sawBoss = false
        for _ in 0..<(60 * 20) {
            _ = sim.step(CombatInput(), dt: 1.0 / 60)
            if sim.boss != nil { sawBoss = true }
            if sim.outcome != .ongoing { break }
        }
        XCTAssertTrue(sawBoss)
    }
}

final class ProgressionTests: XCTestCase {
    func testBloodDebtTradesHealthForDamage() {
        let mods = Modifiers(upgrades: [.bloodDebt])
        XCTAssertEqual(mods.damageMultiplier, 1.35, accuracy: 1e-9)
        XCTAssertEqual(mods.maxHPMultiplier, 0.75, accuracy: 1e-9)
    }

    func testChoosingBloodDebtClampsHP() {
        var run = RunState(seed: 1)
        run.choose(.upgrade(.bloodDebt))
        XCTAssertEqual(run.maxHP, 75, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(run.hp, run.maxHP)
    }

    func testRewardsNeverOfferOwnedUpgrades() {
        var run = RunState(seed: 5)
        for upgrade in [UpgradeID.emberheart, .echoFlame, .soulVessel] { run.choose(.upgrade(upgrade)) }
        for _ in 0..<50 {
            for option in run.rollRewards() {
                if case .upgrade(let id) = option {
                    XCTAssertFalse([UpgradeID.emberheart, .echoFlame, .soulVessel].contains(id))
                }
            }
        }
    }

    func testRewardsAlwaysOfferChoices() {
        var run = RunState(seed: 8)
        for upgrade in UpgradeID.allCases { run.choose(.upgrade(upgrade)) }
        XCTAssertFalse(run.rollRewards().isEmpty)
    }

    func testSaveRoundTrip() throws {
        var save = SaveData()
        _ = save.record(RunState(seed: 1), victory: true)
        let data = try JSONEncoder().encode(save)
        XCTAssertEqual(try JSONDecoder().decode(SaveData.self, from: data), save)
    }

    func testOldSavesStillLoad() throws {
        let old = #"{"expeditions":3,"victories":1,"unlockedFragments":1,"discoveredUpgrades":[]}"#
        let save = try JSONDecoder().decode(SaveData.self, from: Data(old.utf8))
        XCTAssertEqual(save.expeditions, 3)
        XCTAssertEqual(save.unlockedWeapons, ["oathbreaker"])
    }
}

final class DungeonTests: XCTestCase {
    func testEveryRoomIsReachableAndEveryPathEndsAtTheBoss() {
        for seed in UInt64(1)...50 {
            let map = DungeonMap.generate(seed: seed)
            XCTAssertEqual(map.layer(0).count, 1)
            XCTAssertEqual(map.layer(map.layerCount - 1).map { $0.type }, [.boss])
            var reachable: Set<Int> = [map.entranceID]
            var frontier = [map.entranceID]
            while let id = frontier.popLast() {
                let node = map.node(id)
                if node.type != .boss { XCTAssertFalse(node.next.isEmpty, "Dead end at \(node.type)") }
                for next in node.next {
                    XCTAssertEqual(map.node(next).layer, node.layer + 1)
                    if reachable.insert(next).inserted { frontier.append(next) }
                }
            }
            XCTAssertEqual(reachable.count, map.nodes.count, "Seed \(seed) has an unreachable room")
        }
    }

    func testCombatRoomsHaveEncounters() {
        let map = DungeonMap.generate(seed: 11)
        for node in map.nodes {
            XCTAssertEqual(node.encounter != nil, node.type.isCombat)
        }
    }

    func testSameSeedSameMap() {
        XCTAssertEqual(DungeonMap.generate(seed: 4), DungeonMap.generate(seed: 4))
    }

    func testTravelOnlyAlongLinks() {
        var run = RunState(seed: 2)
        let unlinked = run.map.nodes.first { !run.currentNode.next.contains($0.id) && $0.id != run.currentNodeID }!
        XCTAssertFalse(run.travel(to: unlinked.id))
        let next = run.nextChoices[0].id
        XCTAssertTrue(run.travel(to: next))
        XCTAssertEqual(run.currentNodeID, next)
        XCTAssertEqual(run.path.count, 2)
    }
}

final class RoomRewardTests: XCTestCase {
    private func run(standingOn type: RoomType, seed: UInt64 = 3) -> RunState {
        for s in seed..<(seed + 200) {
            var run = RunState(seed: s)
            // Walk the first available path until we stand on the wanted type.
            while run.currentNode.type != type, let next = run.nextChoices.first(where: { $0.type == type }) ?? run.nextChoices.first {
                run.travel(to: next.id)
            }
            if run.currentNode.type == type { return run }
        }
        XCTFail("No \(type) room found")
        return RunState(seed: seed)
    }

    func testTreasureOffersRelicsOrEnhancements() {
        var r = run(standingOn: .treasure)
        for option in r.rollRewards() {
            guard case .upgrade(let id) = option else { return XCTFail("Treasure should offer upgrades") }
            XCTAssertTrue(id.category == .relic || id.category == .enhancement)
        }
    }

    func testShrineOffersOneBlessingAndCurses() {
        var r = run(standingOn: .shrine)
        let options = r.rollRewards()
        let categories = options.compactMap { option -> UpgradeCategory? in
            if case .upgrade(let id) = option { return id.category } else { return nil }
        }
        XCTAssertEqual(categories.filter { $0 == .blessing }.count, 1)
        XCTAssertEqual(categories.filter { $0 == .curse }.count, 2)
    }

    func testRestOffersHealOrKindle() {
        var r = run(standingOn: .rest)
        let options = r.rollRewards()
        XCTAssertTrue(options.contains(.kindle))
        r.choose(.kindle)
        XCTAssertEqual(r.energy, Tuning.Lantern.maxEnergy, accuracy: 1e-9)
    }

    func testEliteGrantsTwoPicks() {
        let r = run(standingOn: .elite)
        XCTAssertEqual(r.rewardPicks, 2)
    }
}

final class BoonTests: XCTestCase {
    func testCleavingOathExtendsReach() {
        let plain = CombatSimulation(encounter: Expedition.battleTiers[0][0], weapon: .oathbreaker, modifiers: Modifiers(),
                                     playerHP: 100, maxHP: 100, energy: 0, seed: 1)
        let cleaving = CombatSimulation(encounter: Expedition.battleTiers[0][0], weapon: .oathbreaker,
                                        modifiers: Modifiers(upgrades: [.cleavingOath]),
                                        playerHP: 100, maxHP: 100, energy: 0, seed: 1)
        XCTAssertGreaterThan(cleaving.reach, plain.reach)
        XCTAssertGreaterThan(cleaving.arcHalfAngle, plain.arcHalfAngle)
    }

    func testFragileFateRaisesCritsAndDamageTaken() {
        let mods = Modifiers(upgrades: [.fragileFate])
        XCTAssertEqual(mods.critMultiplier, 2.5, accuracy: 1e-9)
        XCTAssertEqual(mods.damageTakenMultiplier, 1.25, accuracy: 1e-9)
    }

    func testEliteEnemiesAreTougher() {
        var sim = CombatSimulation(encounter: Expedition.elites[0], weapon: .oathbreaker, modifiers: Modifiers(),
                                   playerHP: 100, maxHP: 100, energy: 0, seed: 9)
        for _ in 0..<120 { _ = sim.step(CombatInput(), dt: 1.0 / 60) }
        let hollowling = sim.enemies.first { $0.kind == .hollowling }
        XCTAssertNotNil(hollowling)
        XCTAssertEqual(hollowling?.maxHP ?? 0, EnemyStats.of(.hollowling).maxHP * 1.3, accuracy: 1e-9)
    }

    func testWatcherChannelsSomething() {
        var sim = CombatSimulation(encounter: Expedition.elites[0], weapon: .oathbreaker, modifiers: Modifiers(),
                                   playerHP: 1000, maxHP: 1000, energy: 0, seed: 5)
        var channeled = false
        for _ in 0..<(60 * 15) {
            // Keep away from everything so the Watcher has time to act.
            let events = sim.step(CombatInput(move: Vec2(sim.player.position.x > 0 ? -1 : 1, 0)), dt: 1.0 / 60)
            if sim.hazards.contains(where: { h in
                if case .ward = h.effect { return true }
                if case .summon = h.effect, h.ownerID != nil { return true }
                return false
            }) { channeled = true }
            if events.contains(.playerDefeated) { break }
        }
        XCTAssertTrue(channeled)
    }
}

final class MilestoneFourTests: XCTestCase {
    private func staffSim(upgrades: [UpgradeID] = [], seed: UInt64 = 1) -> CombatSimulation {
        CombatSimulation(encounter: Expedition.battleTiers[0][0], weapon: .hollowStaff,
                         modifiers: Modifiers(upgrades: upgrades), playerHP: 100, maxHP: 100, energy: 0, seed: seed)
    }

    func testStaffAttacksFromRange() {
        var sim = staffSim()
        var casts = 0
        var closest = Double.infinity
        for _ in 0..<(60 * 20) {
            let events = sim.step(CombatInput(), dt: 1.0 / 60)
            casts += events.filter { if case .playerCast = $0 { return true } else { return false } }.count
            if casts == 1 {
                closest = min(closest, sim.enemies.map { $0.position.distance(to: sim.player.position) }.min() ?? .infinity)
            }
            if sim.outcome != .ongoing { break }
        }
        XCTAssertGreaterThan(casts, 0)
        XCTAssertGreaterThan(sim.kills, 0)
        XCTAssertGreaterThan(closest, 100, "The first bolt should fly before enemies close in")
    }

    func testSplittingBoltsFiresThree() {
        var sim = staffSim(upgrades: [.splittingBolts])
        for _ in 0..<(60 * 10) {
            let events = sim.step(CombatInput(), dt: 1.0 / 60)
            if events.contains(where: { if case .playerCast = $0 { return true } else { return false } }) {
                XCTAssertEqual(sim.projectiles.filter { $0.fromWeapon }.count, 3)
                return
            }
        }
        XCTFail("The staff never cast")
    }

    func testWeaponBoonsAreGatedByWeaponAndMastery() {
        XCTAssertFalse(UpgradeID.shockwave.isAvailable(weapon: .oathbreaker, masteryLevel: 1))
        XCTAssertTrue(UpgradeID.shockwave.isAvailable(weapon: .oathbreaker, masteryLevel: 2))
        XCTAssertFalse(UpgradeID.shockwave.isAvailable(weapon: .hollowStaff, masteryLevel: 4))
        XCTAssertTrue(UpgradeID.emberheart.isAvailable(weapon: .hollowStaff, masteryLevel: 1))

        var run = RunState(seed: 3, weapon: .hollowStaff, masteryLevel: 1)
        for _ in 0..<100 {
            for option in run.rollRewards() {
                if case .upgrade(let id) = option {
                    if let owner = id.weaponID {
                        XCTAssertEqual(owner, WeaponDef.hollowStaff.id)
                        XCTAssertEqual(id.masteryRequired, 1, "\(id) should be locked at mastery I")
                    }
                }
            }
        }
    }

    func testMasteryLevels() {
        XCTAssertEqual(WeaponMastery.level(forKills: 0), 1)
        XCTAssertEqual(WeaponMastery.level(forKills: 40), 2)
        XCTAssertEqual(WeaponMastery.level(forKills: 250), 4)
        XCTAssertNil(WeaponMastery.nextThreshold(forKills: 1000))
    }

    func testRerollOnlyAtMasteryThree() {
        var low = RunState(seed: 1, masteryLevel: 2)
        XCTAssertFalse(low.useReroll())
        var high = RunState(seed: 1, masteryLevel: 3)
        XCTAssertTrue(high.useReroll())
        XCTAssertFalse(high.useReroll())
    }

    func testFragmentsAreFoundInOrderAndTheBossAlwaysHasOne() {
        // Walk to the boss and search every room.
        var run = RunState(seed: 21, knownFragments: 2)
        var found: [Int] = []
        while true {
            if let fragment = run.searchForFragment() { found.append(fragment.number) }
            guard let next = run.nextChoices.first else { break }
            run.travel(to: next.id)
        }
        XCTAssertEqual(run.currentNode.type, .boss)
        XCTAssertFalse(found.isEmpty)
        XCTAssertEqual(found, Array(3..<(3 + found.count)))
    }

    func testNoFragmentsBeyondTheLast() {
        var run = RunState(seed: 5, knownFragments: MemoryFragment.all.count)
        while let next = run.nextChoices.first { run.travel(to: next.id) }
        XCTAssertNil(run.searchForFragment())
    }

    func testRecordingUnlocksStaffAndMastery() {
        var save = SaveData()
        XCTAssertFalse(save.isUnlocked(.hollowStaff))
        var run = save.makeRun(seed: 1, weapon: .oathbreaker)
        var sim = run.makeCombat()
        for _ in 0..<(60 * 60) where sim.outcome == .ongoing { _ = sim.step(CombatInput(), dt: 1.0 / 60) }
        run.absorb(sim)
        let record = save.record(run, victory: false)
        XCTAssertTrue(save.isUnlocked(.hollowStaff))
        XCTAssertEqual(record.newlyUnlockedWeapons, [.hollowStaff])
        XCTAssertEqual(save.kills(with: .oathbreaker), run.kills)
        XCTAssertEqual(save.expeditions, 1)
        // Unlocks are reported once.
        XCTAssertTrue(save.record(run, victory: false).newlyUnlockedWeapons.isEmpty)
    }

    func testFoundFragmentsSurviveDefeat() {
        var save = SaveData()
        var run = save.makeRun(seed: 9, weapon: .oathbreaker)
        while let next = run.nextChoices.first { run.travel(to: next.id) }
        _ = run.searchForFragment()
        _ = save.record(run, victory: false)
        XCTAssertEqual(save.unlockedFragments, 1)
    }
}

final class WeaponPassiveTests: XCTestCase {
    private func sim(_ weapon: WeaponDef, upgrades: [UpgradeID] = [], energy: Double = 0, seed: UInt64 = 1,
                     encounter: EncounterDef = Expedition.battleTiers[0][0]) -> CombatSimulation {
        CombatSimulation(encounter: encounter, weapon: weapon, modifiers: Modifiers(upgrades: upgrades),
                         playerHP: 5000, maxHP: 5000, energy: energy, seed: seed)
    }

    private func run(_ s: inout CombatSimulation, seconds: Double, input: CombatInput = CombatInput(),
                     until predicate: ([CombatEvent]) -> Bool = { _ in false }) -> Bool {
        for _ in 0..<Int(seconds * 60) {
            let events = s.step(input, dt: 1.0 / 60)
            if predicate(events) { return true }
            if s.outcome != .ongoing { return false }
        }
        return false
    }

    func testOathbreakerBuildsMomentumIntoVerdict() {
        var s = sim(.oathbreaker, encounter: Expedition.elites[1])
        XCTAssertTrue(run(&s, seconds: 40) { $0.contains { if case .weaponSpecial(.verdict, _, _, _) = $0 { return true }; return false } })
    }

    func testStaffFiresResonantOrbEveryFourthCast() {
        var s = sim(.hollowStaff)
        var orbSeen = false
        for _ in 0..<(60 * 30) {
            _ = s.step(CombatInput(), dt: 1.0 / 60)
            if s.projectiles.contains(where: { $0.burstRadius > 0 }) {
                orbSeen = true
                XCTAssertEqual(s.player.castCount % Tuning.Passives.resonanceEvery, 0)
                break
            }
            if s.outcome != .ongoing { break }
        }
        XCTAssertTrue(orbSeen)
    }

    func testReaperCollectsSoulsAndBursts() {
        var s = sim(.graveReaper, encounter: Expedition.battleTiers[0][0])
        XCTAssertTrue(run(&s, seconds: 90) { $0.contains { if case .weaponSpecial(.soulBurst, _, _, _) = $0 { return true }; return false } })
    }

    func testWraithfangBleedsAndShadowsteps() {
        var s = sim(.wraithfang)
        var bled = false
        var stepped = false
        // Alternate moving and stopping so Shadowstep has fresh stops to use.
        for frame in 0..<(60 * 40) {
            let moving = (frame / 45) % 3 == 0
            let events = s.step(CombatInput(move: moving ? Vec2(frame % 2 == 0 ? 1 : -1, 0.3) : .zero), dt: 1.0 / 60)
            for event in events {
                if case .enemyBleed = event { bled = true }
                if case .shadowstep = event { stepped = true }
            }
            if (bled && stepped) || s.outcome != .ongoing { break }
        }
        XCTAssertTrue(bled)
        XCTAssertTrue(stepped)
    }

    func testEveryWeaponUltimateDealsDamage() {
        for weapon in WeaponDef.all {
            var s = sim(weapon, energy: Tuning.Lantern.maxEnergy, encounter: Expedition.elites[0])
            // Let the first wave arrive, then fire the Lantern Art.
            _ = run(&s, seconds: 2.5)
            var started = false
            var hits = 0
            for frame in 0..<(60 * 4) {
                let events = s.step(CombatInput(pulse: frame == 0), dt: 1.0 / 60)
                for event in events {
                    if case .ultimateStarted(let kind) = event { started = true; XCTAssertEqual(kind, weapon.kind) }
                    if case .enemyHit = event { hits += 1 }
                }
            }
            XCTAssertTrue(started, "\(weapon.name) never started its ultimate")
            XCTAssertGreaterThan(hits, 1, "\(weapon.name) ultimate dealt no damage")
            XCTAssertNil(s.player.ultimate, "\(weapon.name) ultimate never ended")
        }
    }

    func testThousandCutsMakesYouUntouchable() {
        var s = sim(.wraithfang, energy: Tuning.Lantern.maxEnergy, encounter: Expedition.elites[0])
        _ = run(&s, seconds: 2.5)
        _ = s.step(CombatInput(pulse: true), dt: 1.0 / 60)
        XCTAssertGreaterThan(s.player.invulnerable, 0.2)
    }

    func testGlassLanternMakesPulseCheaper() {
        let s = sim(.oathbreaker, upgrades: [.glassLantern], energy: 75)
        XCTAssertTrue(s.canPulse)
    }
}

final class GearTests: XCTestCase {
    func testRarityDecidesAffixCount() {
        var rng = SplitMix64(seed: 3)
        for _ in 0..<200 {
            let item = Loot.roll(.boss, rng: &rng)
            XCTAssertEqual(item.affixes.count, item.rarity.affixCount)
            XCTAssertTrue(item.rarity.powerRange.contains(item.power))
            XCTAssertEqual(Set(item.affixes.map { $0.kind }).count, item.affixes.count, "affixes must not repeat")
        }
    }

    func testBossLootIsRicherThanRoomLoot() {
        var rng = SplitMix64(seed: 9)
        let average: (LootSource) -> Double = { source in
            var total = 0
            for _ in 0..<2000 { total += Loot.rollRarity(source, rng: &rng).rawValue }
            return Double(total) / 2000
        }
        XCTAssertGreaterThan(average(.boss), average(.room))
    }

    func testGearFoldsIntoModifiers() {
        let item = WeaponItem(id: "x", weaponID: "oathbreaker", rarity: .epic, power: 1.2,
                              affixes: [Affix(kind: .vigor, value: 10), Affix(kind: .alacrity, value: 0.1)],
                              name: "Test", temper: 2)
        let mods = Modifiers(upgrades: [UpgradeID](), gear: item)
        XCTAssertEqual(mods.damageMultiplier, 1.2 * 1.12, accuracy: 1e-9)
        XCTAssertEqual(mods.maxHPBonus, 10, accuracy: 1e-9)
        XCTAssertEqual(mods.cooldownMultiplier, 0.9, accuracy: 1e-9)
        let run = RunState(seed: 1, gear: item)
        XCTAssertEqual(run.maxHP, 110, accuracy: 1e-9)
        XCTAssertEqual(run.hp, 110, accuracy: 1e-9)
    }

    func testEquipReplacesAndSalvagesTheOldItem() {
        var save = SaveData()
        let rare = WeaponItem(id: "a", weaponID: "graveReaper", rarity: .rare, power: 1.1, affixes: [], name: "A")
        let epic = WeaponItem(id: "b", weaponID: "graveReaper", rarity: .epic, power: 1.18, affixes: [], name: "B")
        XCTAssertEqual(save.equip(rare), 0)
        XCTAssertTrue(save.isUnlocked(.graveReaper), "Equipping a find unlocks its family")
        XCTAssertEqual(save.equip(epic), Rarity.rare.salvageValue)
        XCTAssertEqual(save.equipped(.graveReaper).id, "b")
        XCTAssertEqual(save.embers, Rarity.rare.salvageValue)
    }

    func testTemperCostsEmbersAndCaps() {
        var save = SaveData()
        save.embers = 1000
        for _ in 0..<Tuning.Loot.maxTemper { XCTAssertTrue(save.temper(.oathbreaker)) }
        XCTAssertFalse(save.temper(.oathbreaker))
        XCTAssertEqual(save.equipped(.oathbreaker).temper, Tuning.Loot.maxTemper)
        XCTAssertEqual(save.embers, 1000 - (20 + 40 + 60 + 80 + 100))
    }

    func testBossAlwaysDropsLoot() {
        var run = RunState(seed: 4)
        while let next = run.nextChoices.first { run.travel(to: next.id) }
        XCTAssertEqual(run.currentNode.type, .boss)
        XCTAssertFalse(run.rollLoot().isEmpty)
        XCTAssertFalse(run.spoils.isEmpty)
    }

    func testFoundSealedWeaponUnlocksOnRecord() {
        var save = SaveData()
        var run = RunState(seed: 6)
        while let next = run.nextChoices.first { run.travel(to: next.id) }
        let found = run.rollLoot()
        let record = save.record(run, victory: true)
        for item in found { XCTAssertTrue(save.isUnlocked(item.weapon)) }
        XCTAssertFalse(record.newlyUnlockedWeapons.isEmpty)
    }
}

final class MasteryEnhancementTests: XCTestCase {
    private func sim(_ weapon: WeaponDef, upgrades: [UpgradeID], energy: Double = 0,
                     encounter: EncounterDef = Expedition.battleTiers[0][0]) -> CombatSimulation {
        CombatSimulation(encounter: encounter, weapon: weapon, modifiers: Modifiers(upgrades: upgrades),
                         playerHP: 5000, maxHP: 5000, energy: energy, seed: 3)
    }

    func testEveryWeaponHasSixEnhancementsAcrossMastery() {
        for weapon in WeaponDef.all {
            let own = UpgradeID.allCases.filter { $0.weaponID == weapon.id }
            XCTAssertEqual(own.count, 6, weapon.name)
            XCTAssertTrue(own.allSatisfy { $0.category == .enhancement })
            XCTAssertEqual(own.filter { $0.masteryRequired == 1 }.count, 2, weapon.name)
            XCTAssertEqual(Set(own.map { $0.masteryRequired }), [1, 2, 3, 4], weapon.name)
        }
    }

    func testGlyphsAndNamesAreUnique() {
        XCTAssertEqual(Set(UpgradeID.allCases.map { $0.glyph }).count, UpgradeID.allCases.count)
        XCTAssertEqual(Set(UpgradeID.allCases.map { $0.displayName }).count, UpgradeID.allCases.count)
    }

    func testUnbrokenVowRaisesMomentumCap() {
        let s = sim(.oathbreaker, upgrades: [.unbrokenVow])
        XCTAssertEqual(s.momentumMax, 3)
        XCTAssertEqual(s.passiveCharge.max, 3)
    }

    func testHarmonicCoreMakesEveryThirdCastAnOrb() {
        var s = sim(.hollowStaff, upgrades: [.harmonicCore])
        var orb = false
        for _ in 0..<(60 * 30) {
            _ = s.step(CombatInput(), dt: 1.0 / 60)
            if s.projectiles.contains(where: { $0.burstRadius > 0 }) {
                orb = true
                XCTAssertEqual(s.player.castCount % 3, 0)
                break
            }
            if s.outcome != .ongoing { break }
        }
        XCTAssertTrue(orb)
    }

    func testConstellationAddsStars() {
        var s = sim(.hollowStaff, upgrades: [.constellation], energy: Tuning.Lantern.maxEnergy, encounter: Expedition.elites[0])
        for _ in 0..<150 { _ = s.step(CombatInput(), dt: 1.0 / 60) }
        var markers = 0
        for frame in 0..<60 {
            for event in s.step(CombatInput(pulse: frame == 0), dt: 1.0 / 60) {
                if case .ultimateMarker = event { markers += 1 }
            }
        }
        XCTAssertEqual(markers, Tuning.Ultimates.starCount + Tuning.Mastery2.constellationStars)
    }

    func testDeathOfAThousandStrikesTenTimes() {
        var s = sim(.wraithfang, upgrades: [.deathOfAThousand], energy: Tuning.Lantern.maxEnergy)
        for _ in 0..<150 { _ = s.step(CombatInput(), dt: 1.0 / 60) }
        _ = s.step(CombatInput(pulse: true), dt: 1.0 / 60)
        XCTAssertEqual(s.player.ultimate?.targets.count, Tuning.Mastery2.thousandTargets)
    }

    func testEclipseWidensHarvestMoon() {
        let plain = sim(.graveReaper, upgrades: [])
        let eclipse = sim(.graveReaper, upgrades: [.eclipse])
        XCTAssertGreaterThan(eclipse.moonRadius, plain.moonRadius)
    }

    func testOpenVeinsRaisesBleedCap() {
        XCTAssertEqual(sim(.wraithfang, upgrades: [.openVeins]).bleedMaxStacks, Tuning.Passives.bleedMaxStacks + 3)
    }

    func testCrimsonBurstTriggersOnBleedingKill() {
        var s = sim(.wraithfang, upgrades: [.crimsonBurst, .hemorrhage])
        var burst = false
        for frame in 0..<(60 * 60) {
            let moving = (frame / 45) % 3 == 0
            for event in s.step(CombatInput(move: moving ? Vec2(frame % 2 == 0 ? 1 : -1, 0.3) : .zero), dt: 1.0 / 60) {
                if case .weaponSpecial(.crimsonBurst, _, _, _) = event { burst = true }
            }
            if burst || s.outcome != .ongoing { break }
        }
        XCTAssertTrue(burst)
    }

    func testBattleRewardsOftenOfferAnEnhancement() {
        var offered = 0
        for seed in 0..<60 {
            var run = RunState(seed: UInt64(seed), weapon: .oathbreaker, masteryLevel: 4)
            let options = run.rollRewards()
            if options.contains(where: { if case .upgrade(let id) = $0 { return id.category == .enhancement }; return false }) {
                offered += 1
            }
        }
        XCTAssertGreaterThan(offered, 30)
    }
}

final class RegionTests: XCTestCase {
    func testOssuaryMapUsesItsOwnRooms() {
        let map = DungeonMap.generate(seed: 9, template: Region.ossuary.template, region: .ossuary)
        let kinds = Set(map.nodes.compactMap { $0.encounter }.flatMap { $0.waves.flatMap { $0 } })
        XCTAssertTrue(kinds.contains(.drownedHusk))
        XCTAssertTrue(kinds.contains(.drownedMatriarch))
        XCTAssertFalse(kinds.contains(.graveWarden))
    }

    func testDescendMovesToTheOssuaryAndHeals() {
        var run = RunState(seed: 4, weapon: .oathbreaker)
        XCTAssertFalse(run.canDescend)
        run.descend()
        XCTAssertEqual(run.region, .ossuary)
        XCTAssertEqual(run.roomNumber, 1)
        XCTAssertFalse(run.canDescend)
    }

    func testDyingDeepForfeitsDeepSpoilsOnly() {
        var run = RunState(seed: 5, weapon: .oathbreaker)
        // Walk to the boss and take its loot.
        while !run.isFinalRoom { run.travel(to: run.nextChoices[0].id) }
        let first = run.rollLoot()
        XCTAssertFalse(first.isEmpty)
        run.descend()
        while !run.isFinalRoom { run.travel(to: run.nextChoices[0].id) }
        let deep = run.rollLoot()
        XCTAssertGreaterThanOrEqual(deep.count, 2, "The Matriarch always drops two")
        run.forfeitDeepSpoils()
        XCTAssertEqual(run.spoils.count, first.count)
    }

    func testMatriarchUsesEveryPattern() {
        var s = CombatSimulation(encounter: Expedition.ossuaryBoss, weapon: .oathbreaker, modifiers: Modifiers(),
                                 playerHP: 99999, maxHP: 99999, energy: 0, seed: 2)
        var seen = Set<String>()
        for _ in 0..<(60 * 90) {
            _ = s.step(CombatInput(), dt: 1.0 / 60)
            if let boss = s.boss, let pattern = boss.lastPattern { seen.insert(pattern.rawValue) }
            if s.outcome != .ongoing { break }
        }
        XCTAssertTrue(seen.isSuperset(of: ["tidalSweep", "radialBurst", "maelstrom", "drownedSummon"]), "\(seen)")
    }

    func testHuskLeavesBrineAndLancerFiresAFan() {
        let encounter = EncounterDef(name: "test", waves: [[.drownedHusk, .boneLancer]], isBoss: false)
        var s = CombatSimulation(encounter: encounter, weapon: .oathbreaker, modifiers: Modifiers(),
                                 playerHP: 99999, maxHP: 99999, energy: 0, seed: 7)
        var brine = false
        var fan = false
        for _ in 0..<(60 * 60) {
            _ = s.step(CombatInput(), dt: 1.0 / 60)
            let lancerLines = s.hazards.filter {
                if case .projectile = $0.effect, case .line = $0.shape { return true }
                return false
            }
            if lancerLines.count >= 3 { fan = true }
            if s.enemies.contains(where: { $0.kind == .drownedHusk && !$0.isAlive })
                || (s.kills > 0 && s.hazards.contains(where: { $0.ownerID == nil && !$0.isSummon })) {
                brine = true
            }
            if (brine && fan) || s.outcome != .ongoing { break }
        }
        XCTAssertTrue(fan)
        XCTAssertTrue(brine)
    }

    func testSaveRemembersTheDeepestRegion() {
        var save = SaveData()
        var run = RunState(seed: 1, weapon: .oathbreaker)
        run.descend()
        _ = save.record(run, victory: true)
        XCTAssertEqual(save.deepestRegion, 1)
        let data = try! JSONEncoder().encode(save)
        XCTAssertEqual(try! JSONDecoder().decode(SaveData.self, from: data).deepestRegion, 1)
    }
}

final class TalentTests: XCTestCase {
    private func ranks(_ list: [(Talent, Int)]) -> TalentRanks {
        var r = TalentRanks()
        for (talent, n) in list { for _ in 0..<n { r.raise(talent) } }
        return r
    }

    func testBuyingSpendsEmbersAndCaps() {
        var save = SaveData()
        save.embers = 1000
        XCTAssertTrue(save.buy(.vitality))
        XCTAssertEqual(save.embers, 970)
        XCTAssertTrue(save.buy(.vitality))
        XCTAssertTrue(save.buy(.vitality))
        XCTAssertFalse(save.buy(.vitality), "Vitality caps at three ranks")
        XCTAssertEqual(save.talents.rank(.vitality), 3)
        save.embers = 10
        XCTAssertFalse(save.buy(.boonSeeker))
    }

    func testTalentsShapeTheRun() {
        let run = RunState(seed: 1, weapon: .oathbreaker,
                           talents: ranks([(.vitality, 2), (.keenEdge, 1), (.kindledHeart, 2), (.wiseChoice, 1)]))
        XCTAssertEqual(run.maxHP, Tuning.Player.baseMaxHP + 16)
        XCTAssertEqual(run.hp, run.maxHP)
        XCTAssertEqual(run.modifiers.damageMultiplier, 1.04, accuracy: 1e-9)
        XCTAssertEqual(run.energy, 50)
        XCTAssertEqual(run.rerollsRemaining, 1)
    }

    func testBoonSeekerOffersFour() {
        var run = RunState(seed: 2, weapon: .oathbreaker, talents: ranks([(.boonSeeker, 1)]))
        XCTAssertEqual(run.rollRewards().count, 4)
    }

    func testSecondWindSavesOnce() {
        let encounter = EncounterDef(name: "t", waves: [[.hollowling, .hollowling, .hollowling]], isBoss: false)
        var s = CombatSimulation(encounter: encounter, weapon: .oathbreaker, modifiers: Modifiers(),
                                 playerHP: 1, maxHP: 100, energy: 0, seed: 3)
        s.secondWindAvailable = true
        var saved = false
        for _ in 0..<(60 * 40) {
            for event in s.step(CombatInput(), dt: 1.0 / 60) {
                if case .secondWind = event { saved = true }
            }
            if s.outcome != .ongoing { break }
        }
        XCTAssertTrue(saved)
        XCTAssertTrue(s.secondWindUsed)
    }

    func testExpeditionsEarnEmbersAndOldSavesLoad() {
        var save = SaveData()
        var run = RunState(seed: 1, weapon: .oathbreaker)
        while !run.isFinalRoom { run.travel(to: run.nextChoices[0].id) }
        let record = save.record(run, victory: false)
        XCTAssertGreaterThan(record.embersEarned, 0)
        XCTAssertEqual(save.embers, record.embersEarned)
        let old = #"{"expeditions": 2, "embers": 15}"#.data(using: .utf8)!
        let loaded = try! JSONDecoder().decode(SaveData.self, from: old)
        XCTAssertEqual(loaded.talents.total, 0)
        XCTAssertEqual(loaded.embers, 15)
    }

    func testScavengerMultipliesEmbers() {
        var plain = RunState(seed: 1, weapon: .oathbreaker)
        var rich = RunState(seed: 1, weapon: .oathbreaker, talents: ranks([(.scavenger, 2)]))
        for _ in 0..<3 {
            plain.travel(to: plain.nextChoices[0].id)
            rich.travel(to: rich.nextChoices[0].id)
        }
        XCTAssertEqual(Double(rich.embersEarned), Double(plain.embersEarned) * 1.5, accuracy: 1)
    }
}
