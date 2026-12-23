> Catatan pengembangan lama, disimpan sebagai arsip. Bagian awalnya menggambarkan versi awal game, jadi beberapa hal sudah berubah. Ringkasan terbaru ada di README.md.

# Darkened Path — Playable Prototype 0.11

**0.11 (Sound design):**
- **65 efek suara berlabel** (`Tools/Audio/sound-library.json`): setiap suara punya kategori, tone, karakter, intensitas, bentuk energi, perasaan yang ditimbulkan, konteks yang cocok dan yang harus dihindari, serta volume. Pilihan suara di kode mengikuti label ini (`Game/SoundCues.swift`).
- **UI bertema dunia game**, bukan bunyi digital: ketukan tulang dan kayu, palang besi dan dua nada kaca lentera untuk tombol utama, perkamen untuk halaman Guide, kain untuk buka/tutup pause, palang on/off untuk setting, dentum besi teredam saat Embers kurang. Bunyi tombol otomatis mengikuti hierarkinya (primary, secondary, ghost).
- **Setiap senjata punya suara sendiri**: ayunan (greatsword berat, scythe bernyanyi, daggers cepat, staff bergetar kristal), pukulan yang kena, special, dan ultimate. Bintang ultimate staff jatuh dengan siulan dan pecahan kristal.
- **Musuh mati sesuai materialnya**: tulang berserakan, roh menghela lalu hilang, makhluk tenggelam jatuh ke air. Boss mendapat suara kematian panjang dengan raungan yang tenggelam dan lonceng.
- **Region II terdengar basah**: reverb gua banjir, telegraph air, proyektil berlendir, musuh muncul dari air, Lamprey menjerit, Drowned Matriarch meraung berbuih. Banner fase boss kini menyebut Matriarch dengan benar.
- **Hadiah yang terasa**: boon (api menyala + kaca), enhancement (pukulan landasan), talent Sanctum (bara dituang ke anglo + lonceng), loot naik bertahap dari Common sampai Legendary, equip (pedang ditarik dari sarung), temper (tiga pukulan palu lalu desis celup), langkah di peta, perapian saat mend, gemuruh saat descend, bara di layar hasil.
- **Detak jantung** saat HP di bawah 30%, makin cepat saat HP makin rendah.
- **Mixing**: semua file diratakan berdasarkan loudness, bukan puncak sampel; momen besar (ultimate, kematian boss, loot legendary) menurunkan musik sejenak supaya terdengar.

**0.10.2 (UI & typography):**
- **Font baru** (OFL, dibundel):
  - **Alegreya SC** untuk judul, tombol, dan label: small caps yang jelas di ukuran kecil dan tetap bernuansa buku tua.
  - **Alegreya Sans** untuk deskripsi dan angka.
  - **Alegreya Italic** untuk teks lore.
  - **Cinzel** hanya untuk logo.
- **Hierarki tombol:**
  - *primary*: terisi, glow bernapas, kilau yang menyapu sesekali; hanya satu aksi utama per layar;
  - *secondary*: berbingkai;
  - *ghost*: teks saja, untuk Back dan Return.

  Ada badge titik untuk hal baru (misalnya ada talent yang terjangkau di Sanctum). Saat ditekan, tombol mengecil lalu memantul dan memberi haptic ringan.
- **Menu utama ditata ulang:** tombol disusun dari bawah sehingga tidak pernah bertumpuk, DESCEND besar sebagai aksi utama, Sanctum dan Memories berdampingan dengan keterangan, How to Play sebagai tombol ghost, statistik paling bawah, dan Vessel animasi di tengah (tanpa senjata, satu bayangan).
- **HUD:**
  - tepi layar berdenyut merah saat HP di bawah 35%;
  - angka HP lebih besar dan merah saat kritis;
  - objektif ditampilkan dalam pill yang jelas.
- Cahaya lentera kini tepat di lentera pada art Vessel.

