//
//  CombatSimulation.swift
//  Darkened Path — Core
//
//  One room of combat as a pure, deterministic value type:
//      step(input, dt) -> [CombatEvent]
//  Collision is done with simple circle/shape maths instead of SKPhysics so
//  the whole fight can run headless in tests at any speed.
//

import Foundation

struct CombatSimulation {
    let arena: Arena
    let weapon: WeaponDef
    let modifiers: Modifiers
    /// Second Wind talent: the next killing blow leaves 1 HP instead.
    var secondWindAvailable = false
    private(set) var secondWindUsed = false
    let encounter: EncounterDef

    private(set) var player: PlayerState
    private(set) var enemies: [EnemyState] = []
    private(set) var hazards: [Hazard] = []
    private(set) var projectiles: [Projectile] = []
    private(set) var energy: Double
    private(set) var outcome: CombatOutcome = .ongoing
    private(set) var time: Double = 0
    private(set) var waveIndex: Int = -1
    private(set) var kills: Int = 0
    private(set) var bossPhaseTwo = false

    private var waveTimer: Double = Tuning.Room.firstWaveDelay
    private var pendingEchoes: [(origin: Vec2, delay: Double)] = []
    private var pendingBossCleanup = false
    private var perfectDodgeCooldown: Double = 0
    private var rng: SplitMix64
    private var nextID = 1
    private var events: [CombatEvent] = []

    init(encounter: EncounterDef,
         weapon: WeaponDef,
         modifiers: Modifiers,
         playerHP: Double,
         maxHP: Double,
         energy: Double,
         seed: UInt64,
         arena: Arena = .standard) {
        self.encounter = encounter
        self.weapon = weapon
        self.modifiers = modifiers
        self.arena = arena
        self.energy = min(Tuning.Lantern.maxEnergy, max(0, energy))
        self.rng = SplitMix64(seed: seed)
        self.player = PlayerState(position: Vec2(0, -arena.halfHeight + 80),
                                  hp: min(playerHP, maxHP),
                                  maxHP: maxHP)
    }

    // MARK: Read-only helpers for the presentation layer

    /// 0…1 toward the next Pulse (Glass Lantern makes it cheaper).
    var energyFraction: Double { min(1, energy / pulseCost) }
    var pulseCost: Double { Tuning.Lantern.maxEnergy * modifiers.pulseCostMultiplier }

    /// Weapon numbers after boons (Cleaving Oath, Reaping Arc).
    var reach: Double {
        var value = weapon.reach * modifiers.reachMultiplier
        if modifiers.deathlyReach && weapon.kind == .scythe {
            value *= 1 + Double(player.souls) * Tuning.Mastery2.deathlyReachPerSoul
        }
        return value
    }
    var momentumMax: Int { Tuning.Passives.momentumMax + modifiers.momentumMaxBonus }
    var resonanceEvery: Int { modifiers.resonanceEvery }
    var moonRadius: Double { Tuning.Ultimates.moonRadius * (modifiers.eclipse ? Tuning.Mastery2.eclipseRadius : 1) }
    var bleedMaxStacks: Int { Tuning.Passives.bleedMaxStacks + modifiers.bleedMaxBonus }
    var arcHalfAngle: Double { min(Double.pi * 0.95, weapon.arcHalfAngle * modifiers.arcMultiplier) }
    var acquireRange: Double { reach + weapon.lungeDistance }
    var canPulse: Bool { energy >= pulseCost - 1e-9 && player.ultimate == nil }
    var boss: EnemyState? { enemies.first { $0.isBoss && $0.isAlive } }

    /// Progress of the weapon passive for the HUD: (filled, total).
    var passiveCharge: (current: Int, max: Int) {
        switch weapon.kind {
        case .greatsword: return (player.momentum, momentumMax)
        case .staff: return (player.castCount % resonanceEvery, resonanceEvery - 1)
        case .scythe: return (player.souls, Tuning.Passives.soulMax)
        case .daggers: return (player.freshStop ? 1 : 0, 1)
        }
    }

    /// Nearest living enemy and whether a swing would start against it.
    var targetInfo: (id: Int, inRange: Bool)? {
        var best: EnemyState?
        var bestDistance = Double.infinity
        for enemy in enemies where enemy.isAlive {
            let d = enemy.position.distance(to: player.position)
            if d < bestDistance {
                bestDistance = d
                best = enemy
            }
        }
        guard let target = best else { return nil }
        return (target.id, bestDistance - target.radius <= acquireRange)
    }

    // MARK: Step

    mutating func step(_ input: CombatInput, dt: Double) -> [CombatEvent] {
        events.removeAll(keepingCapacity: true)
        guard outcome == .ongoing else { return [] }
        time += dt

        updatePlayer(input, dt)
        updateUltimate(dt)
        if input.pulse { triggerPulse(free: false, kind: .primary) }
        updateEchoes(dt)
        updateEnemies(dt)
        updateHazards(dt)
        updateProjectiles(dt)
        resolveSeparation()
        removeDead()
        checkLastSpark()
        updateWaves(dt)

        return events
    }

    // MARK: Player

    private mutating func updatePlayer(_ input: CombatInput, _ dt: Double) {
        player.invulnerable = max(0, player.invulnerable - dt)
        player.attackCooldown = max(0, player.attackCooldown - dt)
        perfectDodgeCooldown = max(0, perfectDodgeCooldown - dt)

        if let ultimate = player.ultimate, ultimate.locksMovement {
            player.isMoving = false
            return
        }

        var move = input.move
        let magnitude = move.length
        if magnitude > 1 { move = move / magnitude }
        let moving = magnitude > Tuning.Player.moveThreshold
        player.isMoving = moving

        if moving {
            let speed = Tuning.Player.speed * modifiers.moveSpeedMultiplier
            player.position = arena.clamp(player.position + move * (speed * dt), radius: player.radius)
            player.facing = move.angle
            player.stillTime = 0
            player.momentum = 0
            player.freshStop = true
            // Moving cancels the swing: this is the core stop/move trade-off.
            if player.isWindingUp {
                player.windupRemaining = 0
                player.windupTargetID = nil
                events.append(.playerAttackCancelled)
            }
            return
        }

        player.stillTime += dt
        if player.freshStop && player.stillTime > weapon.firstAttackDelay + Tuning.Passives.freshStopWindow {
            player.freshStop = false
        }

        if player.isWindingUp {
            player.windupRemaining -= dt
            player.position = arena.clamp(player.position + player.lungeVelocity * dt, radius: player.radius)
            if let targetID = player.windupTargetID,
               let target = enemies.first(where: { $0.id == targetID && $0.isAlive }) {
                player.facing = (target.position - player.position).angle
            }
            if player.windupRemaining <= 0 {
                player.windupRemaining = 0
                performStrike()
            }
            return
        }

        guard player.stillTime >= weapon.firstAttackDelay, player.attackCooldown <= 0 else { return }
        let shadowstep = weapon.kind == .daggers && player.freshStop
        let range = shadowstep ? Tuning.Passives.shadowstepRange * modifiers.shadowstepMultiplier : acquireRange
        guard let target = nearestTarget(withinEdgeRange: range) else { return }

        var offset = target.position - player.position
        if shadowstep {
            player.freshStop = false
            if offset.length - target.radius > reach * 0.8 {
                // Wraithfang: vanish and reappear at the target's side.
                let from = player.position
                player.position = arena.clamp(target.position - offset.normalized * (target.radius + player.radius + 6),
                                              radius: player.radius)
                events.append(.shadowstep(from: from, to: player.position))
                player.guaranteedCrit = true
                if modifiers.phantomStep {
                    player.invulnerable = max(player.invulnerable, Tuning.Mastery2.phantomStepTime)
                }
                offset = target.position - player.position
            }
        }
        let edge = offset.length - target.radius
        let lunge = max(0, min(weapon.lungeDistance, edge - reach * 0.6))
        player.facing = offset.angle
        player.windupRemaining = weapon.windup
        player.windupTargetID = target.id
        player.lungeVelocity = offset.normalized * (lunge / weapon.windup)
        events.append(.playerAttackStarted(targetID: target.id))
    }

    private func nearestTarget(withinEdgeRange range: Double) -> EnemyState? {
        var best: EnemyState?
        var bestEdge = Double.infinity
        for enemy in enemies where enemy.isAlive {
            let edge = enemy.position.distance(to: player.position) - enemy.radius
            if edge <= range && edge < bestEdge {
                bestEdge = edge
                best = enemy
            }
        }
        return best
    }

