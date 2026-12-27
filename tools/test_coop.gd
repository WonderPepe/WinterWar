extends Node
## NET1 automated co-op test (not part of the game): two copies of the game on one computer,
## connected over ENet (localhost). This copy is the host; it starts the second copy (the
## client) itself with the same script and `--role=client`:
##   godot --headless --path . --script tools/run.gd -- tools/test_coop.gd
## Checks: lobby, load gate, both players on both computers, Soviets made on the client,
## the client's own player follows the host, a shot from the client kills a Soviet (credited
## to the client), and the client's player goes away when he leaves.
## Both copies run this same script, so its RPCs match (they live at /root/TestRunner).

const PORT: int = 7791
const TIMEOUT: float = 120.0

var role: String = "host"
var fails := 0
var client_pid: int = -1
var _client_lines: PackedStringArray = []
var _client_done: bool = false
var _shoot_request: String = ""
var _swing_request: bool = false
var _finish: bool = false


func check(cond: bool, msg: String) -> void:
	print(("PASS  " if cond else "FAIL  ") + ("[%s] " % role) + msg)
	if not cond:
		fails += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Wait until `cond` is true (or `seconds` have gone). Returns the last value.
func wait_for(cond: Callable, seconds: float) -> bool:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await get_tree().process_frame
	return bool(cond.call())


func players() -> Array[Node]:
	return get_tree().get_nodes_in_group("players")


func local_player() -> Player:
	for n in players():
		if (n as Player).is_local_player():
			return n as Player
	return null


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--role=client":
			role = "client"
	await get_tree().process_frame
	if role == "client":
		await _run_client()
	else:
		await _run_host()


# --- Host ------------------------------------------------------------------------------------