**0.10.1 (Art & motion):**
- Karakter Region I memakai art lukis baru (`Assets2D/`). Ukuran sprite mengikuti proporsi gambar, jadi gambar baru tinggal ditaruh lewat `Tools/Art/import_art.py`.
- **Skala:** karakter digambar 1,6× (boss 1,3×) lebih besar dari lingkar hit. Gameplay tidak berubah.
- **Animasi fluid** (`Game/Motion.swift`), semuanya prosedural di atas satu gambar:
  - pegas squash & stretch saat ancang-ancang, melepas serangan, dan terkena pukulan;
  - langkah yang mengikuti kecepatan sebenarnya, sehingga kaki tidak tergelincir;
  - condong mengikuti arah lari;
  - badan berputar melewati posisi miring saat berbalik arah, bukan langsung membalik;
  - senjata bergerak halus ke posenya;
  - warp mesh: jubah tertinggal di belakang saat berlari, kain melambai saat diam, robe dan veil bergoyang saat melayang, dan tubuh Lamprey beriak seperti belut;
  - musuh merunduk selama telegraph serangannya tampil, lalu menerjang saat serangan dilepas.

**0.10 (Range & Sanctum):**
- **Indikator jangkauan serangan:**
  - Busur di sekitar Vessel menunjukkan area yang terkena tebasan, sesuai senjata dan boon (Cleaving Oath, Reaping Arc, Deathly Reach). Busurnya samar saat bergerak, jelas saat diam, dan menyala saat ayunan disiapkan.
  - Lingkar putus-putus menandai jarak musuh mulai diserang (reach + lunge). Lingkarnya berubah emas saat ada target dalam jangkauan.
  - Hollow Staff menampilkan garis bidik, Wraithfang menampilkan lingkar Shadowstep yang berdenyut saat siap.
  - Bisa dimatikan di menu pause ("Attack Range").
- **The Sanctum** (menu utama): 9 talent permanen yang dibeli dengan Embers.

  | Talent | Efek | Rank |
  |---|---|---|
  | Vitality | +8 max HP per rank | 3 |
  | Keen Edge | +4% damage per rank | 3 |
  | Kindled Heart | Mulai dengan lentera 25% per rank | 2 |
  | Mending Light | Heal +4 saat room clear per rank | 2 |
  | Lucky Find | +8% peluang drop senjata per rank | 2 |
  | Scavenger | +25% Embers per rank | 2 |
  | Second Wind | Sekali per ekspedisi, pukulan mematikan menyisakan 1 HP | 1 |
  | Wise Choice | +1 reroll boon per ekspedisi | 1 |
  | Boon Seeker | Battle menawarkan 4 boon | 1 |

- **Embers dari setiap ekspedisi:** 4 per floor, sekitar 1 per 3 kill, dan 40 per boss. Ekspedisi yang gagal pun tetap memberi Embers. Jumlahnya ditampilkan di layar hasil.
- 78 test lulus.

**0.9 (The Drowned Ossuary):**
- **Region II:** setelah Grave Warden kalah, muncul pilihan **Descend** atau **Return with spoils**.
  - Descend memulihkan 35% HP, lalu membawa Vessel ke 6 floor baru dengan lantai batu basah, riak air, cahaya lilin dingin, dan musik sendiri.
  - Di bawah, elite dan treasure 15% lebih sering menjatuhkan senjata dengan rarity lebih tinggi, dan boss selalu menjatuhkan dua senjata.
  - Mati di Region II menghilangkan senjata yang ditemukan di sana saja. Ekspedisi tetap tercatat sebagai kemenangan atas Warden.
- **3 musuh baru:**
  - **Drowned Husk:** tank jarak dekat yang meledak jadi genangan air asin beberapa saat setelah mati.
  - **Bone Lancer:** menembakkan kipas tiga tombak tulang.
  - **Lamprey:** belut cepat yang meliuk lalu menerjang.
