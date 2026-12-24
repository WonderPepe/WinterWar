# Weapons, Maxim, first-person arms (W1, W2, W3)

Moved from CLAUDE.md (2026-11-01). Read when working on this area; keep it up to date.

## Weapons (W1) – how it is built
- Downloads (Sketchfab glTF zips) stay in `assets_source/` (git-ignored); `tools/import_weapons.py`
  writes `assets/models/weapons/<name>/model.gltf` + textures shrunk to ≤1024 px.
  All three models are CC-BY 4.0 → `CREDITS.md` (shown in the main menu via the builder).
- View models: `_place_gun_mesh()` in the builder puts the glTF under `Model/Mesh`, turned and
  scaled so the model's rear sight lands on `AimPoint` (Mosin model points +z → yaw PI, scale
  0.774; Suomi is in cm → 0.0094). `ViewModel` gathers `bolt_part_names` into a Bolt node and
  hides `hidden_part_names` at runtime (names from the glTF). Per-gun `hip_offset`.
- Maxim = `MountedGun` (StaticBody3D, group `mounted_guns`): host owns `user_id`, `ammo`,
  `is_reloading` (GunSync). `Player.mounted_gun_path` (StateSync) links player → gun; host
  pins the player to `SeatPoint` and handles F (`request_interact`/`consume_interact`).
  `WeaponController` routes trigger/ammo/reload to the gun while mounted; the host's bullet
  logic is shared: `WeaponController.resolve_shot()`. `PlayerInput.add_look()` clamps the view
  with `MountedGun.clamp_look()` (left/right traverse separate). Turning model parts are
  reparented under `Pivot` at runtime (`turning_part_names`); the glTF animation is unused.
- Maxim placement: barrel at y 0.2 in the 0.5 m firing slit (y 0.1–0.6, made taller in W1),
  gun at x = 0 behind the funnel hole of the front wall (L2; pivot 0.6 m behind the outer face, muzzle flush with the hole). Limits ±21°,
  -7°…+4°: `test_w1.gd` checks every allowed aim fits through the slit.

## Arms and Maxim polish (W2) – how it is built
- `FirstPersonArms` (Camera3D/Arms, `process_priority = 100` so it runs after the guns moved):
  6 root bones (upper arm, forearm, hand × 2), one skinned mesh built with SoldierMesh's public
  helpers (`begin_build/use_bone/frustum/sphere/finish_build`), soldier shader. Rest pose =
  arms hanging down, so the MeshInstance needs a `custom_aabb` (else culled when raised).
  IK: hand bone = grip marker basis; wrist = marker − basis·`PALM_CONTACT`; elbow by law of
  cosines; bend direction from `elbow_pole_right` with `bend.z >= 0` (an elbow swinging forward
  folds the arm up in front of the eye when aiming). Out of reach → the shoulder moves forward.
  Separate shoulders: right high/back (at the butt), left low (arm comes up from below).
- Grip markers (`_grip()` in the builder): marker axes are hand axes – fingers along −Y, palm
  along −X (right hand) / +X (left), thumb side −Z. `WeaponController.get_hand_grips()` returns
  [right, left] global transforms (view model or mounted gun). ViewModel blends the right hand
  to `BoltGrip` (re-parented into the runtime Bolt node) with `bolt_hand`, and one hand to the
  pouch with `reload_hand` (`reload_with_right_hand`). MountedGun blends the right hand to
  `BeltGrip` during a new belt.
- Hand-weapon grip lessons: fingers of the right hand point forward-DOWN (thumb over the top);
  pointing them up put the mitten right in front of the eye when aiming.
- Maxim: turning parts now go under a `TurnPivot` INSIDE the glTF (same units as the parts),
  which copies `Pivot` every frame (`pivot.global_transform * _turn_offset`). The glTF animation
  is duplicated, its tracks re-pointed to the moved parts, position keys shifted by
  `TurnPivot.position`, the model's own library REMOVED (otherwise AnimationMixer warns about
  unresolved tracks), and it plays once per shot (`speed_scale = length / shot interval`).