    private mutating func performStrike() {
        if weapon.style == .bolt {
            performCast()
            return
        }
        let origin = player.position
        let facing = player.facing
        var reach = self.reach
        var halfAngle = arcHalfAngle
        var multiplier = 1.0
        var special: WeaponSpecial?

        switch weapon.kind {
        case .greatsword:
            if player.momentum >= momentumMax {
                special = .verdict
                reach *= Tuning.Passives.verdictReach
                halfAngle = min(Double.pi * 0.95, halfAngle * Tuning.Passives.verdictArc)
                multiplier = Tuning.Passives.verdictDamage + modifiers.verdictDamageBonus
                if modifiers.judgement { player.guaranteedCrit = true }
            } else {
                multiplier = 1 + Double(player.momentum) * Tuning.Passives.momentumPerStack
            }
        case .scythe:
            if player.souls >= Tuning.Passives.soulMax {
                special = .soulBurst
                reach *= Tuning.Passives.soulBurstReach
                halfAngle = Double.pi
                multiplier = Tuning.Passives.soulBurstDamage
            } else {
                multiplier = 1 + Double(player.souls) * Tuning.Passives.soulDamage
            }
        case .staff, .daggers:
            break
        }

        if let special = special {
            events.append(.weaponSpecial(kind: special, origin: origin, facing: facing, radius: reach))
        }
        events.append(.playerSlash(origin: origin, facing: facing, radius: reach, halfAngle: halfAngle))

        let damage = weapon.damage * modifiers.damageMultiplier * multiplier
        var hitAny = false
        for i in enemies.indices where enemies[i].isAlive {
            if Geometry.circleIntersectsSector(center: enemies[i].position, radius: enemies[i].radius,
                                               origin: origin, facing: facing,
                                               halfAngle: halfAngle, sectorRadius: reach) {
                hitAny = true
                gainEnergy(Tuning.Lantern.energyPerHit * modifiers.energyFromHitMultiplier * weapon.energyPerHitScale)
                strike(at: i, baseDamage: damage)
                if modifiers.echoStrikeChance > 0 && rng.chance(modifiers.echoStrikeChance) {
                    strike(at: i, baseDamage: damage * Tuning.Boons.echoStrikeFraction)
                }
            }
        }

        switch weapon.kind {
        case .greatsword:
            if special == .verdict {
                player.momentum = 0
                if modifiers.judgement {
                    let direction = Vec2.fromAngle(facing)
                    spawnProjectile(position: origin + direction * 20,
                                    velocity: direction * Tuning.Shockwave.speed,
                                    radius: Tuning.Shockwave.radius * 1.4,
                                    damage: damage * Tuning.Mastery2.judgementWaveFraction,
                                    hostile: false,
                                    lifetime: Tuning.Shockwave.lifetime * 1.3)
                }
            } else {
                player.momentum = hitAny ? min(momentumMax, player.momentum + 1) : 0
            }
        case .scythe where special == .soulBurst:
            if modifiers.soulFeast { heal(Double(player.souls) * Tuning.Boons2.soulFeastHeal) }
            if modifiers.soulWard && !player.hasShield {
                player.hasShield = true
                events.append(.shieldGained)
            }
            player.souls = 0
            events.append(.soulGained(count: 0))
        default:
            break
        }

        if modifiers.shockwave {
            let direction = Vec2.fromAngle(facing)
            spawnProjectile(position: origin + direction * 20,
                            velocity: direction * Tuning.Shockwave.speed,
                            radius: Tuning.Shockwave.radius,
                            damage: damage * Tuning.Shockwave.damageFraction,
                            hostile: false,
                            lifetime: Tuning.Shockwave.lifetime)
        }

        player.attackCooldown = weapon.cooldown * modifiers.cooldownMultiplier
        player.windupTargetID = nil
        player.guaranteedCrit = false
    }

    /// Hollow Staff: fire a bolt (or three, with Splitting Bolts) at the target.
    /// Every Nth cast is a Resonant Orb instead.
    private mutating func performCast() {
        let origin = player.position
        if let targetID = player.windupTargetID,
           let target = enemies.first(where: { $0.id == targetID && $0.isAlive }) {
            player.facing = (target.position - origin).angle
        }
        let facing = player.facing
        events.append(.playerCast(origin: origin, facing: facing))
        player.castCount += 1

        let damage = weapon.damage * modifiers.damageMultiplier
        let lifetime = weapon.boltLifetime * (modifiers.pierceBolts ? Tuning.Bolts.pierceLifetimeBonus : 1)
        if player.castCount % resonanceEvery == 0 {
            let direction = Vec2.fromAngle(facing)
            spawnProjectile(position: origin + direction * 16,
                            velocity: direction * weapon.boltSpeed * 0.85,
                            radius: Tuning.Passives.orbRadius,
                            damage: damage * Tuning.Passives.orbDamage,
                            hostile: false,
                            lifetime: lifetime * 1.2,
                            fromWeapon: true,
                            pierce: false,
                            burstRadius: Tuning.Passives.orbBurstRadius
                                * (modifiers.gravityWell ? Tuning.Mastery2.gravityRadius : 1))
        } else {
            var volley: [(angle: Double, damage: Double)] = [(facing, damage)]
            if modifiers.splitBolts {
                volley.append((facing - Tuning.Bolts.splitAngle, damage * Tuning.Bolts.splitDamageFraction))
                volley.append((facing + Tuning.Bolts.splitAngle, damage * Tuning.Bolts.splitDamageFraction))
            }
            for shot in volley {
                let direction = Vec2.fromAngle(shot.angle)
                spawnProjectile(position: origin + direction * 14,
                                velocity: direction * weapon.boltSpeed,
                                radius: weapon.boltRadius,
                                damage: shot.damage,
                                hostile: false,
                                lifetime: lifetime,
                                fromWeapon: true,
                                pierce: modifiers.pierceBolts)
            }
        }
        player.attackCooldown = weapon.cooldown * modifiers.cooldownMultiplier
        player.windupTargetID = nil
        player.guaranteedCrit = false
    }

    /// A weapon hit: may crit, feeds weapon passives and on-hit boons.
    private mutating func strike(at index: Int, baseDamage: Double, forceCrit: Bool = false) {
        guard enemies[index].isAlive else { return }
        let critical = forceCrit || player.guaranteedCrit || rng.chance(modifiers.critChance)
        var amount = baseDamage * (critical ? modifiers.critMultiplier : 1)
        if modifiers.executioner && enemies[index].hp < enemies[index].maxHP * Tuning.Boons2.executionerThreshold {
            amount *= 1 + Tuning.Boons2.executionerBonus
        }
        let position = enemies[index].position
        let id = enemies[index].id
        damageEnemy(at: index, amount: amount, critical: critical)
        if weapon.kind == .daggers {
            applyBleed(at: index, stacks: modifiers.bleedPerHit + (critical ? 1 : 0))
        }
        if critical && modifiers.chainSpark {
            var best: Int?
            var bestDistance = Tuning.Boons2.chainSparkRange
            for j in enemies.indices where enemies[j].isAlive && enemies[j].id != id {
                let d = enemies[j].position.distance(to: position)
                if d < bestDistance {
                    bestDistance = d
                    best = j
                }
            }
            if let j = best {
                events.append(.chainSpark(from: position, to: enemies[j].position))
                damageEnemy(at: j, amount: amount * Tuning.Boons2.chainSparkFraction)
            }
        }
    }

    private mutating func applyBleed(at index: Int, stacks: Int) {
        guard enemies[index].isAlive, stacks > 0 else { return }
        enemies[index].bleedStacks = min(bleedMaxStacks, enemies[index].bleedStacks + stacks)
        enemies[index].bleedTime = Tuning.Passives.bleedDuration
        if enemies[index].bleedTick <= 0 { enemies[index].bleedTick = 0.5 }
    }

    private mutating func heal(_ amount: Double) {
        guard amount > 0, outcome == .ongoing, player.hp > 0 else { return }
        let before = player.hp
        player.hp = min(player.maxHP, player.hp + amount)
        if player.hp > before {
            events.append(.playerHealed(amount: player.hp - before, position: player.position))
        }
    }

