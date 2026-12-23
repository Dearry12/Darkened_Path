//
//  VesselSheet.swift
//  Darkened Path — frame animation for the Vessel.
//
//  The Vessel is a rigged 3D model rendered to sprite frames, one sheet per
//  weapon, so the weapon is already in its hands. Each sheet in Art/ is a
//  trimmed PNG plus a JSON that says where every frame sits in the sheet and
//  where the feet, lantern and weapon tip are. Tools/Art/vessel3d rebuilds them.
//

import CoreGraphics
import Foundation
import SpriteKit

enum VesselClip: String {
    case idle, run, attack, ultimate, hit, death
}

struct VesselFrame {
    let texture: SKTexture
    /// All in sheet pixels, y up, measured from the point between the feet.
    let origin: CGPoint
    let size: CGSize
    let lantern: CGPoint
    let weaponTip: CGPoint

    /// Puts the feet at the sprite's position, whatever the frame was trimmed to.
    var anchorPoint: CGPoint {
        CGPoint(x: -origin.x / max(1, size.width), y: -origin.y / max(1, size.height))
    }
}

struct VesselAnimation {
    let frames: [VesselFrame]
    let fps: Double
    let loops: Bool
    /// The frame where the blow lands.
    let impact: Int

    /// Frame for a time in seconds at the clip's own speed.
    func frame(at time: Double) -> VesselFrame {
        let index = Int(max(0, time) * fps)
        return frames[loops ? index % frames.count : min(index, frames.count - 1)]
    }

    /// Frame for progress 0...1 between two frame indices.
    func frame(from start: Int, to end: Int, progress: Double) -> VesselFrame {
        let t = max(0, min(1, progress))
        let index = start + Int((Double(end - start) * t).rounded(.down))
        return frames[max(0, min(index, frames.count - 1))]
    }
}

final class VesselSheet {
    /// Standing height of the figure in sheet pixels.
    let bodyHeight: CGFloat
    private let clips: [String: VesselAnimation]

    private static var cache: [String: VesselSheet] = [:]

    static func armed(_ kind: WeaponKind) -> VesselSheet { named("vessel_\(kind.rawValue)") }
    static func unarmed() -> VesselSheet { named("vessel_unarmed") }

    private static func named(_ name: String) -> VesselSheet {
        if let cached = cache[name] { return cached }
        let sheet = VesselSheet(name)
        // Sheets are large: keep only the one in use and the menu's.
        cache = cache.filter { $0.key == "vessel_unarmed" }
        cache[name] = sheet
        return sheet
    }

    subscript(_ clip: VesselClip) -> VesselAnimation {
        clips[clip.rawValue] ?? clips[VesselClip.idle.rawValue]!
    }

    func has(_ clip: VesselClip) -> Bool { clips[clip.rawValue] != nil }

    // MARK: Loading

    private struct File: Decodable {
        struct Clip: Decodable {
            let fps: Double
            let loop: Bool
            let impact: Int?
            let frames: [Frame]
        }
        struct Frame: Decodable {
            let r: [CGFloat]  // x, y, width, height in the sheet, from the top left
            let o: [CGFloat]  // lower-left corner relative to the feet
            let l: [CGFloat]  // lantern
            let t: [CGFloat]  // weapon tip
        }
        let width: CGFloat
        let height: CGFloat
        let bodyHeight: CGFloat
        let clips: [String: Clip]
    }

    private init(_ name: String) {
        let url = Bundle.main.url(forResource: name, withExtension: "json")
            ?? Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Art")
        guard let url = url, let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data),
              file.clips[VesselClip.idle.rawValue]?.frames.isEmpty == false else {
            // Without the sheet the Vessel falls back to its single painted image.
            let texture = Art.texture("char_vessel")
            let size = texture.size()
            let still = VesselFrame(texture: texture, origin: CGPoint(x: -size.width / 2, y: -size.height * 0.07),
                                    size: size, lantern: CGPoint(x: 0, y: size.height * 0.35),
                                    weaponTip: CGPoint(x: size.width / 2, y: size.height / 2))
            bodyHeight = max(1, size.height)
            clips = [VesselClip.idle.rawValue: VesselAnimation(frames: [still], fps: 1, loops: true, impact: 0)]
            return
        }
        let sheet = Art.sheet(name)
        bodyHeight = file.bodyHeight
        clips = file.clips.filter { !$0.value.frames.isEmpty }.mapValues { clip in
            let frames = clip.frames.map { f -> VesselFrame in
                let rect = CGRect(x: f.r[0] / file.width, y: 1 - (f.r[1] + f.r[3]) / file.height,
                                  width: f.r[2] / file.width, height: f.r[3] / file.height)
                return VesselFrame(texture: SKTexture(rect: rect, in: sheet),
                                   origin: CGPoint(x: f.o[0], y: f.o[1]),
                                   size: CGSize(width: f.r[2], height: f.r[3]),
                                   lantern: CGPoint(x: f.l[0], y: f.l[1]),
                                   weaponTip: CGPoint(x: f.t[0], y: f.t[1]))
            }
            return VesselAnimation(frames: frames, fps: clip.fps, loops: clip.loop, impact: clip.impact ?? 0)
        }
        sheet.preload {}
    }
}