- Heat (host, synced on GunSync with `delta_interval = 0.1`): +`heat_per_shot` per round,
  cooling `heat * cooling_rate` per second (×0.4 while firing), overheated at 1.0 until
  `overheat_recover_heat`. Steam (`make_steam_emitter`, web_fallback) + `steam_hiss.wav` loop
  above `steam_heat`. Owner side: `_can_fire_now` never fires while overheated (click instead).
- Mounted ADS moves the CAMERA to `Pivot/SightEye` (camera.position in Head space × aim
  amount); `_update_view` resets it to zero off the gun.
- Suomi drum (owner's wish: the left hand went through the drum): `GripL` is UNDER the drum (palm up
  on its rim). `ViewModel.magazine_part_name` ("SuomiKP31_Drum") moves the part into a runtime
  `Model/Magazine` node at its centre. Reload = `magazine_progress` 0..1 (tween_method over the
  reload time; key times `MAG_STEPS`): pull down `magazine_pull_m` with the hand → drop (a
  RigidBody3D copy, layer 0 / mask 1, local only, max 4, freed after 15 s) → pouch → new drum
  comes back with the hand → pushed in. The left hand comes from `_left_hand_on_magazine()` (Model
  space) so hand and drum always agree. Per-gun `reload_offset` / `reload_rotation_deg` (Suomi
  lifts and rolls the gun −60° so the change is in view). `tools/shots_drum.gd`, checks in test_w2.
- `tools/shots_w2.gd [prefix] [side]` (the "side" option adds a camera beside the player to
  check the grips), `tools/test_w2.gd`.

## Arms: winter clothing (AR1)
- Plan + owner decisions for AR1–AR6: project doc `claude/plan-arms-winter-clothing.md`.
- Mesh (`FirstPersonArms._build_mesh`, still ONE skinned surface, 6 bones, ~6300 triangles):
  sleeves are `_tube()`s – rings of points whose radius comes from a shape function (folds =
  sums of sines; per-arm phases so left and right differ), normals from the neighbouring points.
  Upper arm 12×18, forearm 20×22. The fold terms fade out at the tube ends so the ends match the
  round elbow spheres (one on EACH bone – a sharply bent elbow showed an open tube otherwise).
  Sleeve end = a hem turned in towards the tunic (`SMOCK_INSIDE`). Mitten: ribbed knitted cuff
  (`_tube`, 18 ribs) with a closed rolled top, bigger pouch; `PALM_CONTACT.x` −0.027 → −0.03.
- Colours: alpha = cloth code for `fp_arms.gdshader` (0.5 smock, 0.65 tunic, 0.8 mitten).
  `_bake_wear()` paints dirt/snow into the vertex colours once (rest pose): sleeve underside
  (`UNDERSIDE`, per arm, in bone space – MEASURED from the hip/ADS poses of both guns; if AR2
  changes how the sleeves roll, measure again), elbows, cuff edge; faint snow patches on the top
  side; mitten palms, fingertips, oily trigger finger + thumb tip.
- Shader `resources/shaders/fp_arms.gdshader` (the soldier shader is untouched): `cull_disabled`
  (open cuffs show their shaded inside, never a paper-thin edge; back faces ×0.45), grain from
  `snow_mask.png` b channel (fine for the smock, coarser two-size mix for wool), broad variation
  from r; roughness 0.9–0.97, specular 0.1–0.2. Warmed up by `ShaderWarmup` like before (the
  arms are drawn while the view models are shown behind the cover).
- AR1b thumbs + wrist: bones 6/7 = `ThumbL`/`ThumbR` (root bones like the rest), hinged at
  `THUMB_BASE` (hand space, x mirrored for the left). `ViewModel.thumb_right_deg` /
  `thumb_left_deg` (Euler, Godot's YXZ order, hand space: x lifts the thumb from along the
  fingers towards the thumb side, y swings it to/away from the palm, z for the left hand swings
  it towards the palm). `get_thumb_turns()` relaxes a thumb back to the built pose while its
  hand is off the grip (bolt, cocking knob, pouch, drum change); Maxim + bottle: built pose.
  Values: Mosin left (0, −30, 50) = up along the fore-end's left side; Suomi right (64, 58, 15) =
  straight across the gun (hinge and tip both at z ≈ 0.123) over the stock top, right against the
  back of the receiver's end cap (z ≤ 0.105) and just behind the cocking handle (z ≤ 0.095, knob
  at x 0.05) – owner 17 Nov: "straight across the gun, not bent towards the shooter, closer to
  the cocking handle" (first try 100, 62, 0 leaned 3.4 cm back). It can't go further forward:
  the cap is in the way. Found by measuring the glTF parts (AABBs / a slice of the
  triangles at one z) – the Mosin's fore-end wood starts at y 0.014 at z −0.27, so GripL went
  from y −0.012 (palm 2.6 cm below the wood) to 0.015.
