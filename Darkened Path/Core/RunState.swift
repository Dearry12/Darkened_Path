//
//  RunState.swift
//  Darkened Path — Core
//
//  Run progression (reset every expedition, GDD §7.1) and permanent
//  progression (kept between expeditions, GDD §7.2).
//

import Foundation

struct RunState {
    let seed: UInt64
    let weapon: WeaponDef
    private(set) var map: DungeonMap
    /// The region being explored; descending after a boss moves to the next.
    private(set) var region: Region = .catacombs
    /// Spoils found before entering the current region; deeper finds are lost on death.
    private(set) var spoilsKeptOnDeath = 0

    private(set) var currentNodeID: Int
    /// Rooms entered so far, in order (the path drawn on the map).
    private(set) var path: [Int]
    private(set) var upgrades: [UpgradeID] = []
    private(set) var hp: Double
    private(set) var energy: Double = 0
    private(set) var kills = 0
    private(set) var elapsed: Double = 0
    /// Mastery level with `weapon` at the start of the expedition.
    let masteryLevel: Int
    private(set) var rerollsRemaining: Int
    /// How many fragments were already known before this expedition.
    let knownFragments: Int
    /// Fragments discovered during this expedition, in order.
    private(set) var foundFragments: [MemoryFragment] = []
    /// The equipped weapon item this expedition was started with.
    let gear: WeaponItem?
    /// Weapons found during the expedition, decided on at the end.
    private(set) var spoils: [WeaponItem] = []

    /// Sanctum talents in effect for this expedition.
    let talents: TalentRanks
    /// Second Wind (talent): still unused this expedition.
    private(set) var secondWindReady: Bool

    private var rng: SplitMix64

    init(seed: UInt64, weapon: WeaponDef = .oathbreaker, masteryLevel: Int = 1,
         knownFragments: Int = 0, gear: WeaponItem? = nil, map: DungeonMap? = nil,
         talents: TalentRanks = TalentRanks()) {
        self.seed = seed
        self.weapon = weapon
        self.gear = gear
        self.talents = talents
        self.secondWindReady = talents.rank(.secondWind) > 0
        self.masteryLevel = masteryLevel
        self.rerollsRemaining = (masteryLevel >= Tuning.Mastery.rerollLevel ? 1 : 0) + talents.rank(.wiseChoice)
        self.knownFragments = knownFragments
        let dungeon = map ?? DungeonMap.generate(seed: seed)
        self.map = dungeon
        self.currentNodeID = dungeon.entranceID
        self.path = [dungeon.entranceID]
        self.rng = SplitMix64(seed: seed)
        var startMods = Modifiers(upgrades: [UpgradeID](), gear: gear)
        startMods.apply(talents)
        self.hp = (Tuning.Player.baseMaxHP + startMods.maxHPBonus) * startMods.maxHPMultiplier
        self.energy = min(Tuning.Lantern.maxEnergy, Tuning.Talents.kindledEnergy * Double(talents.rank(.kindledHeart)))
    }

    var modifiers: Modifiers {
        var mods = Modifiers(upgrades: upgrades, gear: gear)
        mods.apply(talents)
        return mods
    }
    var maxHP: Double {
        let mods = modifiers
        return (Tuning.Player.baseMaxHP + mods.maxHPBonus) * mods.maxHPMultiplier
    }
    var currentNode: MapNode { map.node(currentNodeID) }
    var currentEncounter: EncounterDef? { currentNode.encounter }
    /// 1-based depth of the current room.
    var roomNumber: Int { currentNode.layer + 1 }
    var totalRooms: Int { map.layerCount }
    var isFinalRoom: Bool { currentNode.type == .boss }
    /// After this region's boss, the expedition may go deeper.
    var canDescend: Bool { isFinalRoom && region.next != nil }
    /// True once the first region's boss has fallen: the expedition counts as a victory.
    var bossDefeated: Bool { region != .catacombs || (isFinalRoom && clearedFinalRoom) }
    private(set) var clearedFinalRoom = false
    var nextChoices: [MapNode] { currentNode.next.map { map.node($0) } }