- **Boss baru: The Drowned Matriarch** (3200 HP), dengan empat serangan:
  - **Tidal Sweep:** gelombang sejajar;
  - **Radial Burst:** cincin proyektil;
  - **Maelstrom:** pusaran di posisimu (dua pusaran di fase 2);
  - memanggil Husk dan Lamprey.
- **Art realistis** (`Tools/Art/characters2.py`): semua karakter, musuh, boss, dan senjata digambar ulang dengan pencahayaan 3D dari peta ketinggian, tekstur material (kain, logam, tulang, kulit basah), specular, rim light dari lentera, bayangan kontak, dan bloom. Lantai Region II dibuat oleh `Tools/Art/ossuary.py`.
- **UI:** kartu judul region, layar pilihan Descend dengan risiko dan hadiahnya, boss bar berwarna dan bernama sesuai region, peta menampilkan region, layar hasil yang membedakan menang/kalah per region, dan menu yang menampilkan region terdalam.
- Balance (bot skill 1): region I tetap 71–91% menang; dari bot yang mencapai Ossuary, 57–80% mengalahkan Matriarch. 72 test lulus.

**0.7 (Enhancements & UX):**
- **6 enhancement per senjata** (sebelumnya 2), total 42 boon. Dua tersedia sejak awal, sisanya terbuka di Mastery II, III, dan IV:

  | Senjata | Awal | II | III | IV |
  |---|---|---|---|---|
  | Oathbreaker | Unbroken Vow (Momentum 3, Verdict ×2), Iron Resolve (−35% damage saat Momentum penuh) | Oath Shockwave | Ruinous Echo (gelombang ke-4, +25%) | Cleaving Oath, Final Judgement (Verdict selalu crit + shockwave emas) |
  | Hollow Staff | Harmonic Core (orb tiap cast ke-3), Ember Siphon (burst mengisi lentera) | Splitting Bolts | Constellation (16 bintang) | Piercing Bolts, Gravity Well (burst lebih luas + menarik musuh) |
  | Grave Reaper | Soul Ward (Soul Burst memberi ward), Deathly Reach (+6% jangkauan per soul) | Reaping Arc | Eclipse (Harvest Moon +50% durasi, +25% luas) | Soul Feast, Reaper's Due (kill saat Moon mengisi lentera) |
  | Wraithfang | Open Veins (bleed +50%, maks 8 stack), Phantom Step (kebal 0.5 dtk setelah Shadowstep) | Hemorrhage | Crimson Burst (musuh yang mati berdarah meledak) | Umbral Step, Death of a Thousand (10 tebasan) |

  Reward battle kini 45% lebih sering menawarkan enhancement. Kartu boon menampilkan senjata dan level mastery-nya, serta badge **NEW** untuk boon yang belum pernah diambil.
- **Guide** (menu utama, tombol **?** di peta, dan **Build & Guide** di pause): Basics, Lantern, Floors & Rooms, Boons, Mastery & Loot, serta halaman **Your Build** berisi passive, Lantern Art, dan semua boon yang sedang dipakai beserta penjelasannya.
- **Floor jelas di mana-mana:** HUD menampilkan "FLOOR II / VI" dan tipe room. Di bawah bar atas ada objektif ("WAVE 1 / 2 · 3 FOES LEFT"). Judul peta berbunyi "FLOOR II CLEARED · choose a room on floor III", dan panel room menunjukkan floor, reward, serta daftar musuh per wave.
- **Armory:** tab **Overview / Enhancements** berisi keenam enhancement dengan status (in boon pool / Mastery yang dibutuhkan) dan jumlah kill.
- Balance (100 run/senjata): Oathbreaker 91%, Staff 80%, Reaper 90%, Wraithfang 71%; bot diam ≤6%. 65 test lulus.

