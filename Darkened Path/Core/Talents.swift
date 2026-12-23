//
//  Talents.swift
//  Darkened Path — Core
//
//  The Sanctum: permanent talents bought with Embers between expeditions.
//  Embers come from salvaged weapons and from every expedition (more the
//  deeper you go), so even a failed run moves you forward.
//

import Foundation

enum Talent: String, Codable, CaseIterable {
    case vitality
    case keenEdge
    case kindledHeart
    case mendingLight
    case luckyFind
    case scavenger
    case secondWind
    case wiseChoice
    case boonSeeker

    var name: String {
        switch self {
        case .vitality: return "Vitality"
        case .keenEdge: return "Keen Edge"
        case .kindledHeart: return "Kindled Heart"
        case .mendingLight: return "Mending Light"
        case .luckyFind: return "Lucky Find"
        case .scavenger: return "Scavenger"
        case .secondWind: return "Second Wind"
        case .wiseChoice: return "Wise Choice"
        case .boonSeeker: return "Boon Seeker"
        }
    }

    /// Short glyph for the Sanctum's medallions.
    var glyph: String {
        switch self {
        case .vitality: return "♥"
        case .keenEdge: return "⚔"
        case .kindledHeart: return "✦"
        case .mendingLight: return "✚"
        case .luckyFind: return "◆"
        case .scavenger: return "⚒"
        case .secondWind: return "☥"
        case .wiseChoice: return "↻"
        case .boonSeeker: return "❖"
        }
    }

    var maxRank: Int {
        switch self {
        case .vitality, .keenEdge: return 3
        case .kindledHeart, .mendingLight, .luckyFind, .scavenger: return 2
        case .secondWind, .wiseChoice, .boonSeeker: return 1
        }
    }

    /// Embers needed to buy the next rank (`rank` is the current one), nil when maxed.
    func cost(fromRank rank: Int) -> Int? {
        guard rank < maxRank else { return nil }
        switch self {
        case .vitality: return [30, 60, 100][rank]
        case .keenEdge: return [40, 80, 130][rank]
        case .kindledHeart: return [35, 70][rank]
        case .mendingLight: return [30, 60][rank]
        case .luckyFind: return [50, 100][rank]
        case .scavenger: return [40, 90][rank]
        case .secondWind: return 160
        case .wiseChoice: return 120
        case .boonSeeker: return 220
        }
    }

    /// What one more rank (or the talent at `rank`) does.
    func text(rank: Int) -> String {
        let r = max(1, rank)
        switch self {
        case .vitality: return "+\(Int(Tuning.Talents.vitalityHP) * r) maximum HP."
        case .keenEdge: return "+\(Int((Tuning.Talents.keenEdgeDamage * Double(r)) * 100))% damage with every weapon."
        case .kindledHeart: return "Begin each expedition with the lantern \(Int(Tuning.Talents.kindledEnergy * Double(r)))% full."
        case .mendingLight: return "Clearing a room heals \(Int(Tuning.Talents.mendingHeal) * r) more HP."
        case .luckyFind: return "+\(Int(Tuning.Talents.luckyDrop * Double(r) * 100))% weapon drop chance from elites and treasure."
        case .scavenger: return "+\(Int(Tuning.Talents.scavengerEmbers * Double(r) * 100))% Embers from every expedition."
        case .secondWind: return "Once per expedition, a killing blow leaves you at 1 HP instead."
        case .wiseChoice: return "One extra boon reroll every expedition."
        case .boonSeeker: return "Battle rooms offer four boons instead of three."
        }
    }
}

/// Talent ranks owned by the player.
struct TalentRanks: Codable, Equatable {
    var ranks: [String: Int] = [:]

    func rank(_ talent: Talent) -> Int { min(talent.maxRank, ranks[talent.rawValue] ?? 0) }

    mutating func raise(_ talent: Talent) {
        ranks[talent.rawValue] = min(talent.maxRank, rank(talent) + 1)
    }

    var total: Int { Talent.allCases.reduce(0) { $0 + rank($1) } }
}

extension Tuning {
    enum Talents {
        static let vitalityHP = 8.0
        static let keenEdgeDamage = 0.04
        static let kindledEnergy = 25.0
        static let mendingHeal = 4.0
        static let luckyDrop = 0.08
        static let scavengerEmbers = 0.25
        static let secondWindInvulnerability = 1.6
    }

    /// Embers earned by an expedition, before Scavenger.
    enum Embers {
        static let perFloor = 4.0
        static let perKill = 0.34
        static let perBoss = 40.0
    }
}

extension Modifiers {
    /// Folds the Sanctum's talents in.
    mutating func apply(_ talents: TalentRanks) {
        maxHPBonus += Tuning.Talents.vitalityHP * Double(talents.rank(.vitality))
        damageMultiplier *= 1 + Tuning.Talents.keenEdgeDamage * Double(talents.rank(.keenEdge))
    }
}