    /// Builds the simulation for the current (combat) room. Each room draws its
    /// own seed from the run RNG, so a whole expedition replays from one seed.
    mutating func makeCombat() -> CombatSimulation {
        guard let encounter = currentEncounter else {
            preconditionFailure("makeCombat called on a non-combat room")
        }
        var combat = CombatSimulation(encounter: encounter,
                                      weapon: weapon,
                                      modifiers: modifiers,
                                      playerHP: hp,
                                      maxHP: maxHP,
                                      energy: energy,
                                      seed: rng.next())
        combat.secondWindAvailable = secondWindReady
        return combat
    }

    /// Carries the result of a finished room back into the run.
    mutating func absorb(_ combat: CombatSimulation) {
        hp = combat.player.hp
        energy = combat.energy
        kills += combat.kills
        elapsed += combat.time
        if combat.secondWindUsed { secondWindReady = false }
        if combat.outcome == .cleared {
            hp = min(maxHP, hp + Tuning.Room.clearHeal + Tuning.Talents.mendingHeal * Double(talents.rank(.mendingLight)))
            if isFinalRoom { clearedFinalRoom = true }
        }
    }

    private var luckBonus: Double { Tuning.Talents.luckyDrop * Double(talents.rank(.luckyFind)) }

    /// Embers this expedition earns: floors cleared, kills, bosses felled, Scavenger.
    var embersEarned: Int {
        let floors = Double(region.index * Tuning.Regions.floorsPerRegion + max(0, roomNumber - (clearedFinalRoom ? 0 : 1)))
        let bosses = Double(region.index + (clearedFinalRoom ? 1 : 0))
        let base = floors * Tuning.Embers.perFloor + Double(kills) * Tuning.Embers.perKill + bosses * Tuning.Embers.perBoss
        return Int((base * (1 + Tuning.Talents.scavengerEmbers * Double(talents.rank(.scavenger)))).rounded())
    }

    /// Goes down into the next region: a new map, a breath of rest.
    mutating func descend() {
        guard let next = region.next else { return }
        region = next
        map = DungeonMap.generate(seed: seed &+ 0x9E37_79B9 &* UInt64(next.index + 1), template: next.template, region: next)
        currentNodeID = map.entranceID
        path = [map.entranceID]
        spoilsKeptOnDeath = spoils.count
        clearedFinalRoom = false
        hp = min(maxHP, hp + maxHP * Tuning.Regions.descentHeal)
    }

    /// Dying below the first region loses what was found down there.
    mutating func forfeitDeepSpoils() {
        guard region != .catacombs else { return }
        spoils = Array(spoils.prefix(spoilsKeptOnDeath))
    }

    /// Moves to a room on the next layer. Returns false if it isn't connected.
    @discardableResult
    mutating func travel(to nodeID: Int) -> Bool {
        guard currentNode.next.contains(nodeID) else { return false }
        currentNodeID = nodeID
        path.append(nodeID)
        return true
    }

