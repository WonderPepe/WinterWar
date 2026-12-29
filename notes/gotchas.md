# Gotchas learned (full list)

Moved from CLAUDE.md (2026-11-01). Read when working on this area; keep it up to date.

## Gotchas learned
- **Export bug:** `@export var x: PackedStringArray = []` loses the scene's values when the export
  converts scenes to binary (web build showed hidden Mosin parts, Maxim didn't turn). Use
  `= PackedStringArray()` as the default. Check exports with `tools/check_web_pack.gd`. The
  export also caches converted scenes in `.godot/exported/` – delete it if in doubt.
- **Particle colour bug:** CPUParticles3D colours (`vertex_color_use_as_albedo` + `color` /
  `color_ramp`) render BLACK in WebGL AND on the owner's Windows/AMD desktop (dark haze from breath and
  Maxim smoke). `ImpactEffects.web_fallback(p)` now ALWAYS turns them into a fixed material colour
  + shrink-away curve. Every new particle effect must call it; set strength via the material's
  `albedo_color.a`. (MultiMesh instance colours on the trees are fine.)
- Shader warm-up effects must be hidden afterwards (`ImpactEffects.hide_all()`), or the warm-up
  smoke hangs in front of the camera when the game starts.
- Editor re-imports: the owner's editor switched the imported weapon textures to VRAM compressed +
  mipmaps (normal maps as normal maps). Keep those `.import` files. Since v0.15.0 the Web preset
  exports desktop AND phone formats (`for_mobile=true`): the textures are stored twice (+12 MB, ≈ +6 MB compressed), but a
  phone would else unpack them all in memory – and the mobile battle was only tested on phones with these formats.
- SurfaceTool: `set_skin_weight_count()` must be called BEFORE `begin()`.
- A child's `_ready()` runs before its parent's `@onready` variables are set (PlayerFX can't use
  `player.camera` in `_ready`; use the node path).
- CPUParticles3D `direction` is in the emitter's own space (rotated emitters: use local axes).
- Headless tests run frames very fast (tiny delta): wait with timers, not frame counts, when
  something is smoothed over time.
- A new `class_name` (e.g. `MountedGun`) or new audio files: run `godot --headless --import`
  once before the builder/tests, or scripts using the name fail to parse.
- Compatibility renderer: a MultiMesh with `use_custom_data` but without `use_colors` made
  `COLOR` zero in the shader. Use instance colours instead of custom data.
- Shader files use `//` comments – `##` is a GDScript thing and breaks shader compilation.
- GLSL reserved words (e.g. `patch`) can't be variable names in shaders.
- Headless runs use a dummy renderer: shader errors only show up with a real GL window
  (xvfb + `--rendering-driver opengl3`), e.g. `tools/shots_p1.gd`.
- UI Controls catch mouse events by default: HUD elements must use `mouse_filter = IGNORE`.
  Mouse look is read in `PlayerInput._input()` for that reason.
- CSG subtraction faces take the material of the subtracting shape (trench walls = log material).
- Additive-blend effects are invisible against bright snow; use normal alpha blending.
- Terrain and forest are generated at runtime by `@tool` scripts (not saved in the scene).
- `--script` files compile before autoloads exist, so any script that (indirectly) uses an
  autoload name can't be referenced from them. Tests are therefore plain Nodes started by the
  launcher: `godot --headless --path . --script tools/run.gd -- tools/test_m1.gd`.
  The builder uses `_initialize()` and only `load()`s game scripts at runtime.
- Tests that clear a wave by hand (`director._on_wave_cleared(n)`): set `spawner.wave_number = n`
  and wait 2 frames FIRST – otherwise the HUD sees "battle n started" after the day screen opened
  and closes it at once.
