//
//  Definitions.swift
//  Darkened Path — Core
//
//  Content data (weapons, enemies, upgrades, fragments) and every balancing
//  number in one place. GDD §15.5: data lives in structures, not scattered
//  through scenes.
//

import Foundation

// MARK: - Tuning

/// All balancing numbers. GDD §5.2 / §6.5: values are first guesses meant to
/// be tuned in playtests, so they are grouped here rather than inlined.
enum Tuning {
    enum Player {
        static let baseMaxHP = 100.0
        static let speed = 175.0
        static let radius = 12.0
        static let moveThreshold = 0.08
        static let invulnerabilityAfterHit = 0.6
        static let critChance = 0.1
        static let critMultiplier = 1.5
    }

    enum Boons {
        static let echoStrikeChance = 0.25
        static let echoStrikeFraction = 0.5
        static let cleavingReach = 1.15
        static let cleavingArc = 1.3
    }

    enum Lantern {
        static let maxEnergy = 100.0
        static let energyPerHit = 4.0
        static let energyPerKill = 5.0
        static let energyPerPerfectDodge = 14.0
        /// Extra distance (beyond touching) that still counts as a perfect dodge.
        static let perfectDodgeMargin = 22.0
        static let grazeMargin = 16.0
        static let perfectDodgeCooldown = 0.35
        static let pulseRadius = 135.0
        static let pulseDamage = 45.0
        static let exposedDuration = 3.0
        static let exposedMultiplier = 1.35
        static let staggerDuration = 0.7
        static let echoDelay = 0.55
        static let echoRadiusFraction = 0.65
        static let echoDamageFraction = 0.6
        static let lastSparkThreshold = 0.25
    }

    enum Shockwave {
        static let speed = 340.0
        static let radius = 14.0
        static let lifetime = 0.65
        static let damageFraction = 0.5
    }

    enum Room {
        static let firstWaveDelay = 0.8
        static let waveDelay = 0.7
        static let spawnTelegraph = 0.9
        static let bossSpawnTelegraph = 1.4
        static let spawnMinDistance = 170.0
        static let clearHeal = 8.0
    }

    enum Rewards {
        static let choices = 3
        static let mendAmount = 35.0
        static let mendThreshold = 0.5
        /// Rest rooms heal this fraction of maximum HP.
        static let restHealFraction = 0.4
        /// Elite rooms grant this many boon picks.
        static let elitePicks = 2
        /// Chance that a battle reward slot is replaced by a weapon enhancement when none was rolled.
        static let enhancementChance = 0.45
    }

    enum Mastery {
        /// Kills with a weapon needed to reach mastery levels II, III and IV.
        static let thresholds = [40, 120, 250]
        /// Mastery level at which one boon reroll per expedition unlocks.
        static let rerollLevel = 3
    }

    enum Fragments {
        /// Chance to find a memory fragment in a Treasure or Shrine room.
        static let roomFindChance = 0.5
    }

    enum Bolts {
        static let splitAngle = 0.28
        static let splitDamageFraction = 0.5
        static let pierceLifetimeBonus = 1.4
    }

    /// Weapon passives (each weapon's signature mechanic).
    enum Passives {
        /// Oathbreaker: damage per Momentum stack; at max stacks the next swing is a Verdict.
        static let momentumPerStack = 0.15
        static let momentumMax = 2
        static let verdictDamage = 1.6
        static let verdictReach = 1.2
        static let verdictArc = 1.4
        /// Hollow Staff: every Nth cast is a Resonant Orb that bursts on impact.
        static let resonanceEvery = 4
        static let orbDamage = 2.2
        static let orbRadius = 10.0
        static let orbBurstRadius = 62.0
        static let orbBurstFraction = 0.7
        /// Grave Reaper: souls from kills; each adds damage; a full set triggers Soul Burst.
        static let soulDamage = 0.08
        static let soulMax = 5
        static let soulBurstDamage = 1.5
        static let soulBurstReach = 1.3
        /// Wraithfang: bleed stacks and the Shadowstep blink when you stop.
        static let bleedPerStackPerSecond = 6.0
        static let bleedDuration = 3.0
        static let bleedMaxStacks = 5
        static let shadowstepRange = 140.0
        static let freshStopWindow = 0.35
    }

    /// Lantern Arts — each weapon's ultimate, fired with the Pulse.
    enum Ultimates {
        static let verdictLineLength = 330.0
        static let verdictLineHalfWidth = 22.0
        static let verdictDamage = 40.0
        static let verdictStepTimes = [0.0, 0.3, 0.6]
        static let verdictDuration = 0.8

        static let starCount = 10
        static let starInterval = 0.14
        static let starDelay = 0.35
        static let starRadius = 46.0
        static let starDamage = 34.0

        static let moonDuration = 3.0
        static let moonRadius = 115.0
        static let moonTick = 0.25
        static let moonDamage = 9.0
        static let moonPull = 45.0
        static let moonHealPerKill = 3.0
        static let moonDamageTaken = 0.7

        static let cutsTargets = 6
        static let cutsInterval = 0.12
        static let cutsDamage = 2.4
        static let cutsBleed = 2
    }

