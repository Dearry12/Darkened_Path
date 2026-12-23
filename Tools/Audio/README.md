# Audio generation (v0.11)

All sound in Darkened Path is synthesized by these scripts, with no third-party samples.
Since 0.8 the effects are built like foley rather than beeps:
- modal synthesis for steel, bone, glass and bells;
- moving band-pass whooshes for blades;
- granular clatter for bones, dust, embers and grit;
- a formant voice for the boss;
- a convolution reverb with a synthetic stone-catacomb impulse response.

Since 0.11:
- 65 sounds, each labelled in `sound-library.json` (category, tone, character, intensity, energy, feeling, best and avoid contexts, volume, game event). Pick sounds by reading the labels; `Game/SoundCues.swift` holds the mapping from game moments to sounds.
- Every file is levelled by loudness (`loud=` target in dB RMS over the loudest 50 ms), so the in-game `Sound.volume` is 1 for almost everything.
- A second impulse response, a flooded cavern, gives Region II its wet sound.
- Every partial and decay is faded at its end, so nothing clicks.

```
pip install numpy scipy
python3 foley.py "../../Darkened Path/Audio"              # all effects
python3 foley.py "../../Darkened Path/Audio" sfx_ui_tap   # only the named ones
python3 build_library.py "../../Darkened Path/Audio"      # re-measure and rewrite sound-library.json
python3 foley.py "../../Darkened Path/Audio"     # sfx_*.wav, with variants sfx_x_2.wav, sfx_x_3.wav ...
python3 music.py /tmp/music                       # music_*.wav, seamless loops (64 s and 48 s)
ffmpeg -i /tmp/music/music_catacombs.wav -c:a alac "../../Darkened Path/Audio/music_catacombs.caf"
ffmpeg -i /tmp/music/music_boss.wav      -c:a alac "../../Darkened Path/Audio/music_boss.caf"
```

- The game loads every variant it finds (up to 8 per sound), never plays the same one twice in a row, and jitters pitch and volume per play (`Sound.pitchJitter` in `Audio.swift`).
- Music is ALAC rather than AAC because AAC encoder padding leaves an audible gap at the loop point.
- `synth.py` is the old 0.4 generator, kept only for reference.

To use recorded samples instead, drop WAV files with the same names (mono, 44.1 kHz, 16-bit) into `Darkened Path/Audio/`. The game picks them up without code changes.
