# Multiplayer architecture and code conventions

Moved from CLAUDE.md (2026-11-01). Read when working on this area; keep it up to date.

## Multiplayer-ready architecture (mandatory)
- Single player = host with no clients (OfflineMultiplayerPeer, peer id 1). Code everything
  through the high-level multiplayer API; check `multiplayer.is_server()` for authority.
- Host is authority for enemy AI, hit detection, damage, deaths, spawning, game state.
- Player nodes are named after their peer id. `PlayerInput` (authority = owning peer) reads
  devices; `Player` only reads `PlayerInput`. One-shot actions are RPCs to peer 1
  (`request_jump/reload/switch/god_mode`), consumed on the host (`consume_*`).
- Shooting: owner's `WeaponController` decides trigger timing + plays effects locally, then
  `server_fire.rpc_id(1, origin, dir)`; host validates (ammo, fire rate, origin), raycasts,
  calls `take_damage()`, broadcasts `show_impact`, sends `confirm_hit` to the shooter.
- Spawning via `MultiplayerSpawner` (players → `Players`, enemies → `Enemies`); synced state via
  `MultiplayerSynchronizer` (InputSync, StateSync, WeaponSync, WaveSync, DummySync).
- No "the player" singleton: use the `players` group. Autoloads: `NetworkManager` (connection)
  and `Settings` (user preferences + quality presets; signal `changed`). Neither holds game state.
- Death: host sets `Player.is_dead` (synced), emits `died`; `Game` respawns after `respawn_time`
  via `Player.respawn()`, which tells the owner's PlayerInput the new view with `set_look` RPC.
- UI only reads state: `HUD` finds the local player and listens to signals. Pause menu (Esc)
  pauses only in single player (`NetworkManager.is_single_player()`), and opens itself whenever
  the mouse is not captured (browser pointer lock needs a click).

## Co-op connection (NET1)
- `NetworkManager`: `host_coop(port)` / `join_coop(address, port)` make an `ENetMultiplayerPeer`
  (port 7777, `MAX_PLAYERS` 4); `coop_available()` is false in the browser. Lobby list
  `lobby_peers` (host 1 first), kept by the host and sent with `_lobby_list` RPC; signals
  `lobby_changed`, `joined`, `connection_lost(text)`, `all_loaded`.
- `begin_battle(test_wave)` (host): `refuse_new_connections`, then `_load_battle` RPC (call_local)
  → everyone sets `coop_battle`, `RunSave.active = false`, `MatchDirector.test_start_wave`, and
  `LoadingScreen.go(game)`.
- **Load gate** (`Game._start_coop`): a client's Game calls `report_loaded()` from `_ready`; the
  host pauses the tree (so no spawns / syncs go to a computer still loading), and on `all_loaded`
  spawns one player per battle peer and unpauses. `ShaderWarmup` waits (up to ~2 min in co-op) for
  the local player; the loading screen shows "Waiting for the other soldiers...".
- `leave_game()` disables the current scene before closing the connection: an offline peer counts
  as the server, so host-only code would otherwise run on a client's battle for one frame.
- Godot prints "Co-op: ..." lines (joined / everyone loaded / left) to the Output panel.
- NET2: the day screen's hold is per computer (`WaveSpawner.set_reader_hold` → `_reader_hold` RPC;
  host = `hold`); a co-op retry is `begin_battle(test_wave, start_battle)` while a battle runs:
  `_stop_battle` RPC (others disable their scene) → host loads → `_load_battle` to each peer.
  `NetworkManager.is_coop_host()`. `--mute` mutes the Master bus for that program start.

## Smoothing on the other computers (NET3)
- Soviet soldiers, tanks and players have a `Smoother` child (`NetSmoother`,
  `scripts/game/net_smoother.gd`, in their scenes). Their StateSync sends
  `Smoother:net_position` (+ `Smoother:net_quat` for Soviets / tanks) instead of `.:position` /
  `.:rotation`, and `Smoother:net_stamp` (host clock, `NetSmoother.now()`) as the **last**
  property – its setter takes the update in, so position and facing of the same update are
  already there. Keep it last when adding synced values.
- Host: `_physics_process` (priority 100, after the parent moved) copies the parent's position /
  quaternion and stamps it. Never moves anything. Single player = host, so nothing changes there.