    enum Regions {
        /// HP restored (fraction of max) when descending to the next region.
        static let descentHeal = 0.35
        /// Extra drop chance for elites and treasure below the first region.
        static let deepDropBonus = 0.15
        static let floorsPerRegion = 6
    }

    /// Mastery enhancements added in 0.7 (six per weapon).
    enum Mastery2 {
        static let vowVerdictBonus = 0.4
        static let ironResolveTaken = 0.65
        static let echoWaveTime = 0.9
        static let echoDamage = 1.25
        static let judgementWaveFraction = 1.0
        static let harmonicEvery = 3
        static let siphonEnergy = 6.0
        static let constellationStars = 6
        static let gravityRadius = 1.3
        static let gravityPull = 40.0
        static let deathlyReachPerSoul = 0.06
        static let eclipseDuration = 1.5
        static let eclipseRadius = 1.25
        static let reapersDueEnergy = 12.0
        static let openVeinsDamage = 1.5
        static let openVeinsStacks = 3
        static let phantomStepTime = 0.5
        static let crimsonPerStack = 10.0
        static let crimsonRadius = 64.0
        static let thousandTargets = 10
    }

    enum Boons2 {
        static let swiftStepSpeed = 1.15
        static let ironWillHP = 20.0
        static let frenzyCooldown = 0.85
        static let bloodthirstHeal = 2.0
        static let executionerThreshold = 0.3
        static let executionerBonus = 0.5
        static let chainSparkFraction = 0.4
        static let chainSparkRange = 130.0
        static let glassLanternCost = 0.7
        static let glassLanternHP = 0.85
        static let thornedWardDamage = 60.0
        static let thornedWardRadius = 90.0
        static let reapingArc = 1.6
        static let soulFeastHeal = 2.0
        static let umbralStepRange = 1.6
    }

    enum Watcher {
        static let preferredMin = 200.0
        static let preferredMax = 280.0
        static let channelTelegraph = 1.3
        static let channelCooldown = 3.5
        static let summonCount = 2
        static let maxHollowlings = 6
        static let wardRadius = 170.0
        static let wardDuration = 5.0
        /// Warded enemies take this fraction of damage.
        static let wardDamageTaken = 0.5
        /// The Watcher's weakness: extra damage while it channels.
        static let channelVulnerability = 1.5
    }

    enum Hollowling {
        static let attackRange = 18.0
        static let biteRadius = 22.0
        static let telegraph = 0.5
        static let damage = 9.0
        static let cooldown = 1.0
    }

    enum Caster {
        static let preferredMin = 150.0
        static let preferredMax = 240.0
        static let maxShotRange = 360.0
        static let aimLength = 260.0
        static let aimHalfWidth = 5.0
        static let telegraph = 0.6
        static let cooldown = 2.0
        static let projectileSpeed = 200.0
        static let projectileRadius = 7.0
        static let projectileLifetime = 3.0
        static let damage = 11.0
    }

    enum Sentinel {
        static let slashTriggerRange = 30.0
        static let slashRadius = 64.0
        static let slashTelegraph = 0.85
        static let slashDamage = 18.0
        static let slashCooldown = 1.4
        static let chargeMinRange = 90.0
        static let chargeMaxRange = 320.0
        static let chargeLength = 250.0
        static let chargeTelegraph = 0.95
        static let chargeSpeed = 480.0
        static let chargeDamage = 20.0
        static let chargeCooldown = 4.0
        static let recovery = 0.9
    }

    enum Boss {
        static let closeRange = 170.0
        static let approachDistance = 70.0
        static let rest = 1.1
        static let phaseTwoRest = 0.8
        static let phaseTwoThreshold = 0.5
        static let phaseTwoTelegraphScale = 0.85
        static let staggerOnInterrupt = 0.5
        static let maxHollowlings = 5
        static let slashHalfAngle = 60.0 * Double.pi / 180
        static let slashRadius = 140.0
        static let slashTelegraph = 0.8
        static let slashDamage = 20.0
        static let ruptureLength = 400.0
        static let ruptureHalfWidth = 16.0
        static let ruptureTelegraph = 0.9
        static let ruptureDamage = 18.0
        static let summonTelegraph = 0.9
        static let executionRadius = 120.0
        static let executionTelegraph = 1.5
        static let executionDamage = 36.0
    }
}

// MARK: - Weapons

enum WeaponStyle: String, Codable {
    /// Strikes a cone in front of the wielder.
    case melee
    /// Fires a bolt at the target.
    case bolt
}

/// Each weapon's family decides its passive and its Lantern Art.
enum WeaponKind: String, Codable {
    case greatsword
    case staff
    case scythe
    case daggers
}

struct WeaponDef: Codable, Equatable {
    let id: String
    let kind: WeaponKind
    let name: String
    let identity: String
    let summary: String
    let style: WeaponStyle
    let damage: Double
    /// Melee: radius of the strike cone. Bolt: targeting range.
    let reach: Double
    let arcHalfAngle: Double
    /// How far the wielder steps toward a target during the wind-up.
    let lungeDistance: Double
    let windup: Double
    let cooldown: Double
    /// Pause after stopping before the first attack, so the rhythm reads (GDD §4.4).
    let firstAttackDelay: Double
    let boltSpeed: Double
    let boltRadius: Double
    let boltLifetime: Double
    /// Scales lantern energy per hit, so fast weapons don't fill it faster.
    let energyPerHitScale: Double

