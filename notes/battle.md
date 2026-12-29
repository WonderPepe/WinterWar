# Battle, waves, enemy pressure, artillery (G1, G2)

Moved from CLAUDE.md (2026-11-01). Read when working on this area; keep it up to date.

## The battle (G1) – how it is built
- `MatchDirector` (Game/MatchDirector, group `match_director`, synced by MatchSync with
  `delta_interval = 0.25`): host applies `DifficultyData` (`Settings.difficulty`, chosen in the
  main menu) to WaveSpawner (`base_enemies`, `enemies_added_per_wave`, `max_waves`),
  `Game.respawn_time`, `Enemy.spread_multiplier` and `Enemy.damage_multiplier` (static). Counts living enemies with
  `is_in_trench()` (y < -0.85 and z > 48) 4×/s → `in_trench`; ≥ `trench_limit` (6 on every
  difficulty since TC1) starts a `trench_clear_time` (30 s) countdown, `breach_time_left` (synced,
  -1 = none); below the limit → -1 (next time the full 30 s again); reaches 0 → DEFEAT. No hard cap.
  `wave_cleared(n)` → heal all players, n ≥ `waves_to_win` → VICTORY. `end_match()` stops the
  spawner (`active = false`) and `freeze()`s enemies. HUD opens `EndScreen` when `is_over()`;
  single player pauses the tree; PauseMenu stays closed while the match is over.
  The benchmark disables the director (`set_process(false)`, `max_waves = 0`, spread 1.0).
- Enemy `State.ASSAULT` (added at the END of the enum – it is synced as a number): PATROL/ALERT/
  ATTACK at the attack point → `_hold_at_goal()` for `assault_hold_min…max` s → `_begin_assault()`
  picks the nearest `trench_entry` NavigationLink3D (10 of them, one per ~20 m of trench, chosen by `_entry_legs()`: ground → floor, one-way;
  the navmesh already had the trench floor as its own island) → runs there, the link makes the path
  drop into the trench → `_trench_fight()`: nearest living player, shoot when in sight (no spotting
  delay, `trench_fire_interval_*`), else follow the navmesh. Stuck > 1 s → step aside (landed on
  someone). `hear_noise` / `take_damage` don't pull an assaulting soldier out of ASSAULT.
- EC1: in the trench he goes **mostly crouched** towards a Finn down low (80 %, 2.2 m/s, short upright
  dashes) and fires from the crouch; upright towards a Finn on open ground and to throw. See milestones EC1.
- EC1b: in the trench: keep ~1 m apart, tight path following (corners), move up on a Finn in sight > 10 m.
- Navmesh vertices sit ~0.4 m above the surface: the trench floor shows up at y ≈ -1.0, not -1.4.
- Ammo crates: `scenes/props/ammo_crate.tscn` (group `ammo_crates`): one in a CSG niche
  (`AmmoNiche`, `_ammo_niche()` in the builder) next to the first spawn, one in the bunker.
  F (Player `_handle_mounted_gun`): a usable gun wins, else the nearest crate → `resupply()` →
  `refill_reserve()` + bandages, `notify_resupplied` RPC → HUD message.
- Bandages: Player `bandages` / `is_bandaging` (StateSync), `request_bandage` (B) on PlayerInput;
  WeaponController can't fire/aim while bandaging and lowers the gun.
- StateSync now also syncs `is_dead`, `kills`, `deaths` (were missing – would have broken co-op),
  WeaponSync `shots_fired` / `shots_hit` (end-screen statistics, counted in `resolve_shot`).
- `DuskLight` (Game/Dusk) – since B3 it applies the WEATHER of the current battle, not a slow sunset:
  see `graphics-and-web.md` ("Weather and time of day (B3)"). It still duplicates the Environment,
  Sky and sky ShaderMaterial at start (never edit the saved resources at runtime – they are cached
  across "Play again"), and changes the look while the day screen is black (`DayScreen.is_black()`).
- `tools/test_g1.gd`, `tools/soak_g1.gd` (real waves at 3× speed vs a god-mode player: with nobody
  shooting, wave 1 breaks the line after ~2.5 min), `tools/shots_g1.gd`.
- Measured (G1, xvfb): ~177 draw calls average (crates add a few).

## Pressure (G2) – how it is built
- Three enemy scenes (all `enemy.gd`, `MultiplayerSpawner` lists all three): `soviet_rifleman`,
  `soviet_officer`, `soviet_mg_gunner`. `EnemyData.kind` (RIFLEMAN / OFFICER / MG_GUNNER) picks the
  body: `SoldierMesh.get_mesh(kind)` (cached per kind; officer = peaked cap, strap, holster, map
  case, TT pistol; gunner = DP-27 on the rifle bone) and `SoldierMesh.muzzle_for(kind)`.
  `EnemyData.fire_sound` (+ pitch) / `fire_sound_recording` ("dp27") override the scene's shot sound.
- **G2 timers use the soldier's own game clock** (`_clock += delta`, `_now()`), not
  `Time.get_ticks_msec()` (the older shot timers still do) – so tests at `Engine.time_scale` work.
- Suppression (host only, not synced): `WeaponController.resolve_shot` calls
  `call_group("enemies", "bullet_near", origin, end, w.suppression)` (WeaponData `suppression`:
  Mosin 0.45, Suomi 0.16, Maxim 0.3). Gain falls off with distance (`suppression_radius_m` 3 m),
  × `nerve`, × 0.6 near a living officer, × 0.5 for 4 s after a whistle, × 1.6 while leaderless;
  ignored near the shooter (< 4 m) and in the trench fight. Wounds add `wounded_suppression`.
  Recovers `suppression_recovery`/s after `recovery_delay`. ≥ `prone_threshold` (0.35) → prone,
  < half of it → up again; ≥ `pinned_threshold` (0.8) → no firing, aim resets. Spread and shot
  interval scale with suppression. Prone + not pinned for `_prone_patience` (6–10 s) → a 3–5 s dash
  (`_dash_until`), otherwise a lone soldier lay pinned for ever in the soak test.
