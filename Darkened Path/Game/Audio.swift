//
//  Audio.swift
//  Darkened Path — sound effects, music and player settings (GDD §14)
//
//  All audio is pre-rendered offline (see Tools/Audio/foley.py and music.py)
//  and levelled by loudness; sound-library.json labels every effect. Effects are preloaded into memory and played through a small
//  pool of AVAudioPlayerNodes, each behind a varispeed unit: repeated sounds
//  pick a random variant (name, name_2, name_3...) and a slightly different
//  pitch, so nothing sounds machine-identical twice. Music is a seamless ALAC
//  loop played with AVAudioPlayer.
//

import AVFoundation
import Foundation
import UIKit

/// Player-facing settings, stored in UserDefaults.
enum Preferences {
    private static let defaults = UserDefaults.standard

    private static func flag(_ key: String, default value: Bool) -> Bool {
        defaults.object(forKey: key) as? Bool ?? value
    }

    static var soundEnabled: Bool {
        get { flag("settings.sound", default: true) }
        set { defaults.set(newValue, forKey: "settings.sound") }
    }

    static var musicEnabled: Bool {
        get { flag("settings.music", default: true) }
        set { defaults.set(newValue, forKey: "settings.music") }
    }

    static var hapticsEnabled: Bool {
        get { flag("settings.haptics", default: true) }
        set { defaults.set(newValue, forKey: "settings.haptics") }
    }

    /// Shows the Vessel's attack reach around it in combat.
    static var rangeIndicator: Bool {
        get { flag("settings.range", default: true) }
        set { defaults.set(newValue, forKey: "settings.range") }
    }

    static var tutorialDone: Bool {
        get { flag("tutorial.done", default: false) }
        set { defaults.set(newValue, forKey: "tutorial.done") }
    }
}

/// Every effect in the game. The labels behind each one (category, tone,
/// character, intensity, feeling, where it fits and where it must not be
/// used) live in Tools/Audio/sound-library.json; pick from there.
enum Sound: String, CaseIterable {
    // Weapons
    case slash = "sfx_slash"
    case swingHeavy = "sfx_swing_heavy"
    case swingReap = "sfx_swing_reap"
    case swingQuick = "sfx_swing_quick"
    case cast = "sfx_cast"
    case hit = "sfx_hit"
    case hitHeavy = "sfx_hit_heavy"
    case hitArcane = "sfx_hit_arcane"
    case crit = "sfx_crit"
    case specialVerdict = "sfx_special_verdict"
    case specialResonance = "sfx_special_resonance"
    case specialSoul = "sfx_special_soul"
    case specialCrimson = "sfx_special_crimson"
    case ultGreatsword = "sfx_ult_greatsword"
    case ultStaff = "sfx_ult_staff"
    case ultScythe = "sfx_ult_scythe"
    case ultDaggers = "sfx_ult_daggers"
    case starImpact = "sfx_star_impact"
    // The Vessel and the lantern
    case hurt = "sfx_hurt"
    case wardBlock = "sfx_ward_block"
    case pulse = "sfx_pulse"
    case pulseReady = "sfx_pulse_ready"
    case perfect = "sfx_perfect"
    case step = "sfx_step"
    case heartbeat = "sfx_heartbeat"
    // Enemies
    case kill = "sfx_kill"
    case killSpirit = "sfx_kill_spirit"
    case killDrowned = "sfx_kill_drowned"
    case bossDeath = "sfx_boss_death"
    case telegraph = "sfx_telegraph"
    case telegraphWater = "sfx_telegraph_water"
    case enemyShot = "sfx_enemy_shot"
    case enemyShotBrine = "sfx_enemy_shot_brine"
    case spawn = "sfx_spawn"
    case spawnWater = "sfx_spawn_water"
    case bossRoar = "sfx_boss_roar"
    case matriarchRoar = "sfx_matriarch_roar"
    case charge = "sfx_charge"
    case chargeLamprey = "sfx_charge_lamprey"
    // Interface
    case ui = "sfx_ui_tap"
    case uiConfirm = "sfx_ui_confirm"
    case uiBack = "sfx_ui_back"
    case uiPage = "sfx_ui_page"
    case uiDeny = "sfx_ui_deny"
    case uiOpen = "sfx_ui_open"
    case uiClose = "sfx_ui_close"
    case uiToggleOn = "sfx_ui_toggle_on"
    case uiToggleOff = "sfx_ui_toggle_off"
    // Progress and rewards
    case boonPick = "sfx_boon_pick"
    case enhancePick = "sfx_enhance_pick"
    case talentBuy = "sfx_talent_buy"
    case lootCommon = "sfx_loot_common"
    case lootRare = "sfx_loot_rare"
    case lootEpic = "sfx_loot_epic"
    case lootLegendary = "sfx_loot_legendary"
    case equip = "sfx_equip"
    case temper = "sfx_temper"
    case mapSelect = "sfx_map_select"
    case rest = "sfx_rest"
    case descend = "sfx_descend"
    case embers = "sfx_embers"
    // Stingers
    case roomClear = "sfx_room_clear"
    case fragment = "sfx_fragment"
    case defeat = "sfx_defeat"
    case victory = "sfx_victory"