    /// Edge distance at which a target is close enough to start an attack.
    var acquireRange: Double { reach + lungeDistance }

    /// GDD §6.1 — Heavy Impact.
    static let oathbreaker = WeaponDef(
        id: "oathbreaker",
        kind: .greatsword,
        name: "Oathbreaker",
        identity: "Heavy Impact",
        summary: "Greatsword. Slow, wide, heavy swings. Step in, stop, and cleave.",
        style: .melee,
        damage: 34,
        reach: 78,
        arcHalfAngle: 70 * Double.pi / 180,
        lungeDistance: 42,
        windup: 0.22,
        cooldown: 0.8,
        firstAttackDelay: 0.12,
        boltSpeed: 0,
        boltRadius: 0,
        boltLifetime: 0,
        energyPerHitScale: 1
    )

    /// GDD §6.2 — Arcane Control.
    static let hollowStaff = WeaponDef(
        id: "hollowStaff",
        kind: .staff,
        name: "Hollow Staff",
        identity: "Arcane Control",
        summary: "Staff. Quick bolts from afar. Keep your distance and keep moving.",
        style: .bolt,
        damage: 22,
        reach: 250,
        arcHalfAngle: 0,
        lungeDistance: 0,
        windup: 0.12,
        cooldown: 0.45,
        firstAttackDelay: 0.1,
        boltSpeed: 430,
        boltRadius: 6,
        boltLifetime: 0.75,
        energyPerHitScale: 0.7
    )

    /// GDD §6.3 — Soul Harvest.
    static let graveReaper = WeaponDef(
        id: "graveReaper",
        kind: .scythe,
        name: "Grave Reaper",
        identity: "Soul Harvest",
        summary: "Scythe. Wide reaping arcs. Every soul you take makes the next swing hungrier.",
        style: .melee,
        damage: 27,
        reach: 92,
        arcHalfAngle: 55 * Double.pi / 180,
        lungeDistance: 30,
        windup: 0.2,
        cooldown: 0.72,
        firstAttackDelay: 0.1,
        boltSpeed: 0,
        boltRadius: 0,
        boltLifetime: 0,
        energyPerHitScale: 0.9
    )

    /// GDD §6.4 — Swift Execution.
    static let wraithfang = WeaponDef(
        id: "wraithfang",
        kind: .daggers,
        name: "Wraithfang",
        identity: "Swift Execution",
        summary: "Twin daggers. A storm of quick cuts that open bleeding wounds. Stop to vanish into a strike.",
        style: .melee,
        damage: 13,
        reach: 46,
        arcHalfAngle: 40 * Double.pi / 180,
        lungeDistance: 20,
        windup: 0.06,
        cooldown: 0.26,
        firstAttackDelay: 0.05,
        boltSpeed: 0,
        boltRadius: 0,
        boltLifetime: 0,
        energyPerHitScale: 0.45
    )

    static let all: [WeaponDef] = [.oathbreaker, .hollowStaff, .graveReaper, .wraithfang]

    /// The weapon's passive, in one name and one line (shown in the Armory).
    var passiveName: String {
        switch kind {
        case .greatsword: return "Momentum"
        case .staff: return "Resonance"
        case .scythe: return "Soul Harvest"
        case .daggers: return "Hemorrhage & Shadowstep"
        }
    }

    var passiveText: String {
        switch kind {
        case .greatsword:
            return "Each hit without moving builds Momentum (+15% damage). At two stacks your next swing is a Verdict: wider, longer, x1.6 damage."
        case .staff:
            return "Every 4th cast is a Resonant Orb: a heavy bolt that bursts on impact, hitting everything nearby."
        case .scythe:
            return "Kills grant souls (+8% damage each, up to 5). With five souls, the next swing becomes a Soul Burst that reaps all around you."
        case .daggers:
            return "Hits open bleeding wounds that stack. When you stop, you Shadowstep to a nearby foe and strike with a guaranteed critical."
        }
    }

    var ultimateName: String {
        switch kind {
        case .greatsword: return "Verdict of Ruin"
        case .staff: return "Starfall"
        case .scythe: return "Harvest Moon"
        case .daggers: return "Thousand Cuts"
        }
    }

    var ultimateText: String {
        switch kind {
        case .greatsword:
            return "Drive the blade into the stone: three waves of shockwaves tear outward in a cross, then a star."
        case .staff:
            return "Call down ten falling stars on your foes over two seconds."
        case .scythe:
            return "Become a reaping vortex for three seconds: pull foes in, cut them apart, heal on every kill. You take 30% less damage."
        case .daggers:
            return "Vanish. Blink between up to six foes, landing a critical triple-damage strike on each. Untouchable while it lasts."
        }
    }

    static func named(_ id: String) -> WeaponDef? {
        all.first { $0.id == id }
    }
}