    private mutating func damagePlayer(_ amount: Double) {
        guard outcome == .ongoing, player.invulnerable <= 0 else { return }
        if player.hasShield {
            player.hasShield = false
            player.invulnerable = Tuning.Player.invulnerabilityAfterHit * 0.6
            events.append(.shieldBlocked(position: player.position))
            if modifiers.thornedWard {
                let origin = player.position
                let radius = Tuning.Boons2.thornedWardRadius
                events.append(.thornBurst(origin: origin, radius: radius))
                for i in enemies.indices where enemies[i].isAlive
                    && enemies[i].position.distance(to: origin) <= radius + enemies[i].radius {
                    damageEnemy(at: i, amount: Tuning.Boons2.thornedWardDamage * modifiers.damageMultiplier)
                }
            }
            return
        }
        var final = amount * modifiers.damageTakenMultiplier
        if player.ultimate?.kind == .scythe { final *= Tuning.Ultimates.moonDamageTaken }
        if modifiers.ironResolve && weapon.kind == .greatsword && player.momentum >= momentumMax {
            final *= Tuning.Mastery2.ironResolveTaken
        }
        player.hp = max(0, player.hp - final)
        player.invulnerable = Tuning.Player.invulnerabilityAfterHit
        events.append(.playerHit(amount: final, position: player.position))
        if player.hp <= 0 && secondWindAvailable {
            secondWindAvailable = false
            secondWindUsed = true
            player.hp = 1
            player.invulnerable = Tuning.Talents.secondWindInvulnerability
            events.append(.secondWind(position: player.position))
            return
        }
        if player.hp <= 0 {
            outcome = .defeated
            events.append(.playerDefeated)
        }
    }

    private mutating func registerPerfectDodge() {
        guard outcome == .ongoing, perfectDodgeCooldown <= 0 else { return }
        perfectDodgeCooldown = Tuning.Lantern.perfectDodgeCooldown
        gainEnergy(Tuning.Lantern.energyPerPerfectDodge)
        events.append(.perfectDodge(position: player.position))
        if modifiers.guardiansGrace && !player.hasShield {
            player.hasShield = true
            events.append(.shieldGained)
        }
    }

    // MARK: Lantern

    private mutating func gainEnergy(_ amount: Double) {
        energy = min(Tuning.Lantern.maxEnergy, energy + amount * modifiers.energyGainMultiplier)
    }

    private mutating func triggerPulse(free: Bool, kind: PulseKind) {
        if !free {
            guard canPulse else { return }
            energy = max(0, energy - pulseCost)
        }
        let origin = player.position
        let radius = Tuning.Lantern.pulseRadius * modifiers.pulseRadiusMultiplier
        let damage = Tuning.Lantern.pulseDamage * modifiers.damageMultiplier * modifiers.pulseDamageMultiplier
        events.append(.pulse(origin: origin, radius: radius, kind: kind))
        applyPulse(origin: origin, radius: radius, damage: damage, interrupts: true)
        if modifiers.echoFlame {
            pendingEchoes.append((origin: origin, delay: Tuning.Lantern.echoDelay))
        }
        // The Pulse opens; the weapon's Lantern Art follows.
        if kind == .primary { startUltimate() }
    }

    private mutating func applyPulse(origin: Vec2, radius: Double, damage: Double, interrupts: Bool) {
        for p in projectiles where p.hostile && p.position.distance(to: origin) <= radius + p.radius {
            events.append(.projectileExpired(id: p.id, position: p.position, hostile: true))
        }
        projectiles.removeAll { $0.hostile && $0.position.distance(to: origin) <= radius + $0.radius }

        for i in enemies.indices where enemies[i].isAlive {
            guard enemies[i].position.distance(to: origin) <= radius + enemies[i].radius else { continue }
            if interrupts { interrupt(at: i) }
            // Light burns away a Watcher's ward before it can soften the blow.
            enemies[i].warded = 0
            damageEnemy(at: i, amount: damage)
            enemies[i].exposed = Tuning.Lantern.exposedDuration
        }
    }

    private mutating func interrupt(at index: Int) {
        let id = enemies[index].id
        var interrupted = false
        if hazards.contains(where: { $0.ownerID == id && $0.interruptible }) {
            hazards.removeAll { $0.ownerID == id && $0.interruptible }
            interrupted = true
        }
        if case .charging = enemies[index].mode {
            enemies[index].mode = .recovering(Tuning.Sentinel.recovery)
            interrupted = true
        }
        guard interrupted else { return }
        enemies[index].stagger = enemies[index].isBoss ? Tuning.Boss.staggerOnInterrupt : Tuning.Lantern.staggerDuration
        events.append(.enemyInterrupted(id: id, position: enemies[index].position))
    }

    private mutating func updateEchoes(_ dt: Double) {
        guard !pendingEchoes.isEmpty else { return }
        var waiting: [(origin: Vec2, delay: Double)] = []
        var ready: [Vec2] = []
        for echo in pendingEchoes {
            let delay = echo.delay - dt
            if delay <= 0 { ready.append(echo.origin) } else { waiting.append((origin: echo.origin, delay: delay)) }
        }
        pendingEchoes = waiting
        for origin in ready {
            let radius = Tuning.Lantern.pulseRadius * modifiers.pulseRadiusMultiplier * Tuning.Lantern.echoRadiusFraction
            let damage = Tuning.Lantern.pulseDamage * modifiers.damageMultiplier * Tuning.Lantern.echoDamageFraction
            events.append(.pulse(origin: origin, radius: radius, kind: .echo))
            applyPulse(origin: origin, radius: radius, damage: damage, interrupts: false)
        }
    }

    private mutating func checkLastSpark() {
        guard modifiers.lastSpark, !player.lastSparkUsed, outcome == .ongoing,
              player.hp > 0, player.hp <= player.maxHP * Tuning.Lantern.lastSparkThreshold else { return }
        player.lastSparkUsed = true
        triggerPulse(free: true, kind: .lastSpark)
    }

    // MARK: Lantern Arts (ultimates)

    private mutating func startUltimate() {
        let kind = weapon.kind
        let origin = player.position
        let duration: Double
        var stars: [PendingStar] = []
        var targets: [Int] = []
        switch kind {
        case .greatsword:
            duration = Tuning.Ultimates.verdictDuration + (modifiers.ruinousEcho ? Tuning.Mastery2.echoWaveTime - 0.5 : 0)
            player.invulnerable = max(player.invulnerable, duration)
        case .staff:
            let alive = enemies.filter { $0.isAlive }
            for k in 0..<(Tuning.Ultimates.starCount + modifiers.bonusStars) {
                let spot: Vec2
                if alive.isEmpty {
                    spot = origin + Vec2.fromAngle(rng.range(0, 2 * Double.pi)) * rng.range(30, 130)
                } else {
                    let target = alive[rng.int(below: alive.count)]
                    spot = target.position + Vec2(rng.range(-12, 12), rng.range(-12, 12))
                }
                let delay = Tuning.Ultimates.starDelay + Double(k) * Tuning.Ultimates.starInterval
                let clamped = arena.clamp(spot, radius: 10)
                stars.append(PendingStar(position: clamped, delay: delay))
                events.append(.ultimateMarker(position: clamped, radius: Tuning.Ultimates.starRadius, delay: delay))
            }
            duration = (stars.last?.delay ?? 0) + 0.2
        case .scythe:
            duration = Tuning.Ultimates.moonDuration * (modifiers.eclipse ? Tuning.Mastery2.eclipseDuration : 1)
        case .daggers:
            let nearest = enemies.filter { $0.isAlive }
                .sorted { $0.position.distance(to: origin) < $1.position.distance(to: origin) }
                .map { $0.id }
            if modifiers.deathOfAThousand && !nearest.isEmpty {
                // Cycle back through the closest foes until every cut is spent.
                let pool = Array(nearest.prefix(Tuning.Ultimates.cutsTargets))
                targets = (0..<Tuning.Mastery2.thousandTargets).map { pool[$0 % pool.count] }
            } else {
                targets = Array(nearest.prefix(Tuning.Ultimates.cutsTargets))
            }
            duration = Tuning.Ultimates.cutsInterval * Double(max(1, targets.count)) + 0.2
            player.invulnerable = max(player.invulnerable, duration + 0.3)
        }
        if player.isWindingUp {
            player.windupRemaining = 0
            player.windupTargetID = nil
        }
        player.ultimate = UltimateState(kind: kind, targets: targets, stars: stars,
                                        origin: origin, facing: player.facing, duration: duration)
        events.append(.ultimateStarted(kind: kind))
    }