    /// Reward choices for the current room. Battle and elite rooms offer any
    /// boon (Mend replaces one when HP is low); treasure offers relics and
    /// weapon enhancements; shrines pair a blessing with curses; rest rooms
    /// trade healing against a full lantern.
    mutating func rollRewards() -> [RewardOption] {
        let mend = RewardOption.mend(Tuning.Rewards.mendAmount)
        let count = Tuning.Rewards.choices

        switch currentNode.type {
        case .rest:
            return [.mend((maxHP * Tuning.Rewards.restHealFraction).rounded()), .kindle]

        case .treasure:
            var pool = available { $0 == .relic || $0 == .enhancement }
            rng.shuffle(&pool)
            var options = pool.prefix(count).map { RewardOption.upgrade($0) }
            if options.count < count {
                var rest = available { $0 != .relic && $0 != .enhancement }
                rng.shuffle(&rest)
                options += rest.prefix(count - options.count).map { RewardOption.upgrade($0) }
            }
            return options.isEmpty ? [mend] : options

        case .shrine:
            var blessings = available { $0 == .blessing }
            var curses = available { $0 == .curse }
            rng.shuffle(&blessings)
            rng.shuffle(&curses)
            var options = blessings.prefix(1).map { RewardOption.upgrade($0) }
            options += curses.prefix(count - options.count).map { RewardOption.upgrade($0) }
            if options.count < count {
                var others = available { $0 != .curse }.filter { id in !options.contains(.upgrade(id)) }
                rng.shuffle(&others)
                options += others.prefix(count - options.count).map { RewardOption.upgrade($0) }
            }
            return options.isEmpty ? [mend] : options

        case .battle, .elite, .boss:
            var pool = available { _ in true }
            rng.shuffle(&pool)
            let offered = count + talents.rank(.boonSeeker)
            var picked = Array(pool.prefix(offered))
            // Weapon enhancements are the heart of a build: offer one often.
            let enhancements = pool.filter { $0.category == .enhancement }
            if !picked.contains(where: { $0.category == .enhancement }), !enhancements.isEmpty, !picked.isEmpty,
               rng.chance(Tuning.Rewards.enhancementChance) {
                picked[0] = enhancements[rng.int(below: enhancements.count)]
            }
            var options: [RewardOption] = picked.map { RewardOption.upgrade($0) }
            if hp < maxHP * Tuning.Rewards.mendThreshold {
                if options.count >= offered {
                    options[options.count - 1] = mend
                } else {
                    options.append(mend)
                }
            } else if options.count < offered {
                options.append(mend)
            }
            return options
        }
    }

    /// How many reward picks the current room grants.
    var rewardPicks: Int {
        switch currentNode.type {
        case .elite: return Tuning.Rewards.elitePicks
        case .boss: return 0
        case .battle, .treasure, .shrine, .rest: return 1
        }
    }

    private func available(_ include: (UpgradeCategory) -> Bool) -> [UpgradeID] {
        UpgradeID.allCases.filter {
            !upgrades.contains($0) && include($0.category) && $0.isAvailable(weapon: weapon, masteryLevel: masteryLevel)
        }
    }

    /// Spends the expedition's reroll, if any. The caller then rolls again.
    mutating func useReroll() -> Bool {
        guard rerollsRemaining > 0 else { return false }
        rerollsRemaining -= 1
        return true
    }

    /// Looks for the next unread memory fragment in the current room.
    /// Treasure and Shrine rooms hide one by chance; defeating the boss always
    /// reveals one (GDD §10.1). Call once per room.
    mutating func searchForFragment() -> MemoryFragment? {
        let nextNumber = knownFragments + foundFragments.count + 1
        guard nextNumber <= MemoryFragment.all.count else { return nil }
        switch currentNode.type {
        case .boss:
            break
        case .treasure, .shrine:
            guard rng.chance(Tuning.Fragments.roomFindChance) else { return nil }
        case .battle, .elite, .rest:
            return nil
        }
        let fragment = MemoryFragment.all[nextNumber - 1]
        foundFragments.append(fragment)
        return fragment
    }

    /// Rolls for a weapon drop after the current room. Elites and treasure
    /// rooms drop sometimes; the boss always drops, sometimes twice.
    mutating func rollLoot() -> [WeaponItem] {
        var found: [WeaponItem] = []
        switch currentNode.type {
        case .elite:
            if rng.chance(Tuning.Loot.eliteDropChance + luckBonus + (region == .catacombs ? 0 : Tuning.Regions.deepDropBonus)) {
                found.append(Loot.roll(region.lootSource(.elite), rng: &rng))
            }
        case .treasure:
            if rng.chance(Tuning.Loot.treasureDropChance + luckBonus + (region == .catacombs ? 0 : Tuning.Regions.deepDropBonus)) {
                found.append(Loot.roll(region.lootSource(.room), rng: &rng))
            }
        case .boss:
            found.append(Loot.roll(.boss, rng: &rng))
            if region != .catacombs || rng.chance(Tuning.Loot.bossBonusDropChance) {
                found.append(Loot.roll(.boss, rng: &rng))
            }
        case .battle, .shrine, .rest:
            break
        }
        spoils += found
        return found
    }