func _run_host() -> void:
	check(NetworkManager.host_coop(PORT) == OK, "host opens port %d" % PORT)
	check(NetworkManager.lobby_peers == [1], "lobby lists only the host at first")
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"),
			"--script", "tools/run.gd", "--", "tools/test_coop.gd", "--role=client"])
	client_pid = OS.create_process(OS.get_executable_path(), args)
	check(client_pid > 0, "client copy started (pid %d)" % client_pid)
	var joined: bool = await wait_for(func() -> bool: return NetworkManager.lobby_peers.size() == 2, 30.0)
	check(joined, "client joined the lobby")
	if not joined:
		_end()
		return
	var client_id: int = NetworkManager.lobby_peers[1]
	await frames(10)
	NetworkManager.begin_battle(1) # Test mode battle 1: the wave comes after 3 s
	check((multiplayer.multiplayer_peer as ENetMultiplayerPeer).refuse_new_connections, "no new connections once the battle starts")
	# The load gate: the host's battle waits with nobody in it until the client is loaded.
	var gated: bool = await wait_for(func() -> bool: return get_tree().get_first_node_in_group("game") != null, 30.0)
	check(gated, "host loaded the battle")
	# A longer countdown than Test mode's 3 s, so the client can watch it run (the host is still
	# paused at the load gate here, so the timer has not moved yet).
	var hs := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	if hs:
		hs.start_at_wave(1, 8.0)
	var two: bool = await wait_for(func() -> bool: return players().size() == 2, TIMEOUT)
	check(two, "both players exist on the host (load gate opened)")
	if not two:
		_end()
		return
	var cp := get_tree().get_first_node_in_group("game").get_node("Players/%d" % client_id) as Player
	check(cp != null and cp.get_peer_id() == client_id, "the client's player is named after his peer id")
	check(cp != null and not cp.is_local_player(), "the client's player is not the host's local player")
	check(not get_tree().paused, "host's battle runs once everyone is in")
	# Soviets come.
	var enemies: bool = await wait_for(func() -> bool: return get_tree().get_nodes_in_group("enemies").size() > 0, 40.0)
	check(enemies, "Soviets spawned on the host")
	if not enemies or cp == null:
		_end()
		return
	await get_tree().create_timer(1.5).timeout
	# Stage a shot: the client's soldier stands in the open field, a Soviet 8 m in front of him.
	var ground := func(x: float, z: float) -> float:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 50, z), Vector3(x, -50, z), 1)
		var hit: Dictionary = cp.get_world_3d().direct_space_state.intersect_ray(q)
		return float(hit.position.y) if not hit.is_empty() else 0.0
	var px: float = 0.0
	var pz: float = 25.0
	cp.respawn(Transform3D(Basis.IDENTITY, Vector3(px, ground.call(px, pz) + 0.1, pz))) # facing -z (the field)
	var enemy: Enemy = null
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Enemy and (e as Enemy).state != Enemy.State.DEAD and not (e as Enemy).is_in_group("tanks"):
			enemy = e
			break
	check(enemy != null, "a living Soviet to aim at")
	if enemy == null:
		_end()
		return
	var ez: float = pz - 8.0
	enemy.global_position = Vector3(px, ground.call(px, ez) + 0.05, ez)
	enemy.velocity = Vector3.ZERO
	enemy.set_physics_process(false) # stand still for the shot (his StateSync still runs)
	await get_tree().create_timer(0.6).timeout
	_shoot.rpc_id(client_id, String(enemy.name))
	var dead: bool = await wait_for(func() -> bool: return not is_instance_valid(enemy) or enemy.state == Enemy.State.DEAD, 15.0)
	check(dead, "a shot from the client killed the Soviet (host decides)")
	check(cp.kills >= 1, "the kill counts for the client (%d)" % cp.kills)
	# MC1: a rifle-butt blow from the client – a Soviet 1.2 m in front of him; the host decides.
	var target: Enemy = null
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Enemy and (e as Enemy).state != Enemy.State.DEAD and not (e as Enemy).is_in_group("tanks"):
			target = e
			break
	if target:
		var mz: float = pz - 1.2
		target.global_position = Vector3(px, ground.call(px, mz) + 0.05, mz)
		target.velocity = Vector3.ZERO
		target.set_physics_process(false)
		var hp: float = target.health
		await get_tree().create_timer(0.4).timeout
		_swing.rpc_id(client_id)
		var shown: bool = await wait_for(func() -> bool: return cp.melee.is_swinging(), 10.0)
		check(shown, "MC1: the client's swing reached the host (his body swings there)")
		var struck: bool = await wait_for(func() -> bool: return not is_instance_valid(target) or target.health < hp, 5.0)
		check(struck and is_instance_valid(target) and absf(hp - target.health - cp.melee.damage) < 0.01,
				"MC1: the host landed the client's blow (%.0f → %.0f)" % [hp, target.health if is_instance_valid(target) else -1.0])
		# MC2: the same Soviet now runs the client through with the bayonet (the host decides).
		await get_tree().create_timer(1.5).timeout # (his stagger is over)
		if is_instance_valid(target) and target.state != Enemy.State.DEAD:
			target.state = Enemy.State.HOLD
			target.hold_point = target.global_position
			target.set_physics_process(true)
			target.start_bayonet(cp)
			var pinned: bool = await wait_for(func() -> bool: return cp.is_bayoneted, 5.0)
			check(pinned, "MC2: a Soviet's bayonet goes into the client's soldier (host)")
			var gone: bool = await wait_for(func() -> bool: return cp.is_dead, 9.0)
			check(gone, "MC2: …and he dies a few seconds later")
	else:
		check(false, "MC1: a living Soviet for the blow")
	# T7: the SMK drives onto the mine, then two bottles on its engine deck.
	var smk: Tank = (get_tree().get_first_node_in_group("tank_spawner") as TankSpawner).spawn_heavy_tank()
	smk._distance = smk._route_length - 3.0
	var front := smk.get_node("Turret2") as SecondTurret
	var stuck: bool = await wait_for(func() -> bool: return smk.track_broken, 15.0)
	check(stuck, "T7: the SMK runs onto the mine (host)")
	front.set_physics_process(false) # T8: held at a known angle, the client reports what he sees
	front.turret_yaw = 0.7
	front.gun_pitch = -0.1
	front.show_gun_fire.rpc()
	await get_tree().create_timer(1.5).timeout
	smk.molotov_hit(smk.engine_deck.get_center())
	await get_tree().create_timer(1.5).timeout
	smk.molotov_hit(smk.engine_deck.get_center())
	var reported: bool = await wait_for(func() -> bool: return _client_done, 20.0)
	check(reported, "client sent its report")
	for line in _client_lines:
		print(line)
		if line.begins_with("FAIL"):
			fails += 1
	# The client leaves: his player goes away on the host.
	_quit_client.rpc_id(client_id)
	var gone: bool = await wait_for(func() -> bool: return players().size() == 1, 15.0)
	check(gone, "the client's player is removed when he leaves")
	_end()


