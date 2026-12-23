# Soldiers, effects, sound (P2), background sounds

Moved from CLAUDE.md (2026-11-01). Read when working on this area; keep it up to date.

## Effects, sound, soldiers (P2) – how it is built
- Soldier = `SoldierVisual` (Enemy's `Visual`): builds a Skeleton3D (16 bones, `SoldierMesh.Bone`;
  SV1 added hands + feet at the end) and one shared skinned ArrayMesh (`SoldierMesh.get_mesh()`,
  ~1 530 tris (MG gunner 1 640; SV1b rounder shapes: `_lathe`, `_grid`, `_brim`, `_band`,
  `_rounded_foot`; SV2 greatcoat: `_skirt_grid`, `_strip`, `COLLAR`), vertex colours; alpha = cloth type for `soldier.gdshader`, 0.15 = face).
  SV1 face: shaped head + `soldier_face.png` (made by `tools/make_soldier_face.gd`) painted on the face
  corners (UV = `SoldierMesh.face_uv`); feet bend at the ankle (`SoldierMesh.foot_pose`) – see
  milestones.md "SV1". Poses are set in code every frame from synced state
  (position delta → walk speed, `state`, `is_kneeling`); arms use 2-bone IK to grip the rifle.
  Muzzle = BoneAttachment3D on the rifle bone (`visual.muzzle`; it lags the bone by one frame).
  Per-soldier material copy (coat tint) and size. Death fall direction comes from `hash(name)`
  so all computers agree. Enemy RPCs: `show_shot_effects`, `show_hit` (flinch),
  `bullet_passed` (sent only to the peer whose head the bullet passed within 3 m).
- `ImpactEffects` pools: holes, sprays per surface (snow/wood/cloth), smoke, flashes, crack
  sounds. `make_smoke_emitter()` / `make_soft_texture()` are static (Maxim, breath reuse them).
- Muzzle flashes in the dark (V1): `spawn_flash()` (enemies, tanks, other players) – 50 ms, one
  shared QuadMesh + material for all 12 pooled flashes. `WeatherData.darkness()` (0 day … 1 night,
  from sun/moon + ambient light; smooth step 1.1 → 0.4) is put into the static
  `ImpactEffects.darkness` by `DuskLight._apply` (reset in `_exit_tree`), so battle 10 darkens as
  its dusk deepens. Values: battles 3/4/7/8 = 0, 9 ≈ 0.07, 5 ≈ 0.28, 1 ≈ 0.44, 10 ≈ 0.52 → 0.98,
  2 ≈ 0.94, 6 = 1. The flash look is updated only when the darkness changed: size 0.35 m ×
  (1 + `night_size_gain` 0.1 × d), colour × (1 + `night_brightness_gain` 0.12 × d) (above 1.0 =
  whiter core, shows through fog). Darkness ≥ 0.3 and within 80 m of this computer's camera: one of
  2 pooled OmniLights (range 3.5 m, energy 0.4 × d, no shadow/specular) glows for the 50 ms; if both
  are on, no glow. Day = exactly as before. Measured with `shots_flash.gd` (brightness change
  around a flash at 60 / 120 m vs. before V1): day 0 %, battle 1 / 10 start about +25–65 %,
  night (2, 6, 10 end) about +50–60 %. (Battle 5 at 60 m reads +170 % only because the old orange
  flash had almost the same brightness as the hazy background there.) Tune the @exports in
  `impact_effects.gd`.
- Footsteps: generated ones were removed (owner: "very bad"). `FootstepSounds` loads real
  recordings by name from `assets/audio/footsteps/` (snow / trench|gravel / wood; trench falls
  back to snow) with `ResourceLoader.list_directory` (works in exports). No files = silent.
  Wind loop is at -14 dB (owner: wind too loud).
- Reload and hurt sounds: the generated reload.wav / belt_reload.wav / hurt_thump.wav were removed
  (owner: "sounding bad"). `RecordedSounds` (scripts/game/recorded_sounds.gd) loads real files by
  name prefix from `assets/audio/recorded/` (`reload_<WeaponData.recording_name>…`, `hurt…`);
  `WeaponData.get_reload_sound()` = `reload_sound` if set, else a recording, else null (silent).
  make_sounds.py still runs those generators without saving (keeps the random numbers the same).
  The generated Mosin bolt click (bolt_cycle.wav) was removed too (owner): `WeaponData.get_cycle_sound()`
  = `cycle_sound` if set, else a recording `bolt_<recording_name>…`, else silent.
  The hit tick (hit_tick.wav, HUD HitSound) was removed too (owner) – hits only show the marker.
  Placeholder sounds that remain: shots, empty click, ambience, cracks, steam.