- `is_prone` is synced (StateSync, ON_CHANGE). Prone: capsule rotated to lie along the body
  (height 1.7, centre y 0.3, z -0.15), eyes at (0, 0.5, -0.7). `_move_to()` refuses to move while
  prone; `_hold_at_goal` doesn't count while prone (no rush). Killed while prone: no fall tween.
- SoldierVisual prone pose: hips at y 0.2 pitched -1.45 rad, chest up 0.3, head up 0.75; the weapon
  target is worked out in SKELETON space (right shoulder + offset, level) and converted into spine
  space with the target hips/spine transforms. Officer: pistol held out / down by his side; left hand
  to the mouth while `_whistle` > 0 (`play_whistle`). Gunner prone: left hand on the butt.
- Officer: `_officer_think` (senses tick) whistles when a comrade within `rally_radius_m` is prone
  (cooldown 9–15 s) → `rally()`; also when he first goes to ATTACK. At his jump-off point
  `_order_assault()` whistles and sends everyone within 1.4 × radius who `can_join_assault()`.
  Death → `lose_leader()` on comrades within 1.5 × radius (+8 s before the rush, more suppression).
  Pistol only within `max_fire_distance_m` (45 m). `play_whistle` RPC (reliable) plays
  `RecordedSounds.pick("officer_whistle")` or `assets/audio/officer_whistle_placeholder.wav`
  (`tools/make_whistle.py`, own RNG – make_sounds.py untouched).
- MG team: the spawner links `gunner.mg_assistant` / `helper.mg_gunner` (host-only references; the
  helper is a rifleman scene). Final gun position (`_mg_final_goal`) = attack point − 5…10 m in z
  (`mg_position_back_min_m` / `_max_m`; was 35 m). "Fire, then move up" (owner 2026-11-02, replaced
  the old "lie down at first sight ≤ 170 m"): `_mg_follow()` (~1×/s) keeps the team
  `mg_follow_back_min/max_m` (5–10 m, random per team) behind the nearest living rifleman/officer
  outside the trench (`_mg_leader()`), never past the final position, never back towards the
  forest, hurrying (`_mg_hurry`) when > 8 m behind. ATTACK + sees a Finn + within its fire range
  of the trench (`mg_fire_range_min/max_m` 80–130 m, random per team; `distance_to_trench()`) →
  `_deploy()`. Deployed: after ≥ `mg_min_fire_time` 8 s (and not changing the pan), once the
  leader is `mg_move_up_m` 20 m further on, the team gets up, catches up (no redeploy before
  `_mg_no_deploy_before_z`) and sets up again. No leader → stays put / walks to the final
  position; at the final position it deploys even without a target. Deployed → own branch
  `_mg_deployed()` in `_physics_process` (bursts `mg_burst_min…max` at `mg_shot_interval`, pause,
  47-round pan, reload 3.5 s helped / 6 s alone). Deploying moves the helper's attack point next to
  the gun; the helper lies down there (`_deployed`) and never assaults while the gunner lives;
  gunner dead → `_gunner_lost()` → helper goes to his `home_point` as a normal rifleman.