**0.6 (Arsenal & Loot):**
- **4 senjata**, masing-masing dengan passive dan Lantern Art (ultimate saat Pulse) sendiri:

  | Senjata | Gaya | Passive | Lantern Art |
  |---|---|---|---|
  | Oathbreaker | greatsword, berat | **Momentum**: hit tanpa bergerak menumpuk +15% damage; 2 stack → swing berikutnya jadi **Verdict** (lebih lebar, ×1.6) | **Verdict of Ruin**: tiga gelombang tebasan cahaya membelah arena |
  | Hollow Staff | bolt jarak jauh | **Resonance**: tiap cast ke-4 jadi Resonant Orb yang meledak area | **Starfall**: 10 bintang jatuh ke musuh |
  | Grave Reaper | scythe, sapuan lebar | **Soul Harvest**: kill memberi soul (+8% dmg, maks 5); 5 soul → **Soul Burst** di sekeliling | **Harvest Moon**: vortex 3 detik yang menarik, mencabik, heal per kill, damage masuk −30% |
  | Wraithfang | dual dagger, sangat cepat | **Hemorrhage**: hit menumpuk bleed. **Shadowstep**: saat berhenti, teleport ke musuh dan critical | **Thousand Cuts**: menghilang, blink ke 6 musuh dengan critical ×3, kebal selama aktif |

- **12 boon baru** (total 26): Swift Step, Iron Will, Frenzy, Bloodthirst, Executioner, Chain Spark, Glass Lantern (kutukan), Thorned Ward, dan enhancement mastery untuk Reaper (Reaping Arc, Soul Feast) serta Wraithfang (Hemorrhage, Umbral Step).
- **Loot senjata dengan rarity:** Common / Rare / Epic / Legendary. Rarity menentukan power (+0–30% damage) dan jumlah affix (0–3): Might, Precision, Ferocity, Alacrity, Vigor, Resonance, Leech, Haste.
  - Boss **selalu** menjatuhkan senjata (35% peluang dua). Elite 40%, Treasure 30%.
  - Drop di tengah run ditampilkan dengan beam rarity; keputusan diambil di akhir ekspedisi (menang ataupun kalah).
  - **Equip** mengganti senjata satu kategori (yang lama otomatis di-salvage), atau **Salvage** jadi **Embers**.
  - Senjata yang belum terbuka (Reaper, Wraithfang) terbuka saat pertama kali ditemukan sebagai loot.
- **The Armory** (pengganti Prepare): semua senjata bisa dilihat, termasuk yang masih tersegel: statistik, passive, Lantern Art, enhancement per level mastery, dan item yang dibawa. **Temper** (5 level, +6% damage per level) dibayar dengan Embers.
- **Visual:** karakter dan senjata kini sprite ber-shading (`Tools/Art/characters.py`) dengan animasi napas, langkah, dan flash saat terkena hit. Ada VFX untuk setiap passive dan ultimate, pip passive di HUD, nama Lantern Art di bawah dial, dan judul room event tidak lagi bertumpuk dengan overlay.
- Balance (harness 100 run per senjata, bot skill): Oathbreaker 88%, Staff 80%, Reaper 88%, Wraithfang 69%; bot diam ≤10%.

**0.5 (Visual overhaul):**
- **Tipografi:** Cinzel untuk judul dan label (huruf kapital bergaya prasasti), Cormorant Garamond italic untuk teks flavour. Keduanya berlisensi OFL dan dibundel.
- **Aset procedural** di `Art/`, dibuat oleh `Tools/Art/generate.py`:
  - lantai flagstone dengan retakan dan urat kutukan;
  - dinding batu, pilar, dan pintu yang tersegel;
  - latar lorong katedral;
  - bingkai ornamen nine-slice, divider, medali, dan dial;
  - tekstur cahaya, cincin, kabut, dan vignette.
- **Suasana combat:**
  - lilin berkedip di keenam pilar;
  - cahaya lentera yang ikut bernapas sesuai energi;
  - kabut bergerak, debu melayang, dan vignette di sudut;
  - Pulse kini berupa gelombang cahaya dengan percikan.