- Wrist: the tunic cuff and the mitten's knitted cuff use `SoldierMesh.use_bone_fn()` – weight
  forearm → hand from `WRIST_BLEND_TOP` (6 cm above the wrist) to `WRIST_BLEND_BOTTOM` (2 cm
  below), smoothstep. Both layers share the same weights at the same height, so the grey sleeve
  stays inside the mitten cuff (tunic tapers to r 0.034 inside it). The smock sleeve and the
  mitten hand are still 100 % one bone (AR2: elbow blend, twist spread).
- Tests (`test_w2.gd`): Mosin left thumb tip up beside the fore-end; Suomi right thumb behind the
  cap/handle and crossing over the stock.

## Arms: bending and the trigger finger (AR2)
- Elbow: the upper-arm tube, both elbow spheres and the forearm tube use one blend function –
  weight upper → forearm over `ELBOW_BLEND` (3.5 cm) above → below the elbow point.
  `_bake_wear` takes the bone with the bigger weight.
- Twist spread (`_solve_arm`): upper arm rolled towards the elbow's bend (`bend * sgn`, so the
  left arm's hint points the same way as its palm-up hand), forearm half-way
  (`upper.x + hand.x`), the wrist cuffs blend the rest. `UNDERSIDE` was measured again and is
  now per bone [L upper, L fore, R upper, R fore] – measure again if the twist changes.
- Trigger finger: bone 8 `IndexR` (right mitten only; the left index stays on the hand bone),
  hinged at `INDEX_BASE`. `ViewModel.index_outside_deg` / `index_trigger_deg` per gun (Euler,
  hand space); `WeaponController.trigger_finger` (local picture only, moved at 6/s towards
  `_trigger_finger_target()`): 0 outside the guard (reloading, sprinting, bandaging, climbing,
  raising the gun incl. Suomi cocking), 0.6 resting on the guard (hip), 1 on the trigger (aiming,
  firing, 0.6 s after a shot), 1.15 for 0.08 s after a shot (the squeeze). On a bolt / cocking
  knob (`bolt_hand`) it curls to `ViewModel.INDEX_KNOB_DEG`.
  Values from the model's trigger + guard shapes (side cut through x ≈ 0): Mosin blade front
  z ≈ 0.115, guard z 0.085–0.147, bottom y −0.045; Suomi blade z 0.017–0.027, guard z
  −0.007–0.04. Mosin (18, −6, 36) / (−9, 0, 6); Suomi (30, −3, 30) / (9, 3, 3). The Suomi hand
  sits far back (for the thumb, AR1b), so its finger only reaches the blade's back edge (5 cm
  finger, 6.6 cm to the front) – seen from the side it looks right.