- Owner (2026-11-02): when every soldier of the wave who is NOT in a gun team is dead (riflemen,
  officers, tank crews; whole wave out of the forest), the gun teams go for the trench like
  riflemen: `WaveSpawner.release_mg_teams_if_alone()` (FIGHTING phase, every
  `mg_release_check` 0.5 s) → `Enemy.advance_as_rifleman()`: `mg_released` (host), not
  deployed, `attack_point = home_point` (the riflemen's attack point; spawner sets it for both),
  helper `_gunner_lost()`. A released gunner skips `_mg_attack` / `_mg_deployed` / the deploy in
  `_hold_at_goal`, fires single shots like a rifleman, rushes the trench, `can_join_assault()`.
  `Enemy.is_mg_team_member()`. Checks in test_g2 (4b).
  Enemy smoke puffs at most every 0.25 s (bursts).
- Waves: `WaveData` (riflemen, officers, mg_teams); `DifficultyData.waves` (builder `WAVE_LISTS`);
  `MatchDirector` copies it to `WaveSpawner.wave_list` (empty = old riflemen formula; the
  benchmark empties it). `_make_groups()`: rifle groups, officers in the middle of groups, MG
  teams after every second group; a group only spawns when it fits under `max_alive`.
  WaveSync also syncs `wave_riflemen/officers/mg_teams` (+ T3 `wave_tanks`); the HUD banner shows
  `WaveData.describe()`. T3 tanks in a wave: see `tank-and-molotov.md`.
- `tools/test_g2.gd`, `tools/soak_g2.gd [waves]` (defender bot firing near misses, 3× speed),
  `tools/shots_g2.gd` (poses; needs xvfb). `check_web_pack.gd` checks the wave lists survive export.

## Artillery barrage – how it is built
- `ArtilleryBarrage` (Game/ArtilleryBarrage, `scripts/game/artillery_barrage.gd`, group
  `artillery`). Host: `WaveSpawner.wave_started` → `get_composition(n).barrage` → `start()`:
  WARNING (`warning_time` 4 s) → FIRING (length of the recording) → `_finish()`. Phases are set
  on every computer by RPCs (`begin_warning/begin_firing/end_barrage`); the 2D recording plays
  on every computer (SFX bus). Old G2 plan: artillery was dropped then, added now on request.
- Shells: `shell_times` / `shell_strengths` (builder `BARRAGE_SHELLS`, 47 bangs found in the
  recording with a Python onset detector). Host picks the spot (`_pick_landing`: `aimed_share`
  near exposed players, else `lerp(far_m, near_m, strength)` from a random player; inside
  `zone_min/max`, never in `trench_rect`), damages exposed players (`is_covered()`: y < -0.5,
  48 < z < 76, |x| < 108 → trench/bunker/Maxim are safe), then `explode.rpc(pos, strength)`.
- Visuals per blast (pool of 6): flash quad + OmniLight (0.18 s), earth clods, dark plume, snow
  cloud, smoke (all `ImpactEffects.web_fallback`), scorch quads (pool 30) fade out
  `scorch_fade_time` after the end. Camera shake: `Player.add_shake()` → `camera.rotation`
  jitter in `Player._process` (local only; nothing else sets camera.rotation).
- The wave meanwhile: `Enemy.barrage_hold_z` (static, host) = `hold_z` (0) while it lasts:
  `_move_to` clamps the destination z to `hold_z + _hold_offset` (−8…0) and hurries;
  `_hold_at_goal` only kneels (no assault). End → INF, every living officer `signal_advance()`
  (whistle + rally). Barrage waves always have an officer (builder `WAVE_LISTS` 4th value).
- Fix (2026-11-01): the static hold line outlived the match – leaving (Esc → Main Menu) or
  losing (the end screen pauses before `_finish`) during a barrage kept it at 0, so the next
  match's soldiers stopped ~50 m short and never assaulted until a barrage ended.
  `ArtilleryBarrage._ready()` and `_exit_tree()` now set it back to INF (checked in test_artillery).
- HUD `ArtilleryWarning` label (top centre): warning, then only "GET INTO THE TRENCH!" for
  anyone in the open; no text in the trench/bunker and none when it lifts. `tools/test_artillery.gd`, `tools/shots_artillery.gd`.
- Artillery upgrade (2026-11-05): warning is 6.5 s and plays `guns_distant.ogg` (Freesound 345844,
  distant gunshots, 5.9 s) on every computer so players can get down before the first shell.
  `shell_close.ogg` (Freesound 256297, first 4 s of the loud explosion) plays for the LOCAL
  player when a barrage shell lands within `close_sound_range_m` (28 m), louder when nearer
  (`_play_close_burst`, from `explode()` only – the tank's `show_explosion` call is unchanged).
  Bigger blasts: kill 6 m, harm 35 m (shrapnel; cover only while CROUCHING in the trench/bunker – `is_covered` = `is_in_shelter` + `is_crouching`; no HUD hint for crouching; the whole bunker room (`is_in_bunker`) is safe, standing or crouching, but NOT while mounted on the Maxim (L2d/L2e: gunner is hit by shells landing in front of the bunker); no "stay down" text during the barrage, only the warning and "GET INTO THE TRENCH!" in the open), near_damage 110, aimed_share 0.55, `blast_scale` 1.5
  (bigger flash/particles/scorch) and `shake_range_m` 120. Both sounds are set in
  `scenes/game.tscn` (edited by hand, so rebuilding scenes would need the same two lines in
  `build_scenes.gd`, which now has them). Trench/bunker still fully safe.
- Sound: Freesound 486086 "Artillery Barrage" by Mozfoo (explosion by Steveygos93), CC-BY 4.0;
  mono, −4 dB + limiter, 1.3 s fade. Original WAV in `assets_source/`.

## Air raid (A1, owner 2026-11-08)
- `AirRaid` (Game/AirRaid, `scripts/game/air_raid.gd`, group `air_raid`). Three Tupolev SB-2 bombers in
  waves/battles 4, 8 and 10 (`raid_waves`; battle n = wave n; 10 added 2026-11-09). Owner's choice: same danger as the artillery
  (`ArtilleryBarrage.is_covered`: open ground deadly, crouching in the trench / the bunker safe, the
  Maxim gunner exposed to bombs in front), bigger bombs (kill 9 m, harm 50 m, near_damage 120).
- Battles 8 and 10 also have an artillery barrage (since 2026-11-09 on every difficulty), so the raid waits for `barrage_ended`
  and starts `after_barrage_delay` (5 s) later WITHOUT a hold line (the attack is already moving).
  A wave without a barrage (battle 4): the raid starts at the wave start and holds the Soviets at z 0
  (`Enemy.barrage_hold_z`, reset in `_exit_tree` like the barrage); officers whistle at the end.
- Phases APPROACH (HUD "AIR RAID! GET INTO THE TRENCH!", engines far away) -> BOMBING (first bomb in the
  air, "GET INTO THE TRENCH!" only for people in the open) -> LEAVING -> IDLE. ~38 s.
- Host makes the plan (`_make_plan`) and sends it once (`begin_raid` RPC: plane data + every bomb's
  landing time/position/strength); every computer runs its own clock from it, only the host hurts
  players (`_land`). Plane i flies along x at its lane z (front 24-40, just behind 74-80, far 96-115),
  110 m/s, ~300 m up, direction random; 8 +-1 bombs per plane, 25 m apart, each lands right under its
  plane `fall_time` (6 s) after release; none inside `trench_rect`.
- Looks: the camera far plane is 600 m, so planes and falling bombs are drawn closer and smaller in the
  same direction (`_cheat`, `cheat_distance` 480); the sounds use the real position. Planes are code-built
  (capsules/boxes, unshaded dark, twin fins). Blasts reuse `ArtilleryBarrage.show_explosion` with
  `blast_scale` 2.3 and the new `height_mul` (1.7: earth and snow go higher and stay up longer); the
  barrage's pool is now `pool_size` 12 (was 6; set in game.tscn + builder).
- Sounds (owner's recordings, `assets/audio/recorded/`, originals in `assets_source/`): engine = the
  existing plane recording (`plane_flyover_viima.ogg`, loudest 10.9 s in, started per plane so its peak
  is at the pass; pitches 1.0/0.94/1.07) or any `raid_engine*` (then set `engine_overhead_at`);
  `raid_whistle.ogg` = Freesound 479924 (craigsmith, CC0), 5.5 s cut from the 12.7 s steady whistle,
  fade in, rising level, ends exactly at the impact (length is capped at `fall_time` 6 s, so keep it
  shorter); `raid_boom_1/2.ogg` = Freesound 256297 / 256299 (YleArkisto), first 6 s, mono, a random one
  per bomb (`_boom_sounds`). No generated placeholders any more; no recording = silence. The artillery's
  `shell_close` layer was dropped (it is the same recording as raid_boom_1); `close_sound` is still an
  export if wanted.
- Tests: `tools/test_airraid.gd` (plan, no bomb in the trench, hurt in the open, hold line, after-barrage
  start), `tools/shots_airraid.gd` (xvfb; aims at plane 1).

## Wave lists rebalanced (owner 2026-11-09)
Easy [riflemen, officers, MG teams, barrage, tanks]: 1 [8,1,0,-,0]; 2 [10,1,2,-,0]; 3 [10,1,0,-,2] (T7, owner 26 Dec: now 1 T-26 + 1 SMK heavy tank); 4 [14,1,2,-,0] + air raid;
5 [10,1,1,barrage,1]; 6 [14,2,1,barrage,0]; 7 [16,2,1,barrage,2]; 8 [18,2,0,barrage,0] + raid; 9 [20,2,2,-,0];
10 [22,2,2,barrage,0] + raid. Normal = Easy + 1 rifleman per battle, Hard = Easy + 2. Barrages, tanks, officers, MGs and
raids are the same on every difficulty. Wave sizes now exceed `max_alive` (16; V10c 2026-11-24: 24) (e.g. battle 10 Hard = 24+2+4): groups come
in as others die. Battle 2 briefing text rewritten by the owner. Edited in `resources/difficulty/*.tres` + builder `WAVE_LISTS`/`MISSIONS`.

## Retake the trench (L3, battle 6)
- `WaveData.occupy_riflemen / occupy_officers / occupy_mg_teams` (builder `RETAKE_LISTS`; only battle 6:
  Easy 7/1/1, Normal 8/1/1, Hard 9/1/1). `has_retake()`.
- WaveSpawner `_start_wave()`: a retake wave → `_start_retake()`: `retaking = true` (synced in WaveSync,
  for the HUD), `Phase.RETAKE` (appended), `_spawn_occupiers()` on the `retake_point` markers (sorted
  west → east, every second spot first; a 2nd man on a spot moves 1.6 m along onto the navmesh; DP-27
  gunner + helper near the east end of the stretch, NOT linked as a team). `wave_started` is NOT emitted
  yet (so no barrage / air raid). All dead → `retaking = false`, `trench_retaken` signal, `retake_pause`
  (8 s) → `_launch_wave()` = the normal wave (emits `wave_started`, barrage, tanks).
- Enemy `State.HOLD` (appended) – `start_holding(at)`: `_hold_senses()` nearest player in line of sight
  (no view cone, no spotting delay; first shot after the reaction time) within `hold_sight_m` 30 m, or
  `hold_alert_sight_m` 40 m for `hold_alert_time` 8 s after a hit / a bullet close past (not after
  mere noise – else the rear spawns, 34–42 m away, would be under fire). `_hold()`: fire (trench
  fire interval; the gunner bursts with his pan), kneel (= hidden) while suppressed ≥ prone threshold,
  never prone; a Finn in the trench out of sight within `hold_chase_m` 14 m and within `hold_leash_m`
  18 m of his spot → goes for him; else back to his spot facing the rear (+z). hear_noise ignored.
- MatchDirector: while `spawner.retaking` no trench count / no DEFEAT (`in_trench` = 0).
- Game: `_start_point()` / `reset_players_to_start()` → west rear spawns when the coming battle is a
  retake (`next_wave_is_retake()`); `_start_points` keeps the trench spot for later battles. Respawn:
  always a random rear spawn; during a retake the west one farthest from living Soviets.
- HUD: battle banner sub "Retake the trench!" + occupiers; TrenchAlert line "RETAKE THE TRENCH – SOVIETS
  LEFT: n"; when `retaking` goes false: "Trench Retaken!" / "Prepare for Counterattack!" (owner's text).

## Saved run – retry / continue (D1, owner 2026-11-13)
- `RunSave` (`scripts/game/run_save.gd`, class with only static vars/functions – no autoload):
  the run's checkpoint in memory (`difficulty`, `battle` = the battle the next match starts at,
  `retries`, `time`, `totals` = peer id → kills/deaths/shots/hits) and the file `user://run.cfg`.
  `active` = the match belongs to a run (Single Player, Continue, Retry, New run); Test Mode and
  the benchmark set it false, and tests that load `game.tscn` directly never have it on – so
  only real runs write the file.
- Host, `MatchDirector`: `_on_wave_cleared` → `RunSave.checkpoint(n + 1, …)` (writes the file);
  victory → `RunSave.clear()`. `_ready`: a run uses `RunSave.difficulty` (not the menu's) and,
  when `RunSave.battle > 1`, `_start_at_wave()` (the old Test Mode start) + `match_time` from the
  save. First `_process`: `RunSave.restore_player()` for everyone in `players`.
- New synced `MatchDirector.start_wave` (MatchSync property 8): the wave the match started at;
  the HUD skips banners / day screens before it. `test_wave` now only means Test Mode (TEST tag).
  `is_run()` = in a run and not Test Mode.
- A new run replaces an older saved run only when its battle 1 is held (`_file_is_ours`), so a
  wrong click on Single Player loses nothing. Retry before that restarts battle 1 from memory.
- `EndScreen.prepare_again()` decides what the button starts (retry / new run / Test Mode stays
  Test Mode at the lost battle); `PlayAgainButton` keeps its node name, the text is set in `open()`.
- Loading screen: the briefing of `RunSave.battle` when a run is active.
- (Before UX5) Main menu in the editor only: with Continue + Test Mode + Quit all visible the button
  list was one row too tall for 720 p. UX5's menu has 3 buttons + a row of links: no such problem.
- Co-op later: totals are stored per peer id, but only "1" (the host) is stable between
  sessions, and `shots_fired` / `shots_hit` are what the HOST sees. Retry / New run buttons are
  single player only, as Play again was. Decide then how clients get their totals back.
- Web: the browser keeps `user://` itself (IndexedDB); private windows and "clear site data"
  lose the run. A new release on the same address keeps it; if the number of battles ever
  changes, the saved battle is clamped to the last one.

## Hand grenades (GR1, owner 2026-11-17)
- `GrenadeManager` (`scripts/weapons/grenade_manager.gd`, Game/Grenades, group `grenades`; in the
  builder AND hand-added to `scenes/game.tscn`). Host `throw(origin, velocity, thrower = -1,
  reserved = true, fuse = -1)` works out the WHOLE flight at once (`simulate`: 1/60 s steps, rays
  world + armour, bounce `restitution` / `tangent_keep` on snow, harder on wood/metal by
  `ImpactEffects.surface_of`, lies still below `rest_speed` on flat ground), keeps every 2nd point
  and sends the list with `grenade_thrown` (reliable) – every computer plays the same "recording".
  Fuse 3.5–4.0 s from the throw → `_explode`: players and soldiers within `harm_radius_m` 9 m
  (`kill_radius_m` 2 → 300 damage, then `near_damage` 95 … `far_damage` 5) only if a ray (world +
  armour, `Tank.SIGHT_MASK`) from 0.15 m above the burst reaches chest or head – trench wall,
  sandbags, bunker walls, wrecks protect; a grenade in the trench / in the bunker room does not.
  Soldiers within 12 m that the blast reaches get suppression. `grenade_exploded` → the barrage's
  `show_explosion(pos, 0, 0.55, 30, 0.8)` (no new particles) + sound.
- Limits (host): `reserve()` before a wind-up – max `max_live` 2 live (+ reserved), `min_gap_s` 4 s
  between throws on the whole field; `cancel_reservation()` if the throw doesn't happen.
- Enemy (host): `grenades` = `EnemyData.grenades_min…max` (1–2 riflemen/officers, 0 DP-27 gunner,
  tank crews set to 0 in `Tank._bail_out`). `_consider_grenade(dt)` after each senses tick: states
  PATROL/ALERT/ATTACK/ASSAULT (not yet in the trench)/HOLD, not prone/pinned/panicking, not an MG
  team; chance `grenade_chance_per_s` 0.25 (a soldier waiting ~10 s at his jump-off point near you almost surely throws); aim = his target if seen within `grenade_seen_memory`
  4 s (`_seen_target_at`), else a Finn's gun heard within 3 s (`hear_noise` with source == interest
  = a player's shot → `_heard_at/_heard_pos`, recorded even in ATTACK/ASSAULT/HOLD); flat range
  6–28 m; no comrade within 4 m of the aim point; aim error 1–2.5 m × (1 + suppression) ×
  `Enemy.spread_multiplier` (difficulty aim); the flight is tried out first (must not end within
  4.8 m of him or near a comrade). Finn in the bunker (`ArtilleryBarrage.is_in_bunker`): from in
  front a flat 14° throw at `BUNKER_SLIT_AIM` (just inside the firing hole; error × 0.4 – about 1 in
  8 gets in), from behind a lob at `BUNKER_DOOR_AIM`.
- The throw: synced `is_throwing` (StateSync ON_CHANGE, all three soldier scenes + builder; no new
  `State`), `_throw_step` stands, faces the target, lets go at `grenade_release_at` 0.62 s,
  done at `grenade_windup` 1.0 s; no prone meanwhile. `_end_throw(killed)` in `_die` / `freeze`:
  killed before letting go → `grenade_drop_chance` 0.5 the live grenade drops at his feet
  (`GrenadeManager.drop`), else the place is given back.
- Looks: `SoldierVisual._throw_swing()` (hand back-up → over the shoulder → down, spine lean),
  rifle hanging in the left hand, `HandAttach` (BoneAttachment on ForearmR) with the F-1 + lever
  until the release (made on first use). `GrenadeManager.make_grenade(with_lever)` (no shadows);
  flying grenades: pool of 6, tumbling / rolling. ShaderWarmup shows one F-1.
- HUD: `GrenadeWarning` (`scripts/ui/grenade_warning.gd`, made in code by `HUD._ready`): an icon
  drawn with shapes over every visible live grenade within 10 m (bigger, redder, faster pulse when
  close); off-screen / behind → at the screen edge with an arrow. No text (owner).
- Sounds: `RecordedSounds` `grenade_boom…` (else raid_boom pitch 1.4, −4 dB), `grenade_land…`
  (else silent), throw silent for now.

## Throwing a grenade back (GR2, owner 2026-11-17)
- `GrenadeGrabHandler` (`scripts/player/grenade_grab_handler.gd`), made in code by `Player._ready`
  as child `GrenadeGrab` on every computer (no scene change; `Player.grab`). F → `Player`
  interact handling calls `grab.try_grab()` FIRST (before the Maxim / boxes): host, not dead /
  climbing / bandaging / on the Maxim, Molotov `can_put_away()` (an unlit bottle is put away);
  `GrenadeManager.find_grabbable(grab_points, 1.5 m)` (feet + waist) → `grab(id)` takes it out of
  the live list, hides it everywhere (`grenade_grabbed`) and returns the fuse left. The fuse keeps
  running (`_fuse_end` on the manager clock): at `throw_at` 0.4 s it is thrown from the camera
  (14 m/s + 2.5 up + half the player's speed, ~20 m) with the thrower's peer id → `_explode` gives
  him the kills; fuse out before that → goes off in the hand; killed meanwhile → drops at his feet.
  `done_time` 0.65 s. `show_grab` RPC (call_local) → `is_busy()` on the owner too: WeaponController
  `_hands_busy()` (= bottle or grenade) lowers the gun, blocks firing / switching / reloading, arms
  on the handler's GripR/GripL (local hand: F-1 without lever under the camera, low → cocked →
  thrown → down). No bandage meanwhile.
- `thrown_back` (host; setter sends it to a co-op owner): end screen line "Grenades thrown back",
  RunSave totals key `thrown_back` (old saves: 0). HUD: `GrenadeWarning.grabbable_index()` (same
  rule on this computer's picture) draws an [F] key next to that grenade's icon and blanks the
  `[F] Take …` prompt. Controls screen: one more F row.
- Tests: GR2 part of `test_grenades.gd`; pictures `shots_grenades.gd` (gr2_*).

## Grenades round a corner in the trench (GR3, owner 2026-11-17)
- A soldier down in the trench (ASSAULT, `is_in_trench()`) may throw too, but only at a Finn he
  can't see now (`_can_see_target` false) and knows is there (seen within 4 s / gun heard within
  3 s), at least `grenade_trench_min_m` 8 m away (flat), no comrade within 4 m of the aim point or
  the landing spot, and the tried-out flight must end IN the trench (y < -0.85) at least 6 m from
  him. Limits as before (2 live, 4 s gap). A Finn in sight is shot, not bombed.
- Note: a STANDING Finn's head shows over the trench edge (soldiers in the trench see across the
  flat ground, see gotchas L3), so in practice this happens to a Finn CROUCHING round a corner.
- Test: GR3 part of `test_grenades.gd`.

## Bayonet charge (MC2, owner 2026-11-30)
- Plan + owner decisions MC1–MC4: project doc `claude/plan-melee.md`.
- `Enemy.BayonetPhase` NONE / CHARGE / WINDUP / THRUST / RECOVER / PIN (new enum; synced
  `bayonet_phase` in the three Soviet scenes' StateSync, before `Smoother:net_stamp`; also in
  `build_scenes.gd`). Host only: `bayonet_target`, `_bayonet_t`, `_bayonet_next` (cooldown), `_last_shot_at`.
- `_consider_bayonet(dt)` (with the senses, ~5×/s): RIFLEMAN only (not an MG helper), ASSAULT in the
  trench or HOLD, target in sight, `can_bayonet()` (flat ≤ `bayonet_start_m` 8, |dy| ≤ 0.8, the Finn not
  pinned, nobody else charging him), chance `bayonet_chance_per_s` 0.35 ×2.5 within 1.5 s after his own
  shot (working the bolt). `start_bayonet(p)` (tests too).
- `_bayonet_step` runs in `_think` after the reel / throw checks (so a wound comes first): CHARGE (nav
  `_move_to` at `bayonet_charge_speed` 4.5, upright – stands at once, gives up after 4 s or 1 s out of
  sight) → WINDUP at `bayonet_windup_m` 2 for 0.4 s → THRUST 0.15 s (a 1.5 m/s lunge) → `bayonet_reaches`
  + `Player.start_bayoneted(self)` → PIN (holds until the Finn is dead, safety 6 s) or RECOVER 0.8 s.
  `_end_bayonet()` sets the cooldown (3 s). `_start_reaction`: CHARGE / WINDUP → ended (shot or blow);
  PIN → flinch only. `_die` ends it (the Finn still dies). No grenades while charging.
- `bayonet_reaches(p)`: flat ≤ `bayonet_reach_m` 2, within ±`bayonet_cone_deg`/2 (40°) of his facing,
  |dy| ≤ `bayonet_max_height_m` 0.8, a `Tank.SIGHT_MASK` ray from his chest (1.1 m) to the Finn's chest is
  clear. The height rule alone keeps the bunker slit safe (Finn y −1.4 inside, Soviet y 0 outside);
  `ArtilleryBarrage.is_point_in_bunker()` added for later.
- Player (`player.gd`, "Bayonet (MC2)"): `start_bayoneted(by)` (false when dead / god mode / already) –
  releases the Maxim, cancels climb / bandage / reload, `bayonet_first_damage` 40, then `_bayoneted_step`
  (host, instead of all movement): held, health in 10-HP steps down to 0 over `bayonet_death_time` 3 s →
  `_kill()` (new: the death part of `take_damage`). Synced `is_bayoneted` (player.tscn + builder).
  Gates: WeaponController (fire, aim, reload, switch; gun sinks), MeleeHandler, Molotov (lit bottle drops
  as when dead), GrenadeGrab, Climb, bandage; PlayerInput: mouse look ×0.12.
- Picture: `SoldierVisual` poses per phase (CHARGE levelled at the hip, WINDUP pulled back on the rear
  foot, THRUST / PIN lunge with the rifle forward at belly height, RECOVER pulling back; the rifle follows
  3× faster in WINDUP / THRUST). Own view: head sags 0.45 m and tilts, HUD `BayonetDark` (ColorRect, to
  0.6) + red edges held, hurt sound once; Ambience muffles (`_local_bayoneted`). Co-op body:
  `PlayerBody.Hands.BAYONETED` (doubled over, knees giving, hands on the wound, gun on the back).
- Sounds: the "Urraa!" shout and the stab are silent until the owner adds recordings.
- Tests: `tools/test_bayonet.gd`; `tools/test_coop.gd` (a guest run through: synced both ways).
  Screenshots: `tools/shots_bayonet.gd [prefix]`.

## Bayonet death scene (MC4, owner 2026-12-01)
- Plan: project doc `claude/plan-bayonet-death.md`. `BayonetDeathScene` (`scripts/player/bayonet_death_scene.gd`,
  Player child "BayonetDeath", made in `Player._ready`) runs on EVERY computer from the moment
  `is_bayoneted` turns true (`t` = seconds since; −1 = none) until the respawn – nothing new is synced.
  Times are constants: JOLT_END 0.3, LOOK_UP_START 1.5, `PULL_OUT_AT` 3.2 (Enemy's PIN → RECOVER uses it),
  KNEES_END 4.2, LENGTH 5.0 (= `Player.bayonet_death_time`).
- Own computer (`drives_camera()`): sets `head.rotation` (pitch, yaw offset from the body, roll) and
  `head.position.y` every frame after Player._process (child runs later): down at `_belly_point()`
  (0.65 m in front of him, 0.85 m up – not straight down, else the near sleeve end showed), up to
  `_face_point()` (Soviet + 1.42 m), kneel (eye 0.9 m, sway), fall (eye 0.25, roll 1.25). `_end()` on the
  respawn puts the head back (yaw 0). PlayerInput: mouse sensitivity 0 while active.
- Hands: `WeaponController.get_hand_grips()` asks the scene first: from the gun's grips (captured with
  the new `get_view_grips()`) to `_rifle_grips()` on the Soviet's barrel (`visual.muzzle` transform; palm
  down, fingers wrapping) by 1.0 s; after the pull-out down to the wound, hidden from 3.55 s. The view
  model is hidden from 0.6 s.
- HUD: `bayonet_dark` alpha = `scene.darkness()` (0.3 → 0.65 → 1.0, black from 5 s until the respawn);
  red edges off after the pull-out; `SCENE_HIDES` (crosshair, vitals, weapon / wave panels, prompts,
  banners, warnings, hit marker, damage indicator) fade out in the first second, back after.
- Sound: buses SFX + Ambience fade by −24 dB from 1.5 s to 5 s (restored on the respawn); heartbeat at the
  start and grunt at the pull-out on Master from `assets/audio/recorded/bayonet_heartbeat.ogg` /
  `bayonet_grunt.ogg` when they exist (owner's recordings later). Breath steam: `ImpactEffects.spawn_breath`
  (smoke pool, slow and thin) from both mouths every 1.1 s until the pull-out.
- `Player.take_damage` returns false while `is_bayoneted` (the scene can't be cut short).
- Co-op body (`PlayerBody` BAYONETED): doubled over, hands on the wound (not on the rifle – kept simple),
  sinks onto his knees between PULL_OUT_AT and KNEES_END, then the normal death fall.
- Tests: `tools/test_bayonet_death.gd`; `test_bayonet.gd` / `test_coop.gd` now wait for the 5 s.
  Screenshots: `tools/shots_bayonet_death.gd [prefix]`.

## The mobile battle (MB2, owner 2026-12-19/20) – phones only
Plan + all owner decisions: project doc `claude/plan-mobile-bunker-battle.md` (sections 1, 3, 13).
- Switch: static `MobileBattle.active` (MB2: the lab's "MB2 – Play the bunker battle"; MB3: the phone menu).
  `Game._ready` then adds `MobileBattle` (Game child) – it also sets `TouchControls.active`. The campaign, the
  desktop and co-op never make it; every change below is behind `MobileBattle.active`.
- Battle data: `resources/battles/mobile_bunker.tres` (a DifficultyData the MatchDirector loads instead of
  Easy/Normal/Hard): 5 waves (8 · 10+1 officer · 10+1+1 MG team + barrage · 12+2+1 · 16+2+1 + barrage),
  `trench_limit` 5 = the got-past limit. Max 12 alive, 8 s between waves, no tanks, no air raid
  (`AirRaid.raid_waves` emptied – the campaign's raids are tied to battle numbers 4/8/10).
- Field of fire: the Maxim at (−0.138, 57.35) turns ±21° (its `traverse_*_deg` in the level). `MobileBattle`
  moves the level's `enemy_spawn` markers to x ±18/±33/±48 at z −118 and the `attack_point` markers to a gate
  at z 46, x within ±2.5 – all paths stay in the wedge (`test_mb2`: worst 0 m outside). From the gate they
  assault the nearest trench entry (x ±13, z 58.7) – that last rush leaves the wedge (the entries beside the
  bunker are ~13 m to the side, so it is longer than the owner's 7 m; told the owner).
- Got past: `MatchDirector._mobile_check` (instead of TC1's countdown) – a Soviet `is_in_trench()` → `got_past`
  += 1 (synced, LAST in MatchSync, also in `build_scenes.gd`), removed (`MobileBattle.remove_got_past`: counted
  out of `alive_count`, queue_free). 5 = DEFEAT; the gunner's death = DEFEAT (owner). A held wave: no
  `_reset_players_later`, no day screen (HUD banner "WAVE n HELD").
- Weather: battle 9's look (13 February 1940, low cloud and fog), mixed towards battle 10's dusk by
  `get_day_progress()` (`DuskLight._mobile_look`).
- Crouch on the gun (touch CROUCH → `crouch_held`): `Player._handle_mounted_gun` sets `is_crouching` on the
  gun only in this battle; WeaponController can't fire, the view drops `DUCK_DROP_M` 0.6 m;
  `ArtilleryBarrage.is_covered` counts a ducked gunner as sheltered; a grenade blast on a ducked gunner is
  capped at `MobileBattle.GRENADE_DUCKED_DAMAGE` 30 (owner).
- THROW BACK (touch, shown while `GrenadeManager.find_grabbable` finds one in reach) = interact: in this battle
  F on the gun releases it and grabs at once (desktop F unchanged: first leave the gun); `MobileBattle`
  remounts the player when his hands are free again.
- Phone profile while it runs: physics 30/s, 3D 540 lines, Low (in memory; restored in `_exit_tree`);
  ImpactEffects pools 12 holes / 6 smoke / 6 flashes / 3 sprays (`MobileBattle.FX_*`).
- Physics census (`tools/census_mb2.gd`, cloud, 20 Dec): 45 static bodies, 1 231 tree-trunk cylinders (no
  measurable cost), 13 CharacterBody3D; the Soviets' own `_physics_process` is the biggest single part;
  cloud numbers too noisy for more – the phone's ~20 ms per frame stays to be profiled on the device.
- HUD in touch mode: "WAVE n / 5", "GOT PAST: n / 5", "ARTILLERY! CROUCH!" / "CROUCH!", no key hints.
- Tests: `tools/test_mb2.gd`.

### MB4 – harder (20 Dec)
- Owner: "too easy, nobody got close". Robot-gunner check (`tools/balance_mb4.gd`, cloud, kills the nearest
  visible Soviet every N s, ducks for shells, MG gunners first) showed WHY: no Soviet bullet ever reached the
  gunner – the Maxim's `GunCollision` box (0.45 × 0.42 m, top 3 cm above his eyes) covered his head, and the
  Soviets aim at the chest (behind the wall). The only damage came from shells. Same in the campaign (not changed).
- Mobile battle only: `GunCollision` disabled (he never leaves the gun), Soviets aim at a mounted upright gunner's
  head (`Enemy._chest_of`), a ducked gunner is safe from bullets (`MobileBattle.covers_gunner` – the bullet only
  cracks over him). Waves in `mobile_bunker.tres`, groups every 2 s of 3–4, `assault_hold_scale` 0.5, spread ×0.85,
  damage ×1.0 (×1.25 was planned, but with the head now hittable and no bandages in the battle that was too much).
- Robot results (new): a kill every 2 s → 1 hit taken, nobody past; every 3 s → ~5 hits (≈ 2 deaths' worth, mostly
  the DP-27s); nobody gets past until ~1 kill / 10 s (new: lost in wave 2, old: wave 4). Damage, not got-past,
  is the real threat now – owner to judge by playing.
- Tests: `tools/test_mb4.gd`.
- MB4b (owner: "Soviets start shooting before I can see them in the fog"): battle 9's `visibility_m` 120 was set
  for High fog (0.0035 × 5.5); the phone's Low fog (0.006) made it ~70 m for the player, and visibility_m blends
  120 → 1000 ("no limit") far faster than the fog thins. Now `DuskLight._mobile_look` sets
  `Enemy.visibility_limit = FOG_SIGHT (1.6, ~20 % of a soldier still shows) / fog density`, and the mobile fog
  uses base 0.0035: ≈ 84 m at the start, ≈ 300 m when it has cleared. Campaign unchanged.
- The fullscreen notice ("Hold [Esc]…") is not shown on phones / with touch / in the mobile battle.
- MB4d (owner, 22 Dec: "grenade explosion heavy on performance"): cloud measurement (software GL, mobile battle,
  blasts 7 m / 30 m in front of the bunker): the first blast froze 1.4 s, later ones +20 % frame time near the bunker
  – the 30 m OmniLight (new light shaders for the bunker / snow / sandbags at first use, then an extra lit pass over
  everything in range). Without the light: first blast +0.2 s, later ones about as before. Mobile battle only: no
  blast light (the bright flash billboard stays), `_burst` amounts halved (fill-rate on the phone's GPU), one blast +
  scorch drawn during `ShaderWarmup` and cleared (`restart()` + `emitting = false`): first blast 1.4 s → ~0.17 s.
- FG2 (owner, 22 Dec): the campaign's `ShaderWarmup` draws one blast too (flash, its light, clouds, scorch). Cloud
  measurement (Low, trench and on the Maxim): the campaign's first blast did NOT freeze before (~165–195 ms frames
  either way, same as later blasts) – the warm-up is a cheap safety net for other drivers / spots, not a measured fix.

### MP2b – the group comes out one by one (23 Dec 2026)
- `WaveSpawner._send_out` decides the group (counted in `alive_count` at once), `_bring_out_next` makes one man per frame; a
  DP-27 gunner and his helper are linked when both are out (`_link_mg_team`). Campaign too.

## Machine-gun teams on the battlefield (F1, 29 Dec 2026)
Stones, trunks and craters hide the ground: a DP-27 gunner who saw a Finn while standing often saw nothing lying down, and stayed silent for good. Now (`Enemy`):
- `_mg_attack` sets the gun up only where he still sees the target lying down (`_sees_target_lying_down`: from `PRONE_EYES`, 12 cm lower and 25 cm to each side – not just by a hair);
  if he wouldn't, he walks on. As far as he goes (`_mg_final_goal`) he sets up anyway.
- `_mg_follow` moves his next place up to 8 m sideways to one with a view (`_place_with_a_view`); he goes there to half a metre (`target_desired_distance` 0.5).
- Checked: 32 of 32 gunners fire (before: about every third was silent at the test's spot). Over whole attacks (battles 4 and 10, old and new field): soldiers on the field have a Finn in
  sight 81–82 % of the time (old field 82–85 %), the guns are set up as long as before.

## Out of the trench again (F1b, 29 Dec 2026)
A Soviet in the trench who followed a Finn up a ramp got above y = −0.85: `is_in_trench()` (pure geometry) turned false, he got the rush order back DOWN, was "in" again … he jittered
half-way up the ramp and the count flickered 1 / 0, so the red text was missing. Now the host remembers it: `Enemy._broken_in` (set in `_assault`, reset in `_begin_assault`).
- `has_broken_in()` = he has been in the trench during this assault: keeps hunting (`_trench_fight`), also outside behind the line, and **counts** for the text and the 30 s countdown.
- `is_in_trench()` stays "he is down there right now": only for crouching (`_crouches_at`), eye height, speed. New rules about the trench fight should ask `has_broken_in()`.
- He still stops where he sees the Finn and shoots – also on a ramp. Test: `tools/test_ramp.gd`.