- The shooting-range practice targets were removed from the level (owner); navmesh re-baked.
  `scenes/props/target_dummy.tscn` stays only for tests (test_m2 / test_w1 / shots_m2 place their own).
- Breath vapour: faint (alpha ~0.1), below the line of sight; Settings `show_breath` (menu
  "Breath vapour") switches it off for you and the soldiers. Maxim smoke: thin, pushed out of
  the slit.
- `PlayerFX` (child of Player): footsteps (surface from a ray down: wood meta / trench y < -0.8 /
  snow), breath (child of the camera, local only), drift (top_level, local only, preset
  `drift_amount`). Player `notify_hurt` RPC → `hurt_from` signal → HUD `DamageIndicator`.
- Buses: Master → SFX (Reverb + HardLimiter), Ambience (LowPass used for muffling; volume from
  Settings `ambience_volume`), UI. Made by `tools/make_buses.gd`. Set `bus` on every new player.
- Measured (High, P2): ~165 draw calls (220 max) – fewer than before thanks to one-draw-call
  soldiers – ~275k triangles. Web download ~50 MB.

## Background sounds – how it is built
- `BackgroundSounds` (Game/BackgroundSounds, `scripts/game/background_sounds.gd`): `sounds` +
  `overhead_at` (seconds into the file when it is loudest). Host picks, at wave 1, a wave
  between 2 and waves_to_win−1 and a moment 15–60 s into it (only while enemies are alive), then
  `play_flyover.rpc(index, heading, side_m)`; every computer spawns an AudioStreamPlayer3D
  around its own camera, 80 m up, moving at 50 m/s so it passes overhead at `overhead_at`.
  `unit_size` 120 and no attenuation filter / doppler (the recording has its own approach),
  bus SFX (not Ambience: that one is muffled in the trench).
- Plane: `assets/audio/background/plane_flyover_viima.ogg` from Freesound 254511 (YleArkisto,
  CC-BY 4.0; credited) – trimmed 1.5 s + 39.3 s, mono, -3 dB + limiter (the stereo mix clipped),
  fades. Original WAV in `assets_source/` (git-ignored). `tools/test_background.gd`.

## Bodies stay (V10b) – how it is built
- `BodyKeeper` (`scripts/enemies/body_keeper.gd`, node `Game/Bodies`, group `body_keeper`).
  `SoldierVisual` counts the seconds since its soldier fell (`body_after` 3 s: the fall takes
  0.55 s, the pose settles in ~1 s) and then calls `BodyKeeper.take(self)`: the Visual node is
  re-parented from the Enemy to `Bodies` (keeping its place) and `become_body()` makes it a plain
  picture – `_process` off, footstep player and breath freed, no shadow, `visibility_range_end`
  170 m. The Enemy node is removed by the host as before (`corpse_time`, now 6 s; `_remove_dead`
  hands the body over first if that has not happened yet).
- So nothing else changed: bodies are NOT in the `enemies` group, have no collision, no nav
  agent and no network sync. Every computer keeps the bodies it saw fall (a late joiner sees
  none from before). Without a BodyKeeper in the scene (some tests, the benchmark) a body goes
  with its soldier node after `corpse_time`, as before.
- `Enemy._update_visuals()` leaves a kept body alone (`visual.is_body`) – a late synced pose
  change must not start the fall tween on a node that now lives under `Bodies`.
- The corpse timer and the body clock both stop while the game is paused
  (`create_timer(corpse_time, false)`): before, a pause right after a kill let the soldier node go
  while the body was not handed over yet.
- A soldier killed in the air (jumping into the trench) used to hang there until he vanished:
  `BodyKeeper._drop_to_ground()` (a ray down on the world layer) brings the body down.
- Limits: `Settings.PRESETS[...].max_bodies` 24 / 24 / 36 (V10c; was 12 on Low; re-checked on
  `Settings.changed`). One body too many: the oldest sinks into the snow (`sink_time` 3 s,
  `sink_depth` 0.7 m), then freed. A baked one first leaves his batch and gets his own plain
  MeshInstance3D "Sinking" for those 3 s (`_show_alone`).
