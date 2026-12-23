import XCTest
@testable import DarkenedPathCore

/// Plays whole expeditions with a scripted bot so balancing changes in
/// `Tuning` can be checked in seconds instead of by hand.
///
/// `skill` is the chance per decision that the bot reacts to a telegraph.
/// 0 = stands still and only auto-attacks; 1 = always steps out of danger.
final class BalanceHarnessTests: XCTestCase {
    private struct Result {
        let victory: Bool
        let roomReached: Int
        let time: Double
        var region: Region = .catacombs
    }

    func testIdleNeverWinsAndSkillMatters() {
        for weapon in WeaponDef.all {
            let idle = simulate(weapon: weapon, skill: 0, runs: 100)
            let skilled = simulate(weapon: weapon, skill: 1, runs: 100)
            print("[balance] \(weapon.name): idle wins \(idle.wins)/100 · skilled wins \(skilled.wins)/100 · skilled avg clear \(Int(skilled.averageClear))s")
            print("[balance] \(weapon.name): skilled deaths by depth: \(skilled.deathsByRoom)")
            XCTAssertLessThanOrEqual(idle.wins, 10, "Standing still must rarely beat the expedition")
            XCTAssertGreaterThanOrEqual(skilled.wins, idle.wins + 50, "Reading telegraphs must pay off")
        }
    }

    func testTheDrownedOssuaryIsHarderButBeatable() {
        for weapon in WeaponDef.all {
            var reachedDeep = 0
            var deepWins = 0
            for seed in 1...60 {
                let result = playExpedition(weapon: weapon, seed: UInt64(seed), skill: 1, deep: true)
                if result.region == .ossuary { reachedDeep += 1 }
                if result.victory && result.region == .ossuary { deepWins += 1 }
            }
            print("[balance] \(weapon.name): reached the Ossuary \(reachedDeep)/60 · beat the Matriarch \(deepWins)/60")
            XCTAssertGreaterThan(deepWins, 5, "\(weapon.name): the second region must be beatable")
            XCTAssertLessThan(deepWins, reachedDeep, "\(weapon.name): the second region must be able to kill you")
        }
    }

    private func simulate(weapon: WeaponDef, skill: Double, runs: Int) -> (wins: Int, averageClear: Double, deathsByRoom: [Int]) {
        var wins = 0
        var clearTimes: [Double] = []
        var deaths = [Int](repeating: 0, count: DungeonMap.catacombsTemplate.count + 1)
        for seed in 1...runs {
            let result = playExpedition(weapon: weapon, seed: UInt64(seed), skill: skill)
            if result.victory {
                wins += 1
                clearTimes.append(result.time)
            } else {
                deaths[result.roomReached] += 1
            }
        }
        let average = clearTimes.isEmpty ? 0 : clearTimes.reduce(0, +) / Double(clearTimes.count)
        return (wins, average, deaths)
    }

    private func playExpedition(weapon: WeaponDef, seed: UInt64, skill: Double, deep: Bool = false) -> Result {
        var run = RunState(seed: seed, weapon: weapon, masteryLevel: 2)
        var rng = SplitMix64(seed: seed &+ 77)
        while true {
            if run.currentNode.type.isCombat {
                var sim = run.makeCombat()
                var frames = 0
                while sim.outcome == .ongoing && frames < 60 * 600 {
                    // The bot re-decides every 4 frames (~67 ms reaction time).
                    let input = decide(sim, skill: skill, rng: &rng)
                    for _ in 0..<4 where sim.outcome == .ongoing {
                        _ = sim.step(input, dt: 1.0 / 60)
                    }
                    frames += 4
                }
                run.absorb(sim)
                if sim.outcome != .cleared {
                    return Result(victory: false, roomReached: run.roomNumber, time: run.elapsed, region: run.region)
                }
                if run.isFinalRoom {
                    if deep && run.canDescend {
                        run.descend()
                        continue
                    }
                    return Result(victory: true, roomReached: run.roomNumber, time: run.elapsed, region: run.region)
                }
            }
            for _ in 0..<run.rewardPicks {
                let options = run.rollRewards()
                run.choose(options[rng.int(below: options.count)])
            }
            let choices = run.nextChoices
            run.travel(to: choices[rng.int(below: choices.count)].id)
        }
    }

    private func decide(_ sim: CombatSimulation, skill: Double, rng: inout SplitMix64) -> CombatInput {
        var input = CombatInput()
        let player = sim.player.position
        if let escape = escapeDirection(sim), rng.nextUnit() < skill {
            input.move = escape
        } else if let nearest = sim.enemies.min(by: { $0.position.distance(to: player) < $1.position.distance(to: player) }) {
            let edge = nearest.position.distance(to: player) - nearest.radius
            if edge > sim.acquireRange - 10 {
                input.move = (nearest.position - player).normalized
            }
        }
        if sim.canPulse {
            let close = sim.enemies.filter { $0.position.distance(to: player) < 140 }.count
            let bossClose = sim.boss.map { $0.position.distance(to: player) < 160 } ?? false
            input.pulse = close >= 2 || bossClose
        }
        return input
    }

    private func escapeDirection(_ sim: CombatSimulation) -> Vec2? {
        let p = sim.player.position
        let r = sim.player.radius + 8
        var push = Vec2.zero
        for hazard in sim.hazards {
            switch hazard.effect {
            case .damage, .charge: break
            case .projectile, .summon, .ward: continue
            }
            guard hazard.shape.intersects(circleAt: p, radius: r) else { continue }
            switch hazard.shape {
            case let .circle(center, _):
                push += (p - center).normalized
            case let .sector(origin, _, _, _):
                push += (p - origin).normalized
            case let .line(origin, angle, _, _):
                let normal = Vec2.fromAngle(angle).perpendicular
                push += normal * ((p - origin).dot(normal) >= 0 ? 1 : -1)
            }
        }
        for shot in sim.projectiles where shot.hostile {
            let rel = p - shot.position
            if rel.length < 70 && rel.dot(shot.velocity) > 0 {
                let normal = shot.velocity.normalized.perpendicular
                push += normal * (rel.dot(normal) >= 0 ? 1 : -1)
            }
        }
        guard push.length > 1e-6 else { return nil }
        var direction = push.normalized
        if abs(p.x) > sim.arena.halfWidth - 30 { direction.x -= p.x > 0 ? 0.8 : -0.8 }
        if abs(p.y) > sim.arena.halfHeight - 30 { direction.y -= p.y > 0 ? 0.8 : -0.8 }
        return direction.normalized
    }
}