    private mutating func updateUltimate(_ dt: Double) {
        guard var ultimate = player.ultimate else { return }
        ultimate.elapsed += dt
        let damageScale = modifiers.damageMultiplier

        switch ultimate.kind {
        case .greatsword:
            let times = Tuning.Ultimates.verdictStepTimes + (modifiers.ruinousEcho ? [Tuning.Mastery2.echoWaveTime] : [])
            let bladeDamage = Tuning.Ultimates.verdictDamage * (modifiers.ruinousEcho ? Tuning.Mastery2.echoDamage : 1)
            while ultimate.step < times.count && ultimate.elapsed >= times[ultimate.step] {
                let quarter = Double.pi / 2
                let angles: [Double]
                switch ultimate.step {
                case 0: angles = [0, quarter, 2 * quarter, 3 * quarter]
                case 1, 3: angles = [quarter / 2, quarter * 1.5, quarter * 2.5, quarter * 3.5]
                default: angles = (0..<8).map { Double($0) * quarter / 2 }
                }
                for angle in angles {
                    let shape = HazardShape.line(origin: ultimate.origin, angle: ultimate.facing + angle,
                                                 length: Tuning.Ultimates.verdictLineLength,
                                                 halfWidth: Tuning.Ultimates.verdictLineHalfWidth)
                    events.append(.ultimateStrike(shape: shape))
                    for i in enemies.indices where enemies[i].isAlive
                        && shape.intersects(circleAt: enemies[i].position, radius: enemies[i].radius) {
                        strike(at: i, baseDamage: bladeDamage * damageScale)
                    }
                }
                ultimate.step += 1
            }

        case .staff:
            var waiting: [PendingStar] = []
            for var star in ultimate.stars {
                star.delay -= dt
                if star.delay > 0 {
                    waiting.append(star)
                    continue
                }
                let shape = HazardShape.circle(center: star.position, radius: Tuning.Ultimates.starRadius)
                events.append(.ultimateStrike(shape: shape))
                for i in enemies.indices where enemies[i].isAlive
                    && shape.intersects(circleAt: enemies[i].position, radius: enemies[i].radius) {
                    strike(at: i, baseDamage: Tuning.Ultimates.starDamage * damageScale)
                }
            }
            ultimate.stars = waiting

        case .scythe:
            let center = player.position
            for i in enemies.indices where enemies[i].isAlive && !enemies[i].isBoss {
                let offset = center - enemies[i].position
                let distance = offset.length
                let contact = enemies[i].radius + player.radius + 4
                if distance < moonRadius * 1.6 && distance > contact {
                    moveEnemy(i, by: offset.normalized * min(distance - contact, Tuning.Ultimates.moonPull * dt))
                }
            }
            ultimate.tickTimer -= dt
            if ultimate.tickTimer <= 0 {
                ultimate.tickTimer += Tuning.Ultimates.moonTick
                for i in enemies.indices where enemies[i].isAlive
                    && enemies[i].position.distance(to: center) <= moonRadius + enemies[i].radius {
                    damageEnemy(at: i, amount: Tuning.Ultimates.moonDamage * damageScale)
                }
            }

        case .daggers:
            ultimate.tickTimer -= dt
            while ultimate.tickTimer <= 0 && ultimate.step < ultimate.targets.count {
                ultimate.tickTimer += Tuning.Ultimates.cutsInterval
                let id = ultimate.targets[ultimate.step]
                ultimate.step += 1
                guard let i = enemies.firstIndex(where: { $0.id == id && $0.isAlive }) else { continue }
                let from = player.position
                let direction = (enemies[i].position - from).normalized
                player.position = arena.clamp(enemies[i].position - direction * (enemies[i].radius + player.radius + 4),
                                              radius: player.radius)
                player.facing = direction.angle
                events.append(.shadowstep(from: from, to: player.position))
                strike(at: i, baseDamage: weapon.damage * Tuning.Ultimates.cutsDamage * damageScale, forceCrit: true)
                applyBleed(at: i, stacks: Tuning.Ultimates.cutsBleed)
            }
        }

        if ultimate.elapsed >= ultimate.duration {
            player.ultimate = nil
            events.append(.ultimateEnded(kind: ultimate.kind))
        } else {
            player.ultimate = ultimate
        }
    }

    // MARK: Enemies

    private mutating func damageEnemy(at index: Int, amount: Double, critical: Bool = false, silent: Bool = false) {
        guard enemies[index].isAlive else { return }
        let id = enemies[index].id
        let exposed = enemies[index].exposed > 0
        var final = amount * (exposed ? Tuning.Lantern.exposedMultiplier : 1)
        if enemies[index].warded > 0 { final *= Tuning.Watcher.wardDamageTaken }
        if enemies[index].kind == .watcher && hazards.contains(where: { $0.ownerID == id }) {
            final *= Tuning.Watcher.channelVulnerability
        }
        enemies[index].hp -= final
        enemies[index].hitFlash = silent ? max(enemies[index].hitFlash, 0.05) : 0.12
        let enemy = enemies[index]
        if silent {
            events.append(.enemyBleed(id: enemy.id, amount: final, position: enemy.position))
        } else {
            events.append(.enemyHit(id: enemy.id, amount: final, position: enemy.position, exposed: exposed, critical: critical))
        }

        guard enemy.hp <= 0 else { return }
        enemies[index].hp = 0
        kills += 1
        events.append(.enemyKilled(id: enemy.id, kind: enemy.kind, position: enemy.position))
        gainEnergy(Tuning.Lantern.energyPerKill + modifiers.bonusKillEnergy)
        hazards.removeAll { $0.ownerID == enemy.id }
        if enemy.isBoss { pendingBossCleanup = true }
        if enemy.kind == .drownedHusk {
            // It bursts into a pool of brine a moment after it falls.
            addHazard(owner: nil,
                      shape: .circle(center: enemy.position, radius: Tuning.Husk.brineRadius),
                      telegraph: Tuning.Husk.brineTelegraph,
                      effect: .damage(Tuning.Husk.brineDamage),
                      interruptible: false)
        }
        heal(modifiers.healOnKill)
        if player.ultimate?.kind == .scythe {
            heal(Tuning.Ultimates.moonHealPerKill)
            if modifiers.reapersDue { gainEnergy(Tuning.Mastery2.reapersDueEnergy) }
        }
        if modifiers.crimsonBurst && enemy.bleedStacks > 0 {
            let radius = Tuning.Mastery2.crimsonRadius
            events.append(.weaponSpecial(kind: .crimsonBurst, origin: enemy.position, facing: 0, radius: radius))
            let burst = Tuning.Mastery2.crimsonPerStack * Double(enemy.bleedStacks) * modifiers.damageMultiplier
            enemies[index].bleedStacks = 0
            for k in enemies.indices where k != index && enemies[k].isAlive
                && enemies[k].position.distance(to: enemy.position) <= radius + enemies[k].radius {
                damageEnemy(at: k, amount: burst)
            }
        }
        if weapon.kind == .scythe && player.souls < Tuning.Passives.soulMax {
            player.souls += 1
            events.append(.soulGained(count: player.souls))
        }
    }

    private mutating func updateEnemies(_ dt: Double) {
        for i in enemies.indices {
            guard enemies[i].isAlive else { continue }
            enemies[i].hitFlash = max(0, enemies[i].hitFlash - dt)
            enemies[i].exposed = max(0, enemies[i].exposed - dt)
            enemies[i].warded = max(0, enemies[i].warded - dt)
            if enemies[i].bleedStacks > 0 {
                enemies[i].bleedTime -= dt
                enemies[i].bleedTick -= dt
                if enemies[i].bleedTick <= 0 {
                    enemies[i].bleedTick += 0.5
                    let amount = Tuning.Passives.bleedPerStackPerSecond * 0.5 * Double(enemies[i].bleedStacks)
                        * modifiers.damageMultiplier * modifiers.bleedDamageMultiplier
                    damageEnemy(at: i, amount: amount, silent: true)
                }
                if enemies[i].bleedTime <= 0 {
                    enemies[i].bleedStacks = 0
                    enemies[i].bleedTick = 0
                }
                if !enemies[i].isAlive { continue }
            }

            if enemies[i].spawnGrace > 0 {
                enemies[i].spawnGrace -= dt
                continue
            }
            if enemies[i].stagger > 0 {
                enemies[i].stagger -= dt
                continue
            }

            switch enemies[i].mode {
            case .charging:
                updateCharge(i, dt)
                continue
            case .recovering(let remaining):
                let left = remaining - dt
                enemies[i].mode = left <= 0 ? .active : .recovering(left)
                continue
            case .active:
                break
            }

            // An enemy stands still while its own telegraph is on screen.
            let id = enemies[i].id
            if hazards.contains(where: { $0.ownerID == id }) { continue }

            enemies[i].attackCooldown -= dt
            enemies[i].specialCooldown -= dt

            switch enemies[i].kind {
            case .hollowling: thinkHollowling(i, dt)
            case .gloomCaster: thinkCaster(i, dt)
            case .cursedSentinel: thinkSentinel(i, dt)
            case .graveWarden: thinkWarden(i, dt)
            case .watcher: thinkWatcher(i, dt)
            case .drownedHusk: thinkHusk(i, dt)
            case .boneLancer: thinkLancer(i, dt)
            case .lamprey: thinkLamprey(i, dt)
            case .drownedMatriarch: thinkMatriarch(i, dt)
            }
        }
    }

