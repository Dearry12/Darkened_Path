# Darkened Path

> The deeper you descend, the less you remember.

A dark fantasy action roguelite for iPhone, built with Swift and SpriteKit. You play as the Vessel, a masked figure who carries a lantern into the catacombs. Every hit fills the lantern, and when it is full you release its light as one powerful attack.

This is my first game in SpriteKit, and it is still in progress.

[![Darkened Path demo](docs/demo-preview.webp)](docs/darkened-path-demo.mp4)

**[Watch the full demo with sound (45 seconds)](docs/darkened-path-demo.mp4)**

*The demo and the screens below come from the game's own code and audio running in a simulation. They are not iPhone recordings.*

## How it plays

- **Drag** to move and dodge.
- **Stop** to strike.
- **Tap the lantern** to release its light once it is full.

Each floor lets you choose a path, fight through a room, and pick one boon. Beat the boss, then go home safely or descend further and risk what you found.

![Menu, map, combat, and boss screens](docs/screens.jpg)

## What is in the game

| | |
|---|---|
| **Weapons** | Greatsword, staff, scythe, and twin daggers, each with its own passive and ultimate |
| **Regions** | The Forgotten Catacombs and The Drowned Ossuary, with six floors each and branching maps |
| **Enemies** | 7 enemy types and 2 bosses: the Grave Warden and the Drowned Matriarch |
| **Builds** | 42 boons, weapon loot in four rarities, and permanent talents |
| **Audio** | 65 sound effects in 120 variations, and 4 music tracks |

## Run it

You need a Mac with Xcode 27 and an iPhone or simulator with **iOS 26 or later**.

1. Clone the repository and open `Darkened Path.xcodeproj`.
2. Select the **Darkened Path** target, open **Signing & Capabilities**, and choose your team. A simulator does not need this step.
3. Choose a device and press **Run**.

The rules can be tested without Xcode or an iPhone:

```sh
swift test
```

## How it is built

The rules and the visuals are kept apart.

```mermaid
flowchart LR
    Game["<b>Game</b><br/>SpriteKit, sound, touch"] -- "movement, time" --> Core["<b>Core</b><br/>rules, enemies, loot, saves"]
    Core -- "events: hit, enemy defeated" --> Game
```

- **`Darkened Path/Core`** holds every rule and imports only Foundation. It moves in fixed steps of 1/60 second and uses a seeded random generator, so the same seed always gives the same run.
- **`Darkened Path/Game`** draws what happens, plays the sound, and reads touch input.
- **`Tests`** checks the rules. It includes bots that play full expeditions, which I use to balance weapons and enemies.
- **`Tools`** holds the Python scripts that prepare art, effects, and audio.

The hero is a rigged 3D model rendered into 567 sprite frames, so the game itself stays 2D.

## Still to do

- Playtest the latest art and effects with other people, and check performance in busy fights on iPhone
- Give the staff its own ultimate animation
- Keep tuning the balance with feedback from real players

## Credits

Game design, direction, and playtesting by **Derry Meiraldy**. AI tools assisted with most of the Swift code, the painted art, and the audio.

Fonts: Cinzel, Cormorant Garamond, Alegreya, Alegreya SC, and Alegreya Sans, under the SIL Open Font License.

Older development notes, in Indonesian: [docs/DEVELOPMENT_NOTES.md](docs/DEVELOPMENT_NOTES.md)