/// Weapon mastery (GDD §7.2). Levels open up variation — new boons in the
/// pool, a reroll — rather than raw stat bonuses.
enum WeaponMastery {
    static let maxLevel = Tuning.Mastery.thresholds.count + 1

    static func level(forKills kills: Int) -> Int {
        1 + Tuning.Mastery.thresholds.filter { kills >= $0 }.count
    }

    /// Kills needed for the next level, or nil at max level.
    static func nextThreshold(forKills kills: Int) -> Int? {
        Tuning.Mastery.thresholds.first { kills < $0 }
    }

    static func numeral(_ level: Int) -> String {
        ["I", "II", "III", "IV", "V"][max(0, min(4, level - 1))]
    }

    /// What reaching `level` with `weapon` unlocks, for the prepare screen.
    static func unlock(level: Int, weapon: WeaponDef) -> String {
        switch level {
        case 2, 4:
            let boons = UpgradeID.allCases.filter { $0.weaponID == weapon.id && $0.masteryRequired == level }
            return boons.map { "\($0.displayName) enters the boon pool" }.joined(separator: ", ")
        case Tuning.Mastery.rerollLevel:
            return "One boon reroll per expedition"
        default:
            return ""
        }
    }
}

// MARK: - Enemies

enum EnemyKind: String, Codable, CaseIterable {
    case hollowling
    case gloomCaster
    case cursedSentinel
    case graveWarden
    case watcher
    case drownedHusk
    case boneLancer
    case lamprey
    case drownedMatriarch

    var isBossKind: Bool { self == .graveWarden || self == .drownedMatriarch }

    var displayName: String {
        switch self {
        case .drownedHusk: return "Drowned Husk"
        case .boneLancer: return "Bone Lancer"
        case .lamprey: return "Lamprey"
        case .drownedMatriarch: return "The Drowned Matriarch"
        case .hollowling: return "Hollowling"
        case .gloomCaster: return "Gloom Caster"
        case .cursedSentinel: return "Cursed Sentinel"
        case .graveWarden: return "The Grave Warden"
        case .watcher: return "Watcher"
        }
    }
}

struct EnemyStats: Codable, Equatable {
    let maxHP: Double
    let radius: Double
    let speed: Double

    static func of(_ kind: EnemyKind) -> EnemyStats {
        switch kind {
        case .hollowling: return EnemyStats(maxHP: 42, radius: 11, speed: 78)
        case .gloomCaster: return EnemyStats(maxHP: 48, radius: 12, speed: 58)
        case .cursedSentinel: return EnemyStats(maxHP: 200, radius: 18, speed: 42)
        case .graveWarden: return EnemyStats(maxHP: 1800, radius: 30, speed: 46)
        case .watcher: return EnemyStats(maxHP: 70, radius: 13, speed: 40)
        case .drownedHusk: return EnemyStats(maxHP: 95, radius: 14, speed: 48)
        case .boneLancer: return EnemyStats(maxHP: 52, radius: 12, speed: 55)
        case .lamprey: return EnemyStats(maxHP: 34, radius: 10, speed: 96)
        case .drownedMatriarch: return EnemyStats(maxHP: 3200, radius: 32, speed: 42)
        }
    }
}

// MARK: - Upgrades (MVP: 8 choices, GDD §16.1)

enum UpgradeCategory: String, Codable {
    case blessing
    case curse
    case relic
    case enhancement

    var label: String {
        switch self {
        case .blessing: return "BLESSING"
        case .curse: return "CURSE"
        case .relic: return "RELIC"
        case .enhancement: return "WEAPON ENHANCEMENT"
        }
    }
}

enum UpgradeID: String, Codable, CaseIterable {
    case emberheart
    case echoFlame
    case soulVessel
    case shatteredHalo
    case lastSpark
    case shockwave
    case bloodDebt
    case guardiansGrace
    case echoStrike
    case hollowSoul
    case fragileFate
    case cleavingOath
    case splittingBolts
    case piercingBolts
    case swiftStep
    case ironWill
    case frenzy
    case bloodthirst
    case executioner
    case chainSpark
    case glassLantern
    case thornedWard
    case reapingArc
    case soulFeast
    case hemorrhage
    case umbralStep
    case unbrokenVow
    case ironResolve
    case ruinousEcho
    case judgement
    case harmonicCore
    case emberSiphon
    case constellation
    case gravityWell
    case soulWard
    case deathlyReach
    case eclipse
    case reapersDue
    case openVeins
    case phantomStep
    case crimsonBurst
    case deathOfAThousand

    /// Weapon-specific boons only appear for that weapon.
    var weaponID: String? {
        switch self {
        case .shockwave, .cleavingOath, .unbrokenVow, .ironResolve, .ruinousEcho, .judgement:
            return WeaponDef.oathbreaker.id
        case .splittingBolts, .piercingBolts, .harmonicCore, .emberSiphon, .constellation, .gravityWell:
            return WeaponDef.hollowStaff.id
        case .reapingArc, .soulFeast, .soulWard, .deathlyReach, .eclipse, .reapersDue:
            return WeaponDef.graveReaper.id
        case .hemorrhage, .umbralStep, .openVeins, .phantomStep, .crimsonBurst, .deathOfAThousand:
            return WeaponDef.wraithfang.id
        default: return nil
        }
    }