- **HUD:** bar atas berbingkai, bar HP dengan jejak damage, boss bar dengan sayap ornamen, medali senjata, boon sebagai permata bercahaya, dan dial lentera yang berputar.
- **Menu yang hidup:** backdrop lorong dengan kabut dan bara, elemen yang masuk satu per satu, kartu boon dengan sigil dan cahaya, peta dengan medali dan jalur bercahaya, serta banner berornamen.

**0.4 (Milestone 5 — Presentation and Polish):**
- **Audio (GDD §14):**
  - 20 SFX dan 2 musik loop (eksplorasi dan boss), semuanya disintesis sendiri. Skripnya ada di `Tools/Audio/`.
  - Telegraph berat punya cue audio yang membantu tanpa menggantikan visual.
  - Ada bunyi saat lentera penuh.
  - Session audio memakai `.ambient`, jadi game ikut mode senyap dan tidak mematikan musik pemain.
- **Game feel:**
  - Hit-stop singkat saat kill dan critical, dan lebih panjang saat boss jatuh.
  - Debu langkah saat bergerak, dan cincin saat musuh muncul.
- **Tutorial:** panduan 4 langkah di room pertama run perdana: gerak → berhenti untuk menyerang → keluar dari telegraph → Pulse. Tiap langkah baru maju setelah pemain benar-benar melakukannya.
- **Pengaturan:** Sound, Music, dan Haptics di menu pause, tersimpan di UserDefaults.

**0.3 (Milestone 4 — RPG Identity):**
- **Prepare Expedition:** layar persiapan untuk memilih senjata (GDD §4.2, langkah 1).
- **Hollow Staff (GDD §6.2):** menembak bolt jarak jauh. Terbuka setelah menyelesaikan satu ekspedisi, baik menang, kalah, maupun abandon.
- **Weapon mastery per senjata:** dihitung dari jumlah kill, dan levelnya membuka variasi, bukan stat:

  | Level | Kill | Yang terbuka |
  |---|---|---|
  | II | 40 | Enhancement pertama senjata masuk pool boon (Oath Shockwave / Splitting Bolts) |
  | III | 120 | Satu reroll boon per ekspedisi |
  | IV | 250 | Enhancement kedua masuk pool (Cleaving Oath / Piercing Bolts) |

- **Memory fragment:**
  - Kini ada 8 fragmen. Fragmen 08 sengaja bertentangan dengan catatan penelitian (GDD §10.2).
  - Ditemukan di dalam room: 50% di Treasure atau Shrine, dan pasti didapat setelah boss.
  - Fragmen yang ditemukan tetap tersimpan meskipun ekspedisi gagal.

**0.2 (Milestone 3 — Dungeon System):** peta bercabang 6 kedalaman, room Battle / Elite / Treasure / Shrine / Rest / Boss, musuh Watcher, 4 boon baru (Echo Strike, Hollow Soul, Fragile Fate, Cleaving Oath), dan critical hit. Detailnya ada di bagian "Dungeon" di bawah.

Implementasi MVP dari GDD v0.6 (Bagian 16): satu Vessel, satu senjata (Oathbreaker), tiga tipe musuh dasar, boss The Grave Warden, Lantern Resonance + Pulse, 8 pilihan upgrade, reward selection, serta victory/defeat dengan restart run. Semua visual digambar dengan shape (tanpa aset), sehingga proyek langsung bisa dijalankan.

## Pembaruan: musuh Region II dan efek hidup

- **Musuh Region II kini lukisan**: Drowned Husk, Bone Lancer, Lamprey, dan Drowned Matriarch (`Assets2D/char_*_source.png`, dipasang lewat `Tools/Art/import_art.py` dengan opsi baru `--lift` supaya terbaca di lantai gelap).
- **Sistem efek baru** (`Game/Effects.swift`) dengan 19 tekstur dari `Tools/Art/effects.py`:
  - Tebasan beranimasi per senjata yang mengikuti busur serangan sebenarnya, juga saat boon melebarkannya.
  - Hit dan kematian sesuai bahan musuh: serpihan tulang, percikan logam, energi kutukan, atau air. Jiwa musuh terbang ke lentera.
  - Serangan musuh: ombak Tidal Sweep, pusaran Maelstrom, tombak tulang Bone Lancer, retakan lantai Warden, jejak saat menerjang, dan gerbang rune saat musuh dipanggil.
  - Lantern Pulse, empat Lantern Art, perubahan fase boss, dan kematian boss punya rangkaian efek sendiri.
  - Suasana: bara lilin, tetes air, riak, dan debu yang melayang.
