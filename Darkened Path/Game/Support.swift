//
//  Support.swift
//  Darkened Path — presentation helpers (palette, fonts, shapes, buttons)
//

import Foundation
import SpriteKit
import UIKit

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        let r = CGFloat((hex >> 16) & 0xFF) / 255
        let g = CGFloat((hex >> 8) & 0xFF) / 255
        let b = CGFloat(hex & 0xFF) / 255
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }
}

/// GDD §13.2 palette, plus a few supporting tones for readability.
enum Palette {
    static let obsidian = UIColor(hex: 0x171923)
    static let slate = UIColor(hex: 0x343746)
    static let void = UIColor(hex: 0x7651A8)
    static let emberlight = UIColor(hex: 0x42D6CF)
    static let relic = UIColor(hex: 0xE7A94B)

    /// Brighter Void for telegraph outlines, so threats pop on the dark floor.
    static let voidBright = UIColor(hex: 0xB78BF2)
    static let floor = UIColor(hex: 0x272936)
    static let floorLine = UIColor(hex: 0x30334A)
    static let panel = UIColor(hex: 0x1D1F2B)
    static let bone = UIColor(hex: 0xE2DDD0)
    static let mist = UIColor(hex: 0x9896B0)
    static let blood = UIColor(hex: 0xC8475A)

    static func color(for category: UpgradeCategory) -> UIColor {
        switch category {
        case .blessing: return emberlight
        case .curse: return voidBright
        case .relic: return relic
        case .enhancement: return bone
        }
    }
}

/// Type system (all OFL, bundled in Fonts/):
/// - logo: Cinzel, only for the game's name.
/// - title: Alegreya SC ExtraBold — headings, buttons, labels. Small caps stay
///   legible at small sizes and keep the inscriptional, old-book feel.
/// - display: Alegreya SC Bold — secondary headings and values.
/// - body / bold / heavy: Alegreya Sans — descriptions, numbers, damage text.
/// - serifItalic: Alegreya Italic — flavour text and lore.
enum Fonts {
    static let logo = FontRegistry.resolve("CinzelDP-Bold", fallback: "Georgia-Bold")
    static let title = FontRegistry.resolve("AlegreyaSC-ExtraBold", fallback: "Georgia-Bold")
    static let display = FontRegistry.resolve("AlegreyaSC-Bold", fallback: "Georgia")
    static let serif = "Georgia"
    static let serifItalic = FontRegistry.resolve("AlegreyaDP-MediumItalic", fallback: "Georgia-Italic")
    static let body = FontRegistry.resolve("AlegreyaSans-Medium", fallback: "AvenirNext-Medium")
    static let bold = FontRegistry.resolve("AlegreyaSans-Bold", fallback: "AvenirNext-DemiBold")
    static let heavy = FontRegistry.resolve("AlegreyaSans-ExtraBold", fallback: "AvenirNext-Bold")
}

extension Vec2 {
    var point: CGPoint { CGPoint(x: CGFloat(x), y: CGFloat(y)) }
}

extension CGPoint {
    var vec2: Vec2 { Vec2(Double(x), Double(y)) }
    var length: CGFloat { hypot(x, y) }

    static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: CGPoint, s: CGFloat) -> CGPoint { CGPoint(x: a.x * s, y: a.y * s) }
}

enum Labels {
    static func make(_ text: String,
                     font: String = Fonts.body,
                     size: CGFloat,
                     color: UIColor,
                     h: SKLabelHorizontalAlignmentMode = .center,
                     v: SKLabelVerticalAlignmentMode = .center) -> SKLabelNode {
        let label = SKLabelNode(fontNamed: font)
        label.text = text
        // Alegreya runs a touch small next to system fonts; nudge body copy up for legibility.
        label.fontSize = (font == Fonts.body || font == Fonts.serifItalic) && font.hasPrefix("Alegreya") ? size * 1.08 : size
        label.fontColor = color
        label.horizontalAlignmentMode = h
        label.verticalAlignmentMode = v
        return label
    }
}

enum Shapes {
    static func circle(_ radius: CGFloat, fill: UIColor, stroke: UIColor = .clear, lineWidth: CGFloat = 0) -> SKShapeNode {
        let node = SKShapeNode(circleOfRadius: radius)
        node.fillColor = fill
        node.strokeColor = stroke
        node.lineWidth = lineWidth
        return node
    }

    static func node(_ path: CGPath, fill: UIColor, stroke: UIColor = .clear, lineWidth: CGFloat = 0) -> SKShapeNode {
        let node = SKShapeNode(path: path)
        node.fillColor = fill
        node.strokeColor = stroke
        node.lineWidth = lineWidth
        return node
    }