    /// Mastery level with `weaponID` needed before this boon can be offered.
    var masteryRequired: Int {
        switch self {
        case .shockwave, .splittingBolts, .reapingArc, .hemorrhage: return 2
        case .ruinousEcho, .constellation, .eclipse, .crimsonBurst: return 3
        case .cleavingOath, .piercingBolts, .soulFeast, .umbralStep,
             .judgement, .gravityWell, .reapersDue, .deathOfAThousand: return 4
        default: return 1
        }
    }

    func isAvailable(weapon: WeaponDef, masteryLevel: Int) -> Bool {
        guard let required = weaponID else { return true }
        return required == weapon.id && masteryLevel >= masteryRequired
    }

    var category: UpgradeCategory {
        switch self {
        case .emberheart, .guardiansGrace, .echoStrike, .swiftStep, .ironWill, .frenzy: return .blessing
        case .bloodDebt, .shatteredHalo, .hollowSoul, .fragileFate, .glassLantern: return .curse
        case .echoFlame, .soulVessel, .lastSpark, .bloodthirst, .executioner, .chainSpark, .thornedWard: return .relic
        case .shockwave, .cleavingOath, .splittingBolts, .piercingBolts, .reapingArc, .soulFeast, .hemorrhage, .umbralStep,
             .unbrokenVow, .ironResolve, .ruinousEcho, .judgement, .harmonicCore, .emberSiphon, .constellation, .gravityWell,
             .soulWard, .deathlyReach, .eclipse, .reapersDue, .openVeins, .phantomStep, .crimsonBurst, .deathOfAThousand:
            return .enhancement
        }
    }

    var displayName: String {
        switch self {
        case .emberheart: return "Emberheart"
        case .echoFlame: return "Echo Flame"
        case .soulVessel: return "Soul Vessel"
        case .shatteredHalo: return "Shattered Halo"
        case .lastSpark: return "Last Spark"
        case .shockwave: return "Oath Shockwave"
        case .bloodDebt: return "Blood Debt"
        case .guardiansGrace: return "Guardian's Grace"
        case .echoStrike: return "Echo Strike"
        case .hollowSoul: return "Hollow Soul"
        case .fragileFate: return "Fragile Fate"
        case .cleavingOath: return "Cleaving Oath"
        case .splittingBolts: return "Splitting Bolts"
        case .piercingBolts: return "Piercing Bolts"
        case .swiftStep: return "Swift Step"
        case .ironWill: return "Iron Will"
        case .frenzy: return "Frenzy"
        case .bloodthirst: return "Bloodthirst"
        case .executioner: return "Executioner"
        case .chainSpark: return "Chain Spark"
        case .glassLantern: return "Glass Lantern"
        case .thornedWard: return "Thorned Ward"
        case .reapingArc: return "Reaping Arc"
        case .soulFeast: return "Soul Feast"
        case .hemorrhage: return "Hemorrhage"
        case .umbralStep: return "Umbral Step"
        case .unbrokenVow: return "Unbroken Vow"
        case .ironResolve: return "Iron Resolve"
        case .ruinousEcho: return "Ruinous Echo"
        case .judgement: return "Final Judgement"
        case .harmonicCore: return "Harmonic Core"
        case .emberSiphon: return "Ember Siphon"
        case .constellation: return "Constellation"
        case .gravityWell: return "Gravity Well"
        case .soulWard: return "Soul Ward"
        case .deathlyReach: return "Deathly Reach"
        case .eclipse: return "Eclipse"
        case .reapersDue: return "Reaper's Due"
        case .openVeins: return "Open Veins"
        case .phantomStep: return "Phantom Step"
        case .crimsonBurst: return "Crimson Burst"
        case .deathOfAThousand: return "Death of a Thousand"
        }
    }