- Aturan warna tetap: cyan dan emas milik Vessel, ungu berarti ancaman, teal milik Region II. Jika terlalu banyak efek hidup, efek hiasan dilewati.
- **Perbaikan**: teks tujuan boss Region II kini "SLAY THE MATRIARCH" dengan nama ruang yang benar, debu arena yang dulu terhapus saat ruang dimulai kini tampil, dan nama passive Wraithfang tidak lagi terpotong di tepi layar.
- Versi lama tersimpan di `_template_backup/sebelum_efek_baru/`.

## Cara menjalankan

1. Buka `Darkened Path.xcodeproj` di Xcode.
2. Pilih simulator iPhone (atau perangkat), lalu Run.
3. Test core (tanpa simulator): `swift test` dari root folder, atau buka `Package.swift` di Xcode lalu ⌘U.

Folder `Darkened Path/` adalah *synchronized folder*: semua file `.swift` di dalamnya otomatis masuk target app, jadi tidak perlu menambahkan file satu per satu.

## Kontrol

| Input | Aksi |
|---|---|
| Drag di mana saja | Bergerak (joystick mengambang muncul di titik sentuh) |
| Lepas / diam | Vessel berhenti dan auto-attack target terdekat |
| Tap lentera (kanan bawah) | Lantern Pulse saat energi penuh |
| Tap kartu | Memilih boon setelah room selesai |

Lingkaran putus-putus di bawah musuh menandai target: **cyan** berarti serangan akan dimulai jika Anda berhenti, **abu-abu** berarti masih di luar jangkauan.

## Struktur

```
Darkened Path/
  Core/                  ← headless: hanya import Foundation, tanpa SpriteKit
    Math.swift           Vec2, Geometry, Arena, SplitMix64
    Definitions.swift    Tuning (semua angka balancing), senjata, musuh, upgrade, encounter, memory fragments
    CombatTypes.swift    State, hazard (telegraph), CombatEvent
    CombatSimulation.swift  Satu room: step(input, dt) -> [CombatEvent]
    Dungeon.swift        Peta bercabang, tipe room
    RunState.swift       Run progression, reward per tipe room, SaveData (permanent progression)
  Game/                  ← presentasi SpriteKit
    CombatScene.swift    Input, fixed-step loop, sinkronisasi node, VFX dari event
    EntityNodes.swift    Vessel, musuh, telegraph, projectile (vector shapes)
    HUDNode.swift        HP, room, boss bar, boon, tombol Pulse
    Overlays.swift       Kartu reward, pause
    MenuScenes.swift     Title, hasil ekspedisi, memory fragments, SaveManager
    MapScenes.swift      Peta dungeon, room Treasure / Shrine / Rest
    (MenuScenes.swift juga berisi PrepareScene: pilih senjata + mastery)
    Audio.swift          AudioManager (pool AVAudioPlayerNode), musik, Preferences
    Tutorial.swift       Panduan run pertama
    Style.swift          Font, tekstur, panel ornamen, partikel, Backdrop
  Art/                   Tekstur procedural (PNG)
  Fonts/                 Cinzel & Cormorant (OFL)
  Audio/                 SFX (.wav) dan musik (.caf, ALAC) hasil sintesis
Tools/Audio/             Skrip Python untuk membuat ulang semua audio
Tools/Art/               Generator tekstur + lisensi font
  GameViewController.swift
Tests/DarkenedPathCoreTests/   unit test + balancing harness
Package.swift            mengompilasi Core/ yang sama untuk testing
```

