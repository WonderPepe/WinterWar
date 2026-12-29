# Winter War: Summa (prototype)

First-person shooter prototype set in the Winter War 1939–40, Battle of Summa.
Godot 4.7, GDScript, Compatibility renderer (so it can be exported to the web).

## Controls
| Action | Key |
|---|---|
| Move | W A S D |
| Look | Mouse |
| Sprint | Shift (uses stamina) |
| Crouch | C (or Ctrl – but avoid Ctrl in the browser, Ctrl+W closes the tab) |
| Jump | Space |
| Fire / aim down sights | Left mouse / right mouse (on the Maxim: look through its sights) |
| Reload | R |
| Mosin-Nagant / Suomi | 1 / 2 |
| Use / leave the Maxim (in the bunker), take from an ammo crate | F |
| Bandage (heals 50, 2 per life) | B |
| Pause menu | Esc |
| Debug: god mode / enemy state labels / debug text | F1 / F2 / F3 |

## Running
- **F5** starts from the main menu. To jump straight into a match while testing, open
  `scenes/game.tscn` and press **F6** (Run Current Scene).

## Web version (browser)
1. **Once:** in Godot choose **Editor → Manage Export Templates → Download and Install** (~1 GB).
2. **Quick test from the editor:** the small browser/HTML5 icon button at the top right of the
   editor ("Run in Browser") exports and opens the game. It is greyed out when the export
   templates are missing or the Web preset has a problem – **Project → Export… → Web** then shows
   the reason in red at the bottom.
3. **Export files:** **Project → Export… → Web → Export Project** → saves to `export/web/`.
   Opening `index.html` by double-clicking does **not** work (browsers block it from disk).
   Instead double-click **`export/web/play_in_browser.bat`**: it starts a small local web server
   (PowerShell, nothing to install) and opens the game. Close its window to stop it.
   (If the .bat is missing, copy `serve.ps1` and `play_in_browser.bat` from `tools/web/`.)
4. **Share on itch.io (free):** create a new project, *Kind of project* = **HTML**. Zip the
   *contents* of `export/web/` (so `index.html` is at the top of the zip), upload it and tick
   **"This file will be played in the browser"**. Viewport 1280 × 720, enable the fullscreen
   button. "SharedArrayBuffer support" is not needed. Keep it as **Draft** (or *Restricted*)
   while testing – only you (and people you give the link/password to) can play it.

## Settings and benchmark
- **Settings** (main menu or Esc menu): graphics quality Low / Medium / High, mouse sensitivity,
  volume, fullscreen. Saved automatically. Browsers start on Medium, desktop on High.
- **Benchmark** (main menu): a fixed 60-second run with a 16-soldier attack. The result screen
  shows FPS, slowest frames, draw calls, triangles, physics time and memory. On desktop it
  turns V-Sync off during the test, so the FPS shows the real speed (not just your monitor's
  60 Hz); browsers always stay in sync with the screen.
  **Copy results** puts the text on the clipboard.