    /// Cone pointing along +x, apex at the origin.
    static func sectorPath(radius: CGFloat, halfAngle: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: .zero)
        path.addArc(center: .zero, radius: radius, startAngle: -halfAngle, endAngle: halfAngle, clockwise: false)
        path.closeSubpath()
        return path
    }

    /// Rectangle starting at the origin and extending along +x.
    static func rectPath(length: CGFloat, halfWidth: CGFloat) -> CGPath {
        CGPath(rect: CGRect(x: 0, y: -halfWidth, width: length, height: halfWidth * 2), transform: nil)
    }

    static func circlePath(radius: CGFloat) -> CGPath {
        CGPath(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2), transform: nil)
    }

    static func roundedRect(size: CGSize, radius: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height),
               cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    static func dashedCircle(radius: CGFloat, dash: CGFloat, gap: CGFloat) -> CGPath {
        circlePath(radius: radius).copy(dashingWithPhase: 0, lengths: [dash, gap])
    }

    static func diamond(size: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: size))
        path.addLine(to: CGPoint(x: size, y: 0))
        path.addLine(to: CGPoint(x: 0, y: -size))
        path.addLine(to: CGPoint(x: -size, y: 0))
        path.closeSubpath()
        return path
    }
}

/// Ornamental button with three levels of emphasis. Hit testing is done by the owning scene.
/// - primary (`emphasize()`): filled, glowing and breathing — the one thing to do next.
/// - secondary (default): an outlined frame.
/// - ghost: text only, for quiet actions such as Back.
final class ButtonNode: SKNode {
    enum Style {
        case primary
        case secondary
        case ghost
    }

    let size: CGSize
    private let accent: UIColor
    private let frameSprite: SKSpriteNode
    private let fill: SKShapeNode
    private let glow: SKSpriteNode
    private let label: SKLabelNode
    private let content = SKNode()
    private var badge: SKNode?
    private var shimmer: SKSpriteNode?
    private(set) var style: Style

    private var subtitleLabel: SKLabelNode?