    private mutating func moveEnemy(_ index: Int, by delta: Vec2) {
        enemies[index].position = arena.clamp(enemies[index].position + delta, radius: enemies[index].radius)
    }

    private mutating func thinkHollowling(_ i: Int, _ dt: Double) {
        let enemy = enemies[i]
        let offset = player.position - enemy.position
        let edge = offset.length - enemy.radius - player.radius
        let direction = offset.normalized
        enemies[i].facing = direction.angle

        if edge <= Tuning.Hollowling.attackRange && enemy.attackCooldown <= 0 {
            let center = enemy.position + direction * (enemy.radius + Tuning.Hollowling.biteRadius * 0.6)
            addHazard(owner: enemy.id,
                      shape: .circle(center: center, radius: Tuning.Hollowling.biteRadius),
                      telegraph: Tuning.Hollowling.telegraph,
                      effect: .damage(Tuning.Hollowling.damage),
                      interruptible: true)
            enemies[i].attackCooldown = Tuning.Hollowling.cooldown
            return
        }

        if edge > 4 {
            // A slight wobble so packs fan out instead of marching in a line.
            let phase: Double = time * 3 + Double(enemy.id)
            let wobble: Double = sin(phase) * 0.35
            let heading: Vec2 = direction.rotated(by: wobble)
            moveEnemy(i, by: heading * (enemy.speed * dt))
        }
    }

    private mutating func thinkCaster(_ i: Int, _ dt: Double) {
        let enemy = enemies[i]
        let offset = player.position - enemy.position
        let distance = offset.length
        let direction = offset.normalized
        enemies[i].facing = direction.angle

        if enemy.attackCooldown <= 0 && distance < Tuning.Caster.maxShotRange {
            addHazard(owner: enemy.id,
                      shape: .line(origin: enemy.position, angle: direction.angle,
                                   length: Tuning.Caster.aimLength, halfWidth: Tuning.Caster.aimHalfWidth),
                      telegraph: Tuning.Caster.telegraph,
                      effect: .projectile(speed: Tuning.Caster.projectileSpeed, damage: Tuning.Caster.damage),
                      interruptible: true)
            enemies[i].attackCooldown = Tuning.Caster.cooldown + rng.range(-0.3, 0.3)
            return
        }

        let move: Vec2
        if distance < Tuning.Caster.preferredMin {
            move = -direction
        } else if distance > Tuning.Caster.preferredMax {
            move = direction
        } else {
            move = direction.perpendicular * (enemy.strafeSign * 0.6)
        }
        let next = enemy.position + move * (enemy.speed * dt)
        if !arena.contains(next, margin: enemy.radius + 6) {
            enemies[i].strafeSign *= -1
        }
        moveEnemy(i, by: move * (enemy.speed * dt))
    }

    private mutating func thinkSentinel(_ i: Int, _ dt: Double) {
        let enemy = enemies[i]
        let offset = player.position - enemy.position
        let distance = offset.length
        let edge = distance - enemy.radius - player.radius
        let direction = offset.normalized
        enemies[i].facing = direction.angle

        if edge <= Tuning.Sentinel.slashTriggerRange && enemy.attackCooldown <= 0 {
            addHazard(owner: enemy.id,
                      shape: .circle(center: enemy.position, radius: Tuning.Sentinel.slashRadius),
                      telegraph: Tuning.Sentinel.slashTelegraph,
                      effect: .damage(Tuning.Sentinel.slashDamage),
                      interruptible: true)
            enemies[i].attackCooldown = Tuning.Sentinel.slashCooldown
            return
        }

        if enemy.specialCooldown <= 0
            && distance >= Tuning.Sentinel.chargeMinRange
            && distance <= Tuning.Sentinel.chargeMaxRange {
            addHazard(owner: enemy.id,
                      shape: .line(origin: enemy.position, angle: direction.angle,
                                   length: Tuning.Sentinel.chargeLength, halfWidth: enemy.radius + 2),
                      telegraph: Tuning.Sentinel.chargeTelegraph,
                      effect: .charge(distance: Tuning.Sentinel.chargeLength, damage: Tuning.Sentinel.chargeDamage),
                      interruptible: true)
            enemies[i].specialCooldown = Tuning.Sentinel.chargeCooldown
            return
        }

        if edge > 6 {
            moveEnemy(i, by: direction * (enemy.speed * dt))
        }
    }

    private mutating func updateCharge(_ i: Int, _ dt: Double) {
        guard case let .charging(direction, remaining, damage, hasHit, closest) = enemies[i].mode else { return }
        let stepLength = min(remaining, Tuning.Sentinel.chargeSpeed * dt)
        let before = enemies[i].position
        let wanted = before + direction * stepLength
        let after = arena.clamp(wanted, radius: enemies[i].radius)
        enemies[i].position = after

        var hit = hasHit
        var nearest = closest
        if !hit {
            let d = Geometry.distanceToSegment(player.position, before, after)
            nearest = min(nearest, d)
            if d <= enemies[i].radius + player.radius {
                hit = true
                damagePlayer(damage)
            }
        }

        let left = remaining - stepLength
        let blocked = (after - wanted).length > 0.5
        if left <= 0.01 || blocked {
            enemies[i].mode = .recovering(Tuning.Sentinel.recovery)
            events.append(.enemyChargeEnded(id: enemies[i].id))
            if !hit && nearest <= enemies[i].radius + player.radius + Tuning.Lantern.perfectDodgeMargin {
                registerPerfectDodge()
            }
        } else {
            enemies[i].mode = .charging(direction: direction, remaining: left, damage: damage, hasHit: hit, closest: nearest)
        }
    }

    /// GDD §9.4 — summons or empowers others, weak while channeling.
    private mutating func thinkWatcher(_ i: Int, _ dt: Double) {
        let enemy = enemies[i]
        let offset = player.position - enemy.position
        let distance = offset.length
        let direction = offset.normalized
        enemies[i].facing = direction.angle

        if enemy.attackCooldown <= 0 {
            let hollowlings = enemies.filter { $0.isAlive && $0.kind == .hollowling }.count
            let allies = enemies.filter { $0.isAlive && $0.id != enemy.id && $0.kind != .watcher }.count
            let ward = enemy.nextChannelIsWard ? allies > 0 : hollowlings >= Tuning.Watcher.maxHollowlings
            if ward {
                addHazard(owner: enemy.id,
                          shape: .circle(center: enemy.position, radius: enemy.radius + 18),
                          telegraph: Tuning.Watcher.channelTelegraph,
                          effect: .ward(radius: Tuning.Watcher.wardRadius, duration: Tuning.Watcher.wardDuration),
                          interruptible: true)
            } else {
                let portalRadius = EnemyStats.of(.hollowling).radius + 8
                for k in 0..<Tuning.Watcher.summonCount {
                    let angle = direction.angle + Double.pi + (Double(k) - 0.5) * 1.4
                    let spot = arena.clamp(enemy.position + Vec2.fromAngle(angle) * 50, radius: 24)
                    addHazard(owner: enemy.id,
                              shape: .circle(center: spot, radius: portalRadius),
                              telegraph: Tuning.Watcher.channelTelegraph,
                              effect: .summon(.hollowling),
                              interruptible: true)
                }
            }
            enemies[i].nextChannelIsWard.toggle()
            enemies[i].attackCooldown = Tuning.Watcher.channelCooldown + rng.range(-0.4, 0.4)
            return
        }

        let move: Vec2
        if distance < Tuning.Watcher.preferredMin {
            move = -direction
        } else if distance > Tuning.Watcher.preferredMax {
            move = direction
        } else {
            move = direction.perpendicular * (enemy.strafeSign * 0.5)
        }
        let next = enemy.position + move * (enemy.speed * dt)
        if !arena.contains(next, margin: enemy.radius + 6) {
            enemies[i].strafeSign *= -1
        }
        moveEnemy(i, by: move * (enemy.speed * dt))
    }

