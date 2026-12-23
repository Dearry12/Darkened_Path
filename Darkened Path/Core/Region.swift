//
//  Region.swift
//  Darkened Path — Core
//
//  The expedition descends through regions. Beating a region's boss offers a
//  choice: return with the spoils, or go deeper for rarer loot.
//

import Foundation

enum Region: String, Codable, CaseIterable {
    case catacombs
    case ossuary

    var index: Int { Region.allCases.firstIndex(of: self) ?? 0 }

    var name: String {
        switch self {
        case .catacombs: return "The Forgotten Catacombs"
        case .ossuary: return "The Drowned Ossuary"
        }
    }

    var tagline: String {
        switch self {
        case .catacombs: return "Where the kingdom buried what it feared."
        case .ossuary: return "Below the tombs, the water remembers everything."
        }
    }

    var bossName: String {
        switch self {
        case .catacombs: return "The Grave Warden"
        case .ossuary: return "The Drowned Matriarch"
        }
    }

    var bossTitle: String {
        switch self {
        case .catacombs: return "Keeper of the Royal Tomb"
        case .ossuary: return "Mother of the Sunken Choir"
        }
    }

    /// The region reached by descending after this one's boss, if any.
    var next: Region? {
        switch self {
        case .catacombs: return .ossuary
        case .ossuary: return nil
        }
    }

    var template: [[RoomType]] {
        switch self {
        case .catacombs: return DungeonMap.catacombsTemplate
        case .ossuary:
            return [
                [.battle],
                [.battle, .elite],
                [.treasure, .battle, .shrine],
                [.elite, .battle],
                [.rest, .treasure, .elite],
                [.boss],
            ]
        }
    }

    var battleTiers: [[EncounterDef]] {
        switch self {
        case .catacombs: return Expedition.battleTiers
        case .ossuary: return Expedition.ossuaryTiers
        }
    }

    var elites: [EncounterDef] {
        switch self {
        case .catacombs: return Expedition.elites
        case .ossuary: return Expedition.ossuaryElites
        }
    }

    var boss: EncounterDef {
        switch self {
        case .catacombs: return Expedition.boss
        case .ossuary: return Expedition.ossuaryBoss
        }
    }

    /// Deeper regions roll loot from a richer table.
    func lootSource(_ base: LootSource) -> LootSource {
        guard self != .catacombs else { return base }
        switch base {
        case .room: return .elite
        case .elite, .boss: return .boss
        }
    }
}

extension Tuning {
    /// Region II enemies and boss.
    enum Husk {
        static let attackRange = 18.0
        static let biteRadius = 26.0
        static let telegraph = 0.65
        static let damage = 14.0
        static let cooldown = 1.3
        static let brineRadius = 44.0
        static let brineTelegraph = 0.75
        static let brineDamage = 10.0
    }

    enum Lancer {
        static let preferredMin = 170.0
        static let preferredMax = 260.0
        static let maxShotRange = 380.0
        static let spread = 0.28
        static let telegraph = 0.75
        static let cooldown = 2.6
        static let damage = 9.0
        static let projectileSpeed = 220.0
    }

    enum Lamprey {
        static let biteRange = 14.0
        static let biteRadius = 18.0
        static let biteTelegraph = 0.4
        static let biteDamage = 7.0
        static let biteCooldown = 0.9
        static let chargeMinRange = 50.0
        static let chargeMaxRange = 260.0
        static let chargeLength = 200.0
        static let chargeTelegraph = 0.6
        static let chargeDamage = 12.0
        static let chargeCooldown = 2.4
    }

    enum Matriarch {
        static let approachDistance = 90.0
        static let rest = 1.05
        static let phaseTwoRest = 0.7
        static let sweepLines = 3
        static let sweepLinesPhaseTwo = 5
        static let sweepSpacing = 62.0
        static let sweepLength = 440.0
        static let sweepHalfWidth = 20.0
        static let sweepTelegraph = 1.0
        static let sweepDamage = 18.0
        static let burstCount = 12
        static let burstCountPhaseTwo = 18
        static let burstLength = 110.0
        static let burstTelegraph = 0.8
        static let burstSpeed = 170.0
        static let burstDamage = 10.0
        static let maelstromRadius = 92.0
        static let maelstromTelegraph = 1.25
        static let maelstromDamage = 26.0
        static let summonTelegraph = 1.1
        static let maxAdds = 4
    }
}

extension Expedition {
    static let ossuaryTiers: [[EncounterDef]] = [
        [
            EncounterDef(name: "Flooded Nave",
                         waves: [[.drownedHusk, .drownedHusk, .hollowling, .hollowling],
                                 [.lamprey, .lamprey, .drownedHusk, .hollowling]],
                         isBoss: false, hpMultiplier: 1.35),
            EncounterDef(name: "Sunken Choir",
                         waves: [[.boneLancer, .drownedHusk, .drownedHusk],
                                 [.boneLancer, .lamprey, .drownedHusk, .boneLancer]],
                         isBoss: false, hpMultiplier: 1.35),
        ],
        [
            EncounterDef(name: "Brine Cistern",
                         waves: [[.drownedHusk, .drownedHusk, .lamprey, .boneLancer],
                                 [.lamprey, .lamprey, .lamprey, .boneLancer],
                                 [.drownedHusk, .drownedHusk, .boneLancer, .boneLancer]],
                         isBoss: false, hpMultiplier: 1.35),
            EncounterDef(name: "Eel Warrens",
                         waves: [[.lamprey, .lamprey, .lamprey],
                                 [.lamprey, .lamprey, .drownedHusk, .gloomCaster],
                                 [.lamprey, .lamprey, .lamprey, .lamprey, .boneLancer]],
                         isBoss: false, hpMultiplier: 1.35),
        ],
        [
            EncounterDef(name: "Drowned Reliquary",
                         waves: [[.cursedSentinel, .drownedHusk, .boneLancer],
                                 [.drownedHusk, .drownedHusk, .boneLancer, .boneLancer, .lamprey],
                                 [.cursedSentinel, .lamprey, .lamprey, .boneLancer, .watcher]],
                         isBoss: false, hpMultiplier: 1.35),
            EncounterDef(name: "Ossuary Abyss",
                         waves: [[.boneLancer, .boneLancer, .lamprey, .lamprey],
                                 [.drownedHusk, .cursedSentinel, .boneLancer],
                                 [.drownedHusk, .drownedHusk, .lamprey, .lamprey, .boneLancer, .gloomCaster]],
                         isBoss: false, hpMultiplier: 1.35),
        ],
    ]

    static let ossuaryElites: [EncounterDef] = [
        EncounterDef(name: "Tidecallers",
                     waves: [[.watcher, .boneLancer, .boneLancer, .drownedHusk],
                             [.drownedHusk, .drownedHusk, .lamprey, .lamprey, .watcher]],
                     isBoss: false, hpMultiplier: 1.7),
        EncounterDef(name: "The Drowned Guard",
                     waves: [[.cursedSentinel, .cursedSentinel, .boneLancer],
                             [.drownedHusk, .drownedHusk, .lamprey, .lamprey, .boneLancer]],
                     isBoss: false, hpMultiplier: 1.7),
    ]

    static let ossuaryBoss = EncounterDef(name: "The Sunken Throne", waves: [[.drownedMatriarch]], isBoss: true)
}