    var summary: String {
        switch self {
        case .emberheart: return "Strikes feed the lantern 50% more energy."
        case .echoFlame: return "Pulse erupts a second, smaller blast a moment later."
        case .soulVessel: return "Each fallen foe grants extra lantern energy."
        case .shatteredHalo: return "Pulse radius +45%, but all energy gain -20%."
        case .lastSpark: return "Once per room, Pulse fires on its own when HP falls below 25%."
        case .shockwave: return "Each swing sends a piercing shockwave forward."
        case .bloodDebt: return "+35% damage, but maximum HP -25%."
        case .guardiansGrace: return "A perfect dodge grants a ward that blocks the next hit."
        case .echoStrike: return "Each strike has a 25% chance to land a second, lighter blow."
        case .hollowSoul: return "Pulse deals +60% damage, but all energy gain -25%."
        case .fragileFate: return "Critical hits deal x2.5 instead of x1.5, but you take +25% damage."
        case .cleavingOath: return "Swings reach 15% farther and cut a 30% wider arc."
        case .splittingBolts: return "Each cast fires two extra bolts at half damage."
        case .piercingBolts: return "Bolts pass through every foe and fly 40% farther."
        case .swiftStep: return "Move 15% faster."
        case .ironWill: return "+20 maximum HP."
        case .frenzy: return "Attack 15% faster."
        case .bloodthirst: return "Every kill restores 2 HP."
        case .executioner: return "+50% damage to foes below 30% HP."
        case .chainSpark: return "Critical hits arc to a nearby foe for 40% damage."
        case .glassLantern: return "Pulse costs 30% less energy, but maximum HP -15%."
        case .thornedWard: return "When a ward blocks a hit, it bursts for 60 damage around you."
        case .reapingArc: return "Scythe swings cut a 60% wider arc."
        case .soulFeast: return "Each soul spent in a Soul Burst restores 2 HP."
        case .hemorrhage: return "Each hit applies two bleed stacks instead of one."
        case .umbralStep: return "Shadowstep reaches 60% farther."
        case .unbrokenVow: return "Momentum stacks to 3, and a Verdict hits for x2.0 instead of x1.6."
        case .ironResolve: return "While Momentum is full, you take 35% less damage."
        case .ruinousEcho: return "Verdict of Ruin strikes a fourth wave, and every blade hits 25% harder."
        case .judgement: return "Every Verdict is a critical hit and hurls a golden shockwave that pierces the line."
        case .harmonicCore: return "Resonance triggers every 3rd cast instead of every 4th."
        case .emberSiphon: return "Each foe caught in an orb burst restores 6 lantern energy."
        case .constellation: return "Starfall calls down 16 stars instead of 10."
        case .gravityWell: return "Orb bursts are 30% wider and drag foes into their center."
        case .soulWard: return "A Soul Burst wraps you in a ward that blocks the next hit."
        case .deathlyReach: return "Each soul held lengthens your swings by 6%."
        case .eclipse: return "Harvest Moon lasts 50% longer and grows 25% wider."
        case .reapersDue: return "Kills during Harvest Moon restore 12 lantern energy."
        case .openVeins: return "Bleed deals 50% more damage and stacks up to 8."
        case .phantomStep: return "After a Shadowstep you are untouchable for half a second."
        case .crimsonBurst: return "Foes that die bleeding burst, dealing 10 damage per stack around them."
        case .deathOfAThousand: return "Thousand Cuts strikes up to 10 times, returning to foes it has already cut."
        }
    }

    /// Single-letter glyph used on the HUD.
    var glyph: String {
        switch self {
        case .emberheart: return "E"
        case .echoFlame: return "F"
        case .soulVessel: return "S"
        case .shatteredHalo: return "H"
        case .lastSpark: return "L"
        case .shockwave: return "W"
        case .bloodDebt: return "B"
        case .guardiansGrace: return "G"
        case .echoStrike: return "X"
        case .hollowSoul: return "O"
        case .fragileFate: return "C"
        case .cleavingOath: return "A"
        case .splittingBolts: return "Y"
        case .piercingBolts: return "P"
        case .swiftStep: return "T"
        case .ironWill: return "I"
        case .frenzy: return "N"
        case .bloodthirst: return "D"
        case .executioner: return "K"
        case .chainSpark: return "J"
        case .glassLantern: return "Q"
        case .thornedWard: return "V"
        case .reapingArc: return "U"
        case .soulFeast: return "M"
        case .hemorrhage: return "R"
        case .umbralStep: return "Z"
        case .unbrokenVow: return "Ω"
        case .ironResolve: return "Θ"
        case .ruinousEcho: return "Ξ"
        case .judgement: return "Ψ"
        case .harmonicCore: return "Φ"
        case .emberSiphon: return "Σ"
        case .constellation: return "Λ"
        case .gravityWell: return "Δ"
        case .soulWard: return "Π"
        case .deathlyReach: return "Γ"
        case .eclipse: return "◐"
        case .reapersDue: return "†"
        case .openVeins: return "♦"
        case .phantomStep: return "◇"
        case .crimsonBurst: return "✶"
        case .deathOfAThousand: return "✕"
        }
    }
}

/// Upgrades folded into flat multipliers the simulation reads every step.
struct Modifiers: Equatable {
    var damageMultiplier = 1.0
    var maxHPMultiplier = 1.0
    var damageTakenMultiplier = 1.0
    var energyFromHitMultiplier = 1.0
    var energyGainMultiplier = 1.0
    var bonusKillEnergy = 0.0
    var pulseRadiusMultiplier = 1.0
    var pulseDamageMultiplier = 1.0
    var echoFlame = false
    var lastSpark = false
    var shockwave = false
    var guardiansGrace = false
    var critChance = Tuning.Player.critChance
    var critMultiplier = Tuning.Player.critMultiplier
    var echoStrikeChance = 0.0
    var reachMultiplier = 1.0
    var arcMultiplier = 1.0
    var splitBolts = false
    var pierceBolts = false
    var moveSpeedMultiplier = 1.0
    var cooldownMultiplier = 1.0
    var maxHPBonus = 0.0
    var healOnKill = 0.0
    var executioner = false
    var chainSpark = false
    var pulseCostMultiplier = 1.0
    var thornedWard = false
    var soulFeast = false
    var bleedPerHit = 1
    var shadowstepMultiplier = 1.0
    // Mastery enhancements (0.7)
    var momentumMaxBonus = 0
    var verdictDamageBonus = 0.0
    var ironResolve = false
    var ruinousEcho = false
    var judgement = false
    var resonanceEvery = Tuning.Passives.resonanceEvery
    var emberSiphon = false
    var bonusStars = 0
    var gravityWell = false
    var soulWard = false
    var deathlyReach = false
    var eclipse = false
    var reapersDue = false
    var bleedDamageMultiplier = 1.0
    var bleedMaxBonus = 0
    var phantomStep = false
    var crimsonBurst = false
    var deathOfAThousand = false