    init(title: String, size: CGSize, accent: UIColor, style: Style = .secondary, subtitle: String? = nil) {
        self.size = size
        self.accent = accent
        self.style = style
        frameSprite = Art.button(size: size, tint: accent)
        fill = SKShapeNode(rect: CGRect(x: -size.width / 2 + 5, y: -size.height / 2 + 5,
                                        width: size.width - 10, height: size.height - 10), cornerRadius: 6)
        glow = Art.glow(radius: size.width * 0.6, color: accent, alpha: 0.1)
        glow.yScale = size.height / size.width * 1.6
        label = Labels.make(title, font: Fonts.title, size: size.height > 50 ? 18 : (size.height > 40 ? 15 : 13), color: accent)
        super.init()
        addChild(content)
        content.addChild(glow)
        fill.strokeColor = .clear
        content.addChild(fill)
        content.addChild(frameSprite)
        content.addChild(label)
        if let subtitle = subtitle {
            label.position = CGPoint(x: 0, y: 6)
            let sub = Labels.make(subtitle, font: Fonts.bold, size: 10.5, color: Palette.mist)
            sub.position = CGPoint(x: 0, y: -10)
            content.addChild(sub)
            subtitleLabel = sub
        }
        apply(style)
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func apply(_ style: Style) {
        self.style = style
        switch style {
        case .primary:
            fill.fillColor = accent.withAlphaComponent(0.22)
            frameSprite.alpha = 1
            label.fontColor = UIColor(hex: 0xF4EFE4)
            glow.alpha = 0.22
        case .secondary:
            fill.fillColor = UIColor.black.withAlphaComponent(0.35)
            frameSprite.alpha = 0.85
            label.fontColor = accent
            glow.alpha = 0.06
        case .ghost:
            fill.fillColor = .clear
            frameSprite.alpha = 0
            label.fontColor = accent.withAlphaComponent(0.85)
            glow.alpha = 0
        }
    }

    /// `point` is in the button's parent coordinate space.
    func hitTest(_ point: CGPoint) -> Bool {
        guard !isHidden, alpha > 0.05 else { return false }
        let rect = CGRect(x: position.x - size.width / 2, y: position.y - size.height / 2,
                          width: size.width, height: size.height)
        return rect.insetBy(dx: -6, dy: -6).contains(point)
    }

    func setTitle(_ title: String) {
        label.text = title
    }

    /// Makes this the primary call to action: filled, breathing glow, a light sweep now and then.
    func emphasize() {
        apply(.primary)
        let pulse = SKAction.sequence([SKAction.fadeAlpha(to: 0.38, duration: 1.1),
                                       SKAction.fadeAlpha(to: 0.16, duration: 1.1)])
        pulse.timingMode = .easeInEaseOut
        glow.run(SKAction.repeatForever(pulse))
        guard shimmer == nil else { return }
        let crop = SKCropNode()
        let mask = SKSpriteNode(color: .white, size: CGSize(width: size.width - 10, height: size.height - 10))
        crop.maskNode = mask
        let band = Art.glow(radius: size.height * 0.9, color: .white, alpha: 0.18)
        band.xScale = 0.35
        band.position = CGPoint(x: -size.width, y: 0)
        crop.addChild(band)
        content.insertChild(crop, at: 2)
        shimmer = band
        let sweep = SKAction.sequence([SKAction.moveTo(x: -size.width * 0.8, duration: 0),
                                       SKAction.wait(forDuration: 2.6),
                                       SKAction.moveTo(x: size.width * 0.8, duration: 0.7)])
        band.run(SKAction.repeatForever(sweep))
    }

    func setStyle(_ style: Style) {
        if style == .primary { emphasize() } else { apply(style) }
    }

    /// A small glowing dot in the corner: "something new here".
    func setBadge(_ visible: Bool, color: UIColor = Palette.emberlight) {
        badge?.removeFromParent()
        badge = nil
        guard visible else { return }
        let dot = SKNode()
        dot.position = CGPoint(x: size.width / 2 - 10, y: size.height / 2 - 8)
        dot.addChild(Art.glow(radius: 10, color: color, alpha: 0.8))
        dot.addChild(Shapes.circle(4, fill: color, stroke: .white, lineWidth: 1))
        dot.run(SKAction.repeatForever(SKAction.sequence([SKAction.scale(to: 1.25, duration: 0.6),
                                                          SKAction.scale(to: 1, duration: 0.6)])))
        content.addChild(dot)
        badge = dot
    }

    /// Press bounce, haptic and sound. By default the sound follows the
    /// button's importance: primary confirms, secondary taps, ghost steps back.
    func pressFeedback(_ sound: Sound? = nil) {
        AudioManager.shared.play(sound ?? (style == .primary ? .uiConfirm : (style == .ghost ? .uiBack : .ui)))
        if Preferences.hapticsEnabled { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        glow.alpha = 0.6
        content.removeAction(forKey: "press")
        let press = SKAction.sequence([SKAction.scale(to: 0.94, duration: 0.05),
                                       SKAction.scale(to: 1.03, duration: 0.09),
                                       SKAction.scale(to: 1, duration: 0.08)])
        content.run(press, withKey: "press")
    }
}

/// Floating joystick that appears where the finger lands (GDD §4.3: no
/// permanent joystick, the arena stays clear).
final class JoystickNode: SKNode {
    private let ring: SKShapeNode
    private let knob: SKShapeNode

    override init() {
        ring = Shapes.circle(46, fill: UIColor.white.withAlphaComponent(0.04),
                             stroke: UIColor.white.withAlphaComponent(0.16), lineWidth: 1.5)
        knob = Shapes.circle(17, fill: UIColor.white.withAlphaComponent(0.18),
                             stroke: UIColor.white.withAlphaComponent(0.3), lineWidth: 1)
        super.init()
        addChild(ring)
        addChild(knob)
        alpha = 0
        zPosition = 90
    }

    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func show(at point: CGPoint) {
        removeAllActions()
        position = point
        knob.position = .zero
        alpha = 1
    }

    func update(origin: CGPoint, knobOffset: CGPoint) {
        position = origin
        knob.position = knobOffset
    }

    func hide() {
        removeAllActions()
        run(SKAction.fadeOut(withDuration: 0.12))
    }
}

/// Small badge icon for a weapon (HUD, prepare screen).
enum WeaponGlyph {
    /// The weapon's shaded sprite, laid diagonally to fit a round medallion.
    static func make(_ weapon: WeaponDef, size: CGFloat = 34) -> SKNode {
        let node = SKNode()
        let texture = Art.texture(PlayerNode.weaponTexture(weapon.kind))
        let sprite = SKSpriteNode(texture: texture)
        let aspect = texture.size().height / max(1, texture.size().width)
        sprite.size = CGSize(width: size, height: size * aspect)
        sprite.zRotation = CGFloat.pi / 4
        node.addChild(sprite)
        return node
    }
}

extension Rarity {
    var color: UIColor {
        switch self {
        case .common: return UIColor(hex: 0xB9B5AA)
        case .rare: return UIColor(hex: 0x5AA8F0)
        case .epic: return UIColor(hex: 0xB77CF2)
        case .legendary: return UIColor(hex: 0xF2B544)
        }
    }
}

extension WeaponDef {
    /// How many pips the HUD shows for the weapon's passive.
    var passivePipCount: Int {
        switch kind {
        case .greatsword: return Tuning.Passives.momentumMax
        case .staff: return Tuning.Passives.resonanceEvery - 1
        case .scythe: return Tuning.Passives.soulMax
        case .daggers: return 1
        }
    }
}

extension Region {
    /// Signature colour of the region (boss bar, banners, map).
    var accent: UIColor {
        switch self {
        case .catacombs: return Palette.voidBright
        case .ossuary: return UIColor(hex: 0x5FD8C8)
        }
    }

    var numeral: String { Roman.numeral(index + 1) }
    var floorTexture: String { self == .catacombs ? "arena_floor" : "arena_floor_ossuary" }
    var explorationMusic: MusicTrack { self == .catacombs ? .catacombs : .ossuary }
    var bossMusic: MusicTrack { self == .catacombs ? .boss : .matriarch }
}
