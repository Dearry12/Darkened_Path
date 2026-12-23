//
//  CombatTypes.swift
//  Darkened Path — Core
//
//  Plain value types for the combat simulation and the event stream the
//  rendering layer consumes.
//

import Foundation

enum CombatOutcome: Equatable {
    case ongoing
    case cleared
    case defeated
}

/// Everything the player can do in one simulation step.
struct CombatInput: Equatable {
    /// Desired movement; magnitude 0…1. Zero means "stopped" → auto-attack.
    var move: Vec2
    /// Lantern Pulse requested this step.
    var pulse: Bool

    init(move: Vec2 = .zero, pulse: Bool = false) {
        self.move = move
        self.pulse = pulse
    }
}

struct PlayerState: Equatable {
    var position: Vec2
    var hp: Double
    var maxHP: Double
    var facing: Double = Double.pi / 2
    var isMoving = false
    var stillTime: Double = 0
    var attackCooldown: Double = 0
    var windupRemaining: Double = 0
    var windupTargetID: Int?
    var lungeVelocity: Vec2 = .zero
    var invulnerable: Double = 0
    var hasShield = false
    var lastSparkUsed = false
    /// Oathbreaker Momentum stacks.
    var momentum = 0
    /// Grave Reaper souls.
    var souls = 0
    /// Hollow Staff casts this room (every Nth is a Resonant Orb).
    var castCount = 0
    /// Wraithfang: just stopped after moving — the next attack may Shadowstep.
    var freshStop = false
    var guaranteedCrit = false
    /// The Lantern Art in progress, if any.
    var ultimate: UltimateState?

    init(position: Vec2, hp: Double, maxHP: Double) {
        self.position = position
        self.hp = hp
        self.maxHP = maxHP
    }

    var radius: Double { Tuning.Player.radius }
    var isWindingUp: Bool { windupRemaining > 0 }
}

enum EnemyMode: Equatable {
    case active
    /// Sentinel dash. `closest` tracks the nearest approach for perfect-dodge checks.
    case charging(direction: Vec2, remaining: Double, damage: Double, hasHit: Bool, closest: Double)
    /// Vulnerable window after a heavy action.
    case recovering(Double)
}

enum BossPattern: String, Codable, CaseIterable {
    case heavySlash
    case groundRupture
    case summon
    case cursedExecution
    case tidalSweep
    case radialBurst
    case maelstrom
    case drownedSummon
}

struct EnemyState: Equatable {
    static let spawnGraceDuration = 0.4

    let id: Int
    let kind: EnemyKind
    var position: Vec2
    var hp: Double
    let maxHP: Double
    let radius: Double
    let speed: Double
    var facing: Double = -Double.pi / 2
    var mode: EnemyMode = .active
    var attackCooldown: Double
    var specialCooldown: Double
    var exposed: Double = 0
    var stagger: Double = 0
    var spawnGrace: Double = EnemyState.spawnGraceDuration
    var hitFlash: Double = 0
    /// Watcher protection: remaining seconds of reduced damage taken.
    var warded: Double = 0
    var strafeSign: Double
    var lastPattern: BossPattern?
    /// Watchers alternate between summoning and warding.
    var nextChannelIsWard = false
    /// Wraithfang bleed.
    var bleedStacks = 0
    var bleedTime = 0.0
    var bleedTick = 0.0

    init(id: Int, kind: EnemyKind, position: Vec2, attackCooldown: Double, specialCooldown: Double,
         strafeSign: Double, hpMultiplier: Double = 1) {
        let stats = EnemyStats.of(kind)
        self.id = id
        self.kind = kind
        self.position = position
        self.hp = stats.maxHP * hpMultiplier
        self.maxHP = stats.maxHP * hpMultiplier
        self.radius = stats.radius
        self.speed = stats.speed
        self.attackCooldown = attackCooldown
        self.specialCooldown = specialCooldown
        self.strafeSign = strafeSign
    }

    var isAlive: Bool { hp > 0 }
    var isBoss: Bool { kind.isBossKind }
}

struct Projectile: Equatable {
    let id: Int
    var position: Vec2
    var velocity: Vec2
    let radius: Double
    let damage: Double
    let hostile: Bool
    var lifetime: Double
    var grazed = false
    var closest = Double.infinity
    var hitIDs: Set<Int> = []
    /// A weapon bolt (Hollow Staff): feeds the lantern and can crit.
    var fromWeapon = false
    /// Keeps flying after hitting an enemy.
    var pierce = true
    /// Resonant Orb: bursts on impact for splash damage.
    var burstRadius = 0.0

    init(id: Int, position: Vec2, velocity: Vec2, radius: Double, damage: Double, hostile: Bool, lifetime: Double) {
        self.id = id
        self.position = position
        self.velocity = velocity
        self.radius = radius
        self.damage = damage
        self.hostile = hostile
        self.lifetime = lifetime
    }
}

// MARK: - Lantern Arts

struct PendingStar: Equatable {
    var position: Vec2
    var delay: Double
}