- New day: `BodyKeeper` polls the day screen (`is_black()`, 2×/s, like the tank wrecks). At the
  moment it turns black `new_day()` frees all but the newest `keep_overnight` (24, V10c; was 12) and adds
  `overnight_snow` (0.3, at most 0.9 in all) to the rest: `SoldierVisual.set_snow_cover()` →
  `soldier.gdshader` uniform `snow_cover` (snow on the parts that face up, in patches from
  snow_mask.png). A retry / Continue reloads the scene: no bodies.
- Cost measured (xvfb, High): one body = 1 draw call and ~780 triangles (a living soldier with
  shadows: ~2.6 draw calls, ~2 200 triangles). 36 bodies all in view = +36 draw calls, +28 000
  triangles. With shadows on (`cast_shadows`) it would be up to +95 draw calls – that is why they
  are off. V10c did the "bake and merge" (below).
- **V10c baked batches.** `take()` → `_bake()` (after the drop, if he was killed in the air):
  `SoldierVisual.bake_body()` freezes the pose with `bake_mesh_from_current_skeleton_pose()` (headless,
  without a renderer, that fails – then `_pose_on_cpu()` does the same skinning in GDScript, ~1.4 ms;
  both give the same shape to 0.01 mm), drops indices (`SurfaceTool.deindex`, so arrays can just be
  appended), puts the coat tint into the vertex colours, keeps positions/normals/colours/UV in the
  body node's space in `baked`, and frees the Skeleton. The node stays as a light, empty Node3D (so
  `get_bodies()`, snow cover, sinking keep working). The keeper puts him into the nearest `Batch` with
  room (`batch_size` 6, first body within `batch_radius_m` 35 m) or a new one; `_rebuild()` joins
  the arrays (native `append_array`, transform with `Transform3D * PackedVector3Array`) – only the
  batch that changed. Snow per body goes into UV2.x; `soldier.gdshader` uses it when the batch
  material has `baked_snow` = true. Batches: no shadow, `visibility_range_end` 170 + 17.5 m (from the
  batch's middle). New day: all batches rebuilt behind the black screen.
- Seen while measuring (not caused by V10b): looking south from a firing position on High the
  frame is already ~260 draw calls and ~450k triangles with nobody on the field – above the
  README's budget numbers, which are averages from the benchmark flight.

## Finnish soldier body for the other players (NET2b) – how it is built
- `FinnMesh` (`scripts/player/finn_mesh.gd`) builds the mesh with SoldierMesh's helpers on the same
  skeleton (`SoldierMesh.Bone`); `get_mesh(FinnMesh.Gun.MOSIN / SUOMI)` is cached. Grip / fore-end
  points and muzzles per gun: `grip_for`, `fore_for`, `muzzle_for`. Grime: `_grime()` through
  `SoldierMesh.use_color_fn` (only cloth with alpha > 0.75), `DIRT_STRENGTH` 0.5.
- `PlayerBody` (`scripts/player/player_body.gd`, Player child `Body`, made in `Player._ready`):
  `visible` only when the player is not this computer's (`force_visible` for shots), `_process` off
  when hidden. Poses like SoldierVisual (smoothed bone targets, `pose_speed`), hands by `Hands` enum;
  `muzzle` Marker3D on a BoneAttachment3D (gun bone); `play_fire()` kick; the Molotov bottle is a
  small CylinderMesh on the right forearm. Fall: tween on the Body node from `hash(player.name)`.
- `SoldierMesh.reach(skeleton, upper, fore, target, pole)` = the shared two-bone arm IK (targets in
  chest = spine space). SoldierVisual._reach calls it.



## HR1 – hit information to every computer (2026-11-30)
Plan: `claude/plan-hit-reactions.md` (HR1–HR4). Groundwork for stumbling (HR2) and falling the right
way (HR3); the only visible change is the flinch.
- `Enemy.take_damage(amount, attacker_id, hit_position, normal, cause = DamageCause.BULLET)` (host).
  `DamageCause { BULLET, FIRE, BLAST }` (synced number: new values at the END). Grenades pass BLAST
  (`GrenadeManager._explode`), Molotov fire passes FIRE (`MolotovManager._burn_things`); everything
  else (bullets, Maxim) leaves it out.
- Zone: `hit_zone_at(hit_position)` for bullets, BODY for fire / blasts. Direction: from the shooter
  (the attacking Player) for bullets, else from `hit_position` (the burst / fire / bullet hit).
  `yaw_from(point)` = flat direction in his own frame: 0 in front, +PI/2 his right, PI behind.
  Sent as one byte: `Enemy.pack_yaw()` / `unpack_yaw()` (256 steps, ≤ 0.7° error).
- Wounded: `show_hit.rpc(zone, yaw_byte, strength)` (unreliable as before; strength 0–255 = damage /
  max_health) → `SoldierVisual.play_hit(zone, yaw, strength)`: the spine is pushed AWAY from the shot
  (pitch × cos(yaw), roll round +Z × sin(yaw) × 0.8), size `_hit_size` = 0.6 + 1.6 × strength
  (0.6–1.4; Suomi round = 1.0, the old flinch).
- Killed: `_die(zone, yaw_byte, cause)` sends `show_death.rpc(...)` (reliable) BEFORE `state = DEAD`
  → `SoldierVisual.play_death()` keeps `has_death_info`, `death_zone`, `death_yaw`, `death_cause`
  for HR3. On a guest the RPC and the synced DEAD state can arrive in either order – HR3 must
  handle `has_death_info` still false at the moment he turns DEAD (wait a moment or use defaults).
  The fall itself is still the old 0.55 s tween.
- Test: `tools/test_hr1.gd` (yaw byte, yaw_from in 4 directions, wound zone / direction / size, death
  info before DEAD, head-shot kill, grenade BLAST from the burst, Molotov FIRE).


## HR2 – wound reactions (stumble), brief slow-down, blood (2026-11-30)
Plan approved by the owner 30 Nov 2026 (numbers as proposed; Blood switch in Settings, On by default).
- Host (`Enemy._start_reaction`, called from `take_damage` on a wound): picks an `Enemy.Reaction`
  (synced number, new values at the END): LOW if kneeling / prone / `_deployed`, else BLAST for
  grenades, else LEGS for a leg hit, else STUMBLE if faster than `reel_run_speed`, else BODY; FIRE =
  NONE (flinch only). While `is_reeling()` `_think` only runs senses + `_reel_step()` (a step away
  from the shot in the first half for BODY / BLAST, ×`reel_run_speed_factor` of his speed for
  STUMBLE, stopped for LEGS / LOW) – no aiming (`_aim_time` = 0), firing, throwing or decisions.
  A hit during the wind-up cancels the throw (`_end_throw(false)`: grenade kept, slot freed).
  More hits extend it, capped at `reel_max_chain` from the first, then `reel_immune_time` of flinch
  only. All numbers: `EnemyData` "Hit reactions (HR2)" (body 0.5 s / 0.3 m, run 0.6 s 40 %, legs 0.9 s,
  low 0.4 s, blast 0.8 s / 0.6 m, chain 1.5 s, immune 1 s). Same on every difficulty.
- Byte sent in `show_hit` (now **reliable**, + `at`, `bleed`): kind in the low 4 bits,
  `REACTION_MIRROR` 16 (LEGS: right leg hit by `to_local(hit).x > 0`; STUMBLE: variant; others: shot
  from his right), `REACTION_VARIANT` 32 (size 1.12 instead of 0.92; from `hash(name)` + hit count).
- Picture: `SoldierClips` (`scripts/enemies/soldier_clips.gd`, data only): key poses of CHANGES
  (bones as euler Vector3, "hips", "rifle", "rifle_pos", "hand_l"), smoothstep between keys, start
  and end at zero, `sample(kind, t, mirrored, size)`. BODY / BLAST / LOW are made for a shot from the
  front: `SoldierVisual._clip_pose()` turns the spine / head tilt round to point away from the real
  shot (conjugate by `Quaternion(UP, -yaw)`) and scales their twist (`y`) by sin(yaw). Laid on top
  AFTER the pose smoothing (`q = clip * _rot[bone]`), so the jerk stays quick; the HR1 flinch is
  ×0.3 while a clip plays. `clip_kind` / `clip_time` on the Visual; a death ends the clip.
- Blood (`ImpactEffects.spawn_blood(at, direction)`, only with `Settings.show_blood`): spray pool
  `blood_sprays` 8 (14 round dark-red drops, 0.45 s, through `web_fallback`), + `blood_drops_per_hit`
  3 drops on the ground (one world-layer ray each, 0.15–0.9 m on along the shot) in ONE MultiMesh
  `BloodDrops` (`blood_drop_pool` 48, oldest reused; matte, no specular – the low sun made them pale).
  Cleared at the day change (day screen black, like TankTracks) and when Blood is switched off.
  Bullets and blasts bleed (also the killing hit, from `show_death`); fire doesn't.
- Settings: `Settings.show_blood` (cfg "graphics"/"show_blood"), `SettingsMenu.blood` CheckButton
  `Panel/VBox/Grid/Blood` (+ BloodLabel / BloodHint) – added to `ui/settings_menu.tscn` by hand AND
  to `build_scenes.gd`.
- Test `tools/test_hr2.gd`; pictures `tools/shots_hr2.gd [prefix] [battle]` (each reaction frozen at
  its strongest moment: `_front`, `_side_<kind>`, `_legs`, `_blood`, `_drops`). Note: under xvfb the
  frame time is ~0.13 s, so the freeze sets `clip_time - delta`.


## HR3 – deaths that fall the right way (2026-11-30)
Plan approved by the owner 30 Nov 2026 (stains cleared at the day change, like the drops).
- The old 0.55 s "plank" tween in `Enemy._update_visuals` is gone; the SoldierVisual plays a fall clip.
- Host: `Enemy._pick_death(zone, from_yaw, cause)` (in `_die`, before velocity is zeroed) →
  `Enemy.Death` (synced number, new values at the END): PRONE if lying; FIRE; BLAST (away from the
  burst); KNEEL; RUN (> `reel_run_speed`, the way he ran); CRUMPLE (head); KNEE (legs); else STAGGER
  (away from the shot ± a little). Fall yaw as `yaw_from` (0 forward, PI/2 his right). Room check
  `_fall_is_clear(yaw, DEATH_REACH[kind])`: rays at 1.0 m and 0.35 m on `Tank.SIGHT_MASK` (world +
  armour) and one down 1 m out (no ground within 1.2 m = trench edge → blocked). Tries: wanted,
  ±90° (side from `hash(name)`), opposite; `DEATH_FRONT_ONLY` clips never fall backwards. Nothing
  free → SLUMP (sits, back to the wall on the wanted side). `show_death(..., kind, fall_yaw byte)`;
  host keeps `death_kind` / `death_fall_yaw` (tests).
- Clips: `SoldierClips.deaths()` (built once; `_lie_back()` / `_lie_front()` final poses, `_with`
  merges). WHOLE poses, not changes: key 0 = a snapshot of his pose when hit (bones, hips, hand
  targets `_last_grip` / `_last_fore_end`, rifle bone). Per value a track (`_build_tracks`), so a
  value a key leaves out blends from the last key that had it. Values: bones (euler → Quaternion),
  "hips", "hand_r"/"hand_l" (chest space), "pitch" (whole body round the feet, + = onto his back),
  "move" (his frame, −z forward), "lift". Per clip: "length", "contact", "rifle_drop". "front" /
  "back" variants; the Visual picks by cos(fall yaw) and turns the clip (`_death_twist`, blended in
  by the contact time) to the exact way. Lengths 0.7–1.4 s.
- Visual (`_pose_death`, from `_pose` when DEAD unless `_falls_old_way()` = PRONE or lying without
  info): Visual node transform = slope (one ground ray at the start, ≤ 30°, weight by |pitch|) ·
  lift · twist · move · pitch. Bones set directly (no smoothing) + per-soldier `_death_vary` (seeded
  by `hash(name)`). Rifle: held until `rifle_drop`, then its world transform flies in 0.5 s
  (`RIFLE_FALL_TIME`, sideways ease-out, down ease-in) to `_rifle_rest_place()` (beside him, on its
  side, ground ray) – converted back into rifle-bone space each frame, so it stays part of the one
  mesh (and of the baked body). Hands: on the rifle until it drops, then blend to the clip's hand
  targets. At `contact`: thud (the old 0.45 s thud only for the old way) + `ImpactEffects.spawn_stain`
  under the chest (not FIRE, not SLUMP, not without info).
- Another computer: `show_death` may arrive after DEAD → hold the pose up to `DEATH_INFO_WAIT` 0.3 s,
  then the default STAGGER, fall from `hash(name)` (70 % back) – same everywhere.
- `body_after` 3 → 3.5 s (longest clip 1.4 s + 0.3 s wait, finished before the BodyKeeper takes it).
- Stains: `ImpactEffects` "BloodStains" MultiMesh, `blood_stain_pool` 24, size 0.45–0.75 m oval,
  grow from 15 % in `stain_grow_time` 2 s (ease-out), darker than the drops, matte; `_stain_xf` keeps
  the transforms (headless can't read a MultiMesh). Cleared with the drops (`clear_blood`: day
  change, Blood off).
- Test `tools/test_hr3.gd`; pictures `tools/shots_hr3.gd [prefix] [battle]` – every fall at 0 / 0.3 /
  0.6 / 0.9 / 1.5 s from the side + low close-ups (`_low_*`) to see the body lies ON the snow.


## HR4 – polish of the falls (2026-11-30)
Plan approved by the owner 30 Nov 2026: the death-sound hook now (he adds recordings later); the
landing puffs reuse the bullet-hit snow spray.
- Settle: `SoldierVisual.settle_bounce(s)` = sin(π s/T)·(1 − s/T) for 0 < s < `SETTLE_TIME` 0.3 s
  after `contact` (peak ≈ 0.58). Body lift + `SETTLE_LIFT` 0.05 × it (≈ 3 cm), head nods away from the
  ground (`SETTLE_HEAD` 0.18 rad × sign(pitch)) and the hands lift `SETTLE_HANDS` 0.05 m, both 0.06 s
  later. Driven by `death_time` (not the clamped clip time: it may run past the clip's end); ends at
  exactly the HR3 pose. Rifle hops `RIFLE_BOUNCE` 2.5 cm in `RIFLE_BOUNCE_TIME` 0.15 s when it lands.
- Puffs: `_on_ground` – near the camera (`effects_distance` 30 m) – `ImpactEffects.spawn_landing_puff`
  = `_spawn_spray("snow", …)` (the bullet-hit snow pool: no nodes / draw calls of its own, no hole, no
  ricochet) at chest + hips, + knees for BLAST / RUN, only hips for SLUMP. Uses the stain's one ground
  ray (now also done for FIRE / SLUMP deaths when near). `landing_puffs` (Visual),
  `landing_puffs_shown` (ImpactEffects) for tests.
- Last cry: `_play_death_voice()` when he turns DEAD (every way of dying, every computer, near the
  camera only): `RecordedSounds.pick("death")` – nothing without files; the `DeathVoice`
  AudioStreamPlayer3D (SFX bus, unit size 4, at head height) is made only when a recording exists,
  pitch 0.92–1.08, freed by `become_body`. Files `assets/audio/recorded/death_*.ogg|wav` (README there).
- Test `tools/test_hr4.gd`; pictures `tools/shots_hr4.gd [prefix] [battle]` (needs `--fixed-fps 30`:
  real landings, 0.05 / 0.15 / 0.35 s after contact).

## Rifle-butt blow on a soldier (MC1)
- `DamageCause.MELEE` → `Reaction.BLOW` (clip 6 in `SoldierClips`: head snaps back and aside, rifle
  knocked off aim, left hand lets go, soft knees; aimed like BODY), `reel_blow_time` 0.8 s,
  `reel_blow_step_m` 0.5. No blood spray / stain (`Enemy.causes_bleeding`). A kill by a blow uses the
  normal HR3 falls (STAGGER away from the blow, …). Player side: `notes/weapons.md` "Rifle-butt blow (MC1)".

## MP2b: fewer jerks (23 Dec 2026)
- Plan: project doc `claude/plan-mp2b-smoother-battle.md`. Test: `tools/test_mp2b.gd`.
- **Bodies** (`BodyKeeper`): at most ONE job per frame – freeze a part of a pose (`SoldierVisual.bake_step`, 3 ms at a time),
  glue one batch, or let the oldest sink. A waiting body keeps his own picture until his batch draws him
  (`drop_picture`). The day change does everything at once (`finish_work`). Godot's
  `bake_mesh_from_current_skeleton_pose` is not used any more: it reads the shape back from the graphics card (twice per
  body) and the processor waits for the picture. The shape's numbers are read once per kind (`source_arrays`).
- **Welded corners** (`SoldierMesh`, `_st.index()`): corners that are exactly alike are stored once – a soldier 4 593 -> 1 410
  corners, every triangle unchanged (`test_net2b` unfolds them and compares with the old sums); also the co-op Finns and
  the first-person arms. Cloud, per body: pose 2.3 -> 0.45 ms, gluing six 3.1 -> 1.3 ms.
- **Loading** (`ShaderWarmup`): officer + machine gunner are shown too (their shapes were built in the battle: 7 / 11 ms in the
  cloud), and in the mobile battle its sounds are unpacked (`battle_sounds`, 20 recordings, 114 s ≈ 42 MB): in a browser
  Godot unpacks a WHOLE recording at its first play, in one frame. New sound in the mobile battle -> add it there.
- Known, not changed: the browser makes a copy of the recording at every play (`library_godot_audio.js`).
