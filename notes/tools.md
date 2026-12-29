# Helper tools and tests

Moved from CLAUDE.md (2026-11-01). Read when working on this area; keep it up to date.

## Running all tests (A7, 2026-11-20)
- `godot --headless --path . --script tools/run_all.gd` runs every test listed in `tools/tests.cfg`,
  one after another, each in its own fresh Godot (so one test can't spoil the next), and prints a
  table. Options after `--`: `--quick` (skip test_coop, test_net3_coop, test_benchmark),
  `--only t5,d9` (names without `test_` / `.gd`; also runs "manual" ones), `--all` (also "manual"),
  `--no-window` (skip `window` tests). Exit code 1 if any test failed.
- A test FAILS if a line starts with `FAIL`, a line says `RESULT: FAILED` / `BROKEN` or its end line
  has a count above 0 ("2 failure(s)"), Godot prints `SCRIPT ERROR` / `Parse Error` / `Invalid call` /
  `Invalid access` / `Failed to load script` (the test is then stopped 3 s later), it quits with a
  code other than 0, its end line (`end=` in tests.cfg, default `RESULT:`) never comes, or it runs
  past its time limit. The "leaked at exit" ERROR lines at the end are normal and ignored.
- Whole output of each test: `tools/test_logs/<name>.log` (git-ignored).
- `window` tests (`test_mouse`) need a display: on Linux without `DISPLAY` they are skipped, so run
  the whole runner under `xvfb-run -a` in the cloud. On Windows a window opens for a moment.
- `tests.cfg` line: `<script> <limit s> [window] [manual] [args=a,b] [end=TEXT]` (end= last).
  `soak_coop.gd` is `manual`. The other soaks (`soak_m3/g1/g2`) only report, they don't check,
  so they are not in the list.
- GitHub: `.github/workflows/tests.yml` runs it on every push / pull request (not for pushes that
  only change `docs/`, `notes/` or `*.md`) on ubuntu-24.04 with Godot 4.7.2 (cached), a project
  import and xvfb. A failed run keeps `tools/test_logs/` as the "test-logs" download for 14 days.
  By hand: Actions → Tests → Run workflow, tick "all" for the manual tests too.
- `test_benchmark.gd` was flaky ("15 soldiers spawned"): the player fires, so one soldier may just
  have fallen at the end. It now counts the most soldiers at once during the run.

## Helper tools (`tools/`, not part of the game)
Run with a Godot 4.7.2 binary from the project folder, e.g.
`godot --headless --path . --script tools/test_m3.gd`.
- `setup_project.gd` writes project settings + input map. `build_scenes.gd` generated the
  scenes/materials/weapon & enemy data. **It overwrites scenes** – once the owner edits scenes in the
  editor, edit the .tscn files (or the editor) instead of regenerating, unless he agrees.
- `build_main_menu.gd` (UX5) builds only `ui/main_menu.tscn` and can be run alone (see
  `notes/day-screen.md` "Main menu (UX5)"). `shots_ux5.gd`: screenshots of the menu and its panels.
  `shots_ux8.gd [prefix]` (UX8 phone layout, run with `--resolution 390x844` upright or `844x390` sideways),
  `test_ux8.gd` (UX8: a computer gets the old menu untouched, a phone the centred layout / note / cards column,
  720 × 1280 upright, 1280 × 720 sideways and after leaving the menu).
- `tools/bunker/` (Python: `make_textures.py`, `make_mesh.py`, see its README) + `build_bunker.gd` make the log bunker (L4); `test_l4.gd`,
  `shots_l4.gd` (pictures into `tools/shots/`; options `b=4` battle, `only=gunner,door`, `pre=x_`).
- `tools/trench/` (Python: `make_earth.py`, `make_mesh.py`, see its README) + `build_trench.gd` make the trench walls (L5); `test_l5.gd`,
  `shots_l5.gd` (same options as `shots_l4.gd`; prints draw calls and triangles per view).
- `build_field.gd` makes the battlefield (F1; numbers at its top), then `bake_nav.gd`, then `test_field.gd`; `field/make_textures.py` draws its pictures. `shots_f1.gd` (views,
  battle, quality, a real attack with tanks, the phone's battle; prints draw calls and triangles), `soak_f1.gd [wave=10]` (a whole attack, nobody shoots: who gets stuck? ~1 min, by hand).
- `bake_csg.gd` bakes `levels/source/trench_csg.tscn` into `levels/baked/*.res` (then `build_bunker.gd`, L4, and `build_trench.gd`, L5); then rebuild the
  level (`build_scenes.gd`) and run `bake_nav.gd`. `make_sounds.py` synthesizes placeholder sounds.
- Run tests through `tools/run.gd` (see above): `test_m1.gd` … `test_m5.gd`,
  `test_benchmark.gd`, `test_mouse.gd` (needs a real window, e.g. xvfb),
  `shots_p1.gd <prefix> [views]` (graphics screenshots, needs xvfb), `test_w1.gd`,
  `shots_w1.gd [prefix]` (weapons + Maxim screenshots), `test_w2.gd`, `shots_w2.gd`, `shots_w3.gd` (Suomi cocking handle, cases), `check_web_pack.gd` also checks the W3 parts, `test_g1.gd`,
  `soak_g1.gd`, `shots_g1.gd`, `test_g2.gd`, `soak_g2.gd`, `shots_g2.gd`, `make_whistle.py`, `shots_reports.gd [days…]` (day screen: completed banner, title, typing, read), `test_background.gd`, `test_artillery.gd`, `shots_artillery.gd`, `test_airraid.gd`, `shots_airraid.gd`, `shots_drum.gd`,
  `_model_shots.gd` (renders imported
  models from 4 sides), `import_weapons.py` (unpacks weapon downloads),
  `make_textures.py` (regenerates `assets/textures/`), `test_p2.gd`, `shots_p2.gd` (soldier
  poses, sprays), `shots_battle.gd` (a wave from the trench), `make_buses.gd` (audio buses),
  `check_web_pack.gd` (checks the exported pck, see gotchas),
  `test_t1.gd`, `shots_t1.gd` (tank), `make_tank_sounds.py` (tank sounds from assets_source/),
  `test_t2.gd`, `shots_t2.gd` (Molotov cocktail), `make_molotov_sounds.py`,
  `test_t3.gd`, `shots_t3.gd` (tanks in the waves, forest lane),
  `test_turret.gd` (T4 turret speeds / delays), `make_turret_sounds.py`,
  `test_b3.gd` (weather per battle, fog limits enemy sight), `shots_weather.gd` (all ten looks), `make_weather.gd` (writes resources/weather/), `test_b1.gd` (loading-screen briefing + march), `shots_briefing.gd` (loading screen for battles 1, 7, 9), `test_controls.gd`, `test_ux9.gd` (UX9: controls picture), `test_ux10.gd` + `make_web_shell.py` + `web_download_test.py` (UX10: the page while the browser version downloads), `shots_controls.gd` (Controls screen, tank route ends, Molotov hint),
  `shots_l2.gd` (bunker views), `test_l3.gd`, `shots_l3.gd` (communication trenches, rear spawns, battle 6 retake), `test_p3.gd` (P3 3D resolution cap: maths per screen height, a 4K window, saved setting, menu hint; uses user://settings.cfg and puts the earlier file back), `test_d1.gd` (D1 saved run: retry, Continue, new run, victory clears it; uses user://run.cfg and puts an earlier file back), `test_v1.gd`, `shots_flash.gd` (V1 enemy muzzle flashes in the dark: measures how much a flash stands out per look, 60/120 m), `test_l1.gd`, `shots_l1.gd` (trench line, exits, the 4 firing positions; top views + player views),
  `earthwork_snow.gd` (V2: makes the soft snow meshes for the builder), `test_v2.gd`, `shots_v2.gd` (V2 snow lips / drifts / heaps / bunker snow; `shots_v2.gd before_` saves with another file prefix to compare),
  `test_v4.gd`, `shots_v4.gd` (V4 sandbags: nobody sees through the wall – thousands of straight and slanted lines against the bag mesh –, loophole free, collision unchanged; `shots_v4.gd before_` saves with another file prefix),
  `test_t5.gd` (T5 armour: a tank / wreck between a soldier and the player stops his sight and bullets, another tank's sight and fire, and a shell's blast),
  `test_hr4.gd` (HR4: settle bounce ends in the HR3 pose, rifle rests, landing puffs from the snow spray pool near the camera only, death… recording hook), `shots_hr4.gd` (a real landing, needs `--fixed-fps 30`),
  `test_hr3.gd` (HR3: fall by zone / stance / cause, away from the shot, walls / trench edge → another side or SLUMP, same clip on the Visual, body + head + rifle end on the ground the right way, stains grow + clear, late show_death default), `shots_hr3.gd` (every fall in 5 moments + low close-ups),
  `test_hr2.gd` (HR2: reaction per stance / zone / cause, reeling = no aiming + step / slower / stopped, chain cap + immune time, throw cancelled, blood spray + drops, Blood switch), `shots_hr2.gd` (each reaction frozen + blood),
  `test_hr1.gd` (HR1: zone, direction (yaw byte) and cause sent with every wound / death, death info before DEAD),
  `test_d9.gd` (D9 hit zones: head / body / legs for a standing, kneeling and prone soldier, damage per weapon, head-shot ring, direct damage untouched),
  `test_c1.gd` (C1 climbing out of the trench: front / rear wall, from a crouch, time, no firing, bottle rules, firing position, death on the wall),
  `test_v10b.gd`, `shots_v10b.gd [prefix]` (V10b: bodies handed to the BodyKeeper, caps, pause, new day keeps 12 with snow, a soldier killed in the air comes down; tank track strips on the ground, pool wraps round, cleared at the day change),
  `test_v10a.gd`, `shots_v10a.gd [battle] [frames] [wind]` (V10a: wind per battle reaches the tree materials, cloud drift speed / update rate, no TIME in the sky shader; the shots script needs xvfb and `--fixed-fps 20`),
  `test_t6.gd`, `shots_t6.gd [battle]` (T6 running tracks: track speeds from the hull's movement – straight, reverse, bends, on the spot, standing, teleport, cap –, materials per tank, wheel data in the model's UV2; pictures from a camera riding beside the tank, needs xvfb and `--fixed-fps 30`), `import_weapons.py --t26-wheels` (T6: writes only the wheel axles into the unpacked T-26 model),
  `web_guard_test.py` (web export: Leave-site warning, fullscreen "hold Esc" notice),
  `test_sv1.gd`, `shots_sv1.gd [prefix] [battle]` (SV1 soldier face, hand + foot bones: bone numbers, triangle budget, face UV + texture, feet flat / on toes / pushing off, bake, Finn bones; the shots script needs xvfb), `make_soldier_face.gd` (paints `assets/textures/soldier_face.png`),
  `test_ec1.gd`, `shots_ec1.gd` (EC1 Soviets crouching in the trench: synced flag, hitbox + zones, crouch/dash rhythm, in-game crouch, stands to throw / for a Finn on open ground; the shots script needs xvfb),
  `test_grenades.gd`, `shots_grenades.gd` (GR1 hand grenades: model, throw maths, bounce, blast + cover, limits, when a soldier throws, bunker throws, dropped grenade, HUD icon; GR2 throwing back: grab range, rules, fuse in the hand, kill credit, F key, saved run, end screen; the shots script needs xvfb), `import_weapons.py --f1` (GR1: rebuilds the F-1 grenade model; needs numpy + meshoptimizer),
  `test_coop.gd` (NET1 co-op: starts a second headless copy as the client over ENet on port 7791 – lobby, load gate, players on both, Soviets and wave number on the client, a client shot kills a Soviet and counts for him, his player goes when he leaves; ~40 s),
  `soak_coop.gd [--log=file]` (NET2 co-op scenario: a headless client copy, muted, does everything – walk, fire, reload, Suomi, Maxim, Molotov, grenade throw-back, climb, bandage, death, both die at once, day screen waits for him, defeat, host's retry to battle 2 – and reports what his own screen shows; its output goes to the log file; ~3 min; run before co-op commits),
  `test_net2b.gd` (NET2b Finnish soldier body: Soviet meshes unchanged, low-poly one-draw-call mesh, grime, own body hidden / other shown, turns, pitch, aim, grip, crouch, legs, weapon switch, muzzle flash, bottle, gun on the back, climb, bandage, Maxim grips, dead + respawn, teleport), `shots_net2b.gd [prefix] [battle]` (NET2b screenshots, needs xvfb; fake players "2"… stand in front of the trench),
  `test_net3.gd` (NET3 NetSmoother on made-up updates: even walking on a LAN / bad connection, delay, extrapolation limit, teleport jump, own player not delayed, turning, lag simulator, scenes' sync settings, host copy), `test_net3_coop.gd [--lag] [--log=file]` (NET3 two copies, port 7793: the client measures how evenly walking Soviets move smoothed vs raw, delay, updates/s, jumps, how far behind the host; `--lag` = client with the lag simulator; ~1 min),
  `test_tr1.gd` (TR1 ground tiles: every point drawn at the collision height, edges match, no LOD, drawn surface = collision surface), `bench_tr1.gd [counts]` (TR1: draw calls / triangles per ground tile count, static views + benchmark route; needs xvfb), `bench_v10c.gd bodies|alive|pose N` (V10c: draw calls of N bodies – needs xvfb; benchmark flight with N alive; script time of N far soldiers),
  `test_melee.gd` (MC1 rifle-butt blow: V + middle mouse, reach / behind / beside / wall, nearest only, 35 damage + BLOW, three blows kill, melee kills, can't-swing cases, no fire / aim, reload restart, saved run, end screen), `shots_melee.gd [prefix] [side]` (MC1/MC3 screenshots: the swing and the puukko stab in first person, a Soviet reeling, a co-op Finn's blow; needs xvfb),
  `test_bayonet.gd` (MC2 bayonet charge: synced values, who / when may charge, wind-up warning, thrust → pinned, can't move / shoot / bandage / swing, dies ~3 s later even if the Soviet is killed, step back = miss, shot / blow stops the charge, no reach up / down / behind / through a wall / the bunker slit, god mode, a real charge in the trench fight), `shots_bayonet.gd [prefix]` (MC2: the poses from the side, the player's view of a charge and of dying, a co-op Finn on a bayonet; needs xvfb),
  `test_bayonet_death.gd` (MC4: the 5 s scene – looks down, no mouse look, hands on his barrel, HUD fades, damage can't cut it short, eyes on his face, sounds fade, pull-out at 3.2 s, knees, dead at ~5 s, black, all back after the respawn; killing the Soviet changes nothing), `shots_bayonet_death.gd [prefix]` (MC4: the scene from the player's eyes; needs xvfb),
  `soak_m3.gd`: automated checks. `shots*.gd`: screenshots (need a GL window).
  Run all tests before every commit (`tools/run_all.gd`, see above).

## MB0 mobile lab (`lab/`, 19 Dec 2026) – kept out of the real game
- `lab/mb0_lab.tscn` + `.gd` (lab page: phone details, gyro readout + dot, invert switches, bunker test buttons,
  results to copy), `lab/lab_run.gd` (bunker test: on the Maxim, god mode, Low quality in memory only, 24 riflemen
  like the benchmark, bursts, gyro / drag aim, 60 s measured), `lab/lab_gyro.gd` (browser `devicemotion` turning
  speed → look; the permission + full screen asked inside a real DOM tap), `lab/finish_lab_build.py`.
  No `class_name` in lab files (they would land in the production class cache).
- Isolation: the "Web" and "Windows Desktop" presets exclude `lab/*`; the "Web Lab" preset (custom feature `lab`,
  phone texture formats ETC2/ASTC on, `export/lab/`) is the only one with it. `project.godot` keys ending in `.lab`
  (main scene = the lab page, own user folder `WinterWarSummaLab`) are only read by a lab build.
  `finish_lab_build.py` adds `"persistentPaths":[]` (the lab never touches the browser storage it would share with the
  real game on wonderpepe.github.io) and `noindex`. `test_mb0.gd` checks the presets / settings.
- Build: `godot --headless --path . --export-release "Web Lab" export/lab/index.html`, then
  `python3 lab/finish_lab_build.py export/lab <the WinterWar-lab repository folder>`. The lab is published from the
  separate throwaway repository `WinterWar-lab` (GitHub Pages, wonderpepe.github.io/WinterWar-lab/) – NEVER `docs/`.
- Proof at each lab build (19 Dec: done): export "Web" and compare with the last release file by file – only
  `index.html` (the pck size) and in the pck only `project.binary` (the 3 `.lab` keys) + `uid_cache.bin` (same entries,
  other order); no `res://lab/` file; `index.wasm` byte-identical.
- MB1: `lab/lab_try.gd` (lab button "MB1 – Try the Maxim (touch)": TouchControls.active, the MB0b D profile –
  12 alive, physics 30/s, 540 lines, Low – on the Maxim, put back on it after a respawn; everything reset when the
  battle is left). `tools/test_mb1.gd`: the touch controls with fake fingers (switch off = nothing new).
- MB2: lab button "MB2 – Play the bunker battle" (`lab_try.gd` with `battle = true`: sets `MobileBattle.active`,
  shows a small fps line, switches it off when the battle is left). `tools/test_mb2.gd` (the mobile battle),
  `tools/census_mb2.gd` (physics census: parts switched off one by one; cloud numbers only relative).
- MB4: dip-finder `lab/lab_dips.gd` (made by `lab_try.gd` in battle mode, only in the lab): every frame > 60 ms with
  what happened in the 0.5 s before (wave / group start, falls, BodyKeeper bake, shells, grenades, first burst,
  overheat, got past); list + Copy on the end screen. `tools/balance_mb4.gd [-- --old] [--kill=3.0]`: robot gunner
  (~2 min per battle at time scale 3; not in tests.cfg).
- MB4e: the dip-finder is made once by the lab page (`mb0_lab.gd`, root node "LabDips"), starts a fresh list for every
  battle (new MatchDirector), and on the web also shows the list IN THE PAGE (a DOM text box + a real Copy button –
  Godot's own clipboard call doesn't reach a phone's clipboard because it isn't inside the tap).
- MP2d: a new shader is named (`window.LAB_LAST()`: lamp / no lamp, many = MultiMesh, the material's own words).
- MP2c: every slow frame in the dip list is split into physics / scripts / drawing / browser (= the rest: the browser or
  the phone itself, e.g. memory clean-up or a busy graphics chip), + new shaders (`window.LAB_LINKS`), "first Soviet
  shot", "you were hit", the average split and "Battle n since the page was opened" (the first is the coldest).
- MP2b: `finish_lab_build.py … "<name>"` writes the build's name + date into the page (`window.LAB_BUILD`); the dip list shows
  it on its first line, + the longest body job, the first officer / machine gunner, the plane's sound.
- `test_m1`: the player has god mode since MP2b – before, a Soviet of the first wave sometimes shot him mid-test.
- T7: `tools/smk/` makes the SMK model from the original (Blender as a Python module; README there). Not part of the game.