- Guest: updates go into a short list (duplicates / older ones dropped). Clock difference = the
  smallest (receive − stamp) of the last 2 s; drawing delay = 1.5 × update interval + 2 × jitter
  (30–150 ms; ~35 ms on a LAN at 60 updates/s). Between updates: lerp / slerp; past the newest:
  carries on ≤ `max_extrapolate` 0.15 s; a jump > `snap_distance` 1.5 m (both drawn and newest)
  is shown at once (`snaps`). `process_priority` −50, so SoldierVisual / PlayerBody / TrackAnimator
  read the smoothed position the same frame.
- Your OWN player on a guest: `own_player` – the newest update at once, as before NET3.
- Players turn by their synced view: PlayerBody smooths yaw (turns its Skeleton after
  `Player.rotation.y`) and pitch, `view_smoothing` 25/s, on every computer. Tank turret / gun:
  `Tank.turret_smoothing` 25/s on guests (`_apply_pivots(delta)`); the host aims with the real values.
- Sending rate unchanged (owner 2026-11-18: keep 60): every network frame; only new stamps (one per
  host physics tick, 60/s) are used. `replication_interval` 1/60 was tried and dropped – it is
  rounded up to whole frames (144 fps → 48/s, 60 fps vsync → 30/s).
- Lag simulator (guest, these updates only): `--net-lag=ms --net-jitter=ms --net-loss=%`.
  F3 overlay on a guest: "Net: n smoothed, updates/s, delay, jumps".
- A guest sees the Soviets `delay` + half a round trip late, so his shots at running Soviets
  can miss a little over the internet; lag compensation (host checks where the guest saw them)
  is left for the online milestones (owner OK 2026-11-18).

## Conventions
- Folders: `scenes/`, `scripts/` (player, weapons, enemies, world, game), `resources/`
  (materials, weapons, enemies), `levels/`, `ui/`, `autoload/`, `assets/`, `tools/` (helpers,
  ignored by Godot via `.gdignore`).
- Static typing everywhere, `@export` for tunables (with `##` doc comments), signals between
  systems, short commented scripts. Input actions live in Project Settings (physical keys).
- Data-driven: `WeaponData` (`resources/weapons/*.tres`), `EnemyData` (`resources/enemies/*.tres`).
- Damage interface: `take_damage(amount: float, attacker_id: int, hit_position: Vector3,
  hit_normal: Vector3) -> bool` (returns true if the hit killed). Enemies use attacker_id -1.
- Groups: `game`, `players`, `enemies`, `terrain`, `impact_effects`, `wave_spawner`, `player_spawn`,
  `enemy_spawn`, `attack_point`, `deep_snow`, `navigation_source`, `match_director`, `ammo_crates`,
  `trench_entry`, `day_screen`, `tanks`, `tank_route`, `tank_spawner`, `tank_wrecks`, `molotovs`,
  `battlefield`, `field_plants`, `molotov_crates`, `fire_post`, `body_keeper`, `tank_tracks`, `grenades` (GR1).
- Physics layers: 1 world, 2 players, 3 enemies, 4 triggers, 5 armour (T5: tanks and wrecks are on
  3 AND 5; 6 "field" (F1: stones, trunks) and 7 "wire" (stops only the player): soldiers' bodies never notice them; enemy rays use `Tank.SIGHT_MASK` world + armour + field / `Tank.BULLET_MASK` world + players +
  armour + field – never layer 3, or soldiers would shoot and hide each other).
- Surface metadata `surface` = `snow` (default) / `wood` / `earthwork` / `cloth`; meta
  `attach_holes` makes bullet holes stick to moving targets.
- Hearing: `get_tree().call_group("enemies", "hear_noise", source, interest, radius)`.
- Map: 300 × 300 m, origin in the centre. Finnish trench at z ≈ 52–70 (floor y = -1.4,
  ground y = 0; the centre line is `TRENCH_XZ` in `tools/build_scenes.gd`, z ≈ 58–64, see L1 in milestones.md); enemies come from the south forest (z ≈ -118) towards +z. Forward is -z.
  L3: two communication trenches zigzag back from the line at x = -40 / +40 to z ≈ 107 (ramp out to
  z ≈ 113), `COMM_XZ` (west; east = mirror) and `COMM_AREAS` in the builder; the same rects are
  `TerrainGenerator.extra_trench_areas` (ground lowered to the floor), `ArtilleryBarrage.COMM_TRENCH_AREAS`
  (shelter, no shells/bombs land there) and keep_clear rects in `ForestScatter` – keep all four in step.
  Groups: `rear_spawn` (8 Marker3D, meta `side` west/east, respawns), `retake_point` (10 spots in the
  west half for battle 6's occupiers).
