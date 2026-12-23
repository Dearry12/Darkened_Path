//
//  Dungeon.swift
//  Darkened Path — Core
//
//  Branching expedition map (GDD §8). Layers run from the entrance down to
//  the boss; after each room the player picks one of the connected rooms on
//  the next layer. Layouts come from a curated template with seeded
//  shuffling (GDD §8.2: "beberapa pola jalur yang dikurasi, bukan procedural
//  generation kompleks").
//

import Foundation

enum RoomType: String, Codable, CaseIterable {
    case battle
    case elite
    case treasure
    case shrine
    case rest
    case boss

    var isCombat: Bool {
        switch self {
        case .battle, .elite, .boss: return true
        case .treasure, .shrine, .rest: return false
        }
    }

    var label: String {
        switch self {
        case .battle: return "BATTLE"
        case .elite: return "ELITE"
        case .treasure: return "TREASURE"
        case .shrine: return "SHRINE"
        case .rest: return "REST"
        case .boss: return "BOSS"
        }
    }

    /// One-line trade-off shown on the map (GDD §8.1: every path has a cost).
    var hint: String {
        switch self {
        case .battle: return "A fight. One boon afterwards."
        case .elite: return "Tougher foes. Two boons afterwards."
        case .treasure: return "No fight. A relic, or an enhancement."
        case .shrine: return "No fight. A blessing, or a stronger curse."
        case .rest: return "No fight. Heal, or kindle the lantern."
        case .boss: return "The Grave Warden."
        }
    }
}

struct MapNode: Equatable {
    let id: Int
    let layer: Int
    /// Position within its layer, 0…count-1 (left to right).
    let slot: Int
    let type: RoomType
    let encounter: EncounterDef?
    var next: [Int]
}

struct DungeonMap: Equatable {
    private(set) var nodes: [MapNode]
    let layerCount: Int

    var entranceID: Int { nodes[0].id }

    func node(_ id: Int) -> MapNode { nodes[id] }

    func layer(_ index: Int) -> [MapNode] {
        nodes.filter { $0.layer == index }.sorted { $0.slot < $1.slot }
    }

    /// Room options per layer. Each inner array is shuffled per run, so the
    /// same room types appear but in different places and with different links.
    static let catacombsTemplate: [[RoomType]] = [
        [.battle],
        [.battle, .treasure],
        [.shrine, .elite, .battle],
        [.battle, .elite],
        [.rest, .treasure, .shrine],
        [.boss],
    ]

    /// Battle difficulty tier by layer.
    private static func battleTier(forLayer layer: Int) -> Int {
        switch layer {
        case 0, 1: return 0
        case 2: return 1
        default: return 2
        }
    }

    static func generate(seed: UInt64, template: [[RoomType]] = catacombsTemplate,
                         region: Region = .catacombs) -> DungeonMap {
        precondition(!template.isEmpty, "A map needs at least one layer")
        var rng = SplitMix64(seed: seed ^ 0xD1CE_5EED)
        var nodes: [MapNode] = []
        var layers: [[Int]] = []

        for (layerIndex, options) in template.enumerated() {
            var types = options
            rng.shuffle(&types)
            // Two battles in one layer should not be the same room.
            var battlePool = region.battleTiers[battleTier(forLayer: layerIndex)]
            rng.shuffle(&battlePool)
            var elitePool = region.elites
            rng.shuffle(&elitePool)

            var ids: [Int] = []
            for (slot, type) in types.enumerated() {
                let encounter: EncounterDef?
                switch type {
                case .battle:
                    encounter = battlePool[slot % battlePool.count]
                case .elite:
                    encounter = elitePool[slot % elitePool.count]
                case .boss:
                    encounter = region.boss
                case .treasure, .shrine, .rest:
                    encounter = nil
                }
                let id = nodes.count
                nodes.append(MapNode(id: id, layer: layerIndex, slot: slot, type: type, encounter: encounter, next: []))
                ids.append(id)
            }
            layers.append(ids)
        }

        // Link neighbouring layers by relative horizontal position. Lines never
        // cross, every room has at least one way in and one way out.
        for layerIndex in 0..<(layers.count - 1) {
            let from = layers[layerIndex]
            let to = layers[layerIndex + 1]
            for (i, fromID) in from.enumerated() {
                let a = (Double(i) + 0.5) / Double(from.count)
                var links: [Int] = []
                for (j, toID) in to.enumerated() {
                    let b = (Double(j) + 0.5) / Double(to.count)
                    let reach = 0.5 / Double(from.count) + 0.5 / Double(to.count)
                    if abs(a - b) < reach - 1e-9 { links.append(toID) }
                }
                if links.isEmpty {
                    // Fallback: nearest room on the next layer.
                    let nearest = to.enumerated().min { lhs, rhs in
                        abs((Double(lhs.offset) + 0.5) / Double(to.count) - a)
                            < abs((Double(rhs.offset) + 0.5) / Double(to.count) - a)
                    }
                    if let nearest = nearest { links.append(nearest.element) }
                }
                nodes[fromID].next = links
            }
        }

        return DungeonMap(nodes: nodes, layerCount: template.count)
    }
}