    private mutating func thinkWarden(_ i: Int, _ dt: Double) {
        let enemy = enemies[i]
        let offset = player.position - enemy.position
        let distance = offset.length
        let direction = offset.normalized
        enemies[i].facing = direction.angle

        if !bossPhaseTwo && enemy.hp <= enemy.maxHP * Tuning.Boss.phaseTwoThreshold {
            bossPhaseTwo = true
            events.append(.bossPhaseChanged)
            enemies[i].attackCooldown = min(enemy.attackCooldown, 0.6)
        }

        guard enemies[i].attackCooldown <= 0 else {
            if distance - enemy.radius - player.radius > Tuning.Boss.approachDistance {
                moveEnemy(i, by: direction * (enemy.speed * dt))
            }
            return
        }

        let pattern = chooseBossPattern(distance: distance, last: enemy.lastPattern)
        enemies[i].lastPattern = pattern
        let tempo = bossPhaseTwo ? Tuning.Boss.phaseTwoTelegraphScale : 1

        switch pattern {
        case .heavySlash:
            addHazard(owner: enemy.id,
                      shape: .sector(origin: enemy.position, facing: direction.angle,
                                     halfAngle: Tuning.Boss.slashHalfAngle, radius: Tuning.Boss.slashRadius),
                      telegraph: Tuning.Boss.slashTelegraph * tempo,
                      effect: .damage(Tuning.Boss.slashDamage),
                      interruptible: true)

        case .groundRupture:
            let count = bossPhaseTwo ? 7 : 5
            let spread = bossPhaseTwo ? 0.45 : 0.55
            for k in 0..<count {
                let slot = Double(k) - Double(count - 1) / 2
                addHazard(owner: enemy.id,
                          shape: .line(origin: enemy.position, angle: direction.angle + slot * spread,
                                       length: Tuning.Boss.ruptureLength, halfWidth: Tuning.Boss.ruptureHalfWidth),
                          telegraph: Tuning.Boss.ruptureTelegraph * tempo,
                          effect: .damage(Tuning.Boss.ruptureDamage),
                          interruptible: false)
            }

        case .summon:
            let count = bossPhaseTwo ? 4 : 3
            let portalRadius = EnemyStats.of(.hollowling).radius + 8
            for k in 0..<count {
                let angle = Double(k) / Double(count) * 2 * Double.pi + rng.range(0, 0.6)
                let spot = arena.clamp(enemy.position + Vec2.fromAngle(angle) * rng.range(70, 110), radius: 24)
                addHazard(owner: enemy.id,
                          shape: .circle(center: spot, radius: portalRadius),
                          telegraph: Tuning.Boss.summonTelegraph,
                          effect: .summon(.hollowling),
                          interruptible: true)
            }

        case .cursedExecution:
            // Locked on where the player stands *now*: leave the circle.
            addHazard(owner: enemy.id,
                      shape: .circle(center: player.position, radius: Tuning.Boss.executionRadius),
                      telegraph: Tuning.Boss.executionTelegraph * tempo,
                      effect: .damage(Tuning.Boss.executionDamage),
                      interruptible: false)

        case .tidalSweep, .radialBurst, .maelstrom, .drownedSummon:
            break
        }

        enemies[i].attackCooldown = (bossPhaseTwo ? Tuning.Boss.phaseTwoRest : Tuning.Boss.rest) + rng.range(0, 0.4)
    }

    // MARK: Region II

    private mutating func thinkHusk(_ i: Int, _ dt: Double) {
        let enemy = enemies[i]
        let offset = player.position - enemy.position
        let edge = offset.length - enemy.radius - player.radius
        let direction = offset.normalized
        enemies[i].facing = direction.angle
        if edge <= Tuning.Husk.attackRange && enemy.attackCooldown <= 0 {
            let center = enemy.position + direction * (enemy.radius + Tuning.Husk.biteRadius * 0.55)
            addHazard(owner: enemy.id,
                      shape: .circle(center: center, radius: Tuning.Husk.biteRadius),
                      telegraph: Tuning.Husk.telegraph,
                      effect: .damage(Tuning.Husk.damage),
                      interruptible: true)
            enemies[i].attackCooldown = Tuning.Husk.cooldown
            return
        }
        if edge > 4 {
            let wobble: Double = sin(time * 2 + Double(enemy.id)) * 0.25
            let heading: Vec2 = direction.rotated(by: wobble)
            let step: Double = enemy.speed * dt
            moveEnemy(i, by: heading * step)
        }
    }

    private mutating func thinkLancer(_ i: Int, _ dt: Double) {
        let enemy = enemies[i]
        let offset = player.position - enemy.position
        let distance = offset.length
        let direction = offset.normalized
        enemies[i].facing = direction.angle
        if enemy.attackCooldown <= 0 && distance < Tuning.Lancer.maxShotRange {
            // A fan of three bone shards.
            for k in -1...1 {
                addHazard(owner: enemy.id,
                          shape: .line(origin: enemy.position, angle: direction.angle + Double(k) * Tuning.Lancer.spread,
                                       length: Tuning.Caster.aimLength * 0.8, halfWidth: Tuning.Caster.aimHalfWidth),
                          telegraph: Tuning.Lancer.telegraph,
                          effect: .projectile(speed: Tuning.Lancer.projectileSpeed, damage: Tuning.Lancer.damage),
                          interruptible: true)
            }
            enemies[i].attackCooldown = Tuning.Lancer.cooldown + rng.range(-0.3, 0.3)
            return
        }
        let move: Vec2
        if distance < Tuning.Lancer.preferredMin {
            move = -direction
        } else if distance > Tuning.Lancer.preferredMax {
            move = direction
        } else {
            move = direction.perpendicular * (enemy.strafeSign * 0.6)
        }
        let next = enemy.position + move * (enemy.speed * dt)
        if !arena.contains(next, margin: enemy.radius + 6) { enemies[i].strafeSign *= -1 }
        moveEnemy(i, by: move * (enemy.speed * dt))
    }

    private mutating func thinkLamprey(_ i: Int, _ dt: Double) {
        let enemy = enemies[i]
        let offset = player.position - enemy.position
        let distance = offset.length
        let edge = distance - enemy.radius - player.radius
        let direction = offset.normalized
        enemies[i].facing = direction.angle
        if edge <= Tuning.Lamprey.biteRange && enemy.attackCooldown <= 0 {
            let center = enemy.position + direction * (enemy.radius + Tuning.Lamprey.biteRadius * 0.5)
            addHazard(owner: enemy.id,
                      shape: .circle(center: center, radius: Tuning.Lamprey.biteRadius),
                      telegraph: Tuning.Lamprey.biteTelegraph,
                      effect: .damage(Tuning.Lamprey.biteDamage),
                      interruptible: true)
            enemies[i].attackCooldown = Tuning.Lamprey.biteCooldown
            return
        }
        if enemy.specialCooldown <= 0 && distance >= Tuning.Lamprey.chargeMinRange && distance <= Tuning.Lamprey.chargeMaxRange {
            addHazard(owner: enemy.id,
                      shape: .line(origin: enemy.position, angle: direction.angle,
                                   length: Tuning.Lamprey.chargeLength, halfWidth: enemy.radius + 2),
                      telegraph: Tuning.Lamprey.chargeTelegraph,
                      effect: .charge(distance: Tuning.Lamprey.chargeLength, damage: Tuning.Lamprey.chargeDamage),
                      interruptible: true)
            enemies[i].specialCooldown = Tuning.Lamprey.chargeCooldown + rng.range(0, 0.6)
            return
        }
        if edge > 4 {
            // Eels circle in rather than charging straight at you.
            let weave: Double = sin(time * 5 + Double(enemy.id)) * 0.7
            let heading: Vec2 = direction.rotated(by: weave)
            let step: Double = enemy.speed * dt
            moveEnemy(i, by: heading * step)
        }
    }

