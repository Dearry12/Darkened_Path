"""Builds sound-library.json: one labelled entry per game sound.

You can't choose a sound by listening inside code review or from a chat, so
every effect carries words that describe it: category, tone, character,
intensity, the shape of its energy, the feeling it leaves, where it fits and
where it must never be used, and the volume to play it at. The vocabulary
follows the SoundWeaver labelling guide. Duration, variant count and loudness
are measured from the rendered files.

Run: python3 build_library.py <audio_dir> [output.json]
"""
import glob
import json
import os
import sys
import wave

import numpy as np

AUDIO = sys.argv[1] if len(sys.argv) > 1 else "../../Darkened Path/Audio"
OUT = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "sound-library.json")

# id: (swift case, category, tone, character, intensity, energy, feeling, best, avoid, volume, game event)
L = {
    # ---------------------------------------------------------------- interface
    "sfx_ui_tap": ("ui", "tap", "dark", "tactile", "low",
        "A dry bone tick over a small wooden knock, gone in a breath.",
        "Quiet acknowledgement that belongs to the crypt, not a phone.",
        ["secondary buttons", "list rows", "map node highlight", "weapon tabs"], ["primary actions", "rapid repeats under 50 ms"], 1.0,
        "Secondary ButtonNode press, selecting a map node"),
    "sfx_ui_confirm": ("uiConfirm", "click", "warm", "premium", "medium",
        "An iron latch catches, then a soft pair of lantern-glass notes ring out.",
        "Decisive and inviting: the lantern opens for you.",
        ["primary buttons", "DESCEND", "BEGIN EXPEDITION", "RETURN HOME"], ["secondary buttons", "repeated taps"], 1.0,
        "Primary ButtonNode press"),
    "sfx_ui_back": ("uiBack", "nav-back", "muted", "organic", "low",
        "A short falling breath of air and a low wooden knock.",
        "Stepping back without fuss.",
        ["BACK", "RETURN TO TITLE", "ghost buttons"], ["confirming", "rewards"], 1.0,
        "Ghost ButtonNode press"),
    "sfx_ui_page": ("uiPage", "tab-switch", "bright", "organic", "low",
        "A brittle parchment page turning, crackle riding a soft swish.",
        "Leafing through an old journal.",
        ["Guide pages and tabs", "Armory OVERVIEW/ENHANCEMENTS tabs"], ["buttons that change game state"], 1.0,
        "Guide next/tab, Armory tab"),
    "sfx_ui_deny": ("uiDeny", "error", "dark", "subtle", "medium",
        "A dull, damped iron thunk with a faint chain rattle, no ring.",
        "A firm 'not yet' without scolding.",
        ["unaffordable talent", "locked or disabled action"], ["success moments", "anything frequent"], 1.0,
        "Sanctum buy with too few Embers"),
    "sfx_ui_open": ("uiOpen", "modal-open", "neutral", "airy", "low",
        "Heavy cloth sweeping upward and a tiny glass tink as it settles.",
        "A cloak parting to show something.",
        ["pause menu", "Guide opened from the map or pause"], ["closing", "frequent overlays"], 1.0,
        "Pause, Guide open"),
    "sfx_ui_close": ("uiClose", "modal-close", "muted", "airy", "low",
        "The same cloth falling back down, ending on a soft low settle.",
        "The cloak closes; back to the dark.",
        ["RESUME", "closing an overlay"], ["opening", "confirming a reward"], 1.0,
        "Resume from pause"),
    "sfx_ui_toggle_on": ("uiToggleOn", "toggle", "crisp", "mechanical", "low",
        "A bright two-stage iron latch with a faint glass glint.",
        "Something engaged.",
        ["settings toggled on"], ["toggled off"], 1.0, "Pause settings ON"),
    "sfx_ui_toggle_off": ("uiToggleOff", "toggle", "muted", "mechanical", "low",
        "The latch released lower, no glint.",
        "Something disengaged.",
        ["settings toggled off"], ["toggled on"], 1.0, "Pause settings OFF"),
    # ---------------------------------------------------------------- progress
    "sfx_boon_pick": ("boonPick", "success", "warm", "impactful", "medium",
        "A flame catches with a whoomp, sparks crackle, two glass notes bloom above it.",
        "The lantern accepts a blessing.",
        ["choosing a blessing, relic or curse"], ["weapon enhancements", "routine UI"], 1.0, "Reward card: boon"),
    "sfx_enhance_pick": ("enhancePick", "unlock", "bright", "impactful", "medium",
        "One hammer blow on an anvil, a spray of sparks and a humming glass overtone.",
        "Your weapon is reforged and stronger.",
        ["choosing a weapon enhancement"], ["boons", "UI taps"], 1.0, "Reward card: enhancement"),
    "sfx_talent_buy": ("talentBuy", "achievement", "warm", "premium", "medium-high",
        "Embers pour into a brazier, catch with a deep whoomp, a low bell tolls once.",
        "A permanent gift, earned with care.",
        ["buying a Sanctum talent"], ["anything inside a run", "denied purchase"], 1.0, "Sanctum buy"),
    "sfx_loot_common": ("lootCommon", "pop", "neutral", "organic", "low",
        "A cloth pouch drops, metal clinks inside, one faint note.",
        "Something small but useful.",
        ["common weapon revealed"], ["rare or better loot"], 1.0, "Loot reveal: Common"),
    "sfx_loot_rare": ("lootRare", "success", "bright", "clean", "medium",
        "Two clear glass notes a fifth apart over a soft thud.",
        "A cool gleam: worth a look.",
        ["rare weapon revealed"], ["common loot", "legendary loot"], 1.0, "Loot reveal: Rare"),
    "sfx_loot_epic": ("lootEpic", "achievement", "warm", "premium", "medium-high",
        "A rising swell, then three bells climbing over a two-voice choir.",
        "Wonder: this one is special.",
        ["epic weapon revealed"], ["common or rare loot", "combat"], 1.0, "Loot reveal: Epic"),
    "sfx_loot_legendary": ("lootLegendary", "achievement", "warm", "impactful", "high",
        "A long rising rush, a deep boom, a four-bell peal, a full choir chord and drifting embers.",
        "Awe. The rarest find in the game.",
        ["legendary weapon revealed"], ["anything else; it must stay rare"], 1.0, "Loot reveal: Legendary"),
    "sfx_equip": ("equip", "select", "crisp", "tactile", "medium",
        "Leather creaks, a blade scrapes out of its sheath and rings.",
        "Ready in hand.",
        ["equipping a weapon", "switching weapon tab in the Armory"], ["menus without weapons"], 1.0, "Loot equip, Armory weapon tab"),
    "sfx_temper": ("temper", "unlock", "bright", "mechanical", "medium-high",
        "Three hammer strikes on an anvil, each lower, sparks, then the hiss and bubble of quenching.",
        "Patient craft paying off.",
        ["tempering a weapon"], ["fast repeated actions"], 1.0, "Armory TEMPER"),
    "sfx_map_select": ("mapSelect", "nav-forward", "dark", "organic", "low",
        "Two footsteps on stone with the lantern chain jingling.",
        "Setting off down the chosen path.",
        ["entering a map node"], ["menus outside the dungeon"], 1.0, "Map: enter room"),
    "sfx_rest": ("rest", "success", "warm", "organic", "medium",
        "A crackling hearth fades in under a low, two-voice hum.",
        "Safety, for a moment.",
        ["choosing to mend at a rest room"], ["combat"], 1.0, "Reward option: mend"),
    "sfx_descend": ("descend", "transition", "dark", "impactful", "medium-high",
        "A deep rumble and grinding stone fall away; water drips; a low bell in a flooded cave.",
        "Dread and resolve: going deeper.",
        ["choosing DESCEND after a boss"], ["returning home"], 1.0, "Descend button"),
    "sfx_embers": ("embers", "coin", "warm", "organic", "low",
        "Rising crackle of embers ending on a small high glint.",
        "Your effort was kept.",
        ["Embers earned on the result screen"], ["combat"], 1.0, "Result screen"),
    # ---------------------------------------------------------------- vessel
    "sfx_heartbeat": ("heartbeat", "warning", "dark", "organic", "low",
        "A muffled lub-dub felt more than heard, under 220 Hz.",
        "Pressure: you are close to death.",
        ["health below 30%, repeating, faster as it falls"], ["UI", "loud moments"], 0.7, "Low health loop"),
    "sfx_hurt": ("hurt", "error", "dark", "punchy", "high",
        "A heavy body blow with a short clatter of the lantern.",
        "Pain: you were hit.",
        ["player takes damage"], ["enemy damage"], 1.0, "playerHit"),
    "sfx_ward_block": ("wardBlock", "success", "bright", "clean", "medium",
        "A struck glass bowl rings out over a sharp contact.",
        "Protected.",
        ["ward absorbs a hit"], ["taking damage"], 1.0, "shieldBlocked"),
    "sfx_pulse": ("pulse", "whoosh", "warm", "impactful", "high",
        "A deep whoomp blooms into a fire roar with crackling embers.",
        "Power released.",
        ["lantern Pulse"], ["UI"], 1.0, "pulse"),
    "sfx_pulse_ready": ("pulseReady", "notification", "bright", "clean", "medium",
        "A flame ignites upward and a small chime rings.",
        "Ready.",
        ["lantern full", "kindle at a rest room"], ["frequent events"], 1.0, "Pulse ready, kindle"),
    "sfx_perfect": ("perfect", "success", "bright", "airy", "medium",
        "A fast air rush with a high glint.",
        "Precise and clean.",
        ["perfect dodge", "Second Wind"], ["damage"], 1.0, "perfectDodge"),
    "sfx_step": ("step", "tap", "neutral", "organic", "barely-there",
        "Heel on stone, grit and a cloth brush.",
        "Presence, unnoticed.",
        ["every other footstep while moving"], ["anything else"], 0.5, "Movement"),
    # ---------------------------------------------------------------- weapons
    "sfx_slash": ("slash", "whoosh", "neutral", "airy", "medium",
        "A mid blade swoosh with a faint ring.", "A clean cut.",
        ["generic blade swing (fallback)"], ["staff"], 1.0, "Fallback swing"),
    "sfx_swing_heavy": ("swingHeavy", "whoosh", "dark", "impactful", "medium",
        "A long, low wall of air pushed by a big blade, cloth moving with it.",
        "Weight and commitment.",
        ["Greatsword attack"], ["daggers", "staff"], 1.0, "Greatsword playerSlash"),
    "sfx_swing_reap": ("swingReap", "whoosh", "neutral", "airy", "medium",
        "A wide airy arc whose blade sings upward, a pendant chain ticking at the end.",
        "A reaper's sweep.",
        ["Scythe attack"], ["daggers", "staff"], 1.0, "Scythe playerSlash"),
    "sfx_swing_quick": ("swingQuick", "swipe", "bright", "airy", "low",
        "A tiny high flick of air with a glint.",
        "Speed.",
        ["Twin Daggers attack", "Thousand Cuts strikes"], ["heavy weapons"], 1.0, "Daggers playerSlash"),
    "sfx_cast": ("cast", "whoosh", "bright", "airy", "low",
        "A rising breath with sparkles, a low thrum and a crystal ring.",
        "Arcane focus.",
        ["Hollow Staff bolt"], ["blades"], 1.0, "playerCast"),
    "sfx_hit": ("hit", "pop", "neutral", "punchy", "medium",
        "A body thump with a quick bone crunch.",
        "Connection.",
        ["Daggers landing", "light blows"], ["heavy weapons"], 1.0, "enemyHit (daggers)"),
    "sfx_hit_heavy": ("hitHeavy", "pop", "dark", "punchy", "medium-high",
        "A deep thud, wet weight and a cracking of bone, with sub weight below.",
        "Crushing force.",
        ["Greatsword and Scythe landing"], ["daggers", "staff"], 1.0, "enemyHit (greatsword, scythe)"),
    "sfx_hit_arcane": ("hitArcane", "pop", "bright", "crisp", "medium",
        "A dry zap, a spray of tiny glass sparks and a light thump.",
        "Magic striking home.",
        ["Staff bolt landing"], ["blades"], 1.0, "enemyHit (staff)"),
    "sfx_crit": ("crit", "pop", "sharp", "impactful", "high",
        "A heavy hit plus a ringing clang, low boom and sparks.",
        "A devastating blow.",
        ["critical hit"], ["ordinary hits"], 1.0, "enemyHit critical"),
    "sfx_special_verdict": ("specialVerdict", "whoosh", "dark", "impactful", "high",
        "A ground-shaking boom, a ringing clang and falling debris.",
        "Judgement lands.",
        ["Greatsword Verdict", "Verdict of Ruin strike"], ["small hits"], 1.0, "weaponSpecial verdict"),
    "sfx_special_resonance": ("specialResonance", "whoosh", "warm", "impactful", "medium-high",
        "A glass harmonic swells and bursts into flame.",
        "Built-up power breaking free.",
        ["Staff Resonance Burst"], ["blades"], 1.0, "weaponSpecial resonanceBurst"),
    "sfx_special_soul": ("specialSoul", "whoosh", "dark", "organic", "medium-high",
        "A ghostly rush and a falling breathy wail over two low voices.",
        "Souls torn loose.",
        ["Scythe Soul Burst"], ["bright moments"], 1.0, "weaponSpecial soulBurst"),
    "sfx_special_crimson": ("specialCrimson", "swipe", "sharp", "punchy", "medium-high",
        "Four rapid flicks, a meaty hit and a spatter.",
        "A bloody flurry.",
        ["Daggers Crimson Burst"], ["heavy weapons"], 1.0, "weaponSpecial crimsonBurst"),
    "sfx_ult_greatsword": ("ultGreatsword", "transition", "dark", "impactful", "high",
        "A low drone and rushing air climb for a second, then a bright blade shing.",
        "Power gathering for one terrible swing.",
        ["Greatsword ultimate start"], ["other weapons"], 1.0, "ultimateStarted greatsword"),
    "sfx_ult_staff": ("ultStaff", "transition", "bright", "premium", "medium-high",
        "A high choir with a falling cascade of glass notes.",
        "The sky opens.",
        ["Staff ultimate start"], ["other weapons"], 1.0, "ultimateStarted staff"),
    "sfx_ult_scythe": ("ultScythe", "transition", "dark", "organic", "high",
        "Wind howls down through low voices while a deep bell tolls.",
        "Death itself arrives.",
        ["Scythe ultimate start"], ["other weapons"], 1.0, "ultimateStarted scythe"),
    "sfx_ult_daggers": ("ultDaggers", "transition", "sharp", "punchy", "medium-high",
        "Nine flicks accelerating into a blur over a shadowy hiss.",
        "Too fast to follow.",
        ["Daggers ultimate start"], ["other weapons"], 1.0, "ultimateStarted daggers"),
    "sfx_star_impact": ("starImpact", "pop", "bright", "impactful", "medium",
        "A falling whistle, a crystal shattering and a soft boom.",
        "A star lands.",
        ["Staff ultimate star strikes"], ["frequent hits"], 1.0, "ultimateStrike (staff)"),
    # ---------------------------------------------------------------- enemies
    "sfx_kill": ("kill", "delete", "dark", "organic", "medium",
        "A body collapses into a clatter of bones and dust.",
        "Ended.",
        ["Hollowling, Sentinel, Bone Lancer deaths"], ["spirits", "drowned enemies"], 1.0, "enemyKilled (bone)"),
    "sfx_kill_spirit": ("killSpirit", "delete", "bright", "airy", "medium",
        "A small pop, then a breathy sigh falling away with glass shimmer.",
        "A spirit released.",
        ["Gloom Caster, Watcher deaths"], ["bone or drowned enemies"], 1.0, "enemyKilled (spirit)"),
    "sfx_kill_drowned": ("killDrowned", "delete", "dark", "organic", "medium",
        "A body slumps into water: thud, splash and gurgling bubbles in a flooded cave.",
        "Returned to the deep.",
        ["Drowned Husk, Lamprey deaths"], ["Region I enemies"], 1.0, "enemyKilled (drowned)"),
    "sfx_boss_death": ("bossDeath", "achievement", "dark", "impactful", "high",
        "A dying roar sinks for seconds while the body crashes down, stone crumbles and a bell tolls.",
        "Triumph earned through dread.",
        ["Grave Warden and Drowned Matriarch deaths"], ["anything else"], 1.0, "enemyKilled (boss)"),
    "sfx_telegraph": ("telegraph", "warning", "dark", "organic", "medium",
        "Grinding stone with cracks and a rumble.",
        "Something heavy is coming.",
        ["slow, heavy telegraphs in Region I"], ["Region II"], 0.5, "hazardCreated (catacombs)"),
    "sfx_telegraph_water": ("telegraphWater", "warning", "dark", "organic", "medium",
        "Water swelling and churning over a low rumble.",
        "The tide is rising against you.",
        ["slow, heavy telegraphs in Region II"], ["Region I"], 0.5, "hazardCreated (ossuary)"),
    "sfx_enemy_shot": ("enemyShot", "whoosh", "dark", "airy", "low",
        "A hissing void bolt with a low whoof.", "Incoming.",
        ["enemy projectile in Region I"], ["Region II"], 0.7, "projectileFired (catacombs)"),
    "sfx_enemy_shot_brine": ("enemyShotBrine", "whoosh", "dark", "organic", "low",
        "A wet spit with a gurgle and a low whoof.", "Something foul flying at you.",
        ["enemy projectile in Region II"], ["Region I"], 0.7, "projectileFired (ossuary)"),
    "sfx_spawn": ("spawn", "transition", "dark", "organic", "low",
        "A swelling rumble of crumbling earth and breath.", "Something rises.",
        ["enemy appears in Region I"], ["Region II"], 0.6, "enemySpawned (catacombs)"),
    "sfx_spawn_water": ("spawnWater", "transition", "dark", "organic", "low",
        "Bubbles rise faster and break the surface with a splash.", "Something surfaces.",
        ["enemy appears in Region II"], ["Region I"], 0.6, "enemySpawned (ossuary)"),
    "sfx_boss_roar": ("bossRoar", "warning", "dark", "impactful", "high",
        "A growling, rising vocal roar in a stone hall.", "Fear.",
        ["Grave Warden intro and phase change"], ["Region II"], 1.0, "Boss intro/phase (catacombs)"),
    "sfx_matriarch_roar": ("matriarchRoar", "warning", "dark", "impactful", "high",
        "A lower, gurgling roar frothing with bubbles in a flooded cavern.", "Something vast and drowned.",
        ["Drowned Matriarch intro and phase change"], ["Region I"], 1.0, "Boss intro/phase (ossuary)"),
    "sfx_charge": ("charge", "warning", "dark", "mechanical", "medium",
        "Armour clanking faster with stomps and a scrape.", "A knight charging.",
        ["Cursed Sentinel charge"], ["Lamprey"], 1.0, "enemyChargeStarted"),
    "sfx_charge_lamprey": ("chargeLamprey", "warning", "sharp", "organic", "medium-high",
        "A rising wet screech with hiss and bubbles.", "Teeth coming fast.",
        ["Lamprey charge"], ["Sentinel"], 1.0, "enemyChargeStarted (lamprey)"),
    # ---------------------------------------------------------------- stingers
    "sfx_room_clear": ("roomClear", "success", "warm", "premium", "medium",
        "Two church bells a fifth apart.", "Relief.", ["room cleared"], ["boss rooms"], 1.0, "roomCleared"),
    "sfx_fragment": ("fragment", "notification", "warm", "premium", "medium",
        "A soft three-voice choir with a high bell.", "A memory returns.",
        ["memory fragment found"], ["combat"], 1.0, "Fragment overlay"),
    "sfx_defeat": ("defeat", "error", "dark", "organic", "medium-high",
        "Two falling cellos, wind and a bell toll.", "Loss, but not the end.",
        ["player defeated"], ["anything else"], 1.0, "playerDefeated"),
    "sfx_victory": ("victory", "achievement", "warm", "premium", "high",
        "A four-bell peal over a choir.", "Glory.", ["expedition won"], ["anything else"], 1.0, "Result: victory"),
}