## Keputusan teknis dan alasannya

**Simulasi headless terpisah dari SpriteKit.** GDD §15.1 meminta logika dipisah dari rendering. `CombatSimulation` adalah struct murni: scene hanya mengirim `CombatInput` dan membaca state + event. Hasilnya, seluruh pertarungan bisa dijalankan di test tanpa simulator, dan scene tidak memegang aturan game.

**Collision manual, bukan SKPhysics.** Semua entitas berupa lingkaran, dan telegraph berupa lingkaran/kerucut/garis. Matematika sederhana ini deterministik dan bisa ditest, sedangkan physics body menambah kompleksitas yang tidak dibutuhkan (GDD §15.6: "Hindari physics body yang terlalu kompleks").

**Fixed timestep 60 Hz.** Hasil simulasi tidak bergantung pada frame rate perangkat, dan dengan seed yang sama satu run selalu berjalan identik. Test `testSameSeedSameFight` mengunci perilaku ini.

**Setiap serangan musuh adalah `Hazard`.** Bentuk area muncul lebih dulu, isinya membesar sampai menyentuh garis tepi, lalu serangan mendarat. Ini memenuhi aturan GDD §9 bahwa setiap serangan harus memiliki telegraph yang terbaca. Spawn musuh juga memakai telegraph, sehingga tidak ada musuh yang muncul tiba-tiba di dekat pemain.

**Satu file `Tuning`.** Semua angka (damage, cooldown, energi, radius) ada di `Definitions.swift`, sesuai GDD §5.2 dan §6.5 yang menyebut angka harus ditentukan lewat playtest.

**`ignoresSiblingOrder = false`.** Art placeholder tersusun dari banyak shape bertumpuk. Dengan sibling order dihormati, urutan `addChild` menentukan layering tanpa perlu mengatur zPosition per shape. Biaya performanya kecil untuk jumlah node di prototipe ini.

## Mekanik yang sudah diimplementasikan

- **Move / stop / strike:** bergerak membatalkan wind-up. Ada jeda 0,12 detik setelah berhenti sebelum ayunan pertama (GDD §4.4). Greatsword melakukan lunge pendek ke target agar melee tidak terasa kaku.
- **Lantern Resonance:** energi dari hit, kill, dan *perfect dodge* (menghindari serangan dengan jarak tipis, termasuk projectile yang lewat dekat). Energi tidak berkurang saat bergerak (mitigasi risiko GDD §5.5).
- **Lantern Pulse:** damage area, menghancurkan projectile musuh, memberi status **Exposed** (+35% damage selama 3 detik), dan menginterupsi telegraph yang bisa diinterupsi (label "BROKEN"). Ground Rupture dan Cursed Execution milik boss tidak bisa diinterupsi.
- **Musuh:** Hollowling (gigitan jarak dekat), Gloom Caster (aim line → projectile, menjaga jarak), Cursed Sentinel (tebasan area + charge dengan jendela recovery).
- **The Grave Warden:** Heavy Slash, Ground Rupture (garis menyebar), Summon Hollowlings, Cursed Execution (lingkaran terkunci di posisi pemain). Di bawah 50% HP masuk fase 2: telegraph lebih cepat dan pola lebih padat.
- **8 boon:** Emberheart, Echo Flame, Soul Vessel, Shattered Halo (curse), Last Spark, Oath Shockwave, Blood Debt (curse), Guardian's Grace. Saat HP di bawah 50%, salah satu kartu diganti Ember Mend.
- **Ekspedisi:** 3 room + boss, dengan heal kecil setiap room selesai.
- **Permanent progression (UserDefaults):** jumlah ekspedisi, kemenangan, waktu clear terbaik, dan Memory Fragment 01–03 yang terbuka satu per kemenangan.

## Dungeon (0.2)