    init() {}

    init<S: Sequence>(upgrades: S, gear: WeaponItem?) where S.Element == UpgradeID {
        self.init(upgrades: upgrades)
        if let gear = gear { apply(gear) }
    }

    /// Folds an equipped weapon item (rarity power, affixes, temper) in.
    mutating func apply(_ gear: WeaponItem) {
        damageMultiplier *= gear.power * (1 + Double(gear.temper) * Tuning.Loot.temperDamagePerLevel)
        for affix in gear.affixes {
            switch affix.kind {
            case .might: damageMultiplier *= 1 + affix.value
            case .precision: critChance += affix.value
            case .ferocity: critMultiplier += affix.value
            case .alacrity: cooldownMultiplier *= 1 - affix.value
            case .vigor: maxHPBonus += affix.value
            case .resonance: energyGainMultiplier *= 1 + affix.value
            case .leech: healOnKill += affix.value
            case .haste: moveSpeedMultiplier *= 1 + affix.value
            }
        }
    }

    init<S: Sequence>(upgrades: S) where S.Element == UpgradeID {
        for upgrade in upgrades {
            switch upgrade {
            case .emberheart:
                energyFromHitMultiplier *= 1.5
            case .echoFlame:
                echoFlame = true
            case .soulVessel:
                bonusKillEnergy += 10
            case .shatteredHalo:
                pulseRadiusMultiplier *= 1.45
                energyGainMultiplier *= 0.8
            case .lastSpark:
                lastSpark = true
            case .shockwave:
                shockwave = true
            case .bloodDebt:
                damageMultiplier *= 1.35
                maxHPMultiplier *= 0.75
            case .guardiansGrace:
                guardiansGrace = true
            case .echoStrike:
                echoStrikeChance = Tuning.Boons.echoStrikeChance
            case .hollowSoul:
                pulseDamageMultiplier *= 1.6
                energyGainMultiplier *= 0.75
            case .fragileFate:
                critMultiplier = 2.5
                damageTakenMultiplier *= 1.25
            case .cleavingOath:
                reachMultiplier *= Tuning.Boons.cleavingReach
                arcMultiplier *= Tuning.Boons.cleavingArc
            case .splittingBolts:
                splitBolts = true
            case .piercingBolts:
                pierceBolts = true
            case .swiftStep:
                moveSpeedMultiplier *= Tuning.Boons2.swiftStepSpeed
            case .ironWill:
                maxHPBonus += Tuning.Boons2.ironWillHP
            case .frenzy:
                cooldownMultiplier *= Tuning.Boons2.frenzyCooldown
            case .bloodthirst:
                healOnKill += Tuning.Boons2.bloodthirstHeal
            case .executioner:
                executioner = true
            case .chainSpark:
                chainSpark = true
            case .glassLantern:
                pulseCostMultiplier *= Tuning.Boons2.glassLanternCost
                maxHPMultiplier *= Tuning.Boons2.glassLanternHP
            case .thornedWard:
                thornedWard = true
            case .reapingArc:
                arcMultiplier *= Tuning.Boons2.reapingArc
            case .soulFeast:
                soulFeast = true
            case .hemorrhage:
                bleedPerHit = 2
            case .umbralStep:
                shadowstepMultiplier *= Tuning.Boons2.umbralStepRange
            case .unbrokenVow:
                momentumMaxBonus += 1
                verdictDamageBonus += Tuning.Mastery2.vowVerdictBonus
            case .ironResolve:
                ironResolve = true
            case .ruinousEcho:
                ruinousEcho = true
            case .judgement:
                judgement = true
            case .harmonicCore:
                resonanceEvery = Tuning.Mastery2.harmonicEvery
            case .emberSiphon:
                emberSiphon = true
            case .constellation:
                bonusStars += Tuning.Mastery2.constellationStars
            case .gravityWell:
                gravityWell = true
            case .soulWard:
                soulWard = true
            case .deathlyReach:
                deathlyReach = true
            case .eclipse:
                eclipse = true
            case .reapersDue:
                reapersDue = true
            case .openVeins:
                bleedDamageMultiplier *= Tuning.Mastery2.openVeinsDamage
                bleedMaxBonus += Tuning.Mastery2.openVeinsStacks
            case .phantomStep:
                phantomStep = true
            case .crimsonBurst:
                crimsonBurst = true
            case .deathOfAThousand:
                deathOfAThousand = true
            }
        }
    }
}