## Performance budget (measured after P1 graphics, High quality)
| | Now | Budget for future graphics |
|---|---|---|
| Draw calls per frame | 183 average, 258 max (owner's benchmark after F1, 29 Dec 2026) | ≤ 300 |
| Triangles per frame (incl. shadows) | ~329 000 (same benchmark) | ≤ 400 000 |
| CPU: physics (16 enemies; 24 since v0.12: ~+1 ms) | ~2.5–3 ms (desktop) | ≤ 8 ms total in the browser |
| Download (web) | ~91 MB (≈42 MB compressed; F1, the battlefield: +4.5 MB, ≈ +2.3 MB compressed; L4 + L5, the wood of the log bunker and the earth of the trench: +7 MB, ≈ +4.5 MB; v0.16.0 was ~79 / ≈35 – the phone texture formats are +12 MB, ≈ +6 MB compressed of it) | ≤ 100 MB uncompressed, target ≤ 30 MB transferred (compressed). May be exceeded when visual quality or gameplay justify it – browser loading time and runtime performance come first (owner, 12 Dec 2026) |
| Textures | 6 generated textures, ≤ 2048 px, VRAM-compressed | ≤ 2048 px, VRAM-compressed |

## Graphics (P1: clear freezing day)
- **Sky**: `resources/shaders/winter_sky.gdshader` (blue gradient, glow around the low sun,
  thin clouds). Its colours can be changed in `resources/materials/winter_sky.tres`.
- **Snow**: `resources/shaders/snow.gdshader` – wind ripples, soft patches, sparkles, ice on
  the bog and trampled snow on the trench floor. Material: `resources/materials/snow_ground.tres`.
- **The trench** (L5): log walls at the bunker, the firing positions and the ammunition niche, half finished walls
  beside them, bare dug earth elsewhere – made by `tools/trench/`, picture only.
- **Soft earthworks** (V2): rounded earth heaps and a snow cap on the bunker – made by `tools/earthwork_snow.gd`
  when the scenes are built. Only pictures: they stop no bullets.
- **Log walls**: `resources/shaders/log_wall.gdshader` – the Soviet machine gun nests, snow on top.
- **Tank tracks and wheels** (T6): `resources/shaders/tank_track.gdshader` slides the link picture
  along the track belts (with a little packed snow and dirt), `tank_wheels.gdshader` turns the
  wheels – both driven by `scripts/enemies/track_animator.gd` from how the tank really moves.
- **Trees**: `resources/shaders/spruce.gdshader` + `scripts/world/forest_scatter.gd` (two spruce
  shapes close up, a simple one further away – each tree softly dissolves into the other –
  and a ring of distant forest on the horizon).
- **Textures** in `assets/textures/` are generated by `tools/make_textures.py` (Python), so no
  outside assets are needed. Real photo textures can replace them later (same file names).
- Sun direction/colour and the haze are on the **Sun** and **WorldEnvironment** nodes in
  `levels/test_level.tscn`.

## Weapons (W1)
- **Mosin-Nagant** and **Suomi** use real 3D models (CC-BY, see `CREDITS.md`). The downloads
  in `assets_source/` are unpacked and their textures shrunk by `tools/import_weapons.py` into
  `assets/models/weapons/`.
- **Maxim M/09-21** stands in the bunker at the firing slit (`scenes/weapons/maxim_mg.tscn`,
  script `scripts/weapons/mounted_gun.gd`, data `resources/weapons/maxim_m09_21.tres`).
  Walk up to it and press **F**; **R** loads a new belt (250 rounds, unlimited belts);
  **F** again to leave. It turns 14° left / 40° right and a little up and down – as far as
  the slit allows.
- The models' licence (CC-BY 4.0) requires naming their makers: `CREDITS.md` and the
  **Credits** button in the main menu. Keep them when you publish the game.

## Arms and Maxim polish (W2)
- **Your own arms** (`scripts/player/fp_arms.gd`, node `Player/Head/Camera3D/Arms`): white
  snow-camo smock sleeves (lumipuku) over the grey tunic and white wool trigger-finger mittens,
  built in code as one mesh with a skeleton (one draw call). The hands are placed on the
  gun's grip points every frame – `GripR` / `GripL` markers on each view model and on the
  Maxim – and the elbows bend to fit ("two-bone IK"). The right hand works the Mosin's bolt
  (`BoltGrip`, moves with the bolt); one hand goes to the pouch when reloading.
  To move a hand, move the marker (in `tools/build_scenes.gd`, `_grip()`); the shoulders and
  elbow direction are exported values on the Arms node.
- **Aiming closer**: the sights now come nearer the eye (Mosin 0.39 m, Suomi 0.35 m; were
  0.42 / 0.40). Change `ads_eye_distance` on a view model to tune it.
- **Maxim**:
  - right mouse brings your eye down behind the rear sight (`Pivot/SightEye`);
  - the model's own belt-feed animation plays while firing (cartridges move in, empty cases drop);
  - the water jacket heats up: about 120 rounds of non-stop fire make it **steam** (and hiss),
    about 390 boil it – **OVERHEATED**, no firing until it cools to about half (~8 s);
  - short bursts never overheat it (a hot gun cools faster);
  - the HUD shows a heat bar while you are on the gun;
  - the heat numbers are in `maxim_m09_21.tres` (Heat group): `heat_per_shot`, `cooling_rate`, …;
  - the right hand feeds the new belt when you press R.

## The battle (G1)
- **Goal:** hold the line until dusk – clear all waves (Easy 6 / Normal 8 / Hard 10) and you win.
- **Losing:** if too many Soviets are inside your trench at the same time (Easy 6 / Normal 4 /
  Hard 3), the line is broken. The HUD warns "SOVIETS IN THE TRENCH: x / y".
- **The assault:** soldiers advance to a jump-off point in front of the trench, fire from there
  for a while, then rush, jump into the trench and fight inside it.
- **Supplies:** two ammo crates (a niche in the trench next to the first spawn point, and the
  bunker): **F** refills spare ammo and bandages. **B** = bandage (+50 health, 3 s, no shooting).
  Everyone is patched up to full health when a wave is cleared.
- **Weather and time of day:** every battle has its own look – moonlit before dawn, clear, smoke, overcast, dense fog (clearing during battle 8), low cloud, and dusk in the last battle (fading to violet).
- **End screen:** victory / defeat with waves held, kills, deaths, hit percentage, time;
  Play again or Main menu.
- **Difficulty:** chosen in the main menu (saved). The numbers are in
  `resources/difficulty/easy.tres`, `normal.tres`, `hard.tres` – open them in the Inspector.
- Scripts: `scripts/game/match_director.gd` (rules), `scripts/game/dusk.gd`,
  `scripts/world/ammo_crate.gd`, `scripts/ui/end_screen.gd`; the enemy's new ASSAULT state is in
  `scripts/enemies/enemy.gd`.

## Pressure (G2)
- **Suppression:** your bullets flying close past a Soviet soldier pin him down. A near miss
  with the Mosin (within about a metre) throws him flat; Suomi and Maxim bursts pin him for good.
  Lying flat he doesn't advance, aims worse and fires more slowly; fully pinned he doesn't fire
  at all and doesn't rush the trench. It wears off a few seconds after the fire stops – and
  nobody lies there for ever: when the fire eases he jumps up and dashes forward.
- **Officer** (peaked cap, belts, map case, pistol – from wave 2): the soldiers around him are
  steadier. When they are pinned he blows his **whistle** and they get back up; at the jump-off
  point his whistle sends the whole group into the trench together. His pistol only reaches
  ~45 m. Shoot him and the soldiers around him hesitate (easier to pin, slower to rush).
- **DP-27 machine-gun team** (from wave 3): a gunner with the DP-27 (flat pan magazine on top,
  bipod) and a helper. They stop further back (~90 m from the trench) or as soon as the gunner
  sees you within ~170 m, lie down and the gunner fires bursts of 4–9 rounds; a new 47-round
  pan takes 3.5 s with the helper next to him, 6 s alone. They never rush the trench. Kill the
  gunner and the helper carries on as a rifleman.
- **Wave list:** every difficulty has a list of waves (riflemen, officers, MG teams) in
  `resources/difficulty/*.tres` → `waves`. The banner at the start of a wave says what is coming.
- Sounds: put `officer_whistle….ogg` and `dp27….ogg` into `assets/audio/recorded/` and they
  replace the placeholders (generated whistle; the Maxim sound, pitched up, for the DP-27).
- Numbers: `resources/enemies/soviet_officer.tres`, `soviet_mg_gunner.tres` (and the rifleman's
  "Suppression" group); the weapons' `suppression` value in `resources/weapons/*.tres`.

## Artillery barrage
- Before some waves (Normal: 4, 6, 8 · Easy: 4, 6 · Hard: 3, 5, 7, 9) the Soviet artillery
  shells the line: "ARTILLERY! GET DOWN INTO THE TRENCH!", then ~28 s of shelling.
- **In the trench or the bunker you are safe.** Out in the open a shell within ~12 m hurts you,
  within ~3.5 m kills you – and many shells are aimed at anyone standing in the open.
- A shell lands at every bang you hear in the recording (louder bang = closer): flash, earth and
  snow thrown up, smoke, a dark mark in the snow (fades afterwards), and the ground shakes.
- Meanwhile that wave's Soviets hurry forward behind the shells, but stop about 50 m in front of
  the trench. When the barrage lifts, the officers blow their whistles and the attack goes on.
- Which waves: `barrage` in the wave lists (`resources/difficulty/*.tres`). Numbers (how close
  the Soviets may come, damage, …) on `Game/ArtilleryBarrage`.
- Sound: "Artillery Barrage" by Mozfoo (explosion by Steveygos93), CC-BY 4.0 – see Credits.

## Background sounds
- Once per battle, at a random moment in the middle of a random wave (not the first or the
  last), an old propeller plane flies over you – the sound comes from one direction, passes
  overhead and goes away. Recording: YleArkisto, CC-BY 4.0 (see Credits).
- More can be added: put the file in `assets/audio/background/`, add it to `sounds` (and the
  second when it is loudest to `overhead_at`) on `Game/BackgroundSounds` – in
  `tools/build_scenes.gd`, `_build_game()`.

## Front reports
- **Off by default:** switch them on in the menu → Settings → "Front reports" (saved).
- After every cleared wave a front report for that day arrives as a telegram ("SÄHKÖSANOMA" on
  a sheet of paper, typewriter letters typed out one by one) at the top of the screen
  (21.12.1939 after wave 1, 22.12.1939 after wave 2, … 28.12.1939 after wave 8). When you win,
  the end screen shows the report of the last day.
- The texts are in `resources/front_reports.tres` (Inspector: `dates` and `texts`, in pairs).
  There are 10: waves 9 and 10 (Hard only) get 31.12.1939 and 01.01.1940.
- Typing speed and reading time: `type_speed` / `report_time` on the HUD. A typewriter or
  teleprinter recording `assets/audio/recorded/telegraph….ogg` plays while it types (silent without).

## Effects, sound and soldiers (P2)
- **Soviet soldiers** are built in code (`scripts/enemies/soldier_mesh.gd`): greatcoat, budenovka,
  boots, Mosin with bayonet – one mesh with a skeleton, so each soldier is a single draw call.
  `scripts/enemies/soldier_visual.gd` animates them in code: walking/running, kneeling to
  fire, rifle carried / held forward / shouldered, recoil, flinching when hit, falling.
- **Effects** (`scripts/weapons/impact_effects.gd`): snow sprays, wood splinters, cloth dust,
  gun smoke (your own gun's is fainter), breath vapour, drifting snow (High/Medium).
- **Sound**: audio buses in `default_bus_layout.tres` (SFX with an outdoor echo, Ambience,
  UI), wind and the distant battle (`scripts/game/ambience.gd`, muffled down in the trench),
  the crack of bullets passing close, a red arc showing where a hit came from. These sounds are
  made by `tools/make_sounds.py` – they can be swapped for real recordings later (same names).
- **Footsteps** use real recordings only: put .ogg/.wav files with "snow", "trench" or "wood" in
  the name into `assets/audio/footsteps/` (see the README there – e.g. Kenney "Impact Sounds",
  CC0). Without files the game has no footsteps. (The generated ones sounded bad.)
- **Settings**: a separate "Wind and battle" volume, and "Breath vapour" on/off.
- **Reload and "you got hit" sounds** use real recordings only (the generated ones sounded bad):
  put files named `reload_mosin…`, `reload_suomi…`, `reload_maxim…` and `hurt…` (several
  hurt files = a random one each time) into `assets/audio/recorded/` – see the README there.
  Without files these moments are silent.

## Editing the trench and bunker
They are built from CSG shapes in `levels/source/trench_csg.tscn` and baked into plain meshes
(`levels/baked/`) because CSG is slow to load in a browser. After editing the CSG scene, the
meshes and the navigation mesh must be re-baked (`tools/bake_csg.gd`, `tools/build_bunker.gd`, `tools/build_trench.gd`, then `tools/bake_nav.gd`
– or ask Claude to do it).

## Folders
- `autoload/` – scripts that are always loaded (NetworkManager)
- `scenes/` – game.tscn (a match), player.tscn
- `levels/` – test_level.tscn (terrain, forest, trench, bunker)
- `scripts/` – all game code, grouped by topic
- `resources/` – materials, weapon data (`resources/weapons/*.tres`) and enemy data
  (`resources/enemies/*.tres`) – tune weapons and enemies here
- `ui/` – main menu, HUD, pause menu, theme (`ui/winter_theme.tres`)
- `assets/` – sounds (placeholders), generated textures (`assets/textures/`), weapon models
  (`assets/models/weapons/`)
- `resources/shaders/` – sky, snow, log wall, spruce and tree-line shaders

## Multiplayer-ready design
- Single player = host with no clients (OfflineMultiplayerPeer, our peer id is 1).
- Player nodes are named after their peer id. `PlayerInput` reads the keyboard/mouse;
  `Player` only reads `PlayerInput`, and only the host moves players.
- `MultiplayerSpawner` creates players; `MultiplayerSynchronizer` nodes sync input and state.
- Shooting: the owner's WeaponController decides when the trigger fires and plays effects,
  then calls `server_fire` on the host, which checks ammo/fire rate, raycasts and applies
  damage through `take_damage()`.

## Enemy navigation
Enemies walk on a pre-baked navigation mesh (`levels/test_level_navmesh.res`).
If you change the level (terrain, trench, trees), open `levels/test_level.tscn`,
select the **Navigation** node and click **Bake NavigationMesh** in the toolbar.

## Play in the browser
**https://wonderpepe.github.io/WinterWar/** – the latest released version (desktop browser with
mouse and keyboard; Chrome, Edge or Firefox; on a phone one battle on the Maxim). Development goes on here in the meantime;
how a new version is released: see `RELEASES.md`.

## Milestones
- [x] M1: project setup, input map, test level, player movement
- [x] M2: weapons and shooting
- [x] M3: enemy AI and wave spawner
- [x] M4: HUD, death/respawn, main menu
- [x] M5: web export test and performance check
- [x] P1: graphics – clear freezing day: sky, snow, log walls, spruce forest
- [x] W1: real Mosin and Suomi models, Maxim in the bunker (Lahti-Saloranta later, if a model turns up)
- [x] P2: effects, sound, soldiers
- [x] G1: a real battle – win/lose, trench assault, ammo crates, bandages, dusk, end screen, difficulty
- [x] W2: first-person arms (snow camo, mittens), aiming closer, Maxim sights / belt feed / steam / overheating
- [x] G2: pressure – suppression and going prone, officers with whistles, DP-27 machine-gun teams, wave list