    mutating func choose(_ option: RewardOption) {
        switch option {
        case .upgrade(let id):
            guard !upgrades.contains(id) else { return }
            let before = maxHP
            upgrades.append(id)
            // Boons that raise maximum HP also heal by the same amount.
            hp = min(maxHP, hp + max(0, maxHP - before))
        case .mend(let amount):
            hp = min(maxHP, hp + amount)
        case .kindle:
            energy = Tuning.Lantern.maxEnergy
        }
    }
}

/// What the result screen shows.
struct ExpeditionSummary: Equatable {
    let victory: Bool
    let roomsReached: Int
    let totalRooms: Int
    let kills: Int
    let time: Double
    let upgrades: [UpgradeID]
    let weapon: WeaponDef
    let fragments: [MemoryFragment]
    let record: ExpeditionRecord
    let bestTime: Double?
    let spoils: [WeaponItem]
    var region: Region = .catacombs
}

/// Permanent progress gained from one expedition.
struct ExpeditionRecord: Equatable {
    let masteryBefore: Int
    let masteryAfter: Int
    let weaponKillsAfter: Int
    let newlyUnlockedWeapons: [WeaponDef]
    var embersEarned = 0
}

/// Permanent progression. Persisted by the app layer (UserDefaults for the
/// prototype, GDD §15.3); the core only defines the data and the rules.
struct SaveData: Codable, Equatable {
    var expeditions = 0
    var victories = 0
    var bestClearTime: Double?
    var unlockedFragments = 0
    var discoveredUpgrades: [String] = []
    var unlockedWeapons: [String] = [WeaponDef.oathbreaker.id]
    var weaponKills: [String: Int] = [:]
    var lastWeapon: String = WeaponDef.oathbreaker.id
    /// The equipped item for each weapon family, keyed by weapon id.
    var armory: [String: WeaponItem] = [:]
    var embers = 0
    /// Deepest region reached (0 = catacombs).
    var deepestRegion = 0
    /// Sanctum talents bought with Embers.
    var talents = TalentRanks()

    init() {}

    init(from decoder: Decoder) throws {
        // Tolerant decoding: fields added later never wipe an older save.
        let c = try decoder.container(keyedBy: CodingKeys.self)
        expeditions = try c.decodeIfPresent(Int.self, forKey: .expeditions) ?? 0
        victories = try c.decodeIfPresent(Int.self, forKey: .victories) ?? 0
        bestClearTime = try c.decodeIfPresent(Double.self, forKey: .bestClearTime)
        unlockedFragments = try c.decodeIfPresent(Int.self, forKey: .unlockedFragments) ?? 0
        discoveredUpgrades = try c.decodeIfPresent([String].self, forKey: .discoveredUpgrades) ?? []
        unlockedWeapons = try c.decodeIfPresent([String].self, forKey: .unlockedWeapons) ?? [WeaponDef.oathbreaker.id]
        weaponKills = try c.decodeIfPresent([String: Int].self, forKey: .weaponKills) ?? [:]
        lastWeapon = try c.decodeIfPresent(String.self, forKey: .lastWeapon) ?? WeaponDef.oathbreaker.id
        armory = try c.decodeIfPresent([String: WeaponItem].self, forKey: .armory) ?? [:]
        embers = try c.decodeIfPresent(Int.self, forKey: .embers) ?? 0
        deepestRegion = try c.decodeIfPresent(Int.self, forKey: .deepestRegion) ?? 0
        talents = try c.decodeIfPresent(TalentRanks.self, forKey: .talents) ?? TalentRanks()
    }

    /// The item carried for a weapon family (a plain starter if none was found yet).
    func equipped(_ weapon: WeaponDef) -> WeaponItem {
        armory[weapon.id] ?? WeaponItem.starter(for: weapon)
    }