enum RewardOption: Equatable {
    case upgrade(UpgradeID)
    case mend(Double)
    /// Rest room alternative to healing: start the next fight with a full lantern.
    case kindle
}

// MARK: - Encounters (GDD §8.2: curated patterns, not procedural, for MVP)

struct EncounterDef: Equatable {
    let name: String
    let waves: [[EnemyKind]]
    let isBoss: Bool
    /// Elite rooms field tougher versions of the same enemies.
    var hpMultiplier: Double = 1
}

enum Expedition {
    static let regionName = "The Forgotten Catacombs"

    /// Battle rooms, grouped by depth tier.
    static let battleTiers: [[EncounterDef]] = [
        [
            EncounterDef(name: "Ossuary Gate",
                         waves: [[.hollowling, .hollowling, .hollowling],
                                 [.hollowling, .hollowling, .hollowling, .hollowling, .hollowling]],
                         isBoss: false),
            EncounterDef(name: "Weeping Stair",
                         waves: [[.hollowling, .gloomCaster, .hollowling],
                                 [.hollowling, .hollowling, .gloomCaster, .hollowling]],
                         isBoss: false),
        ],
        [
            EncounterDef(name: "Hall of Whispers",
                         waves: [[.hollowling, .gloomCaster, .hollowling],
                                 [.gloomCaster, .hollowling, .hollowling, .gloomCaster],
                                 [.hollowling, .hollowling, .hollowling, .gloomCaster, .gloomCaster]],
                         isBoss: false),
            EncounterDef(name: "Bone Gallery",
                         waves: [[.cursedSentinel, .hollowling, .hollowling],
                                 [.gloomCaster, .hollowling, .gloomCaster, .hollowling, .hollowling]],
                         isBoss: false),
        ],
        [
            EncounterDef(name: "Sentinel's Crypt",
                         waves: [[.cursedSentinel, .hollowling, .hollowling],
                                 [.gloomCaster, .hollowling, .gloomCaster, .hollowling, .hollowling],
                                 [.gloomCaster, .cursedSentinel, .hollowling, .gloomCaster, .cursedSentinel]],
                         isBoss: false),
            EncounterDef(name: "Ossuary Depths",
                         waves: [[.gloomCaster, .gloomCaster, .hollowling, .hollowling],
                                 [.cursedSentinel, .hollowling, .gloomCaster],
                                 [.hollowling, .hollowling, .hollowling, .cursedSentinel, .gloomCaster]],
                         isBoss: false),
        ],
    ]

    static let elites: [EncounterDef] = [
        EncounterDef(name: "Watcher's Vigil",
                     waves: [[.watcher, .hollowling, .hollowling, .cursedSentinel],
                             [.gloomCaster, .watcher, .gloomCaster, .hollowling]],
                     isBoss: false, hpMultiplier: 1.3),
        EncounterDef(name: "Twin Sentinels",
                     waves: [[.cursedSentinel, .cursedSentinel, .watcher],
                             [.gloomCaster, .hollowling, .hollowling, .gloomCaster]],
                     isBoss: false, hpMultiplier: 1.3),
    ]

    static let boss = EncounterDef(name: "Tomb of the Grave Warden", waves: [[.graveWarden]], isBoss: true)
}

// MARK: - Memory fragments (GDD §10.2)

struct MemoryFragment: Equatable, Codable {
    let number: Int
    let title: String
    let quote: String
    let note: String

    static let all: [MemoryFragment] = [
        MemoryFragment(number: 1,
                       title: "The Last Prayer",
                       quote: "If the light goes out, do not follow the voices beneath the stone.",
                       note: "A guard's note, written as the kingdom fell."),
        MemoryFragment(number: 2,
                       title: "The Vessel Project",
                       quote: "The body rejected the flame. But it accepted the darkness.",
                       note: "A research record on the people used in the experiments."),
        MemoryFragment(number: 3,
                       title: "A Familiar Light",
                       quote: "I have seen that lantern before. It belonged to the one we buried.",
                       note: "Testimony from someone who recognised your lantern."),
        MemoryFragment(number: 4,
                       title: "Ledger of the Wardens",
                       quote: "Forty-one entered the lower crypts this season. One came back without a name.",
                       note: "A catacomb warden's ledger. The last page is torn out."),
        MemoryFragment(number: 5,
                       title: "The Keeper's Doubt",
                       quote: "We never lit the First Flame. We only learned how to feed it.",
                       note: "Marginalia in a scholar's hand, scratched over twice."),
        MemoryFragment(number: 6,
                       title: "Orders at the Third Gate",
                       quote: "Let no light pass the third gate. Not even ours.",
                       note: "Engraved along the Grave Warden's blade."),
        MemoryFragment(number: 7,
                       title: "A Child's Letter",
                       quote: "Mother says the lantern man will bring father home. I hope he remembers the way.",
                       note: "Folded small and hidden inside a reliquary."),
        MemoryFragment(number: 8,
                       title: "The Second Account",
                       quote: "There was no first success. There was only the one who refused to stay buried.",
                       note: "It contradicts the research records. Someone wanted it found."),
    ]
}
