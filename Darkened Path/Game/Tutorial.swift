//
//  Tutorial.swift
//  Darkened Path — first-run guide (GDD Milestone 5: Tutorial)
//
//  Teaches the core loop one step at a time inside the first room, and only
//  advances when the player has actually done the thing: move, stop to
//  strike, step out of a telegraph, Pulse.
//

import Foundation
import SpriteKit
import UIKit

final class TutorialGuide: SKNode {
    enum Step: Int {
        case move
        case strike
        case dodge
        case pulse
        case done
    }

    private(set) var step: Step = .move
    private let label: SKLabelNode
    private let counter: SKLabelNode
    private var moved = 0.0
    private var stepTime = 0.0
    private var lastPosition: Vec2?

    private static let moveDistance = 90.0
    private static let dodgeTimeout = 8.0

    init(width: CGFloat) {
        label = Labels.make("", font: Fonts.bold, size: 13, color: Palette.bone, v: .center)
        label.numberOfLines = 0
        label.preferredMaxLayoutWidth = width - 40
        counter = Labels.make("", font: Fonts.title, size: 9, color: Palette.emberlight)
        super.init()
        zPosition = 140
        let glow = Art.glow(radius: width * 0.6, color: Palette.emberlight, alpha: 0.12)
        glow.yScale = 0.3
        addChild(glow)
        addChild(Art.panel(size: CGSize(width: width, height: 68), tint: Palette.emberlight))
        counter.position = CGPoint(x: 0, y: 20)
        addChild(counter)
        label.position = CGPoint(x: 0, y: -6)
        addChild(label)
        show(.move)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    var isFinished: Bool { step == .done }

    private func text(for step: Step) -> String {
        switch step {
        case .move: return "Drag anywhere to move."
        case .strike: return "Now let go. Standing still, the Vessel strikes on its own."
        case .dodge: return "Purple shapes fill up, then strike. Step out before they're full."
        case .pulse: return "Hits and close dodges fill the lantern. When it glows, tap it."
        case .done: return ""
        }
    }

    private func show(_ next: Step) {
        step = next
        stepTime = 0
        guard next != .done else {
            Preferences.tutorialDone = true
            run(SKAction.sequence([SKAction.fadeOut(withDuration: 0.4), SKAction.removeFromParent()]))
            return
        }
        counter.text = "GUIDE  \(next.rawValue + 1) / 4"
        label.text = text(for: next)
        removeAllActions()
        alpha = 0
        run(SKAction.fadeIn(withDuration: 0.3))
    }

    private func advance() {
        AudioManager.shared.play(.ui)
        show(Step(rawValue: step.rawValue + 1) ?? .done)
    }

    /// Call once per frame with the current simulation.
    func update(dt: Double, sim: CombatSimulation) {
        guard step != .done else { return }
        stepTime += dt
        let position = sim.player.position
        if let last = lastPosition { moved += position.distance(to: last) }
        lastPosition = position

        switch step {
        case .move where moved >= TutorialGuide.moveDistance:
            advance()
        case .dodge where stepTime >= TutorialGuide.dodgeTimeout:
            advance()
        default:
            break
        }
    }

    func observe(_ event: CombatEvent) {
        switch (step, event) {
        case (.strike, .playerSlash), (.strike, .playerCast):
            advance()
        case (.dodge, .perfectDodge):
            advance()
        case (.pulse, .pulse):
            advance()
        case (_, .roomCleared):
            show(.done)
        default:
            break
        }
    }
}