@rpc("any_peer", "call_remote", "reliable")
func _client_report(lines: PackedStringArray) -> void:
	_client_lines = lines
	_client_done = true


func _end() -> void:
	if client_pid > 0 and OS.is_process_running(client_pid):
		await get_tree().create_timer(2.0).timeout
		if OS.is_process_running(client_pid):
			OS.kill(client_pid)
	NetworkManager.close_connection()
	print("RESULT: %s (%d failed)" % ["OK" if fails == 0 else "FAILED", fails])
	get_tree().quit(1 if fails > 0 else 0)


# --- Client ----------------------------------------------------------------------------------

var _lines: PackedStringArray = []


func ccheck(cond: bool, msg: String) -> void:
	var line: String = ("PASS  " if cond else "FAIL  ") + "[client] " + msg
	print(line)
	_lines.append(line)


@rpc("authority", "call_remote", "reliable")
func _shoot(enemy_name: String) -> void:
	_shoot_request = enemy_name


@rpc("authority", "call_remote", "reliable")
func _swing() -> void:
	_swing_request = true


@rpc("authority", "call_remote", "reliable")
func _quit_client() -> void:
	_finish = true


func _run_client() -> void:
	# The host may still be opening its port: try a few times.
	var connected: bool = false
	for attempt in 10:
		NetworkManager.join_coop("127.0.0.1", PORT)
		connected = await wait_for(func() -> bool:
			return multiplayer.multiplayer_peer is ENetMultiplayerPeer \
					and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED, 3.0)
		if connected:
			break
	ccheck(connected, "connected to the host")
	if not connected:
		get_tree().quit(1)
		return
	var lobby: bool = await wait_for(func() -> bool: return NetworkManager.lobby_peers.size() == 2, 10.0)
	ccheck(lobby, "client sees both soldiers in the lobby")
	var started: bool = await wait_for(func() -> bool: return NetworkManager.coop_battle, 30.0)
	ccheck(started, "host's Start reached the client")
	var both: bool = await wait_for(func() -> bool: return players().size() == 2, TIMEOUT)
	ccheck(both, "both players exist on the client")
	var me := local_player()
	ccheck(me != null and me.get_peer_id() == multiplayer.get_unique_id(), "the client has its own local player")
	ccheck(me != null and me.input.is_multiplayer_authority(), "the client controls its own input")
	# The countdown to the first wave runs on the host; the client shows the synced copy.
	var ws := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	await wait_for(func() -> bool: return ws != null and ws.get_time_to_next_wave() > 0.0, 3.0)
	var first: float = ws.get_time_to_next_wave() if ws else 0.0
	var ticking: bool = await wait_for(func() -> bool:
		return ws != null and ws.get_time_to_next_wave() > 0.0 and ws.get_time_to_next_wave() < first, 4.0)
	ccheck(first > 0.0 and ticking, "the client's countdown to the battle moves (%d s → %d s)" % [int(first), int(ws.get_time_to_next_wave()) if ws else -1])
	var enemies: bool = await wait_for(func() -> bool: return get_tree().get_nodes_in_group("enemies").size() > 0, 40.0)
	ccheck(enemies, "Soviets appear on the client (MultiplayerSpawner)")
	var spawner := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	var synced: bool = await wait_for(func() -> bool: return spawner != null and spawner.wave_number >= 1, 10.0)
	ccheck(synced, "wave number is synced to the client (WaveSync)")
	var asked: bool = await wait_for(func() -> bool: return _shoot_request != "", 60.0)
	ccheck(asked, "host asked for the test shot")
	if asked and me != null:
		var game := get_tree().get_first_node_in_group("game")
		var enemy := game.get_node_or_null("Enemies/" + _shoot_request) as Enemy
		ccheck(enemy != null, "the Soviet exists on the client under the same name")
		# Own position comes from the host (respawn into the field at z = 25).
		var moved: bool = await wait_for(func() -> bool: return absf(me.global_position.z - 25.0) < 1.0, 5.0)
		ccheck(moved, "the host moved the client's soldier (synced position %s)" % str(me.global_position))
		if enemy:
			await wait_for(func() -> bool: return enemy.global_position.distance_to(me.global_position) < 10.0, 5.0)
			var tries: int = 0
			while tries < 12 and is_instance_valid(enemy) and enemy.state != Enemy.State.DEAD:
				var origin: Vector3 = me.camera.global_position
				var target: Vector3 = enemy.global_position + Vector3.UP * 1.1
				me.weapons.server_fire.rpc_id(1, origin, (target - origin).normalized())
				tries += 1
				await get_tree().create_timer(1.6).timeout # Mosin bolt time
			ccheck(not is_instance_valid(enemy) or enemy.state == Enemy.State.DEAD, "the client sees the Soviet die (after %d shots)" % tries)
		# MC1: the host asks for a rifle-butt blow – the swing starts here at once (no waiting).
		var swing: bool = await wait_for(func() -> bool: return _swing_request, 30.0)
		ccheck(swing, "host asked for the rifle-butt blow")
		if swing:
			me.input.look_pitch = 0.0
			me.melee.press()
			ccheck(me.melee.is_swinging(), "MC1: the client's own swing starts at once")
			# MC2: the host then puts a bayonet into this soldier – synced here.
			var pinned: bool = await wait_for(func() -> bool: return me.is_bayoneted, 8.0)
			ccheck(pinned, "MC2: the client sees his own soldier on the bayonet (is_bayoneted synced)")
			var pin_seen: bool = false
			for e in get_tree().get_nodes_in_group("enemies"):
				if e is Enemy and (e as Enemy).bayonet_phase == Enemy.BayonetPhase.PIN:
					pin_seen = true
			ccheck(pin_seen, "MC2: the client sees the Soviet holding the bayonet (bayonet_phase synced)")
			await wait_for(func() -> bool: return me.is_dead, 9.0)
			ccheck(me.is_dead, "MC2: the client's soldier dies on it")
	# T7: the host's SMK, seen here.
	var smk: Array[Tank] = [null]
	var came: bool = await wait_for(func() -> bool:
		for t in get_tree().get_nodes_in_group("tanks"):
			if (t as Tank).mine_at_end:
				smk[0] = t
		return smk[0] != null, 20.0)
	ccheck(came, "T7: the client gets the SMK")
	if came:
		await wait_for(func() -> bool: return smk[0].track_broken, 15.0)
		ccheck((smk[0].model.find_child("broken_track_L", true, false) as Node3D).visible, "T7: the client sees the mine break its track")
		var front := smk[0].get_node("Turret2") as SecondTurret
		await wait_for(func() -> bool: return absf(front.rotation.y - 0.7) < 0.02, 4.0)
		ccheck(absf(front.rotation.y - 0.7) < 0.02 and absf(front.gun_pivot.rotation.x + 0.1) < 0.02 and front._gun_mesh.global_position.distance_to((front.gun_pivot.global_transform * front._gun_offset).origin) < 0.05, "T8: the client sees the front turret turn (%.2f)" % front.rotation.y)
		await wait_for(func() -> bool: return smk[0].deck_hits == 1, 8.0)
		ccheck(smk[0].get_node_or_null("DeckSmoke") != null, "T7: ...and the engine smoke after the first bottle")
		await wait_for(func() -> bool: return smk[0].state == Tank.State.BURNING, 8.0)
		var fire: bool = smk[0].get_node_or_null("EngineFire") != null
		await frames(3) # (the old smoke goes at the end of the frame)
		ccheck(fire and smk[0].get_node_or_null("DeckSmoke") == null, "T7: ...and the fire after the second (fire %s, state %d)" % [fire, smk[0].state])
	_client_report.rpc_id(1, _lines)
	await wait_for(func() -> bool: return _finish, 30.0)
	NetworkManager.leave_game() # like the pause menu's "Main menu"
	await frames(10)
	get_tree().quit(0)
