//
//  SoundCues.swift
//  Darkened Path — which sound belongs to which moment
//
//  The choices follow the labels in Tools/Audio/sound-library.json: each
//  weapon has its own swing, hit, special and ultimate; enemies die by their
//  material (bone, spirit, drowned flesh); Region II swaps stone for water;
//  buttons sound by their importance (primary confirms, ghost steps back).
//

import Foundation

extension WeaponKind {
    /// The basic attack: steel through air, a reaper's arc, a dagger's flick.
    var swingSound: Sound {
        switch self {
        case .greatsword: return .swingHeavy
        case .scythe: return .swingReap
        case .daggers: return .swingQuick
        case .staff: return .cast
        }
    }

    /// What a landed blow sounds like with this weapon.
    var hitSound: Sound {
        switch self {
        case .greatsword, .scythe: return .hitHeavy
        case .daggers: return .hit
        case .staff: return .hitArcane
        }
    }

    /// The wind-up when the ultimate is released.
    var ultimateSound: Sound {
        switch self {
        case .greatsword: return .ultGreatsword
        case .staff: return .ultStaff
        case .scythe: return .ultScythe
        case .daggers: return .ultDaggers
        }
    }
}

extension WeaponSpecial {
    var sound: Sound {
        switch self {
        case .verdict: return .specialVerdict
        case .resonanceBurst: return .specialResonance
        case .soulBurst: return .specialSoul
        case .crimsonBurst: return .specialCrimson
        }
    }
}

extension EnemyKind {
    /// Bone clatters, spirits sigh away, the drowned collapse into water.
    var deathSound: Sound {
        switch self {
        case .graveWarden, .drownedMatriarch: return .bossDeath
        case .gloomCaster, .watcher: return .killSpirit
        case .drownedHusk, .lamprey: return .killDrowned
        case .hollowling, .cursedSentinel, .boneLancer: return .kill
        }
    }

    var roarSound: Sound {
        self == .drownedMatriarch ? .matriarchRoar : .bossRoar
    }

    var chargeSound: Sound {
        self == .lamprey ? .chargeLamprey : .charge
    }
}

extension Region {
    var telegraphSound: Sound { self == .ossuary ? .telegraphWater : .telegraph }
    var enemyShotSound: Sound { self == .ossuary ? .enemyShotBrine : .enemyShot }
    var spawnSound: Sound { self == .ossuary ? .spawnWater : .spawn }
    var bossRoarSound: Sound { self == .ossuary ? .matriarchRoar : .bossRoar }
}

extension Rarity {
    /// Loot reveals grow with rarity: a dropped pouch up to a full bell peal.
    var revealSound: Sound {
        switch self {
        case .common: return .lootCommon
        case .rare: return .lootRare
        case .epic: return .lootEpic
        case .legendary: return .lootLegendary
        }
    }
}

extension RewardOption {
    var pickSound: Sound {
        switch self {
        case let .upgrade(id): return id.category == .enhancement ? .enhancePick : .boonPick
        case .mend: return .rest
        case .kindle: return .pulseReady
        }
    }
}