- `WeaponController.get_finger_turns()` → [right thumb, left thumb, right index] (replaces
  AR1b's `get_thumb_turns`). The Maxim's thumbs: W5 at the end of this file.
- No mitten "compression" (bone scale) – not needed in the close-ups.
- Tests (`test_w2.gd`): finger 0.6 at the hip / 1 aiming / 0 sprinting, tip within 2 cm of the
  trigger when aiming, >100 elbow vertices shared, forearm roll between upper arm and hand,
  Maxim thumbs press while firing.

## Arms: hand positions (AR3)
- Mosin `BoltGrip`: palm down towards the rifle, fingers forward over the knob (was the firing
  grip's angle). `ViewModel._hand_to_knob()`: on the knob the hand turns only
  `bolt_hand_roll_share` (Mosin 0.35 → 28° of the handle's 80°; its turn before the handle moves
  is `_bolt_grip_rest`, saved in `_ready` before BoltGrip is re-parented into the Bolt node);
  on the way it follows a curve bowed out by `bolt_hand_lift` (Mosin (0.03, 0.03, 0) Model
  space = up and out, over the receiver). Suomi: share 1, no lift (the cocking handle slides,
  it doesn't turn).
- Suomi `GripL` (owner: "the left hand keeps the gun up when aimed and pulls it slightly back to
  the shooter"): stays on the drum; palm on the drum's FRONT-lower edge – z −0.163 (drum
  −0.17 … −0.121, centre z −0.145), 0.081 from the drum's axis (r 0.077), palm tilted back
  towards the shooter (palm (0.3, 1, 0.45)). Wrist 37°. The drum change starts/ends there.
- Right wrists measured (forearm ↔ hand): Mosin 75°, Suomi 59°. The right forearm comes up
  steeply from the fixed shoulder below the gun; straightening the hand was tried (Suomi 36–44°)
  but then the thumb (owner-approved) moves back and the trigger finger loses 1–2 cm of reach –
  NOT done. The cure would be the shoulder position, which is out of scope (owner's brief).
- Tests (`test_w2.gd`, AR3): hand turn on the knob 15–40°, palm stays on the knob, curve up and
  out at half-way, the palm never inside the receiver box on the way, left palm on the drum's
  front-lower edge, left wrist < 45°.
  Old, not AR1: on the Suomi the right upper arm passes the camera's near plane at the screen edge.
- Daylight screenshots: `MatchDirector.test_start_wave = 4` before loading the game, with the
  enemies / air raid / artillery disabled (battle 1 is night – colours can't be judged there).

## Mosin bolt cycle (after each shot)
- `ViewModel.play_bolt_cycle()`: handle rolls up (`bolt_roll_deg` 80°, around the bolt axis
  `bolt_roll_pivot`, measured from the glTF parts), bolt slides back `bolt_travel`, forward, handle
  rolls down. Right hand rides on `BoltGrip`. Timings are fractions of `bolt_cycle_time` (1.25 s),
  matched to the clicks of `assets/audio/recorded/bolt_mosin.ogg` (0.78 s, cut from
  `assets_source/370345…mosin-nagant-bolt-action-cycle.wav` at 13.38 s; the sound starts at 25 % of the cycle).

## Suomi cocking handle and cases (W3, W3b)
- Open bolt, non-reciprocating handle: the bolt is NOT animated (owner: not visible), and the
  handle (`SuomiKP31_Handle`, the lever under the rear of the receiver) never moves when firing.
- WHEN it is cocked (owner, W3b): first time the gun is taken out in each life (also after a
  respawn), and a reload of an EMPTY drum. A tactical reload (rounds left) does not cock and is
  exactly the W2 drum change. `ViewModel.is_cocked` (false for a fresh gun, set true at the snap,
  false again on respawn – WeaponController `_was_dead`); `needs_cocking()`.
  `WeaponController._raise_current()` raises + cocks and blocks firing for `cock_time()`;
  no aiming while `is_cocking`. `_set_is_reloading` passes `cock = mag empty or not cocked`.
- `ViewModel.cocking_handle_part_name` moves the part into a runtime `Model/CockingHandle` node;
  `BoltGrip` (the knob) is re-parented onto it, so the right hand (`bolt_hand`) rides along.
  `_add_cocking(start)` adds to the parallel tween (times in seconds, `COCK_*`): the gun turns
  to `cock_offset` / `cock_rotation_deg` in `COCK_POSE_TIME` so the handle is in view, the hand
  goes to the knob, the handle is pulled back `cocking_travel` (0.045 m – limited by the slot
  under the end cap in this model; ease-out), let go at `COCK_RELEASE_AT`, snaps forward in 0.06 s
  (ease-in), a small knock (`_cock_knock`, sets `is_cocked`), hand and gun back to rest
  (`COCK_END` ≈ 0.96 s after `start`, plus the 0.25 s pose = `cock_time()` ≈ 1.2 s). In an empty
  reload the cocking ends just before the reload time and the drum change runs a little faster
  (`mag_time`) so the drum is in before the gun turns. `_restart_tween()` resets the handle.
- Sound: `assets/audio/recorded/cock_suomi.ogg` (0.48 s, cut from freesound 676588 "Colt SMG -
  Firing, Handling" by hyperix6, CC0, 0.47–0.95 s of the file: scrape, clack, rattle; the rattle
  ×2.5 louder; its gunshot at 1.10 s is NOT used). `WeaponData.get_cock_sound()` →
  `cock_<recording_name>…`. The ViewModel emits `cock_sound_cue` so the clack
  (`COCK_SOUND_CLACK_AT` 0.12 s in) lands when the handle is fully back – the rattle then falls on
  the snap forward. WeaponController plays it on its own `CockAudio` player (never cuts a reload
  sound), only for the player on this computer.
- Empty cases: `eject_case_part_name` ("9mm_Case", still hidden on the gun; the bullet child is
  removed from the copy) → a pool of `CASE_POOL_SIZE` (12) holders made once at start and reused
  round-robin. They fly in the space of the WeaponHolder (camera-fixed; `_case_xform`), NOT the
  world (W3b: in world space walking right made them fly left, and jumping bent their arc).
  `play_fire()` throws the next one out of `Model/EjectionPort` (right side, in front of the drum)
  to the right, a little up and back, spinning; plain maths in `_process` (gravity = view's down),
  hidden after `CASE_LIFETIME` 0.5 s. No physics bodies, no particles (so no web_fallback).
  Local only, like the rest of the view model.
- Tests in `test_w2.gd` (W3 blocks: first equip, cases while moving, tactical vs empty reload,
  respawn); screenshots `tools/shots_w3.gd [prefix]` (reload frozen at several moments of the
  cocking, cases in the air – also while running right; each also from the side).

## Hit zones (D9)
- `WeaponController.resolve_shot` (host): if the bullet hit an `Enemy`, `hit_zone_at()` gives
  `Enemy.HitZone` (BODY / HEAD / LEGS) and `zone_damage_multiplier()` scales the damage (after the
  distance falloff). Numbers per enemy type: `EnemyData` → Combat → head 4, legs 0.6.
- Zone limits are constants at "damage & death" in `enemy.gd` (`HEAD_LENGTH`, `LEGS_STANDING`,
  `LEGS_KNEELING`, `LEGS_PRONE`). They follow the capsule sizes in `_update_visuals()` (1.8 / 1.2 m,
  prone 1.7 m lying along the body) – change both together.
- Result with 100 health: Mosin / Maxim – head and body kill, legs 60. Suomi – head kills (to 60 m,
  less with falloff), body 25, legs 15. Beyond 400 m the Mosin's falloff already left a body hit
  short of a kill before D9; a head shot now kills at any range.
- Signal `hit_confirmed(killed, zone)`: anything listening must take both arguments.
- Not zoned: `take_damage()` called directly (fire, shells, bombs), the tank, the target dummy,
  and damage to players.

## Rifle-butt blow (MC1)
- Plan + owner decisions for MC1–MC4: project doc `claude/plan-melee.md`.
- Input action `melee` = V + middle mouse (project.godot; Controls screen row under Reload).
  `PlayerInput` calls `Player.melee.press()` (owner side: the picture starts at once) →
  `MeleeHandler.request_swing` RPC to the host (checks the sender, `can_swing()`, cooldown with 0.1 s
  tolerance) → host times the swing itself (`_host_t`), `show_swing` (call_remote) to the others, and
  at `hit_at` `_strike()` → `find_target()`.
- `MeleeHandler` (`scripts/player/melee_handler.gd`, Player child "Melee" made in `Player._ready`):
  `reach_m` 1.8 (eye → nearest point of the soldier's upright centre line, minus his capsule radius),
  `cone_deg` 70 (full width; right up against him the angle doesn't matter), one world-layer ray from
  the eye (walls, sandbags, bunker block it), the NEAREST soldier only. `damage` 35 →
  `Enemy.take_damage(…, DamageCause.MELEE)`; `confirm_hit` (hit marker, zone BODY) and `blow_landed`
  (owner: `add_shake` 0.45 + `ViewModel.add_kick`). `hear_noise` 10 m. `kills` (= "Melee kills", synced
  to the owner like GR2's `thrown_back`; `RunSave` key `melee_kills`; end screen line).
  `can_swing()`: not dead / climbing / bandaging / on the Maxim / bottle selected / grabbing a grenade /
  while the gun is raised or cocked (`WeaponController.is_raising()` – a swing would kill the cocking
  tween and leave the Suomi uncocked). A reload is cut short (host `is_reloading = false`) and restarted
  with `WeaponController.start_reload_now()` when the swing ends. `reset()` on respawn.
- WeaponController: no firing (`_can_fire_now`), aiming, reload start or weapon switch while
  `melee.is_swinging()`; trigger finger outside the guard; `get_view_model()`.
- ViewModel `play_melee(duration, hit_at)`: tween of `anim_offset` / `anim_rotation` – wind-up
  (`melee_windup_*`, 45 % of hit_at, pulled back and turned right) → strike (`melee_strike_*`: rotation
  (23°, 157°, −20°) = the gun swung round, muzzle back over the LEFT shoulder, butt forward at head
  height; offset (−0.42, 0.34, −0.04) puts the butt near the screen centre) → held 0.08 s → back by
  `duration`. Model origin lies between the hands (Mosin GripR z 0.19, GripL z −0.27), so the gun
  turns round its middle; the arms follow by IK. Same values for both guns (screenshots looked right).
- PlayerBody: `_blow_amount()` (0 → 1 at the blow, held, back) blends the gun to chest-space
  (−0.02, 0.56, −0.42) with its muzzle back over the right side (looking_at (0.25, 0.12, 0.96)), spine
  leans in and twists; no gun smoothing during the blow.
- Enemy: `DamageCause.MELEE`, `Reaction.BLOW` (both appended), `EnemyData` "Close combat (MC1)"
  `reel_blow_time` 0.8 / `reel_blow_step_m` 0.5; the source of a blow is the attacker (like bullets);
  `Enemy.causes_bleeding()` (no blood for FIRE or MELEE, used by show_hit / show_death / the stain).
  `body_height()` / `body_radius()` for the reach. Clip 6 in `SoldierClips` (head snaps back and aside,
  rifle knocked off aim, left hand lets go, staggers on soft knees); SoldierVisual turns it like BODY.
- Tests: `tools/test_melee.gd` (reach, behind / beside / wall, nearest only, 3 blows kill, melee kills,
  can't-swing cases, no fire / aim, reload restart, saved run, end screen); `test_coop.gd` (a guest's
  blow reaches the host and lands). Screenshots: `tools/shots_melee.gd [prefix] [side]`.

## Puukko (MC3)
- Model: `tools/import_weapons.py --puukko` reads the UNZIPPED Sketchfab download in
  `assets_source/finnish_sami_knife/` (39 k triangles, sixteen 2048 px maps) and writes
  `assets/models/weapons/puukko/` (617 triangles, 4 materials = colour + normal at 256 px, fixed
  metal/roughness; 189 kB): metres, 23 cm long, origin = the middle of the wooden grip, blade along −z,
  edge down (−y). 4 surfaces = 4 draw calls while it is in the hand.
- Loadout slot **2** (`WeaponController.KNIFE_SLOT`) – the Mosin stays slot 0, the Suomi slot 1, so the
  ammo arrays, saved runs and the old tests are unchanged; only the KEYS moved:
  `PlayerInput.WEAPON_KEYS` {weapon_1 → 2, weapon_2 → 0, weapon_3 → 1}; new action `weapon_3` (key 3;
  project.godot + `setup_project.gd`). Controls screen rows updated.
- `WeaponData.is_melee` + group "Close combat (is_melee)" (`melee_reach_m` 1.3, `melee_damage` 70,
  `melee_damage_behind` 100, `melee_swing_time` 0.45, `melee_hit_at` 0.15, `melee_recover_time` 0.15);
  `resources/weapons/puukko.tres` (magazine 0 → never reloads). WeaponController: the fire button calls
  `player.melee.press()` (once per click), no aiming (`is_aiming` false), `is_knife_out()`; HUD hides the
  ammo text.
- MeleeHandler: the swing's numbers come from the weapon in the hand when it starts (`_knife()`):
  `shown_time` / `shown_hit_at` (every computer, also PlayerBody) and `_host_time` / `_host_hit_at` /
  `_host_knife` (host). `_strike` with the knife: `find_target(knife reach)`, `DamageCause.KNIFE`
  (appended), 100 if `is_behind(e)` (> 100° from his facing) or `e.is_reeling()`, else 70; `last_damage`.
- Enemy: `KNIFE` = from the attacker, bleeds, `_start_reaction` → NONE (flinch only) – after ending a
  bayonet CHARGE / WINDUP.
- View model `scenes/weapons/puukko_viewmodel.tscn` (written by `_build_puukko_view` in the builder, then
  tuned by hand in the .tscn – see gotchas: the builder can't be run as a whole any more): `_view_root`
  (unused Muzzle/flash), Mesh turned 30° up / 15° in, `hip_offset` (0.03, −0.05, 0), GripR = the Mesh's own
  turn (fingers −y, palm −x of the knife) at knife-space (−0.022, 0.012, −0.008): the handle runs through the
  middle of the mitten's pouch, 2.2 cm in from the palm, so only the brass ends show (owner 2026-12-01: "the
  hand hides the handle"; before, the palm only touched the handle's side and the whole handle showed).
  GripL hanging down out of view (−0.34, −0.5, 0.25); the stab =
  `play_melee` with its own `melee_windup_*` / `melee_strike_*` (drawn back, then forward to the middle).
- PlayerBody `Hands.KNIFE` (after BANDAGE, before GUN): rifle on the back (on_back), `_update_knife()` puts
  the glTF on a BoneAttachment at the right forearm's end (rotation −90° x = blade along the forearm, out of
  the fist); right hand (0.18, 0.18, −0.3) → (0.06, 0.38, −0.56) by `_blow_amount()`, left hand on guard.
- Tests: `test_melee.gd` (keys, no ammo text, no aiming, fire stabs, 70 front, no stagger, blood, 1.65 m
  out of reach, one stab from behind kills); `test_bayonet.gd` (a stab stops a charge); `check_web_pack.gd`.
  Screenshots: `shots_melee.gd` now also slot 2.

## MP1: the Maxim in 6 draw calls (23 Dec 2026)
- The imported model is 27 visible parts = 27 draw calls. `MountedGun._simplify_model` (at start, everywhere the
  gun is used) joins the parts that never move against each other – `JoinedMount` (3 materials) and `JoinedGun`
  (under TurnPivot) – and draws the belt as two MultiMeshes, `BeltCartridges` (11) + `BeltEmpty` (7). The parts'
  nodes stay, hidden: the belt animation still moves them, `_update_belt` copies them on `mixer_applied` (only
  while firing).
- The picture is the same (compared before / after: 3 views × 3 belt positions; only single pixels on the cartridges'
  edges differ). Join with `_append_surface`, NOT `SurfaceTool.append_from`: some parts are stretched and it bends their
  normals (the light on the gun changed).
- Test: `tools/test_mp1.gd`.

## W4: the Maxim on the M/21 tripod and a gun table (23 Dec 2026)
- Owner: no wheels in a bunker; chose mockup A (tripod) with the spare boxes and water can on the shelf. History: the
  Finnish M/21 tripod (1921) – grip loops on the front legs, telescoping rear leg, spare-bolt box under the cradle, a
  steel band round the water jacket (jaegerplatoon.net MG1). No bunker-specific Finnish mount was found described.
- `tools/build_maxim_mount.gd` makes two meshes with one material (`maxim_mount.tres`, texture `maxim_mount.png` from
  `make_textures.py`: upper half wood, lower half worn paint, alpha = roughness; colours = vertex colours):
  `Mount` (table, tripod, boxes, can, step; stands still) and `Pivot/Cradle` (cradle, band, elevating screw; turns
  and tilts with the gun). Change numbers there and run it again – don't edit the .res files.
- Limits: the front wall's inner face is z = -0.10 and the slit's sill y = 0.238 in the gun's space (test_mp1 checks);
  the tripod's hub is exactly under `Pivot`, else the cradle slides off it when the gun turns.
- The glTF's carriage and "AMMO" box are hidden with `hidden_part_names` – set in BOTH `maxim_mg.tscn` and the
  gun's node in `levels/test_level.tscn` (the level keeps its own copy of the list and wins).
- `PlatformCollision` now ends at the table's top (-0.13); same footprint, so no navmesh bake. Gun, sights, hands, seat
  and limits unchanged. Gun + mount = 5 draw calls (before W4: 8; before MP1: 29).
- W4b (owner: "bullets are still in the belt when it has been fired"): a Maxim pulls the cartridges out, so the left
  side of the belt is EMPTY – `BeltEmpty` draws `maxim_belt_empty.res` (the model's fired piece without its brass, made by
  the same builder; `MountedGun.empty_belt_mesh`). On the right only the rounds that are left hang (`_show_belt_left`: the
  last 11 run up into the gun, 0 = none; the new belt appears half-way through the reload).
- W4c (owner: "belt does not move", "when reloading, the belt is staying on the left side"): the belt is now
  `scripts/weapons/gun_belt.gd` (TurnPivot child `Belt`, `Cartridges` + `EmptyBelt` MultiMeshes; replaces `_update_belt`,
  `_show_belt_left` and the model's own animation, which stood still for 45 % of each shot and then jumped back a step –
  with equal pieces that looked like no movement). Worked out on every computer from the synced `ammo` / `is_reloading`:
  one even step per round; left: 3 loops with a full belt, growing by one per round, a pile of 20 on the table (then the
  top fold is reused); reload (share of the 6 s): 0.08–0.30 old belt out, 0.30–0.44 it slides off the table, 0.46–0.66 the
  new one rises out of the box, 0.66–0.78 its end comes out on the left. No work while the belt is still.
- Lesson: MP1's test only saw the hidden animated parts move, not the drawn belt – check what is DRAWN.

## W5: the Maxim's real handgrip and thumb trigger (24 Dec 2026)
- Owner's picture ("Handgrip" of the Finnish Maxim) + mockup approved: two checkered dark brown wooden grips with
  knurled caps, steel plate with catch and safety strip, oval ringed button on a hinged lever; BOTH thumbs press.
- `tools/build_maxim_grip.gd` (uses the shapes of `build_maxim_mount.gd`) writes `maxim_handgrip.res` (steel + wood) and
  `maxim_trigger.res` = 3 draw calls, ~7 400 triangles; `… build_maxim_grip.gd textures` paints the wood's two pictures
  (then `--import`). Nodes `Pivot/Handgrip`, `Pivot/Trigger` (its origin = the hinge) in `maxim_mg.tscn`.
- The model's own block grips are part of its body mesh: `MountedGun.model_ends_at_z` (0.3855) leaves out every triangle
  that reaches further back (346) when the parts are joined; a plate behind the steel one closes the holes.
- Press: `trigger_press` 0..1 (picture only, on every computer): 0.06 s down, 0.22 s back; the lever turns 11° only
  after the thumbs touch it (`TOUCH_AT`). Gunner's computer: `WeaponController.is_pressing_spade_trigger()` (button held, not
  overheated / empty / reloading / ducked); others: the gun's shots.
- Owner (24 Dec): the shot came just before the button was in. Now the first round WAITS for the button (`trigger_press` = 1,
  ~0.06 s after the click, `WeaponController._owner_process`); a click shorter than that still fires one round (`shot_waiting`).
- Hands: `FirstPersonArms` has a second mesh (`SpadeArmsMesh`, `_mitten_spade`): mittens closed round an upright bar,
  thumbs with two joints (`spade_thumb_turns` works the joints out from the tip point `get_thumb_tip()`); 6 more bones, own
  shoulders / elbow direction on the gun. Only one of the two meshes is ever drawn. During a new belt the right mitten is an
  OPEN one in the same mesh (the closed one shrunk to nothing): a closed fist can't leave a bar without going through it.
- Lesson: the mockup's grips were see-through (triangles wound the wrong way – you saw the inside of the far wall and the
  bracket behind). `test_w5.gd` checks the winding of every triangle, and every corner of the drawn arms against grips,
  plate, brackets, button and the other thumb. Pictures: `tools/shots_w5.gd`.