- Headless tests must free `Game/PauseMenu` (the mouse can't be captured, so it would pause).
- The navigation map needs a few physics frames after loading before paths are returned.
- After delivering files that change `project.godot` (new autoloads, settings, input actions) or
  add `class_name`s, tell the owner to use **Project → Reload Current Project**: an editor that was
  open keeps the old project settings and shows "Parse error" for scripts using the new names.
- The desktop app may create a `Claude outputs/` folder in the project: it is git-ignored and
  has a `.gdignore`.
- After changing the level geometry, re-bake: select `Navigation` in `levels/test_level.tscn`
  → Bake NavigationMesh (saves `levels/test_level_navmesh.res`).
- Flaky tests, fixed 2026-11-13 (tests only, the game was right): `test_artillery.gd` "…and the
  attack goes on" looked after exactly 6 s, but a soldier who just knelt to fire stays up to 7 s
  (failed ~1 run in 2) – it now waits until someone has moved (max 20 s); "GET INTO THE TRENCH!"
  waits for the HUD text instead of a fixed 0.3 s. `test_t1.gd`: four DT hits kill, the dead
  player respawned in the rear and "DT fires / turret turned / DT bullets hurt (100 → 100) /
  fires a 45 mm shell" failed in turn (~1 run in 4) – the player now has 100000 health there.
  **Lesson:** a test that turns `god_mode` off must keep the player alive (or expect the respawn),
  and must wait for a condition, not a fixed time, when the AI has random pauses.
- `JavaScriptBridge.eval()` in the web export did not return a JavaScript true/false as a
  GDScript bool: comparing the result (`== true`) silently stopped the function (no error in the
  console). Ask for a string instead: `FullscreenNotice._js_yes()` evaluates `(expr) ? 'yes' : 'no'`.
- Playwright: `page.close(run_before_unload=True)` showed no `beforeunload` dialog here; navigating
  away (`page.goto("about:blank")`) after a click does. Software WebGL is slow: give it 30 s.
- `test_m1.gd` deep-snow / exit-ramp checks failed once (3 FAILs) under heavy load in the cloud,
  then passed 4× in a row (also without the change being tested) – re-run before suspecting code.
- **Trench line (L1):** many tests teleport the player / soldiers to fixed trench spots
  ((-30, 61), (-10, 61), (10, 61), (50/70/90, 61), bunker front x = -6…6 at z = 64, exits at
  x = ±40 / ±80 at z = 64; L3: at ±40 the communication trenches start, the exit ramps are only at ±80). The line in `TRENCH_XZ` deliberately passes all of them – keep that
  when editing it (`test_l1.gd` checks the rest). The 6 m straight at x = -34…-28 is the
  longest straight the walking-speed test can use; the targets of `test_m2.gd` are shot from x = -10
  because the firing position at x = -23.5 blocks the line from the spawn at x = -30.
- (L2) The bunker now faces the enemy on open ground (no pit); test_w1 rays from the gunner's eye are
  only 2 m long (the ground in front would stop a longer -7° ray). Tests that shoot from / stand at
  x = 0 on the ground (test_m2, test_p2) must stay out of the bunker (x -3…3, z 56.75…62.25).
- (L2) A `CSGPolygon3D` used as a SUBTRACTION did NOT cut in the headless bake (no error, hole just
  missing) – the funnel hole is made of three `CSGBox3D` steps instead.
- A `MultiMesh` built in a headless builder run is saved WITHOUT its instance transforms (the
  dummy renderer has no buffer) – the sandbags would be invisible. Merge meshes into one `ArrayMesh`
  instead (`_bags_mesh()`).
- `build_scenes.gd` also rewrites `scenes/game.tscn`, `player.tscn`, `suomi_viewmodel.tscn` and
  `ui/main_menu.tscn` with real differences from the committed versions (hand edits / newer credits
  text): after a build `git checkout` them – only `levels/` and the new materials should change.
- (L3) The navmesh bake box (`filter_baking_aabb`) is stored in `test_level_navmesh.res`: once that file
  exists the builder reuses it, so changing the box in `build_scenes.gd` alone does nothing – `bake_nav.gd`
  sets it before baking (keep both the same). It now reaches z = 118 (communication trenches), which
  also covers the forest behind the line: ~5300 navmesh vertices (was ~3000).
- (L3) The builder re-saves `resources/difficulty/*.tres` WITHOUT their uids – edit those by hand
  (keep the uid lines) and restore the builder's versions; same for `muzzle_flash.tres`,
  `winter_sky.tres`, `winter_theme.tres` (only noise). `scenes/game.tscn` is hand-edited too (WaveSync
  got `retaking`).
- (L3) Soldiers standing in the trench see over the edge (eyes ~0.2 m above the ground): across the
  flat ground a head is visible far away. That is why HOLD sight is short (30/40 m) – the rear spawns
  would otherwise be shot at from the line.
- (V2) The soft snow (`EarthworkSnow`, heap meshes) is picture only. Keep it that way: anything that
  should stop bullets or feet belongs in the CSG / collision shapes, and then the navmesh must be
  re-baked. The lips must stay low (< 0.17 m, `test_v2.gd`): standing eyes are only 0.2 m above the ground.
- (V2) The builder rewrites `levels/baked/snow_*_mesh.res` and `heap_*_mesh.res` on every run (binary,
  the bytes may differ although the mesh is the same) – commit them only when the snow really changed.
- (V2b, owner tested) The first bunker banks left a wedge of snow IN the Maxim's hole: the "keep the
  front clear" mask only became full 0.2 m in front of the wall, and the test only looked at points
  in front of the wall face. Masks around a hole must be complete already inside the wall;
  `test_v2.gd` now casts the gunner's sight lines (straight and ±21°) against the snow mesh.
- (V10b) Headless (dummy renderer): `MultiMesh.get_instance_transform()` returns identity for what
  `set_instance_transform()` just wrote – a test can't read strips back. Keep your own copy of
  the transforms (`TankTracks._placed`).
- (V10b) `get_tree().create_timer(t)` keeps counting while the game is PAUSED (second argument
  `process_always` is true by default), a node's `_process` does not. Two clocks that must agree
  (the corpse timer and the body hand-over) both have to stop in a pause: `create_timer(t, false)`.
- (V10b) A test must not call `Settings.set_quality()`: it SAVES the player's settings file. Set
  `Settings.quality` and emit `Settings.changed` instead.
- **T-26 wheels live in UV2 (T6):** the chassis meshes' second UV channel holds each wheel
  vertex's axle (`import_weapons.py` `bake_t26_wheels`). Never let anything else write UV2 there
  (lightmap unwrap: keep the model's import at "Light Baking: Static", not "Static Lightmaps"),
  and after re-importing the model from the zip check that test_t6 still finds 14 axles per side.
  Not yet checked in Godot (2026-11-16): that the importer keeps TEXCOORD_1 as UV2 unchanged, and
  that the wheels' shadows turn with them (the importer's "shadow mesh" has no UV2).
- Shader random numbers: use whole-number (uint) hashes on `ivec2` cells, not `fract(sin(...))` or
  `fract(p * 123.34)` – those need every float digit and gave seams in Chrome's default path (S1).
- `MultiplayerSynchronizer.replication_interval` is rounded up to whole process frames: 1/60 s
  gives 48 updates/s at 144 fps and 30/s at 60 fps (NET3). Leave it 0 and drop duplicates.
- NET3: a new synced position for something the host moves goes through its `Smoother`
  (`Smoother:net_position`), never `.:position`, and `Smoother:net_stamp` stays the last property.
- Tests: a body made (or moved) just before a raycast may not be in the physics world yet – with
  no physics step in between, the ray flies through it. Headless tests run many frames per physics
  step, so `await frames(2)` is not enough: create targets early or `await get_tree().physics_frame`.
  (test_m2's 100 m shot failed ~1 in 10 this way until 19 Nov 2026.)
- EC1b: NavigationAgent3D `path_desired_distance` 1.0 cuts the corners of the zigzag trench (soldiers stick
  on the inner corner). Path points sit ~0.4 m above the floor, so a distance below ~0.45 m is never reached.
- `test_m3` "enemy fire damages the player" failed once in run_all (27 Nov 2026, SV2 – a picture-only
  change) and passed on 3 reruns: one kneeling soldier sometimes misses for the whole 60 s. Rerun
  before hunting a bug; if it repeats, look at enemy accuracy / the test's time limit.
- (MC3, 2026-12-01) `build_scenes.gd` no longer runs as a whole: it now fails on scripts that use the
  `Settings` autoload (not loaded under `--script`) and stops part-way, after rewriting many scenes, levels,
  materials and ui files with noise. Don't run it: write / edit the .tscn and .tres files by hand (MC2 and
  MC3 did), keep the builder functions in step for documentation. MC3 ran it once to write
  `puukko_viewmodel.tscn` + `puukko.tres`, then `git checkout` everything else it touched.
- (UX5) The main menu has its own builder, `tools/build_main_menu.gd`, which DOES run alone under
  `--script` (it only writes `ui/main_menu.tscn`). The Credits panel text is copied from CREDITS.md at
  build time. `RunSave.clear()` only removes a file the run itself wrote – tests that need "no saved
  run" back up `user://run.cfg`, delete it, and put it back (test_d1, test_ux5, shots_ux5).
- (UX5b) Don't slowly zoom / pan a sharp photo in 2D: a move of less than a pixel per frame makes its
  fine detail shimmer (sharpness measured jumping ±20 % frame to frame with linear filtering, no mipmaps).
  The menu photo stays still.
- `test_airraid` "standing in the open where a bomb lands = dead" failed once in run_all (11 Dec 2026,
  UX5b – a menu-only change; the cloud machine was paused mid-run) and passed on 3 reruns. Rerun
  before hunting a bug.
- (UX7) In the cloud's software GL (xvfb, 1080p) tweens and timers drift apart: a 0.9 s tween fade took
  ~2 s of timer time. Screenshot scripts wait for the state (e.g. the LoadingScreen gone), not a fixed time.
- `test_l3` "x = -40: a path along the trench floor from the rear spawn to the line (0 m, 0 points)" failed
  once in run_all (11 Dec 2026, UX7 – no navigation change) and passed on 3 reruns: the navmesh map was
  probably not synced yet. Rerun before hunting a bug.
- (UX7b) PlayerInput only notices "the mouse was locked again" in `_process`, which doesn't run while the
  tree is paused. The loading screen pauses single player while it waits, so the START click went
  straight into `fire`. Whatever unpauses with a click must call `PlayerInput.block_fire_until_release()`
  (LoadingScreen.start_now() does).
- (UX7) In single player `WaveSpawner` doesn't count down while a `LoadingScreen` exists – a test that starts the game
  through `LoadingScreen.go()` must call `start_now()` (or set `_timer = 0`) before it expects a wave.
- A test that checks a pulsing label (e.g. TrenchAlert, alpha 0.3–1.0 by the clock) must only check "not hidden" (> 0.25): test_ux7 checked > 0.5 and failed on GitHub at a dim moment (fixed 12 Dec 2026).

- WU2 (22 Dec 2026): `CPUParticles3D.restart()` followed by `emitting = false` does NOT remove the particles already
  in the air (the warm-up's 8 m smoke puffs hung in front of the gunner for ~7 s, cutting the snow in a hard line).
  To really empty one: `emitting = false`, then change `amount` (n + 1, then n) – Godot rebuilds the particle list.
  `ArtilleryBarrage.clear_particles(p)`.
- (MP1) `Performance.TIME_PHYSICS_PROCESS` / `TIME_PROCESS` are the SLOWEST step of the last second, not an average
  (about twice too high in the cloud check) – don't add them up per frame. The MB0b "physics ~20 ms" came from that.
- (MP1) `add_theme_color_override` every frame rebuilds the label's theme each time, even with the same colour and
  even while hidden; the same for changing a StyleBox or a label's text twice in a frame. Set only on a change
  (`HUD._set_label_color`): HUD script 453 → 171 µs per frame in the cloud.
- (MP1) Headless Godot keeps no MultiMesh transforms (`get_instance_transform` gives nothing useful).
- T7: `TerrainGenerator.get_height()` is −1.4 over the whole strip z ≈ 52.5–66 (cut away under the earthworks), also where solid
  ground stands in front of the trench: near the trench measure heights with a ray (`Tank._surface`), and find the trench itself
  with rays too (`test_t7._in_trench`; in front of the bunker / middle route it lies at z ≈ 60–64).
- T7: a `material_overlay` is drawn on the mesh as it is – not moved by the surface's own vertex shader (star patterns on wrecks).
- QF1: a one-shot `CPUParticles3D` with `explosiveness` < 1 shows its late starters AGAIN at the starting point after `lifetime` (for
  (1 − explosiveness) × lifetime seconds). Always 1.0 for one-shot effects; spread the speeds instead. `test_qf1` checks all of them.
- L4: a `varying` can only be set in `vertex()` / `fragment()` itself, not in a function they call – so a `.gdshaderinc` that sets varyings must
  contain the whole `vertex()`.
- L4: `DuskLight` preloads `bunker_inside.tres`: deleting that file breaks every script that knows DuskLight (also `build_bunker.gd`).
- L5: relief (a normal map) on a wall that throws no shadow itself: where the wall is turned a little AWAY from the low sun its bumps still catch it and
  the dark side is full of bright specks. `trench_earth.gdshader` `light()` lets the sun in only where the wall itself faces it.
- L5: corners of walls read from a baked CSG mesh differ by a few cm; rounding them to 0.1 m splits some pairs. Snap points closer than 10 cm together.
- F1: the navigation bake reads physics layer 1 only (`geometry_collision_mask`). Obstacles on another layer are silently ignored – the first field mockup's soldiers
  walked straight through the stones. `test_field.gd` checks the ways against every obstacle.
- F1: a static body with hundreds of shapes: use `create_shape_owner()` / `shape_owner_add_shape()` BEFORE adding it to the tree (no nodes, one build).
- F1: things stand all over the field now. A test that needs a free line between two men asks `tools/open_lane.gd` (`x_near`) for a place; heights always from `get_height()`.
- F1: right after loading the walking map needs a moment (~0.3 s, longer on a busy computer): wait until `map_get_path()` gives something (`test_field.gd`).
- F1: don't change scripts while `run_all.gd` runs: every test loads them again.
- `web_smoke_test.py` clicked where the old menu's button was and never opened a battle (UX5 … F1). Now it starts a new campaign and saves `web_game.png` – look at it.