    private mutating func thinkMatriarch(_ i: Int, _ dt: Double) {
        let enemy = enemies[i]
        let offset = player.position - enemy.position
        let distance = offset.length
        let direction = offset.normalized
        enemies[i].facing = direction.angle

        if !bossPhaseTwo && enemy.hp <= enemy.maxHP * Tuning.Boss.phaseTwoThreshold {
            bossPhaseTwo = true
            events.append(.bossPhaseChanged)
            enemies[i].attackCooldown = min(enemy.attackCooldown, 0.6)
        }
        guard enemies[i].attackCooldown <= 0 else {
            if distance - enemy.radius - player.radius > Tuning.Matriarch.approachDistance {
                moveEnemy(i, by: direction * (enemy.speed * dt))
            }
            return
        }

        let adds = enemies.filter { $0.isAlive && !$0.isBoss }.count
        var options: [(BossPattern, Double)] = [(.tidalSweep, 3), (.radialBurst, 3), (.maelstrom, 2),
                                                (.drownedSummon, adds < Tuning.Matriarch.maxAdds ? 1.5 : 0)]
        options = options.filter { $0.0 != enemy.lastPattern && $0.1 > 0 }
        let total = options.reduce(0.0) { $0 + $1.1 }
        var roll = rng.range(0, total)
        var pattern = options[options.count - 1].0
        for (candidate, weight) in options {
            if roll < weight { pattern = candidate; break }
            roll -= weight
        }
        enemies[i].lastPattern = pattern
        let tempo = bossPhaseTwo ? Tuning.Boss.phaseTwoTelegraphScale : 1

        switch pattern {
        case .tidalSweep:
            let count = bossPhaseTwo ? Tuning.Matriarch.sweepLinesPhaseTwo : Tuning.Matriarch.sweepLines
            let side = direction.perpendicular
            for k in 0..<count {
                let slot = Double(k) - Double(count - 1) / 2
                let origin = enemy.position + side * (slot * Tuning.Matriarch.sweepSpacing) - direction * 30
                addHazard(owner: enemy.id,
                          shape: .line(origin: origin, angle: direction.angle,
                                       length: Tuning.Matriarch.sweepLength, halfWidth: Tuning.Matriarch.sweepHalfWidth),
                          telegraph: Tuning.Matriarch.sweepTelegraph * tempo + Double(k % 2) * 0.25,
                          effect: .damage(Tuning.Matriarch.sweepDamage),
                          interruptible: false)
            }
        case .radialBurst:
            let count = bossPhaseTwo ? Tuning.Matriarch.burstCountPhaseTwo : Tuning.Matriarch.burstCount
            let start = rng.range(0, 2 * Double.pi)
            for k in 0..<count {
                addHazard(owner: enemy.id,
                          shape: .line(origin: enemy.position, angle: start + Double(k) / Double(count) * 2 * Double.pi,
                                       length: Tuning.Matriarch.burstLength, halfWidth: 4),
                          telegraph: Tuning.Matriarch.burstTelegraph * tempo,
                          effect: .projectile(speed: Tuning.Matriarch.burstSpeed, damage: Tuning.Matriarch.burstDamage),
                          interruptible: false)
            }
        case .maelstrom:
            addHazard(owner: enemy.id,
                      shape: .circle(center: player.position, radius: Tuning.Matriarch.maelstromRadius),
                      telegraph: Tuning.Matriarch.maelstromTelegraph * tempo,
                      effect: .damage(Tuning.Matriarch.maelstromDamage),
                      interruptible: false)
            if bossPhaseTwo {
                let ahead = arena.clamp(player.position + Vec2.fromAngle(rng.range(0, 2 * Double.pi)) * 120, radius: 40)
                addHazard(owner: enemy.id,
                          shape: .circle(center: ahead, radius: Tuning.Matriarch.maelstromRadius * 0.8),
                          telegraph: Tuning.Matriarch.maelstromTelegraph * tempo + 0.4,
                          effect: .damage(Tuning.Matriarch.maelstromDamage),
                          interruptible: false)
            }
        case .drownedSummon:
            let kinds: [EnemyKind] = bossPhaseTwo ? [.drownedHusk, .lamprey, .lamprey] : [.drownedHusk, .lamprey]
            for (k, kind) in kinds.enumerated() {
                let angle = Double(k) / Double(kinds.count) * 2 * Double.pi + rng.range(0, 0.8)
                let spot = arena.clamp(enemy.position + Vec2.fromAngle(angle) * rng.range(80, 120), radius: 24)
                addHazard(owner: enemy.id,
                          shape: .circle(center: spot, radius: EnemyStats.of(kind).radius + 8),
                          telegraph: Tuning.Matriarch.summonTelegraph,
                          effect: .summon(kind),
                          interruptible: true)
            }
        case .heavySlash, .groundRupture, .summon, .cursedExecution:
            break
        }
        enemies[i].attackCooldown = (bossPhaseTwo ? Tuning.Matriarch.phaseTwoRest : Tuning.Matriarch.rest) + rng.range(0, 0.4)
    }

    private mutating func chooseBossPattern(distance: Double, last: BossPattern?) -> BossPattern {
        let hollowlings = enemies.filter { $0.isAlive && $0.kind == .hollowling }.count
        let weights: [(BossPattern, Double)] = distance < Tuning.Boss.closeRange
            ? [(.heavySlash, 4), (.groundRupture, 2), (.cursedExecution, 2), (.summon, 1)]
            : [(.heavySlash, 0), (.groundRupture, 3), (.cursedExecution, 3), (.summon, 2)]
        let allowed = weights.filter { entry in
            entry.0 != last && entry.1 > 0 && !(entry.0 == .summon && hollowlings >= Tuning.Boss.maxHollowlings)
        }
        let total = allowed.reduce(0.0) { $0 + $1.1 }
        guard total > 0 else { return .groundRupture }
        var roll = rng.range(0, total)
        for (pattern, weight) in allowed {
            if roll < weight { return pattern }
            roll -= weight
        }
        return allowed[allowed.count - 1].0
    }

    // MARK: Hazards

    @discardableResult
    private mutating func addHazard(owner: Int?, shape: HazardShape, telegraph: Double,
                                    effect: HazardEffect, interruptible: Bool) -> Int {
        let id = makeID()
        hazards.append(Hazard(id: id, ownerID: owner, shape: shape, remaining: telegraph,
                              total: telegraph, effect: effect, interruptible: interruptible))
        events.append(.hazardCreated(id: id))
        return id
    }

    private mutating func updateHazards(_ dt: Double) {
        guard !hazards.isEmpty else { return }
        var resolved: [Hazard] = []
        var index = 0
        while index < hazards.count {
            hazards[index].remaining -= dt
            if hazards[index].remaining <= 0 {
                resolved.append(hazards.remove(at: index))
            } else {
                index += 1
            }
        }
        for hazard in resolved { resolve(hazard) }
    }

    private mutating func resolve(_ hazard: Hazard) {
        events.append(.hazardResolved(id: hazard.id))
        switch hazard.effect {
        case .damage(let amount):
            if hazard.shape.intersects(circleAt: player.position, radius: player.radius) {
                damagePlayer(amount)
            } else if player.invulnerable <= 0,
                      hazard.shape.intersects(circleAt: player.position,
                                              radius: player.radius + Tuning.Lantern.perfectDodgeMargin) {
                registerPerfectDodge()
            }

        case let .projectile(speed, damage):
            guard case let .line(origin, angle, _, _) = hazard.shape else { return }
            let direction = Vec2.fromAngle(angle)
            spawnProjectile(position: origin + direction * 16,
                            velocity: direction * speed,
                            radius: Tuning.Caster.projectileRadius,
                            damage: damage,
                            hostile: true,
                            lifetime: Tuning.Caster.projectileLifetime)

        case let .charge(distance, damage):
            guard case let .line(_, angle, _, _) = hazard.shape,
                  let ownerID = hazard.ownerID,
                  let i = enemies.firstIndex(where: { $0.id == ownerID && $0.isAlive }) else { return }
            enemies[i].mode = .charging(direction: Vec2.fromAngle(angle), remaining: distance,
                                        damage: damage, hasHit: false, closest: Double.infinity)
            events.append(.enemyChargeStarted(id: ownerID))

        case .summon(let kind):
            guard case let .circle(center, _) = hazard.shape else { return }
            spawnEnemy(kind, at: center)

        case let .ward(radius, duration):
            guard case let .circle(center, _) = hazard.shape else { return }
            var warded: [Int] = []
            for i in enemies.indices where enemies[i].isAlive && enemies[i].kind != .watcher {
                if enemies[i].position.distance(to: center) <= radius + enemies[i].radius {
                    enemies[i].warded = duration
                    warded.append(enemies[i].id)
                }
            }
            events.append(.enemiesWarded(origin: center, radius: radius, ids: warded))
        }
    }

    // MARK: Projectiles

    private mutating func spawnProjectile(position: Vec2, velocity: Vec2, radius: Double,
                                          damage: Double, hostile: Bool, lifetime: Double,
                                          fromWeapon: Bool = false, pierce: Bool = true, burstRadius: Double = 0) {
        let id = makeID()
        var projectile = Projectile(id: id, position: position, velocity: velocity, radius: radius,
                                    damage: damage, hostile: hostile, lifetime: lifetime)
        projectile.fromWeapon = fromWeapon
        projectile.pierce = pierce
        projectile.burstRadius = burstRadius
        projectiles.append(projectile)
        events.append(.projectileFired(id: id, hostile: hostile))
    }