struct UltimateState: Equatable {
    let kind: WeaponKind
    var elapsed = 0.0
    var step = 0
    var tickTimer = 0.0
    var targets: [Int] = []
    var stars: [PendingStar] = []
    let origin: Vec2
    let facing: Double
    let duration: Double

    /// Verdict and Thousand Cuts take control of the Vessel while they play.
    var locksMovement: Bool { kind == .greatsword || kind == .daggers }
}

/// Visible moments of weapon passives.
enum WeaponSpecial: Equatable {
    case verdict
    case resonanceBurst
    case soulBurst
    case crimsonBurst
}

// MARK: - Hazards (telegraphed attacks)

/// Every enemy attack is announced as a hazard shape before it lands
/// (GDD §9: "Setiap serangan harus memiliki telegraph yang dapat dibaca").
enum HazardShape: Equatable {
    case circle(center: Vec2, radius: Double)
    case sector(origin: Vec2, facing: Double, halfAngle: Double, radius: Double)
    case line(origin: Vec2, angle: Double, length: Double, halfWidth: Double)

    func intersects(circleAt point: Vec2, radius r: Double) -> Bool {
        switch self {
        case let .circle(center, radius):
            return point.distance(to: center) <= radius + r
        case let .sector(origin, facing, halfAngle, radius):
            return Geometry.circleIntersectsSector(center: point, radius: r, origin: origin,
                                                   facing: facing, halfAngle: halfAngle, sectorRadius: radius)
        case let .line(origin, angle, length, halfWidth):
            let end = origin + Vec2.fromAngle(angle) * length
            return Geometry.distanceToSegment(point, origin, end) <= halfWidth + r
        }
    }
}

enum HazardEffect: Equatable {
    /// Damage everything inside the shape when the telegraph ends.
    case damage(Double)
    /// Fire a projectile along the line's angle.
    case projectile(speed: Double, damage: Double)
    /// The owner dashes along the line.
    case charge(distance: Double, damage: Double)
    /// A new enemy appears at the circle's centre.
    case summon(EnemyKind)
    /// Allies within `radius` of the circle's centre become warded.
    case ward(radius: Double, duration: Double)
}

struct Hazard: Equatable {
    let id: Int
    /// nil = environment (room spawns). Owned hazards vanish if the owner dies.
    let ownerID: Int?
    let shape: HazardShape
    var remaining: Double
    let total: Double
    let effect: HazardEffect
    /// Whether Lantern Pulse can cancel it.
    let interruptible: Bool

    var progress: Double { total > 0 ? max(0, min(1, 1 - remaining / total)) : 1 }

    var isDamaging: Bool {
        if case .damage = effect { return true } else { return false }
    }

    var isSummon: Bool {
        if case .summon = effect { return true } else { return false }
    }
}

// MARK: - Event stream

enum PulseKind: Equatable {
    case primary
    case echo
    case lastSpark
}

/// What happened during a step. The scene uses these for VFX, haptics and
/// floating text; the simulation never knows how they are presented.
enum CombatEvent: Equatable {
    case waveStarted(index: Int, total: Int)
    case enemySpawned(id: Int, kind: EnemyKind, position: Vec2)
    case playerAttackStarted(targetID: Int)
    case playerAttackCancelled
    case playerSlash(origin: Vec2, facing: Double, radius: Double, halfAngle: Double)
    case playerCast(origin: Vec2, facing: Double)
    case weaponSpecial(kind: WeaponSpecial, origin: Vec2, facing: Double, radius: Double)
    case shadowstep(from: Vec2, to: Vec2)
    case enemyBleed(id: Int, amount: Double, position: Vec2)
    case chainSpark(from: Vec2, to: Vec2)
    case playerHealed(amount: Double, position: Vec2)
    case soulGained(count: Int)
    case thornBurst(origin: Vec2, radius: Double)
    case ultimateStarted(kind: WeaponKind)
    case ultimateMarker(position: Vec2, radius: Double, delay: Double)
    case ultimateStrike(shape: HazardShape)
    case ultimateEnded(kind: WeaponKind)
    case enemyHit(id: Int, amount: Double, position: Vec2, exposed: Bool, critical: Bool)
    case enemyKilled(id: Int, kind: EnemyKind, position: Vec2)
    case enemyInterrupted(id: Int, position: Vec2)
    case enemiesWarded(origin: Vec2, radius: Double, ids: [Int])
    case enemyChargeStarted(id: Int)
    case enemyChargeEnded(id: Int)
    case hazardCreated(id: Int)
    case hazardResolved(id: Int)
    case projectileFired(id: Int, hostile: Bool)
    case projectileExpired(id: Int, position: Vec2, hostile: Bool)
    case playerHit(amount: Double, position: Vec2)
    case shieldGained
    case shieldBlocked(position: Vec2)
    case perfectDodge(position: Vec2)
    case pulse(origin: Vec2, radius: Double, kind: PulseKind)
    case bossPhaseChanged
    case roomCleared
    case playerDefeated
    case secondWind(position: Vec2)
}