    /// How far the playback pitch may wander, as a fraction (0.05 = ±5%).
    var pitchJitter: Float {
        switch self {
        case .hit, .hitHeavy, .hitArcane, .slash, .swingHeavy, .swingReap, .swingQuick, .kill, .killSpirit,
             .killDrowned, .step, .cast, .enemyShot, .enemyShotBrine, .spawn, .spawnWater, .starImpact:
            return 0.07
        case .crit, .hurt, .wardBlock, .perfect, .telegraph, .telegraphWater, .charge, .chargeLamprey,
             .ui, .uiBack, .uiPage, .uiDeny, .mapSelect, .equip:
            return 0.04
        default:
            return 0
        }
    }

    /// Repeats closer together than this are dropped, so a crowd of enemies
    /// doesn't turn into noise.
    var minInterval: TimeInterval {
        switch self {
        case .hit, .hitHeavy, .hitArcane, .kill, .killSpirit, .killDrowned: return 0.05
        case .step: return 0.12
        case .telegraph, .telegraphWater, .spawn, .spawnWater, .enemyShot, .enemyShotBrine: return 0.12
        case .perfect, .wardBlock, .starImpact: return 0.08
        case .heartbeat: return 0.4
        default: return 0.03
        }
    }

    /// Mix level. The files are already levelled by loudness (foley.py), so
    /// most effects play at 1; background cues sit lower on purpose.
    var volume: Float {
        switch self {
        case .telegraph, .telegraphWater, .step: return 0.5
        case .spawn, .spawnWater: return 0.6
        case .enemyShot, .enemyShotBrine, .heartbeat: return 0.7
        default: return 1
        }
    }

    /// Big moments push the music down for a moment so they land.
    var ducksMusic: TimeInterval {
        switch self {
        case .ultGreatsword, .ultStaff, .ultScythe, .ultDaggers: return 1.4
        case .bossDeath, .lootLegendary: return 2.5
        case .bossRoar, .matriarchRoar, .descend: return 1.6
        case .lootEpic, .talentBuy: return 1.2
        default: return 0
        }
    }
}

enum MusicTrack: String {
    case catacombs = "music_catacombs"
    case boss = "music_boss"
    case ossuary = "music_ossuary"
    case matriarch = "music_matriarch"
}

final class AudioManager {
    static let shared = AudioManager()

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var varispeeds: [AVAudioUnitVarispeed] = []
    private var buffers: [Sound: [AVAudioPCMBuffer]] = [:]
    private var lastVariant: [Sound: Int] = [:]
    private var lastPlayed: [Sound: TimeInterval] = [:]
    private var nextPlayer = 0
    private var music: AVAudioPlayer?
    private var currentTrack: MusicTrack?
    private var started = false
    /// True while the app is in the background or audio is interrupted (a call, Siri).
    private var suspended = false
    private var observers: [NSObjectProtocol] = []

    private static let voices = 10
    private static let musicVolume: Float = 0.5