- `Core/Dungeon.swift`: peta dibangkitkan dari template terkurasi per kedalaman, lalu diacak dengan seed run. Jalur tidak pernah bersilangan, setiap room bisa dicapai, dan semua jalur berakhir di boss (dikunci oleh `DungeonTests`).
- Template: Battle → Battle/Treasure → Shrine/Elite/Battle → Battle/Elite → Rest/Treasure/Shrine → Boss.
- Reward per room:
  - **Battle:** satu boon bebas. Saat HP di bawah 50%, salah satu kartu diganti Ember Mend.
  - **Elite:** musuh +30% HP, dua kali pilih boon.
  - **Treasure:** relic atau weapon enhancement.
  - **Shrine:** satu blessing melawan dua curse.
  - **Rest:** heal 40% HP *atau* Kindle (lentera penuh di fight berikutnya).
- **Watcher:** menjaga jarak, lalu bergantian memanggil Hollowling dan memberi ward (damage diterima −50%) ke musuh di sekitarnya. Kelemahannya, saat channeling ia menerima +50% damage. Pulse menginterupsi channel-nya dan membakar ward.
- **Critical hit:** dasar 10% dengan damage ×1.5. Angka crit tampil dengan tanda "!".

## Vessel 3D (sprite frame)

- Vessel adalah model 3D ber-rig yang dirender jadi frame, satu sheet per senjata: `Art/vessel_<senjata>.png` + `.json`, dan `vessel_unarmed` untuk menu. Senjata sudah menyatu di frame, jadi tidak ada lagi node senjata terpisah.
- `Game/VesselSheet.swift` memuat sheet dan posisi kaki, lentera, serta ujung senjata tiap frame. Kalau sheet hilang, game kembali memakai `char_vessel.png`.
- `PlayerNode` memilih frame dari state simulasi: wind-up selalu selesai tepat saat pukulan mendarat, dan langkah lari mengikuti kecepatan sebenarnya. Core tidak berubah.
- Sumber: `Assets3D/vessel_rigged_weapons.blend`. Cara render ulang: `Tools/Art/vessel3d/README.md`.

## Balancing harness

`BalanceHarnessTests` memainkan 100 ekspedisi dengan bot. Hasil saat ini:

- Bot yang hanya diam dan auto-attack: **0%** menang (mati di room 3–4).
- Bot yang selalu menghindari telegraph (jalur dan boon acak, mastery II): Oathbreaker sekitar **80%** menang, Hollow Staff sekitar **57%**. Bot tidak memanfaatkan jarak staff dengan baik (tidak kiting), jadi angka staff kemungkinan meremehkan pemain manusia.
- Semua kekalahan bot terjadi di boss. Room sebelum boss masih terlalu ringan bagi bot yang tidak pernah salah langkah, jadi ini titik pertama untuk playtest dan tuning.

Waktu harness hanya menghitung combat dan reaksi bot instan. Durasi bermain manusia (memilih jalur, kartu, banner) akan lebih panjang. Tetap perlu diukur langsung terhadap target 5–8 menit.

## Belum termasuk (sesuai cakupan MVP)

Room Mystery, senjata ketiga dan keempat, hub, art final (sprite), dan wilayah lain. Rencananya mengikuti Milestone 2–5 di GDD.

## Pembaruan: polesan tampilan (23 Desember 2026)

- Hanya satu judul besar yang tampil dalam satu waktu. Di tengah pertarungan, judul mengecil dan pindah ke bawah HUD.
- Deretan boon di HUD dibagi per 8 ikon dan mengecil otomatis, jadi tidak menimpa nama senjata.
- Di peta dungeon, boon tidak lagi menutupi label BOSS.
- Tekstur `char_` dan `wpn_` memakai mipmap supaya ikon kecil tidak bergerigi.
- File sebelum perubahan ada di `_template_backup/sebelum_poles/`. Core tidak berubah. Perubahan ini sudah dijalankan di simulasi, belum di Xcode atau iPhone.
