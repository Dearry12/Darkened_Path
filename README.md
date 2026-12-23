# Darkened Path

> The deeper you descend, the less you remember.

A dark fantasy action roguelite for iPhone, built with Swift and SpriteKit. You play as the Vessel, a masked figure who carries a lantern into the catacombs. Every hit fills the lantern, and when it is full you release its light as one powerful attack.

This is my first game in SpriteKit, and it is still in progress.

[![Darkened Path demo](docs/demo-preview.webp)](docs/darkened-path-demo.mp4)

**[Watch the full demo with sound (45 seconds)](docs/darkened-path-demo.mp4)**

*The demo and the screens below come from the game's own code and audio running in a simulation. They are not iPhone recordings.*

**Contents:** [How to play](#how-to-play) · [Weapons](#weapons) · [What is in the game](#what-is-in-the-game) · [Tech stack](#tech-stack) · [Try it on your iPhone](#try-it-on-your-iphone) · [Run it in the simulator](#run-it-in-the-simulator) · [How it is built](#how-it-is-built) · [Project structure](#project-structure) · [Tests](#tests) · [Troubleshooting](#troubleshooting) · [Still to do](#still-to-do) · [Credits](#credits)

![Menu, map, combat, and boss screens](docs/screens.jpg)

## How to play

| Do this | What happens |
|---|---|
| **Drag** anywhere | The Vessel moves. Moving cancels a swing. |
| **Stop** | The Vessel attacks the nearest target on its own. |
| **Leave a marked area at the last moment** | A perfect dodge fills the lantern faster. |
| **Tap the lantern** when it glows | A blast of light hits everything nearby and releases your weapon's ultimate. |

One run, called an expedition, goes like this:

1. Choose a weapon in the Armory.
2. Pick a path on the map: battle, elite, treasure, shrine, or rest.
3. Clear the room and choose one boon.
4. Beat the boss on floor six.
5. Return with your loot, or descend into the second region and risk it.

You earn Embers even when a run fails. Spend them on permanent talents in the Sanctum.

## Weapons

| Weapon | Type | Passive | Ultimate |
|---|---|---|---|
| **Oathbreaker** | Greatsword | **Momentum:** hits without moving build up to one wider, stronger swing | **Verdict of Ruin:** three waves of shockwaves tear outward |
| **Hollow Staff** | Staff | **Resonance:** every fourth cast bursts on impact | **Starfall:** ten stars fall on your enemies |
| **Grave Reaper** | Scythe | **Soul Harvest:** kills collect souls for a strike all around you | **Harvest Moon:** a vortex pulls enemies in and heals you on every kill |
| **Wraithfang** | Twin daggers | **Hemorrhage & Shadowstep:** hits cause bleeding, and stopping blinks you to a nearby enemy | **Thousand Cuts:** vanish and strike up to six enemies |

## What is in the game

| | |
|---|---|
| **Region I** | The Forgotten Catacombs: Hollowling, Gloom Caster, Cursed Sentinel, Watcher, and the boss, the Grave Warden |
| **Region II** | The Drowned Ossuary: Drowned Husk, Bone Lancer, Lamprey, and the boss, the Drowned Matriarch |
| **Map** | Six floors per region, with branching paths that change every run |
| **Builds** | 42 boons, plus six enhancements for each weapon |
| **Loot** | Four rarities, from Common to Legendary, with random bonuses |
| **Progress** | Weapon mastery, 9 permanent talents, and memory fragments that tell the story |
| **Audio** | 65 sound effects in 120 variations, and 4 music tracks |

## Tech stack

| Part | Used for |
|---|---|
| **Swift 5** | The whole game, in Swift 5 language mode |
| **SpriteKit** | Scenes, sprites, animation, and particle effects |
| **UIKit** | App life cycle and hosting the game view |
| **AVFoundation** | Music and sound effects |
| **Foundation only** | The rules in `Core`, so they can run without a screen |
| **UserDefaults** | Saved progress and settings, stored on the device |
| **XCTest and Swift Package Manager** | Automated tests from the command line |
| **Blender** | The rigged 3D hero, rendered into sprites |
| **Python** (NumPy, SciPy, Pillow, cairocffi) | Scripts that prepare art, effects, and audio |

The app has no third-party dependencies, no account, and no network code. You only need Python or Blender if you want to recreate the assets.

## Try it on your iPhone

There is no App Store or TestFlight version yet, so you build it yourself with Xcode. A free Apple Account is enough.

**You need**

- A Mac with **Xcode 27** or later
- An iPhone with **iOS 26** or later, and a cable

**Steps**

1. Clone the repository. It is a little over 100 MB because the art and audio are included.
   ```sh
   git clone https://github.com/Dearry12/Darkened_Path.git
   cd Darkened_Path
   open "Darkened Path.xcodeproj"
   ```
2. In Xcode, open **Xcode > Settings > Apple Accounts** and sign in with your Apple Account.
3. Select the **Darkened Path** project, then the **Darkened Path** target, and open **Signing & Capabilities**.
4. Turn on **Automatically manage signing** and choose your **Team**.
5. Change the **Bundle Identifier** to something of your own, for example `com.yourname.darkenedpath`. The original one belongs to my account.
6. Connect your iPhone, unlock it, and tap **Trust** if it asks.
7. On the iPhone, turn on **Settings > Privacy & Security > Developer Mode** and let it restart.
8. Choose your iPhone as the run destination in Xcode and press **Run** (`Cmd + R`).
9. The first launch may be blocked. On the iPhone, go to **Settings > General > VPN & Device Management**, tap your developer certificate, and choose **Trust**. Then open the game again.

After that you can unplug the cable and play offline.

> With a free account, the installed app stops opening after 7 days. Connect the iPhone and press **Run** again to renew it. Do not delete the app first, because that also deletes your progress.

## Run it in the simulator

1. Open `Darkened Path.xcodeproj` in Xcode.
2. Choose any iPhone simulator with iOS 26 or later.
3. Press **Run**. You do not need a team or an Apple Account for this.

Drag with the mouse to move, and click the lantern to use it.

## How it is built

The rules and the visuals are kept apart.

```mermaid
flowchart LR
    Game["<b>Game</b><br/>SpriteKit, sound, touch"] -- "input" --> Core["<b>Core</b><br/>rules, enemies, loot, saves"]
    Core -- "events" --> Game
```

Game sends touch input and time to Core. Core answers with events, such as a hit or a defeated enemy, and Game turns them into animation and sound.

- **`Darkened Path/Core`** holds every rule and imports only Foundation. It moves in fixed steps of 1/60 second and uses a seeded random generator, so the same seed always gives the same run.
- **`Darkened Path/Game`** draws what happens, plays the sound, and reads touch input.

The hero is a rigged 3D model rendered into 567 sprite frames, so the game itself stays 2D.

## Project structure

```text
Darkened Path/
├── Core/              Rules: combat, enemies, map, loot, talents
├── Game/              Scenes, HUD, effects, sound
├── Art/               Sprites and textures
├── Audio/             Music and sound effects
├── Fonts/
└── Assets.xcassets/   App icon and colors
Tests/                 Unit tests and balance bots
Tools/                 Python and Blender scripts for assets
Assets2D/, Assets3D/   Source art and the rigged hero
docs/                  Demo video, screenshots, older notes
```

## Tests

The rules can be tested without Xcode's simulator or an iPhone:

```sh
swift test
```

There are 78 tests. Some of them are bots that play full expeditions, which I use to see whether a weapon or a region is too strong or too easy.

## Troubleshooting

| Problem | Try this |
|---|---|
| "Signing requires a development team" | Choose your team in **Signing & Capabilities**. |
| "Failed to register bundle identifier" | Change the Bundle Identifier to one that nobody else uses. |
| The app is installed but will not open | Trust your certificate in **VPN & Device Management**, with the iPhone online. |
| The app worked last week but not today | The 7-day limit of a free account has passed. Press **Run** in Xcode again. |
| Xcode cannot open the project | Update to Xcode 27. The project uses its newer project file format. |

## Still to do

- Playtest the latest art and effects with other people, and check performance in busy fights on iPhone
- Give the staff its own ultimate animation
- Keep tuning the balance with feedback from real players

## Credits

Game design, direction, and playtesting by **Derry Meiraldy**. AI tools assisted with most of the Swift code, the painted art, and the audio.

Fonts: Cinzel, Cormorant Garamond, Alegreya, Alegreya SC, and Alegreya Sans, under the SIL Open Font License.

Older development notes, in Indonesian: [docs/DEVELOPMENT_NOTES.md](docs/DEVELOPMENT_NOTES.md)