    /// Files live in "Audio/"; depending on how Xcode copies the synchronized
    /// folder they end up at the bundle root or in a subfolder, so try both.
    private static func resource(_ name: String, _ ext: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: ext)
            ?? Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Audio")
    }

    /// Loads every effect and starts the engine. Safe to call more than once.
    func start() {
        guard !started else { return }
        started = true
        // Ambient: respects the silent switch and mixes with the player's own music.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)

        var format: AVAudioFormat?
        for sound in Sound.allCases {
            // Variants: sfx_hit.wav, sfx_hit_2.wav, sfx_hit_3.wav ...
            var loaded: [AVAudioPCMBuffer] = []
            for index in 1...8 {
                let name = index == 1 ? sound.rawValue : "\(sound.rawValue)_\(index)"
                guard let url = AudioManager.resource(name, "wav") else { break }
                guard let file = try? AVAudioFile(forReading: url),
                      let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                    frameCapacity: AVAudioFrameCount(file.length)),
                      (try? file.read(into: buffer)) != nil else { continue }
                if format == nil { format = file.processingFormat }
                // Every voice shares one format; skip a file that doesn't match.
                if let format = format, file.processingFormat != format { continue }
                loaded.append(buffer)
            }
            if !loaded.isEmpty { buffers[sound] = loaded }
        }
        guard let effectFormat = format else { return }
        for _ in 0..<AudioManager.voices {
            let player = AVAudioPlayerNode()
            let varispeed = AVAudioUnitVarispeed()
            engine.attach(player)
            engine.attach(varispeed)
            engine.connect(player, to: varispeed, format: effectFormat)
            engine.connect(varispeed, to: engine.mainMixerNode, format: effectFormat)
            players.append(player)
            varispeeds.append(varispeed)
        }
        observeLifecycle()
        ensureRunning()
    }

    /// Leaving the game (home, app switcher, lock, a call) silences everything;
    /// coming back brings the music back where it was.
    private func observeLifecycle() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil,
                                            queue: .main) { [weak self] _ in self?.suspend() })
        observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil,
                                            queue: .main) { [weak self] _ in self?.suspend() })
        observers.append(center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil,
                                            queue: .main) { [weak self] _ in self?.resume() })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil,
                                            queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if raw == AVAudioSession.InterruptionType.began.rawValue {
                self?.suspend()
            } else if UIApplication.shared.applicationState == .active {
                self?.resume()
            }
        })
        // A route change (headphones out, Bluetooth) stops the engine; restart it.
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine,
                                            queue: .main) { [weak self] _ in
            guard let self = self, !self.suspended else { return }
            self.ensureRunning()
        })
    }

    func suspend() {
        guard started, !suspended else { return }
        suspended = true
        stopEffects()
        engine.pause()
        music?.pause()
    }

    func resume() {
        guard suspended else { return }
        suspended = false
        try? AVAudioSession.sharedInstance().setActive(true)
        ensureRunning()
        guard Preferences.musicEnabled else { return }
        if let music = music {
            music.volume = AudioManager.musicVolume
            _ = music.play()
        } else if let track = currentTrack {
            // The scene changed while we were away: start its track now.
            currentTrack = nil
            playMusic(track)
        }
    }

    /// Cuts every effect that is still ringing (long tails of a boss death,
    /// a rest, an ultimate) without touching the music.
    func stopEffects() {
        for player in players { player.stop() }
        if engine.isRunning { for player in players { player.play() } }
    }

    @discardableResult
    private func ensureRunning() -> Bool {
        if engine.isRunning { return true }
        do {
            try engine.start()
            for player in players { player.play() }
            return true
        } catch {
            return false
        }
    }

    func play(_ sound: Sound, volume: Float = 1) {
        guard Preferences.soundEnabled, !suspended, !players.isEmpty, let variants = buffers[sound], !variants.isEmpty else { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let last = lastPlayed[sound], now - last < sound.minInterval { return }
        lastPlayed[sound] = now
        guard ensureRunning() else { return }

        // A different variant from last time, when there is more than one.
        var index = Int.random(in: 0..<variants.count)
        if variants.count > 1, index == lastVariant[sound] { index = (index + 1) % variants.count }
        lastVariant[sound] = index
        let buffer = variants[index]

        let voice = nextPlayer
        let player = players[voice]
        nextPlayer = (nextPlayer + 1) % players.count
        let jitter = sound.pitchJitter
        varispeeds[voice].rate = jitter > 0 ? Float.random(in: (1 - jitter)...(1 + jitter)) : 1
        player.volume = sound.volume * volume * (jitter > 0 ? Float.random(in: 0.85...1) : 1)
        player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !player.isPlaying { player.play() }
        if sound.ducksMusic > 0 { duckMusic(for: sound.ducksMusic) }
    }

    private var duckToken = 0

    /// Lowers the music under a big moment, then brings it back.
    func duckMusic(for duration: TimeInterval) {
        guard let music = music else { return }
        duckToken += 1
        let token = duckToken
        music.setVolume(AudioManager.musicVolume * 0.35, fadeDuration: 0.08)
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self = self, token == self.duckToken, let music = self.music else { return }
            music.setVolume(AudioManager.musicVolume, fadeDuration: 0.9)
        }
    }

    /// Cross-fades to `track`; nil fades the music out.
    func playMusic(_ track: MusicTrack?) {
        if track == currentTrack, music?.isPlaying == true { return }
        currentTrack = track
        fadeOut(music)
        music = nil
        guard let track = track, Preferences.musicEnabled, !suspended,
              let url = AudioManager.resource(track.rawValue, "caf"),
              let player = try? AVAudioPlayer(contentsOf: url) else { return }
        player.numberOfLoops = -1
        player.volume = 0
        _ = player.prepareToPlay()
        _ = player.play()
        player.setVolume(AudioManager.musicVolume, fadeDuration: 1.5)
        music = player
    }

    /// Re-applies the music setting after it is toggled.
    func refreshMusic() {
        if Preferences.musicEnabled {
            let track = currentTrack ?? .catacombs
            currentTrack = nil
            playMusic(track)
        } else {
            fadeOut(music)
            music = nil
        }
    }

    private func fadeOut(_ player: AVAudioPlayer?) {
        guard let player = player else { return }
        player.setVolume(0, fadeDuration: 0.8)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            player.stop()
        }
    }
}