    private mutating func updateProjectiles(_ dt: Double) {
        var index = 0
        while index < projectiles.count {
            var p = projectiles[index]
            p.position += p.velocity * dt
            p.lifetime -= dt
            var dead = p.lifetime <= 0 || !arena.contains(p.position, margin: -p.radius)

            if !dead {
                if p.hostile {
                    let d = p.position.distance(to: player.position)
                    if d <= p.radius + player.radius {
                        damagePlayer(p.damage)
                        dead = true
                    } else {
                        // Graze: it came close, then moved away without touching.
                        if !p.grazed && p.closest <= p.radius + player.radius + Tuning.Lantern.grazeMargin
                            && d > p.closest + 2 {
                            p.grazed = true
                            registerPerfectDodge()
                        }
                        p.closest = min(p.closest, d)
                    }
                } else {
                    for j in enemies.indices where enemies[j].isAlive && !p.hitIDs.contains(enemies[j].id) {
                        guard p.position.distance(to: enemies[j].position) <= p.radius + enemies[j].radius else { continue }
                        p.hitIDs.insert(enemies[j].id)
                        if p.fromWeapon {
                            gainEnergy(Tuning.Lantern.energyPerHit * modifiers.energyFromHitMultiplier * weapon.energyPerHitScale)
                            strike(at: j, baseDamage: p.damage)
                            if modifiers.echoStrikeChance > 0 && rng.chance(modifiers.echoStrikeChance) {
                                strike(at: j, baseDamage: p.damage * Tuning.Boons.echoStrikeFraction)
                            }
                            if p.burstRadius > 0 {
                                // Resonant Orb bursts, splashing everything nearby.
                                let hitID = enemies[j].id
                                events.append(.weaponSpecial(kind: .resonanceBurst, origin: p.position, facing: 0, radius: p.burstRadius))
                                if modifiers.emberSiphon { gainEnergy(Tuning.Mastery2.siphonEnergy) }
                                for k in enemies.indices where enemies[k].isAlive && enemies[k].id != hitID
                                    && enemies[k].position.distance(to: p.position) <= p.burstRadius + enemies[k].radius {
                                    damageEnemy(at: k, amount: p.damage * Tuning.Passives.orbBurstFraction)
                                    if modifiers.emberSiphon { gainEnergy(Tuning.Mastery2.siphonEnergy) }
                                    if modifiers.gravityWell && enemies[k].isAlive && !enemies[k].isBoss {
                                        let pull = p.position - enemies[k].position
                                        let distance = pull.length
                                        if distance > enemies[k].radius {
                                            moveEnemy(k, by: pull.normalized * min(distance - enemies[k].radius,
                                                                                  Tuning.Mastery2.gravityPull))
                                        }
                                    }
                                }
                                dead = true
                                break
                            }
                        } else {
                            damageEnemy(at: j, amount: p.damage)
                        }
                        if !p.pierce {
                            dead = true
                            break
                        }
                    }
                }
            }

            if dead {
                projectiles.remove(at: index)
                events.append(.projectileExpired(id: p.id, position: p.position, hostile: p.hostile))
            } else {
                projectiles[index] = p
                index += 1
            }
        }
    }

    // MARK: Spatial upkeep

    private mutating func resolveSeparation() {
        let count = enemies.count
        guard count > 0 else { return }
        for a in 0..<count where enemies[a].isAlive {
            // Enemies never overlap the player; the player is never shoved.
            let fromPlayer = enemies[a].position - player.position
            let minPlayer = enemies[a].radius + player.radius
            let dp = fromPlayer.length
            if dp < minPlayer {
                let push = dp > 1e-6 ? fromPlayer / dp : Vec2(0, 1)
                enemies[a].position += push * (minPlayer - dp)
            }

            var b = a + 1
            while b < count {
                defer { b += 1 }
                guard enemies[b].isAlive else { continue }
                let offset = enemies[b].position - enemies[a].position
                let minimum = enemies[a].radius + enemies[b].radius
                let d = offset.length
                guard d < minimum else { continue }
                let normal = d > 1e-6 ? offset / d : Vec2(1, 0)
                let overlap = minimum - d
                if enemies[a].isBoss {
                    enemies[b].position += normal * overlap
                } else if enemies[b].isBoss {
                    enemies[a].position -= normal * overlap
                } else {
                    enemies[a].position -= normal * (overlap * 0.5)
                    enemies[b].position += normal * (overlap * 0.5)
                }
            }
        }
        for i in enemies.indices {
            enemies[i].position = arena.clamp(enemies[i].position, radius: enemies[i].radius)
        }
    }

    private mutating func removeDead() {
        if pendingBossCleanup {
            pendingBossCleanup = false
            // The Warden falls; its summons crumble with it.
            for i in enemies.indices where enemies[i].isAlive && !enemies[i].isBoss {
                enemies[i].hp = 0
                events.append(.enemyKilled(id: enemies[i].id, kind: enemies[i].kind, position: enemies[i].position))
            }
            hazards.removeAll()
            for p in projectiles where p.hostile {
                events.append(.projectileExpired(id: p.id, position: p.position, hostile: true))
            }
            projectiles.removeAll { $0.hostile }
            waveIndex = encounter.waves.count - 1
        }
        enemies.removeAll { !$0.isAlive }
    }

    // MARK: Waves

    private mutating func updateWaves(_ dt: Double) {
        guard outcome == .ongoing else { return }
        guard enemies.isEmpty, !hazards.contains(where: { $0.isSummon }) else { return }

        if waveIndex >= encounter.waves.count - 1 {
            outcome = .cleared
            events.append(.roomCleared)
            return
        }

        waveTimer -= dt
        guard waveTimer <= 0 else { return }
        waveIndex += 1
        waveTimer = Tuning.Room.waveDelay
        spawnWave(encounter.waves[waveIndex])
        events.append(.waveStarted(index: waveIndex, total: encounter.waves.count))
    }

    private mutating func spawnWave(_ kinds: [EnemyKind]) {
        for kind in kinds {
            if kind.isBossKind {
                let spot = Vec2(0, arena.halfHeight * 0.45)
                addHazard(owner: nil,
                          shape: .circle(center: spot, radius: EnemyStats.of(kind).radius + 10),
                          telegraph: Tuning.Room.bossSpawnTelegraph,
                          effect: .summon(kind),
                          interruptible: false)
            } else {
                let spot = spawnPosition(for: kind)
                addHazard(owner: nil,
                          shape: .circle(center: spot, radius: EnemyStats.of(kind).radius + 8),
                          telegraph: Tuning.Room.spawnTelegraph,
                          effect: .summon(kind),
                          interruptible: false)
            }
        }
    }

    /// Spawns are never on top of the player: GDD "Fair difficulty".
    private mutating func spawnPosition(for kind: EnemyKind) -> Vec2 {
        let r = EnemyStats.of(kind).radius
        var best = Vec2(0, arena.halfHeight * 0.5)
        var bestDistance = -1.0
        for _ in 0..<24 {
            let x = rng.range(-arena.halfWidth + r + 20, arena.halfWidth - r - 20)
            let lowY = (kind == .gloomCaster || kind == .boneLancer) ? 0.0 : -arena.halfHeight + r + 20
            let y = rng.range(lowY, arena.halfHeight - r - 20)
            let spot = Vec2(x, y)
            let d = spot.distance(to: player.position)
            if d >= Tuning.Room.spawnMinDistance && !isNearPendingSpawn(spot) { return spot }
            if d > bestDistance {
                bestDistance = d
                best = spot
            }
        }
        return best
    }

    private func isNearPendingSpawn(_ spot: Vec2) -> Bool {
        for hazard in hazards where hazard.isSummon {
            if case let .circle(center, _) = hazard.shape, center.distance(to: spot) < 40 { return true }
        }
        return false
    }

    private mutating func spawnEnemy(_ kind: EnemyKind, at position: Vec2) {
        let stats = EnemyStats.of(kind)
        let id = makeID()
        let enemy = EnemyState(id: id,
                               kind: kind,
                               position: arena.clamp(position, radius: stats.radius),
                               attackCooldown: rng.range(0.4, 1.0) + (kind.isBossKind ? 1.2 : 0),
                               specialCooldown: rng.range(1.5, 3.0),
                               strafeSign: rng.chance(0.5) ? 1 : -1,
                               hpMultiplier: kind.isBossKind ? 1 : encounter.hpMultiplier)
        enemies.append(enemy)
        events.append(.enemySpawned(id: id, kind: kind, position: enemy.position))
    }

    private mutating func makeID() -> Int {
        defer { nextID += 1 }
        return nextID
    }
}
