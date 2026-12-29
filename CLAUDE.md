# CLAUDE.md – Winter War: Summa

Read this first. Each milestone gets its own chat; this file + `notes/` are the memory
between chats. Kept short on purpose: details live in `notes/` – read the note for the area
you work on. Update this file and the right note at the end of every milestone.

## The project
- FPS, Winter War 1939–40, Battle of Summa. Player is a Finnish soldier holding a trench against
  Soviet attacks. Long-term: real Summa terrain (Copernicus
  GLO-30 DEM – Finnish NLS data doesn't cover today's Russia), WebRTC co-op for 2–4 players.
- Godot **4.7.2**, **GDScript only**, **Compatibility renderer** (must export to web/HTML5), Jolt.
- Status: M1–M5, P1–P2, W1–W2, G1–G2, T1–T4 done (T4 = heavy hand-cranked turret), L1 (new trench line + 4 sandbag firing positions), L2 (bunker faces the enemy, trench behind, back door), + Controls screen / Molotov hint, B1 (10 battles with real dates, weather and briefings shown before each battle), B2 (loading screen with a marching soldier), B3 (weather and time of day per battle), A1 (air raid of three SB-2 bombers in battles 4 and 8); battles rebalanced (R1: air raid also in battle 10, tanks in 3/5/7) and a tank-route fix; public
  v0.5.0 on GitHub Pages. L3: two zigzag communication trenches to the rear (x = ±40) with the
  rear (re)spawn points, and battle 6 "retake the trench" (Soviets hold the west half first).
  W3: Suomi cocking handle pulled back + snaps forward when the gun needs cocking (first time
  out each life, empty-drum reload; never when firing), empty cases fly out to the right.
  V1: enemy muzzle flashes a little bigger/brighter + a brief tiny glow, scaled by the battle's darkness.
  D1: a lost battle can be retried and a run continued from the main menu (`RunSave`,
  `user://run.cfg`, saved at each battle held; statistics cover the whole run).
  P3 (review item P1): the 3D picture is capped at 1080 / 900 / 720 lines (High / Medium / Low)
  on big or high-density screens; Settings "3D resolution: Auto / Full".
  V2 (review item V2): soft snow over the box edges of the earthworks – lips on the trench
  edges, drifts at the wall foot, rounded heaps, bunker snow cap + side banks (picture only, no
  collision; `tools/earthwork_snow.gd`, node `EarthworkSnow`).
  V4 (review item V4): sandbags are sagging burlap pillows (texture + normal map, smooth normals)
  that press into each other, with a dark filling inside the wall (`SandbagCore`) – no daylight
  between the bags; collision and loophole unchanged.
  C1: climbing out of the trench – Space at a wall too high to jump onto (0.9–1.7 m) hauls the
  soldier over the edge in 1 s, hands busy (`ClimbHandler`, Player child `Climb`, synced
  `Player.is_climbing`); owner: not with a lit bottle, also from a crouch, no help text.
  T5: tanks and wrecks stop ENEMY bullets, shells, sight and the 45 mm blast too (physics layer
  5 "armour", `Tank.SIGHT_MASK` / `BULLET_MASK`) – a wreck is cover for the player.
  D9 (review item D9): hit zones for the player's bullets – head ×4, legs ×0.6, worked out from
  where on the soldier's one capsule the bullet lands (`Enemy.hit_zone_at`, numbers in
  `EnemyData`); a head shot adds a ring to the hit marker (`hit_confirmed(killed, zone)`).
  V10b (review item V10, steps 3–4): the fallen stay on the field – a body is handed to the
  `BodyKeeper` (node `Bodies`) 3 s after the fall, as a plain picture; caps 36 / 24 / 12 per
  quality, the newest 12 stay for the next day with a little snow on them – and tanks leave
  tracks (`TankTracks`, one MultiMesh of pooled strips, cleared at the day change).
  V10a (review item V10, steps 1–2): the spruces sway (vertex shader, TIME) and the clouds drift
  (`cloud_offset`, moved 8×/s by DuskLight – never TIME in the sky shader); strength from each
  battle's `WeatherData.wind`.
  T6: running tracks and turning wheels – `TrackAnimator` (tank child node, picture only, every
  computer by itself) reads the hull's real movement, left/right track = forward ∓ turn × half
  gauge; link picture slides (`tank_track.gdshader`, + snow/dirt), wheels turn around axles
  baked into the model's UV2 (`tank_wheels.gdshader`, `import_weapons.py --t26-wheels`).
  P4: web build loads the battle's files one by one with frames in between (no more 10 s
  "Page unresponsive" freeze while reading); photo + briefing fade away at the click prompt.
  S1: sky noise uses a whole-number hash – fix for straight seams / blocks on the sky in Chrome
  (Windows/AMD default path) – owner confirmed it works. Public v0.9.1 (P4 + S1).
  AR1: first-person arms in winter clothing – baggy folded ivory snow-smock sleeves, grey wool
  cuff, thick grey-ivory trigger-finger mittens, baked dirt/wear, own matte shader (one draw call);
  steps AR2–AR6 planned in project doc `claude/plan-arms-winter-clothing.md`.
  AR2: smooth elbow, twist spread, a moving trigger finger (outside the guard / on the guard /
  on the trigger / round the knob), Maxim thumbs press while firing.
  AR3: Mosin bolt hand palm-down over the knob (turns a third, curved path), Suomi left hand
  cups the drum's front-lower edge.
  GR1: Soviet hand grenades – riflemen/officers carry 1–2 F-1s, throw them (6–28 m) at a Finn seen /
  heard a moment ago, also at the bunker's firing hole / back door; host works out the whole bouncing
  flight and sends it to everyone; blast needs a clear line (trench wall / bunker / wreck protect);
  friendly fire; max 2 live, 4 s apart; HUD grenade icon only (`GrenadeManager`, `GrenadeWarning`).
  GR2: F next to a live grenade (1.5 m) snatches it up and throws it back (~20 m, fuse keeps running,
  kills count for you; `GrenadeGrabHandler`, child `GrenadeGrab` made in code); [F] key on its icon;
  end screen + saved run count "Grenades thrown back".
  GR3: in the trench a soldier throws only round a corner (a Finn he can't see but knows of, ≥ 8 m).
  NET1 (review item A1, step 1): co-op over ENet – Host / Join Co-op lobby (desktop only, port
  7777, 2–4), load gate (host waits paused until every computer has loaded), launch options
  `--coop-host` / `--coop-join` / `--coop-wave=N` for two windows on one PC; co-op never touches the
  saved run.
  NET2 (A1 step 2): `tools/soak_coop.gd` scenario + `notes/coop-issues.md`; the next battle waits
  until every player closed his day screen; host's end screen "Retry battle n" / "New game" for all;
  host's Main menu warns it ends the battle for everyone; free respawn spot; `--mute`.
  NET2b: the other players are Finnish soldiers, not grey capsules (`PlayerBody`, Player child `Body`
  made in code, own body hidden; mesh `FinnMesh` – M/39 fur hat, dirty off-white snow smock + trousers,
  Mosin / Suomi – on the Soviets' skeleton; posed only from state already synced; shared arm IK
  `SoldierMesh.reach`).
  NET3: Soviets, tanks and other players glide on a guest's computer (`NetSmoother`, child
  `Smoother`; StateSync sends `Smoother:net_position/net_quat` + `net_stamp` LAST; ~35 ms delay on a
  LAN, own player never delayed; lag simulator `--net-lag/--net-jitter/--net-loss`).
  EX1: Windows desktop export preset (`.exe` + `.pck`, unsigned) for co-op with a friend on the same
  network – private builds, not releases (RELEASES.md "Windows build", `tools/windows_readme.txt`).
  TR1 (review item P3): the drawn ground is 4 × 4 tiles (`GroundTiles`) so tiles behind you are
  skipped – ~28 % fewer triangles on the benchmark flight; never LOD on the ground (owner: far
  soldiers must not look sunk in / floating); collision + navmesh unchanged.
  A7 (review item A7): `tools/run_all.gd` runs every test in `tools/tests.cfg` in its own Godot,
  judges the output (FAIL lines, script errors, missing end line, time limit), exit code 1 on a
  failure; GitHub Actions runs it on every push (not the manual co-op soak, no web export) –
  first GitHub run green (20 Nov 2026).
  TC1: Soviets in the trench at the limit (6 on every difficulty) start a 30 s countdown – kill them
  below it and the clock resets, run out and the line is broken; no hard cap (`breach_time_left`).
  Public v0.11.0 (TC1 + TR1).
  V10c: bodies 24 / 24 / 36 per quality, the newest 24 stay overnight – baked (pose frozen, no
  skeleton) and glued into batches of ≤ 6 (`BodyBatch…`, one draw call each: 24 bodies ≈ +5 draw
  calls instead of +23); max 24 soldiers alive on every difficulty (was 16); far soldiers posed every
  2nd / 3rd frame (60 / 120 m).
  EC1: Soviets in the trench go mostly crouched towards a Finn down low (80 % of the time, 2.2 m/s,
  short upright dashes) and fire from the crouch; hitbox 1.3 m, head below the trench edge
  (synced `Enemy.is_crouching`); upright towards a Finn on open ground and to throw.
  EC1b: in the trench soldiers keep ~1 m apart (soft push, `_keep_apart`), follow the path tightly so
  they don't stick on the zigzag corners, move up on a Finn in sight > 10 m (shoot 1–2, advance 2–3 s),
  see from a fixed crouch/stand eye height, keep a pose ≥ 0.5 s.
  SV1: the Soviet soldier has a face (shaped head, nose, ears, neutral painted face texture,
  `soldier_face.png`) and 4 new bones at the end – hands (fists) and feet that bend at the ankle (flat
  when crouching, on the toes when kneeling); 16 bones, one draw call. Plan for
  SV2 (greatcoat) and HR1–HR4 (hit reactions; owner: brief slow-down / going down, blood) in project
  doc `claude/plan-soldier-polish.md`.
  SV1b: rounder soldiers, Soviets and co-op Finns – oval chests into round shoulder caps, rounded
  boots, the budenovka / officer's cap with bulging sides and curved peaks (`SoldierMesh._lathe`,
  `_grid`, `_brim`, `_band`, `_rounded_foot`); ≤ 1 450 triangles, one draw call.
  SV2: the greatcoat – long flaring skirt to mid-calf with soft folds, back pleat, front edge,
  fold-down collar with crimson tabs, 8-sided sleeves with round elbows and turned-back cuffs, belt
  buckle; ≤ 1 650 triangles (`_skirt_grid`, `_strip`).
  HR1: hit information to every computer – `show_hit(zone, from_yaw, strength)` + reliable
  `show_death(zone, from_yaw, cause)` sent before DEAD (`Enemy.DamageCause` BULLET / FIRE / BLAST,
  yaw = one byte `Enemy.pack_yaw`); the flinch leans away from the shot, bigger for a harder hit.
  HR2: wound reactions – host picks body / stumble / legs / low / blast (`Enemy.Reaction`, byte in
  the now reliable `show_hit`), soldier "reels" (no aim/fire/throw, step back / slower / stopped;
  ≤ 1.5 s in a row, then 1 s immune; numbers in `EnemyData`), clips as data in `SoldierClips` laid on
  top of the pose; blood spray + drops (one MultiMesh) via `ImpactEffects.spawn_blood`, Settings
  "Blood" switch (`Settings.show_blood`, On).
  HR3: deaths fall the right way – host picks `Enemy.Death` (stagger away from the shot, crumple,
  knee, run, kneel, fire, blast, prone, slump) + fall direction with wall / trench-edge rays, sends
  it in `show_death`; whole-pose clips in `SoldierClips.deaths()` (snapshot start, front / back
  variants turned to the exact way), rifle drops into the snow, body on the slope, thud at contact,
  growing blood stain (one MultiMesh, cleared at the day change); `body_after` 3.5 s.
  HR4: polish – a small settle bounce after landing, the rifle hops once, snow puffs where he lands
  (the bullet-hit snow spray pool), `death…` recordings as the last cry (silent until the owner adds them).
  MC1: close combat, rifle-butt blow – V / middle mouse swings the gun, the butt forward at head height;
  host hits the nearest Soviet within 1.8 m in front (no walls between), 35 damage (owner: three blows
  kill) + `Reaction.BLOW` (no blood); "Melee kills" on the end screen / saved run (`MeleeHandler`,
  Player child `Melee` made in code; `DamageCause.MELEE`). Plan MC2 (Soviet bayonet, a thrust kills
  slowly – no escape), MC3 (puukko on key 1, Mosin 2, Suomi 3), MC4 (dramatic bayonet death) in
  project doc `claude/plan-melee.md`.
  MC2: Soviet bayonet charge – riflemen in the trench fight / holding charge a Finn in sight ≤ 8 m: run
  in, 0.4 s wind-up (the warning), thrust (2 m, same height, no wall); a hit = `Player.is_bayoneted`
  (pinned, dies over 3 s, no escape – killing the Soviet doesn't help). A shot / rifle-butt blow stops a
  charge. Synced `Enemy.bayonet_phase` (`BayonetPhase`) + `Player.is_bayoneted`. Details `notes/battle.md`.
  MC3: the puukko – key 1 (loadout slot 2, `WeaponController.KNIFE_SLOT`; Mosin key 2 = slot 0, Suomi
  key 3 = slot 1, `PlayerInput.WEAPON_KEYS`); fire / V stabs: 1.3 m, 70 front, 100 from behind or into a
  reeling soldier (`DamageCause.KNIFE`, blood, no stagger). Model from `assets_source/finnish_sami_knife/`
  via `tools/import_weapons.py --puukko`. `build_scenes.gd` can't be run as a whole any more (gotchas).
  MC4: the dramatic bayonet death – a 5 s scene on your screen (`BayonetDeathScene`, Player child
  "BayonetDeath", runs on every computer from `is_bayoneted`): down to the rifle, hands on his barrel, up
  to his face, he pulls it out at 3.2 s, knees, fall, black; no mouse look, nothing cuts it short.
  Heartbeat / grunt recordings: owner later. Details `notes/battle.md`.
  UX5 (plan `claude/plan-ui-polish.md`, review `claude/review-ui-2026-12-11.md`): new main menu – SA-kuva
  144608 photo (baked grey/dark, still – UX5b: a slow zoom shimmered), menu on the left: big cream CONTINUE ("Battle n · date ·
  difficulty") or NEW CAMPAIGN, Co-op panel (Host / Join), links; New campaign = 3 difficulty cards + "RUN
  WILL BE LOST" question; Benchmark inside Settings (+ section headings, help follows the quality); Sound
  on/off (wind, `Settings.menu_sound`). Built by `tools/build_main_menu.gd` (runs alone). Details
  `notes/day-screen.md`.
  UX7 (plan `claude/plan-ux7-into-battle.md`): loading screen in the menu's style – the battle's photo full
  screen, date / weather / briefing on the left, the owner's phrases above a thin bar (no march), START
  BATTLE n (single player waits on the desktop too), fade in from black; banner at the top with the date,
  no enemy list, top HUD block waits while it is up; countdown waits for START; briefing photos 1920 px.
  UX5c: the menu's three photos crossfade (dugout a_128 first, field, bunker; 30 s + 5 s fade, paused
  under a panel, next visit = next photo); version-B choices (no border until selected, white border +
  sliding shade `menu_sweep.gdshader`). Web budget (README, owner 12 Dec): ≤ 100 MB / target ≤ 30 MB
  compressed, loading time + runtime performance first.
  UX5d: white buttons everywhere in the menus (thin white border; START with the sliding shade; chosen
  difficulty card = bright white border). UX5e: the highlight stays where the mouse last pointed (a
  link: white underline; no flash in the gaps); all selection frames white.
  UX8: the main menu on a phone / tablet (browser, touch screen and no mouse / touchpad – laptops and
  bigger screens unchanged): centred, bigger, the owner's "designed for keyboard and mouse" note in a white
  frame, cards one under another; upright laid out for 720 × 1280 (`PhoneLayout`, made in code). Details
  `notes/day-screen.md`.
  Public v0.14.0 (UX8).
  Next (owner, 19 Dec): the MOBILE BUNKER BATTLE MB0–MB4 – a phone-only battle on the Maxim with gyro aiming;
  owner decisions + plan in project doc `claude/plan-mobile-bunker-battle.md` (start with MB0: phone speed + gyro
  test page – BUILT: `lab/`, "Web Lab" preset, published only from the separate repo WinterWar-lab, see
  `notes/tools.md` "MB0 mobile lab"; owner's phone, 19 Dec: Mali-G51 / Firefox ≈ 30 fps, CPU-bound (physics + draw calls) → MB0 passed with
  conditions, results in the plan doc section 10; gyro axis order fixed; MB0b series 20 Dec: 12 alive + physics
  30/s + bodies / hit effects hidden = 32 fps in Chrome → gate passed; physics ~20 ms/frame is the main cost and does
  not shrink with fewer soldiers – plan doc section 11)
  MB1 (20 Dec): touch controls for the Maxim – `TouchControls` (Player child "Touch": FIRE hold + drag, SIGHTS
  toggle, BELT, II pause, finger-drag aim, "Turn your phone sideways" + paused) and `GyroInput` (child "Gyro",
  phone turning speed → look, 1:1, × sights slow-down), made ONLY when the static `TouchControls.active` is set (the
  lab's "MB1 – Try the Maxim" now, the mobile battle in MB2) – campaign / desktop / co-op never. `PlayerInput` touch
  branch (fire / sights / belt from the buttons, never from mouse actions – a tap is also a click); the pause menu
  doesn't open by itself in touch mode (no mouse lock on a phone). Crouch + Throw back → MB2.
  MB2 (20 Dec): the mobile battle – `MobileBattle` (Game child, only when the static `MobileBattle.active`; the lab
  button now, the phone menu in MB3): `resources/battles/mobile_bunker.tres` (5 waves, got-past limit 5), spawns +
  attack points moved into the Maxim's ±21° field of fire, a Soviet in the trench = got past (removed; 5 = lost),
  the gunner's death = lost, no day screen / reset between waves, weather 13 Feb 1940 (battle 9 → 10's dusk), no
  air raid, CROUCH on the gun (no fire, safe from shells, grenade ≤ 30) and THROW BACK from the gun, phone profile
  (physics 30/s, 540 lines, Low in memory, small effect pools). Details `notes/battle.md` "The mobile battle".
  MB3 (20 Dec): the battle's screens – phone menu (campaign / co-op hidden, the battle button, the note's 2nd
  line), touch Controls list, loading screen with the owner's photo (SA-kuva 144604) / date / name / tip, first-time
  hints, big pause buttons, end screen (owner's won / lost texts, stats incl. head shots, best on this phone in
  `user://mobile.cfg`, Play again / End, the full-game note + address + Share). Owner's texts are constants in
  `MobileBattle`. Details `notes/day-screen.md` "The mobile battle's screens".
  MB4 (20 Dec, step 1): harder battle – waves 10 · 12+1O · 14+1O+1MG+barrage · 16+2O+2MG · 22+3O+2MG+barrage, groups
  every 2 s (3–4), half the wait at the gate, aim ×0.85; the Maxim's receiver box (`GunCollision`) is off in the
  mobile battle – it hid the gunner's whole head, no Soviet bullet could reach him; ducked = safe from bullets
  (`MobileBattle.covers_gunner`). Lab dip-finder (`lab/lab_dips.gd`, list + Copy on the end screen); robot-gunner
  balance check `tools/balance_mb4.gd`. Campaign NOT changed (its gunner is equally untouchable – owner to decide).
  MB4b: in the mobile battle the Soviets see only as far as the fog lets you (`MobileBattle.FOG_SIGHT` / fog
  density, ≈ 84 m at the start), fog base 0.0035 (High's, thinner than Low's); no "hold Esc" fullscreen notice
  on phones / in the mobile battle.
  FG1 (owner): campaign on Low / Medium – the weather's enemy sight (`visibility_m`, set by eye on High) shrinks
  with the preset's denser fog (× 0.0035 / preset fog: Low ≈ ×0.58, Medium ≈ ×0.78; `DuskLight._set_enemy_sight`).
  MB4c (iPhone tester: "Turn your phone sideways" stuck, picture turned behind it): lab page keeps the canvas out
  of the page flow (`#canvas` position fixed !important, `finish_lab_build.py`) + re-reads the size after a turn;
  TouchControls asks the browser (matchMedia portrait) instead of the canvas size; GyroInput learns the browser's
  axis order from the first quick turns (turning speed vs gravity, `order_from`). Production page has the same
  fix since v0.15.0 (not yet confirmed on an iPhone).
  MB4d (owner: grenade blasts heavy on the phone; lowest second 15 fps): in the mobile battle a shell / grenade
  blast has no flash light (a light redraws everything lit around it; its first use stalled 1.4 s in the cloud),
  half the earth / snow / smoke puffs, and one blast is drawn in the shader warm-up (`ArtilleryBarrage.warm_up_blast`
  / `clear_warm_up`). FG2 (owner): the campaign's shader warm-up draws one blast too (with its light).
  WU1 (owner's phone dip list, 22 Dec: worst frames 250–300 ms at wave 1, first Maxim burst, first shell, first
  enemy fire): the loading warm-up (`ShaderWarmup`) didn't prepare the effects – (1) short sprays died before the
  slow first warm-up frame was drawn, (2) in the mobile battle everything sat in front of the SPAWN, 30 m from the
  Maxim (behind you), (3) lit things need a variant with and without a lamp near. Now models follow the camera,
  short effects are shown again every frame, every other frame without flash lights, until 4 quick frames in a row
  (max 120); + Maxim flash/smoke, blood, stain, landing puff. Cloud, cold shader cache: every first use 0.3–0.7 s
  → none (`tools/first_use_check.gd`). Campaign gets it too.
  MB4f (owner: gyro inverted on Android after MB4c): the axis-order vote (turning speed vs gravity) was fooled by
  tipping the phone up/down. Now physics: seen from the phone gravity turns as dg = -w x g; the order whose w explains
  how gravity moved wins (no vote from turning round the up/down line; until decided, `xyz_order` = his Android).
  Simulated 6 400 runs (noise, both g signs, ms/s intervals): none wrong, ~2–6 s of aiming. Owner's phone after
  WU1: lowest second 21–24 fps, 0 seconds below 20, worst frames 60–136 ms.
  WU2 (owner: "unrealistic smog with a hard line in the first 5 s"): the warm-up blast's smoke column (FG2/WU1) was
  never cleared – `restart()` + `emitting = false` doesn't empty a CPUParticles3D; `ArtilleryBarrage.clear_particles`
  changes `amount` (n+1, n), which does. Also the Maxim's warm-up smoke. Campaign had it too since FG2.
  MP1 (23 Dec; review `claude/review-mobile-performance-2026-12-23.md`, owner picked two items): the Maxim is drawn in
  6 draw calls instead of 27, same picture (`MountedGun._simplify_model`: joined parts, belt as MultiMesh), and the
  HUD changes a label's colour / text only when it really changes (HUD script −62 % in the cloud). Campaign too.
  "Physics ~20 ms" above was a wrong reading (Godot's monitor = the slowest step of a second, see gotchas).
  W4 (23 Dec, owner chose mockup A): the bunker's Maxim stands on the Finnish M/21 tripod on a gun table (spare belt
  boxes + water can on the shelf), no wheels; cradle turns with the gun; built by `tools/build_maxim_mount.gd`, 5 draw
  calls for gun + mount. Campaign too. W4b / W4c: the belt really runs (`gun_belt.gd`): one step per round, empty on the
  left, growing into a pile on the table; a reload clears it away and brings a new one. Details `notes/weapons.md` W4.
  W5 (24 Dec, owner's picture + mockup): the Maxim's real handgrip – checkered dark brown grips, steel plate, hinged thumb
  trigger both thumbs press while firing and let go of on release; own closed mittens (second arms mesh) on the gun, open
  right hand for a new belt; built by `tools/build_maxim_grip.gd`, +3 draw calls. Campaign too. Details `notes/weapons.md` W5.
  MP2b (23 Dec, owner's dip lists; plan `claude/plan-mp2b-smoother-battle.md`): the fallen are put away one small job per
  frame, a group of Soviets comes out one man per frame, officer / machine gunner / the mobile battle's sounds are
  prepared while loading, soldiers' alike corners stored once (a third of the corners, same picture). Details
  `notes/soldiers-effects-sound.md` "MP2b".
  MP2c / MP2d (owner's phone, 23 Dec: battle 2 worst frame 67 ms, battle 1 134 + 124 ms, each "1 new shader"): the dip
  list splits a slow frame into physics / scripts / drawing / browser and names a new shader; the loading warm-up draws
  one tiny sample of EVERY material, with and without a lamp (`ShaderWarmup._make_samples`, node `ShaderSamples`) – the
  spruces beside a muzzle flash had been missing; no tank in the mobile battle's warm-up. Campaign too.
  UX9 (25 Dec, owner-approved mockup): the controls picture – a drawn keyboard + mouse (`ControlsPicture`, made in code, key →
  action read from the Input Map) on the loading screen of a NEW campaign only (`LoadingScreen.is_new_campaign`; Close / Show
  controls, clicks on it never start the battle) and in Controls (main + pause menu) instead of the text list; phones keep the
  touch list. Details `notes/day-screen.md` "UX9".
  T7 (26 Dec, owner): the SMK heavy tank, battle 3 only (one SMK + one T-26): same `tank.gd`, scene `soviet_smk.tscn`, his Sketchfab
  model rebuilt from 2.36 million to 7,565 triangles (`tools/smk/`); a mine at the end of its route breaks the left track, it stays
  there and keeps shooting; two Molotovs on the engine deck stop it (`WaveData.heavy_tanks`, `Tank.mine_at_end`, `molotovs_needed`).
  T8 (27 Dec): its front turret looks, turns (±100°) and fires by itself – 45 mm (only standing) + machine gun (`SecondTurret`, SMK child
  `Turret2`); at least 2.5 s between any two shells. Details `notes/tank-and-molotov.md` "SMK heavy tank (T7)" / "front turret (T8)".
  QF1 (27 Dec): the small bugs Q1–Q6 of the review of 26 Dec (project doc `claude/review-2026-12-26.md`): no smoke coming back after an
  explosion, no scorch mark hanging over the trench, Molotov text inside the screen with the right keys, a readable trench alert, nothing
  showing through the pause menu / end screen, no prompt at a crate when you are full. Details `notes/milestones.md` "QF1".
  UX10 (28 Dec, owner-approved mockup): the browser's download page shows the menu's dugout photo + title + bar ("42 % · 14 of 33 MB"),
  then the menu takes over in the same place (`web/shell_template.html` → `tools/make_web_shell.py` → `web/shell.html`; change the menu's
  title / photo → change it too); upright phone: photo at 62 %; NEW CAMPAIGN says only "10 battles". Details
  `notes/day-screen.md` "UX10".
  L4 (28 Dec, owner's photo SA-kuva 65411 + mockups): the Maxim's bunker is a real log bunker – round peeled logs, beams on posts, plank floor,
  door posts with spiked planks, plank-lined firing hole; bark cut out of his photo, light worked out beforehand (`tools/bunker/`,
  `tools/build_bunker.gd`, `scripts/world/bunker_room.gd`). Picture only, plus collision for the plank floor (3 cm) and the beams. Details
  `notes/graphics-and-web.md` "The log bunker (L4)".
  Public v0.18.0 (29 Dec: F1). Before: v0.17.0 (28 Dec: L4, L5), v0.16.1 (28 Dec: UX10), v0.16.0 (27 Dec: T7, T8, QF1), v0.15.0 (25 Dec: the mobile battle MB1–MB4 + MP1–MP2d, W4, W5, UX9; Web preset now also
  with phone textures).
  L5 (28 Dec, owner-approved mockup): the trench "dug in a hurry" – log walls at the bunker / firing positions / ammunition niche, half finished walls
  beside them, bare earth elsewhere, ragged edge, slatted walkway; 12 pieces, picture only; bullets in bare earth throw soil (`tools/trench/`,
  `tools/build_trench.gd`, `scripts/world/trench_walls.gd`). Details `notes/graphics-and-web.md` "The trench dug in a hurry (L5)".
  F1 (29 Dec, owner-approved mockups; plan `claude/plan-battlefield-look.md`): the battlefield – tank stones with five gaps, wire, boulders, stumps, shot-off trunks, logs, craters, a road
  with telegraph poles, deep snow (only craters show earth), no lone spruces; made by `tools/build_field.gd` → then ALWAYS `bake_nav.gd`. Stones and wood = physics layer 6 "field"
  (bullets, sight, player – never the soldiers' bodies, so nobody gets stuck), wire = layer 7. DP-27 gunners look for a place with a view (`notes/battle.md`). Details `notes/graphics-and-web.md` "The battlefield in front (F1)". F1b (owner's first test):
  no plants between trench and stones, whole pines only at the forest, bare / broken pines + broken logs on the field; a Soviet who follows you up a ramp no longer gets stuck and still counts
  (`Enemy.has_broken_in()`, `test_ramp.gd`). F1c / F1d: only 105 knee-high bushes, half the heather, a quarter fewer stumps / logs far out. Owner OK, 29 Dec. Next (owner: "wires later"): F1e wire belts at both
  sides of the field (mockup made, project doc), then F2: six tank routes, soldiers use cover.
  L5 OK'd by the owner. Idea he finds interesting, not ordered: the trench wears down battle by battle. Next: play the public version on his phone; MB4 step 2 speed fixes if the dip list shows any. Full touch controls (`claude/plan-mobile-touch.md`) parked.
  Later: owner's choice – the rest of the UI plan (UX1 screen bugs, UX2 battle won → briefing, UX3, UX4 end
  screens, UX6), online co-op ON0–ON5 (plan in Claude Docs, project doc
  `claude/plan-online-coop.md`), AR4 (reloads: Mosin stripper clip, grey cuff reveal), the v0.6.0
  review's list (project doc `claude/review-2026-11-12.md`: U3, U4, D6, P2, V5, …) or wreck cover /
  field cover (idea 0). See `notes/milestones.md`.

## Working with the owner
- **Privacy:** never put the owner's real name, e-mail or personal details in any project file,
  comment, commit or build. Commits may be authored as `Claude <noreply@anthropic.com>` or as
  the owner's pseudonym `WonderPepe` (repo-local git config) – never with his real name or e-mail.
- Total beginner (coding + Godot): explain important concepts briefly, in plain words.
- Before code for a milestone: show a short plan + node tree and **wait for approval**.
- One milestone at a time, then stop with exact test steps in Godot, then a git commit with a
  clear message. He pushes with GitHub Desktop. Releases only when asked (see RELEASES.md).
- Check `git status` before writing files – never overwrite his own edits.
- If something can't be done well in the web export, say so and suggest an alternative.
- Never reword the owner's own texts (front reports, day-screen texts). Respect recorded owner
  decisions in the notes (e.g. Easy only has fewer riflemen; officers/MGs never change).

## Session setup (Cowork: cloud workspace + owner's computer)
- Get the repo into the cloud: on his computer `git bundle create "Claude outputs/repo.bundle" --all`
  → stage it → `git clone` in the cloud (the bundle is ~60 MB and staging can time out: if his
  `git rev-parse HEAD origin/main` are equal and `git status` is clean, clone the public GitHub
  repo instead). Godot 4.7.2 Linux + Web export templates from
  github.com/godotengine/godot/releases (into `~/.local/share/godot/export_templates/4.7.2.stable/`);
  xvfb for screenshots/GL; Python Playwright for `tools/web_smoke_test.py`.
- Run builder/tests/exports in the cloud copy; deliver changed files as a zip → unzip in his
  folder → `git status`. Cloud commits are scratch only.
- `build_scenes.gd` gives scenes new random `unique_id`s: restore files whose ONLY change is
  `unique_id` lines (`git show HEAD:file > file`) – never binary files (`git diff --numstat`
  shows `-`), or the baked meshes / navmesh are lost. It overwrites scenes: once the owner edits
  a scene in the editor, edit the .tscn instead unless he agrees.
- Git in his folder needs delete permission (lock files): ask once per chat before committing.
  `git fsck` "unable to mmap" errors there are a mount quirk, objects are fine.
- freesound.org is not reachable from the cloud – the owner downloads sounds into `assets_source/`.
- Clean up your temporary files in `Claude outputs/` at the end.

## Commands
- All tests (A7): `godot --headless --path . --script tools/run_all.gd` (in the cloud under
  `xvfb-run -a` so `test_mouse` gets a window; `-- --quick`, `-- --only t5,d9`, `-- --all`). List +
  time limits: `tools/tests.cfg` – **a new test gets a line there**. Logs: `tools/test_logs/`.
  **Run all tests before every commit.** GitHub runs the same on every push
  (`.github/workflows/tests.yml`, ✅ / ❌ beside the commit).
- One test: `godot --headless --path . --script tools/run.gd -- tools/test_m1.gd` (plain Nodes via
  the launcher, because `--script` files compile before autoloads exist). Tools: `notes/tools.md`.
- New `class_name` or new audio files: run `godot --headless --import` first.
- Windows export: `godot --headless --path . --export-release "Windows Desktop" export/windows/WinterWarSumma.exe`
  (`mkdir -p export/windows` first; needs the windows templates).
- Web export (`mkdir -p export/web` first in a fresh clone): `godot --headless --path . --export-release "Web" export/web/index.html`, then
  `python3 tools/web_smoke_test.py`, `python3 tools/web_download_test.py` and `tools/check_web_pack.gd`.
- Shader errors only show with a real GL window (xvfb + `--rendering-driver opengl3`).

## Rules that are easy to break
- Multiplayer-ready always: single player = host (peer 1); host is authority for AI, hits,
  damage, spawning, game state; use the `players` group, never a "the player" singleton; UI only
  reads state. Details: `notes/architecture.md`.
- Synced enums (Enemy State, Tank State, Molotov phase…): add new values at the END.
- Positions of things the host moves are synced through their `Smoother` (`Smoother:net_position`),
  never `.:position`; `Smoother:net_stamp` stays the LAST synced property (NET3).
- `@export` PackedStringArray defaults must be `= PackedStringArray()`, not `[]` (export bug).
- Every new particle effect must go through `ImpactEffects.web_fallback()` (particle colours
  render black in WebGL / on AMD).
- New `project.godot` settings, autoloads or `class_name`s: tell the owner **Project → Reload
  Current Project**.
- Level geometry or the battlefield changed → re-bake the navmesh (`tools/bake_nav.gd`; it reads physics layer 1 only).
- Keep new art within the README's performance budget (web: ≤ 100 MB / target ≤ 30 MB compressed; may be
  exceeded for clear visual / gameplay gains – loading time and runtime performance first); web limits:
  `notes/graphics-and-web.md`.

## Notes index (`notes/`, ignored by Godot)
- `milestones.md` – milestone history, owner decisions per milestone, development ideas
- `coop-issues.md` – co-op: what works, what breaks, status (NET2)
- `architecture.md` – multiplayer architecture, co-op connection + load gate (NET1) + retry / day-screen hold (NET2), conventions, groups, physics layers, map coordinates
- `graphics-and-web.md` – web export limits, quality presets, P1 graphics (sky, snow, forest LOD), weather per battle (B3), motion: spruce sway + cloud drift (V10a), ground tiles (TR1), the log bunker (L4), trench walls (L5), the battlefield (F1)
- `weapons.md` – Mosin/Suomi view models, Maxim, first-person arms (W1, W2, AR1 clothing), Suomi cocking handle + cases (W3), hit zones (D9), rifle-butt blow (MC1), puukko (MC3), Maxim draw calls (MP1), tripod + table (W4), handgrip + thumb trigger (W5)
- `soldiers-effects-sound.md` – soldier mesh/poses, impact effects, audio buses, background sounds, bodies that stay (V10b) + baked body batches (V10c), Finnish soldier body for the other players (NET2b), hit information (HR1), wound reactions + blood (HR2), death falls (HR3) + settle / puffs / last cry (HR4)
- `battle.md` – MatchDirector, assault, ammo/bandages, dusk, waves, suppression, officers, MGs, artillery, air raid (A1), saved run / retry / continue (D1), hand grenades (GR1) + throwing them back (GR2) + round a corner in the trench (GR3), trench countdown (TC1), bayonet charge (MC2) + death scene (MC4)
- `day-screen.md` – main menu (UX5), controls picture (UX9), the browser's download page (UX10), battle briefings (B1), photos, day screen
- `tank-and-molotov.md` – T-26 tank (T1), Molotov cocktail (T2), tanks in the waves (T3), turret feel (T4), armour stops enemy fire (T5), climbing out of the trench (C1), tank tracks (V10b), running tracks + turning wheels (T6), SMK heavy tank (T7) + its front turret (T8)
- `gotchas.md` – full list of lessons learned
- `tools.md` – helper tools and tests
