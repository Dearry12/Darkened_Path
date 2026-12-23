//
//  Gear.swift
//  Darkened Path — Core
//
//  RPG gear: weapons found as loot, each with a rarity, a power roll and
//  random affixes. One item is equipped per weapon family; a better find can
//  replace it, and unwanted finds are salvaged into Embers used to temper
//  the equipped weapon.
//

import Foundation

extension Tuning {
    enum Loot {
        /// Rarity weights [common, rare, epic, legendary] per source.
        static let roomWeights = [55.0, 30.0, 12.0, 3.0]
        static let eliteWeights = [38.0, 38.0, 19.0, 5.0]
        static let bossWeights = [15.0, 45.0, 30.0, 10.0]
        static let eliteDropChance = 0.4
        static let treasureDropChance = 0.3
        static let bossBonusDropChance = 0.35
        static let temperDamagePerLevel = 0.06
        static let maxTemper = 5
    }
}

enum Rarity: Int, Codable, CaseIterable, Comparable {
    case common
    case rare
    case epic
    case legendary

    static func < (lhs: Rarity, rhs: Rarity) -> Bool { lhs.rawValue < rhs.rawValue }

    var label: String {
        switch self {
        case .common: return "COMMON"
        case .rare: return "RARE"
        case .epic: return "EPIC"
        case .legendary: return "LEGENDARY"
        }
    }

    var affixCount: Int { rawValue }

    /// Base damage multiplier range for the rarity.
    var powerRange: ClosedRange<Double> {
        switch self {
        case .common: return 1.0...1.04
        case .rare: return 1.06...1.12
        case .epic: return 1.14...1.2
        case .legendary: return 1.22...1.3
        }
    }

    /// Embers gained when an item of this rarity is salvaged.
    var salvageValue: Int {
        switch self {
        case .common: return 5
        case .rare: return 15
        case .epic: return 40
        case .legendary: return 100
        }
    }

    var prefixes: [String] {
        switch self {
        case .common: return ["Worn", "Plain", "Chipped"]
        case .rare: return ["Tempered", "Runed", "Gravebound"]
        case .epic: return ["Cinder-Forged", "Moonlit", "Hollowed"]
        case .legendary: return ["First Flame", "Kingsbane", "Last Vigil"]
        }
    }
}

enum AffixKind: String, Codable, CaseIterable {
    case might
    case precision
    case ferocity
    case alacrity
    case vigor
    case resonance
    case leech
    case haste

    var range: ClosedRange<Double> {
        switch self {
        case .might: return 0.06...0.12
        case .precision: return 0.04...0.08
        case .ferocity: return 0.2...0.4
        case .alacrity: return 0.05...0.1
        case .vigor: return 8...18
        case .resonance: return 0.08...0.16
        case .leech: return 1...3
        case .haste: return 0.05...0.1
        }
    }

    var name: String {
        switch self {
        case .might: return "Might"
        case .precision: return "Precision"
        case .ferocity: return "Ferocity"
        case .alacrity: return "Alacrity"
        case .vigor: return "Vigor"
        case .resonance: return "Resonance"
        case .leech: return "Leech"
        case .haste: return "Haste"
        }
    }
}

struct Affix: Codable, Equatable {
    let kind: AffixKind
    let value: Double

    var text: String {
        switch kind {
        case .might: return "+\(Int((value * 100).rounded()))% damage"
        case .precision: return "+\(Int((value * 100).rounded()))% critical chance"
        case .ferocity: return "+\(Int((value * 100).rounded()))% critical damage"
        case .alacrity: return "\(Int((value * 100).rounded()))% faster attacks"
        case .vigor: return "+\(Int(value.rounded())) maximum HP"
        case .resonance: return "+\(Int((value * 100).rounded()))% lantern energy"
        case .leech: return "Kills restore \(Int(value.rounded())) HP"
        case .haste: return "+\(Int((value * 100).rounded()))% movement speed"
        }
    }
}

struct WeaponItem: Codable, Equatable {
    let id: String
    let weaponID: String
    let rarity: Rarity
    let power: Double
    let affixes: [Affix]
    let name: String
    var temper: Int = 0

    var weapon: WeaponDef { WeaponDef.named(weaponID) ?? .oathbreaker }

    /// A single comparable number for the Armory: base power, affixes and temper.
    var score: Int {
        let damage = power * (1 + Double(temper) * Tuning.Loot.temperDamagePerLevel)
        return Int((damage * 100).rounded()) + affixes.count * 6
    }

    /// The plain weapon carried when nothing better has been found.
    static func starter(for weapon: WeaponDef) -> WeaponItem {
        WeaponItem(id: "starter-\(weapon.id)", weaponID: weapon.id, rarity: .common, power: 1,
                   affixes: [], name: "Worn \(weapon.name)")
    }

    var temperCost: Int? {
        temper < Tuning.Loot.maxTemper ? 20 * (temper + 1) : nil
    }

    var salvageValue: Int {
        rarity.salvageValue + temper * 10
    }
}

enum LootSource {
    case room
    case elite
    case boss

    var weights: [Double] {
        switch self {
        case .room: return Tuning.Loot.roomWeights
        case .elite: return Tuning.Loot.eliteWeights
        case .boss: return Tuning.Loot.bossWeights
        }
    }
}

enum Loot {
    static func rollRarity(_ source: LootSource, rng: inout SplitMix64) -> Rarity {
        let weights = source.weights
        var roll = rng.range(0, weights.reduce(0, +))
        for (index, weight) in weights.enumerated() {
            if roll < weight { return Rarity(rawValue: index) ?? .common }
            roll -= weight
        }
        return .legendary
    }

    static func roll(_ source: LootSource, rng: inout SplitMix64) -> WeaponItem {
        let weapon = WeaponDef.all[rng.int(below: WeaponDef.all.count)]
        let rarity = rollRarity(source, rng: &rng)
        let power = rng.range(rarity.powerRange.lowerBound, rarity.powerRange.upperBound)
        var kinds = AffixKind.allCases
        rng.shuffle(&kinds)
        let affixes = kinds.prefix(rarity.affixCount).map { kind in
            Affix(kind: kind, value: rng.range(kind.range.lowerBound, kind.range.upperBound))
        }
        let prefix = rarity.prefixes[rng.int(below: rarity.prefixes.count)]
        let id = String(rng.next(), radix: 36)
        return WeaponItem(id: id, weaponID: weapon.id, rarity: rarity, power: power,
                          affixes: affixes, name: "\(prefix) \(weapon.name)")
    }
}