def band(ms):
    if ms < 80:
        return "ultra-short (<80ms)"
    if ms < 300:
        return "short (80-300ms)"
    if ms < 1000:
        return "medium (300ms-1s)"
    return "long (>1s)"


def read(path):
    with wave.open(path) as w:
        return np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768, w.getframerate()


def measure(x, sr):
    env = np.abs(x)
    above = np.where(env > env.max() * 10 ** (-40 / 20))[0]
    audible = (above[-1] + 1) / sr if len(above) else len(x) / sr
    n = int(sr * 0.05)
    c = np.cumsum(np.concatenate([[0], x ** 2]))
    st = 20 * np.log10(np.sqrt(((c[n:] - c[:-n]) / n).max()) + 1e-9) if len(x) > n else -99
    return int(round(audible * 1000)), round(float(st), 1)


sounds = []
for name, (case, cat, tone, char, inten, energy, feeling, best, avoid, vol, event) in L.items():
    path = os.path.join(AUDIO, name + ".wav")
    if not os.path.exists(path):
        raise SystemExit(f"missing file for {name}")
    x, sr = read(path)
    ms, st = measure(x, sr)
    variants = 1 + len([p for p in glob.glob(os.path.join(AUDIO, name + "_*.wav"))
                        if p[len(os.path.join(AUDIO, name)) + 1:-4].isdigit()])
    sounds.append({
        "id": name.replace("sfx_", "").replace("_", "-"),
        "swiftCase": f"Sound.{case}",
        "file": f"Darkened Path/Audio/{name}.wav",
        "format": "wav",
        "variants": variants,
        "category": cat, "tone": tone, "character": char,
        "durationMs": ms, "durationBand": band(ms),
        "intensity": inten, "energy": energy, "feeling": feeling,
        "bestContexts": best, "avoidContexts": avoid,
        "recommendedVolume": vol,
        "peakLoudnessDb": st,
        "gameEvent": event,
        "source": "Darkened Path foley.py (pre-rendered offline, physical modelling)",
        "license": "Original work, part of Darkened Path",
    })