    /// Equips a found item, salvaging whatever it replaces. Returns the Embers gained.
    @discardableResult
    mutating func equip(_ item: WeaponItem) -> Int {
        let weapon = item.weapon
        var gained = 0
        if let old = armory[weapon.id] { gained = old.salvageValue }
        armory[weapon.id] = item
        embers += gained
        if !unlockedWeapons.contains(weapon.id) { unlockedWeapons.append(weapon.id) }
        return gained
    }

    /// Breaks a found item down into Embers.
    @discardableResult
    mutating func salvage(_ item: WeaponItem) -> Int {
        embers += item.salvageValue
        return item.salvageValue
    }

    /// Spends Embers to temper the equipped item one level. Returns false if it can't.
    mutating func temper(_ weapon: WeaponDef) -> Bool {
        var item = equipped(weapon)
        guard let cost = item.temperCost, embers >= cost else { return false }
        embers -= cost
        item.temper += 1
        armory[weapon.id] = item
        return true
    }

    var fragments: [MemoryFragment] {
        Array(MemoryFragment.all.prefix(unlockedFragments))
    }

    func isUnlocked(_ weapon: WeaponDef) -> Bool {
        unlockedWeapons.contains(weapon.id)
    }

    func kills(with weapon: WeaponDef) -> Int {
        weaponKills[weapon.id] ?? 0
    }

    func masteryLevel(for weapon: WeaponDef) -> Int {
        WeaponMastery.level(forKills: kills(with: weapon))
    }

    /// Buys the next rank of a talent. Returns false if maxed or too expensive.
    @discardableResult
    mutating func buy(_ talent: Talent) -> Bool {
        guard let cost = talent.cost(fromRank: talents.rank(talent)), embers >= cost else { return false }
        embers -= cost
        talents.raise(talent)
        return true
    }

    /// Unlock rule for each weapon, shown on locked cards.
    static func unlockHint(for weapon: WeaponDef) -> String {
        switch weapon.id {
        case WeaponDef.hollowStaff.id: return "Finish one expedition, or find it as loot."
        case WeaponDef.oathbreaker.id: return ""
        default: return "Find it as loot from an elite, a reliquary or the Warden."
        }
    }

    /// Starts an expedition with the save's weapon mastery, gear and fragment progress.
    func makeRun(seed: UInt64, weapon: WeaponDef) -> RunState {
        RunState(seed: seed, weapon: weapon, masteryLevel: masteryLevel(for: weapon),
                 knownFragments: unlockedFragments, gear: armory[weapon.id], talents: talents)
    }

    /// Records a finished expedition (won, lost or abandoned).
    mutating func record(_ run: RunState, victory: Bool) -> ExpeditionRecord {
        expeditions += 1
        lastWeapon = run.weapon.id
        deepestRegion = max(deepestRegion, run.region.index)
        for upgrade in run.upgrades where !discoveredUpgrades.contains(upgrade.rawValue) {
            discoveredUpgrades.append(upgrade.rawValue)
        }
        // Memories found are kept even in defeat.
        unlockedFragments = min(MemoryFragment.all.count, max(unlockedFragments, run.knownFragments + run.foundFragments.count))

        let before = masteryLevel(for: run.weapon)
        weaponKills[run.weapon.id, default: 0] += run.kills
        let after = masteryLevel(for: run.weapon)

        var newWeapons: [WeaponDef] = []
        if !isUnlocked(.hollowStaff) {
            unlockedWeapons.append(WeaponDef.hollowStaff.id)
            newWeapons.append(.hollowStaff)
        }
        // Finding a weapon of a sealed family unlocks the family.
        for item in run.spoils where !isUnlocked(item.weapon) {
            unlockedWeapons.append(item.weaponID)
            newWeapons.append(item.weapon)
        }

        if victory {
            victories += 1
            if let best = bestClearTime {
                bestClearTime = min(best, run.elapsed)
            } else {
                bestClearTime = run.elapsed
            }
        }
        let earned = run.embersEarned
        embers += earned
        return ExpeditionRecord(masteryBefore: before, masteryAfter: after,
                                weaponKillsAfter: kills(with: run.weapon), newlyUnlockedWeapons: newWeapons,
                                embersEarned: earned)
    }
}