doc = {
    "manifestVersion": "1.0.0",
    "description": "Darkened Path sound library. Every effect is a real, pre-rendered WAV built offline by "
                   "Tools/Audio/foley.py and levelled by loudness (peakLoudnessDb = loudest 50 ms, dB RMS). "
                   "Choose sounds from these labels; keep them accurate when a sound changes.",
    "labelingGuide": {
        "vocabularies": {
            "tone": ["soft", "sharp", "warm", "bright", "dark", "neutral", "crisp", "muted"],
            "character": ["subtle", "impactful", "clean", "premium", "minimal", "playful", "mechanical",
                          "organic", "digital", "tactile", "airy", "punchy"],
            "intensity": ["barely-there", "low", "medium", "medium-high", "high"],
        },
        "palette": "Bone, iron, wood, parchment, lantern glass, fire and stone in Region I; water, brine and "
                   "a flooded-cave reverb in Region II. No digital blips.",
        "rules": [
            "Frequent events (steps, taps, hits) stay short and low; high intensity is for rare moments.",
            "Pairs stay symmetric: open/close, toggle on/off, confirm/back.",
            "Region II swaps stone for water versions of telegraph, projectile, spawn and boss roar.",
            "Loot reveals must escalate with rarity and the legendary peal must stay exclusive.",
        ],
    },
    "sounds": sounds,
}
with open(OUT, "w") as f:
    json.dump(doc, f, indent=2, ensure_ascii=False)
print(f"{len(sounds)} sounds labelled -> {OUT}")
