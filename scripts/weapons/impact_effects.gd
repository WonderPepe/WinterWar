class_name ImpactEffects
extends Node3D
## Bullet holes, impact sprays, gun smoke, muzzle flashes of other players and the
## crack of bullets flying past you.
##
## Everything is "pooled": a fixed number of each effect is created once and then
## reused in turn. Creating and deleting nodes for every shot would be slow,
## especially in a web browser. (Godot's Decal node is not available in the
## Compatibility renderer, so holes are small flat round quads instead.)

@export var max_holes: int = 64
@export var sprays_per_surface: int = 8
@export var max_smoke: int = 16
@export var max_flashes: int = 12
@export var max_cracks: int = 4
@export var hole_size: float = 0.07
## HR2: blood when a soldier is hit (only with Settings.show_blood). A dark-red spray out of the
## far side (`blood_sprays` pooled), and a few drops in the snow under him: all drops are ONE
## MultiMesh (one draw call), `blood_drop_pool` of them, the oldest used again; cleared at a new day.
@export var blood_sprays: int = 8
@export var blood_drop_pool: int = 48
@export var blood_drops_per_hit: int = 3
@export var blood_color: Color = Color(0.26, 0.015, 0.02)
## HR4: snow powder bursting up where a falling soldier hits the ground – the bullet-hit snow
## spray (same pool: no extra nodes or draw calls), without the hole or a ricochet sound.
func spawn_landing_puff(pos: Vector3, normal: Vector3) -> void:
	var up: Vector3 = Vector3.RIGHT if absf(normal.y) > 0.99 else Vector3.UP
	_spawn_spray("snow", pos + normal * 0.05, normal, up)
	landing_puffs_shown += 1


## HR3: a dark stain spreading in the snow under a fallen soldier (ONE MultiMesh, `blood_stain_pool`
## of them, the oldest used again; cleared at a new day). Grows to its size in `stain_grow_time` s.
@export var blood_stain_pool: int = 24
@export var stain_size_min: float = 0.45
@export var stain_size_max: float = 0.75
@export var stain_grow_time: float = 2.0
@export var flash_duration: float = 0.05
@export var flash_size: float = 0.35 ## Metres, in daylight.
@export_group("Muzzle flashes in the dark (V1)")
## At full darkness the flash is this much bigger (0.2 = +20 %) and brighter (0.5 = ×1.5).
@export var night_size_gain: float = 0.1
@export var night_brightness_gain: float = 0.12
@export var flash_light_energy: float = 0.4 ## Brief glow on the snow around the shooter, at full darkness.
@export var flash_light_range: float = 3.5
@export var flash_light_min_darkness: float = 0.3 ## No glow when it is lighter than this.
@export var flash_light_max_distance: float = 80.0 ## No glow further from your camera than this.

const TRENCH_WALLS = preload("res://scripts/world/trench_walls.gd") ## L5: log wall or bare earth
const BUNKER_ROOM = preload("res://scripts/world/bunker_room.gd") ## L4: where the logs of the bunker bulge out
const HOLE_COLORS: Dictionary = {
	"snow": Color(0.32, 0.36, 0.44),
	"wood": Color(0.09, 0.06, 0.04),
}
const FLASH_COLOR := Color(1.0, 0.78, 0.35)
const FLASH_LIGHT_COUNT: int = 2 ## At most this many flashes light up their surroundings at once.

## How dark the current battle is, 0 (day) … 1 (night). Set by DuskLight from the weather
## (`WeatherData.darkness()`). A static so every computer gets it without syncing.
static var darkness: float = 0.0

const CRACK_SOUNDS: Array[String] = ["res://assets/audio/bullet_crack_1.wav", "res://assets/audio/bullet_crack_2.wav"]

var _holes: Array[MeshInstance3D] = []
var _hole_materials: Dictionary = {}
var _next_hole: int = 0
var _sprays: Dictionary = {} # surface -> Array[CPUParticles3D]
var _next_spray: Dictionary = {}
var _smoke: Array[CPUParticles3D] = []
var _next_smoke: int = 0
var _flashes: Array[MeshInstance3D] = []
var _blood_sprays: Array[CPUParticles3D] = []
var _next_blood_spray: int = 0
var blood_sprays_shown: int = 0 ## HR2: since the start (tests).
var landing_puffs_shown: int = 0 ## HR4: since the start (tests).
var _drops: MultiMesh
var _next_drop: int = 0
var _drop_check: float = 0.0
var _was_black: bool = false
var _stains: MultiMesh
var _next_stain: int = 0
var _growing: Array = [] # [index, age, Basis (full size), position]
var _stain_xf: Array[Transform3D] = [] # where each stain lies now (a headless build can't ask the MultiMesh)
var _next_flash: int = 0
var _flash_mat: StandardMaterial3D
var _flash_quad: QuadMesh
var _flash_darkness: float = -1.0 ## The darkness the flash material was last set for.
var _flash_lights: Array[OmniLight3D] = []
var _cracks: Array[AudioStreamPlayer3D] = []
var _next_crack: int = 0
var _crack_streams: Array[AudioStream] = []
var _round_tex: GradientTexture2D
var cracks_played: int = 0 ## How many near-miss cracks were heard (used by the tests).
var _soft_tex: GradientTexture2D
var _ricochets: Array[AudioStreamPlayer3D] = []
var _next_ricochet: int = 0
var _cover_hits: Array[AudioStreamPlayer3D] = [] ## Machine-gun bullets thumping into sandbags / the bunker.
var _next_cover_hit: int = 0
var _last_cover_hit: float = -10.0
var _cover_seq: int = 0 ## Which hit of the current burst comes next.
var _cover_tokens: Dictionary = {} ## player -> id of the hit it plays (a stale stop timer must not cut a newer hit).


func _ready() -> void:
	add_to_group("impact_effects")
	if MobileBattle.active:
		# MB2: the phone's battle – every effect stays, but smaller pools (the oldest is reused
		# sooner): each hole / puff / flash is its own draw call, ~70 of them cost the phone ~5 fps.
		max_holes = mini(max_holes, MobileBattle.FX_HOLES)
		max_smoke = mini(max_smoke, MobileBattle.FX_SMOKE)
		max_flashes = mini(max_flashes, MobileBattle.FX_FLASHES)
		sprays_per_surface = mini(sprays_per_surface, MobileBattle.FX_SPRAYS)
		blood_sprays = mini(blood_sprays, MobileBattle.FX_SPRAYS)
	_round_tex = _make_round_texture()
	_soft_tex = make_soft_texture()
	for surface: String in HOLE_COLORS:
		var m := StandardMaterial3D.new()
		m.albedo_color = HOLE_COLORS[surface]
		m.albedo_texture = _round_tex
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.roughness = 1.0
		_hole_materials[surface] = m
	var quad := QuadMesh.new()
	quad.size = Vector2(hole_size, hole_size)
	for i in max_holes:
		var hole := MeshInstance3D.new()
		hole.mesh = quad
		hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hole.visible = false
		add_child(hole)
		_holes.append(hole)
	for surface in ["snow", "wood", "earth", "cloth", "metal"]:
		var pool: Array[CPUParticles3D] = []
		for i in sprays_per_surface:
			var p := _make_spray(surface)
			add_child(p)
			pool.append(p)
		_sprays[surface] = pool
		_next_spray[surface] = 0
	for i in blood_sprays:
		var b := _make_blood_spray()
		add_child(b)
		_blood_sprays.append(b)
	_make_blood_drops()
	_make_blood_stains()
	for i in max_smoke:
		var s := make_smoke_emitter(_soft_tex)
		add_child(s)
		_smoke.append(s)
	_flash_mat = _make_flash_material(_round_tex)
	_flash_quad = QuadMesh.new()
	_flash_quad.material = _flash_mat
	_update_flash_look()
	for i in max_flashes:
		var f := MeshInstance3D.new()
		f.mesh = _flash_quad
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.visible = false
		add_child(f)
		_flashes.append(f)
	for i in FLASH_LIGHT_COUNT:
		var l := OmniLight3D.new()
		l.name = "FlashLight%d" % i
		l.light_color = Color(1.0, 0.72, 0.4)
		l.omni_range = flash_light_range
		l.omni_attenuation = 2.0 # falls off quickly: a small pool of light, not a lamp
		l.shadow_enabled = false
		l.light_specular = 0.0
		l.visible = false
		add_child(l)
		_flash_lights.append(l)
	for path in CRACK_SOUNDS:
		_crack_streams.append(load(path))
	for i in 3: # bullets glancing off a tank (only if a "ricochet…" recording exists)
		var r := AudioStreamPlayer3D.new()
		r.bus = &"SFX"
		r.unit_size = 10.0
		add_child(r)
		_ricochets.append(r)
	for i in 6: # machine-gun bursts hitting cover (only if a "mg_cover…" recording exists)
		var c := AudioStreamPlayer3D.new()
		c.bus = &"SFX"
		c.unit_size = 12.0
		add_child(c)
		_cover_hits.append(c)
	for i in max_cracks:
		var a := AudioStreamPlayer3D.new()
		a.bus = &"SFX"
		a.unit_size = 4.0
		a.volume_db = -3.0
		add_child(a)
		_cracks.append(a)


## Show a bullet hole and a spray (snow powder, wood splinters, cloth dust) where a bullet hit.
func spawn_impact(pos: Vector3, normal: Vector3, surface: String, attach_to: Node3D = null, silent: bool = false) -> void:
	if not silent and (surface == "metal" or surface == "stone"): # a bullet whining off hard material
		_play_ricochet(pos)
	if not _sprays.has(surface):
		surface = "snow"
	if attach_to == null:
		var wall: Array = TRENCH_WALLS.hit(pos, normal, surface) # L5: bare earth throws up soil, no splinters
		pos = wall[0]
		normal = wall[1]
		surface = wall[2]
	if surface == "wood" and attach_to == null: # L4: the bunker's logs are round, its collision is flat
		var on_log: Array[Vector3] = BUNKER_ROOM.on_the_logs(pos, normal)
		pos = on_log[0]
		normal = on_log[1]
	var up: Vector3 = Vector3.RIGHT if absf(normal.y) > 0.99 else Vector3.UP
	_spawn_spray(surface, pos, normal, up)
	if not HOLE_COLORS.has(surface):
		return # no bullet holes on moving soldiers
	var facing := Basis.looking_at(-normal, up) # quad's front (+Z) points along the normal

	var hole := _holes[_next_hole]
	_next_hole = (_next_hole + 1) % _holes.size()
	var parent: Node = attach_to if attach_to else self # stick to moving targets
	if hole.get_parent() != parent:
		hole.get_parent().remove_child(hole)
		parent.add_child(hole)
	hole.global_transform = Transform3D(facing.rotated(normal, randf() * TAU), pos + normal * 0.01)
	hole.material_override = _hole_materials[surface]
	hole.visible = true


func _spawn_spray(surface: String, pos: Vector3, normal: Vector3, up: Vector3) -> void:
	var pool: Array[CPUParticles3D] = _sprays[surface]
	var i: int = _next_spray[surface]
	_next_spray[surface] = (i + 1) % pool.size()
	var p := pool[i]
	p.global_transform = Transform3D(Basis.looking_at(-normal, up) * Basis(Vector3.RIGHT, PI / 2.0), pos)
	p.visible = true
	p.restart()


## HR2: blood where a soldier was hit: `pos` = the hit, `direction` = the way the bullet (or the
## blast) was going. A spray out of the far side, and `blood_drops_per_hit` drops on the ground
## below, scattered a little that way. Nothing when the player switched blood off.
func spawn_blood(pos: Vector3, direction: Vector3) -> void:
	if not Settings.show_blood:
		return
	var dir: Vector3 = direction.normalized() if direction.length() > 0.01 else Vector3.DOWN
	var spray := _blood_sprays[_next_blood_spray]
	_next_blood_spray = (_next_blood_spray + 1) % _blood_sprays.size()
	var up: Vector3 = Vector3.RIGHT if absf(dir.y) > 0.99 else Vector3.UP
	spray.global_transform = Transform3D(Basis.looking_at(-dir, up) * Basis(Vector3.RIGHT, PI / 2.0), pos)
	spray.visible = true
	spray.restart()
	blood_sprays_shown += 1
	if not is_inside_tree():
		return
	var flat := Vector3(dir.x, 0.0, dir.z)
	flat = flat.normalized() if flat.length() > 0.01 else Vector3.ZERO
	var space := get_world_3d().direct_space_state
	for i in blood_drops_per_hit:
		var along: float = randf_range(0.15, 0.9)
		var side := Vector3(-flat.z, 0.0, flat.x) * randf_range(-0.25, 0.25)
		var from: Vector3 = pos + flat * along + side + Vector3.UP * 0.2
		var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 3.0, 1) # 1 = the world layer
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			continue
		_place_drop(hit.position, hit.normal, randf_range(0.04, 0.1) * (1.6 if i == 0 else 1.0))


## HR2: drops in the snow now shown (tests).
func blood_drops_shown() -> int:
	return _drops.visible_instance_count


## HR2: removes all drops (HR3: and stains) – a new day, or blood switched off.
func clear_blood() -> void:
	_next_drop = 0
	_drops.visible_instance_count = 0
	_next_stain = 0
	_stains.visible_instance_count = 0
	_growing.clear()


## HR3: a dark stain spreading in the snow at `pos` (on the ground, `normal` = its slope).
func spawn_stain(pos: Vector3, normal: Vector3) -> void:
	if not Settings.show_blood:
		return
	var n: Vector3 = normal.normalized()
	var fwd: Vector3 = Vector3.FORWARD if absf(n.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x: Vector3 = n.cross(fwd).normalized()
	var z: Vector3 = x.cross(n).normalized()
	var size: float = randf_range(stain_size_min, stain_size_max)
	var full := Basis(x * size * randf_range(1.0, 1.35), n, z * size).rotated(n, randf() * TAU)
	var i: int = _next_stain
	_next_stain = (_next_stain + 1) % _stains.instance_count
	_stains.visible_instance_count = mini(_stains.visible_instance_count + 1, _stains.instance_count)
	for g in _growing.duplicate():
		if g[0] == i:
			_growing.erase(g)
	var at: Vector3 = pos + n * 0.02 # (just above the drops, 0.015)
	_growing.append([i, 0.0, full, at])
	_set_stain(i, Transform3D(full.scaled(Vector3.ONE * 0.15), at))


## HR3: stains now shown (tests).
func blood_stains_shown() -> int:
	return _stains.visible_instance_count


## HR3: how big stain `i` is now (tests).
func stain_size(i: int) -> float:
	return _stain_xf[i].basis.x.length()


func _set_stain(i: int, xf: Transform3D) -> void:
	_stains.set_instance_transform(i, xf)
	_stain_xf[i] = xf


func _place_drop(pos: Vector3, normal: Vector3, size: float) -> void:
	var n: Vector3 = normal.normalized()
	var fwd: Vector3 = Vector3.FORWARD if absf(n.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var x: Vector3 = n.cross(fwd).normalized()
	var z: Vector3 = x.cross(n).normalized()
	var stretch: float = randf_range(1.0, 1.6) # a little oval
	var basis := Basis(x * size * stretch, n, z * size).rotated(n, randf() * TAU)
	_drops.set_instance_transform(_next_drop, Transform3D(basis, pos + n * 0.015))
	_next_drop = (_next_drop + 1) % _drops.instance_count
	_drops.visible_instance_count = mini(_drops.visible_instance_count + 1, _drops.instance_count)


func _process(delta: float) -> void:
	if _drops == null:
		return
	for g in _growing.duplicate():
		g[1] += delta
		var k: float = clampf(g[1] / stain_grow_time, 0.0, 1.0)
		var grow: float = lerpf(0.15, 1.0, 1.0 - (1.0 - k) * (1.0 - k)) # fast at first, then slower
		_set_stain(g[0], Transform3D((g[2] as Basis).scaled(Vector3.ONE * grow), g[3]))
		if k >= 1.0:
			_growing.erase(g)
	if _drops.visible_instance_count == 0 and _stains.visible_instance_count == 0:
		return
	_drop_check -= delta
	if _drop_check > 0.0:
		return
	_drop_check = 0.25
	# A new day: clear the drops behind the black day screen (like the tank tracks).
	var screen: Node = get_tree().get_first_node_in_group("day_screen")
	var black: bool = screen != null and screen.has_method("is_black") and screen.is_black()
	if (black and not _was_black) or not Settings.show_blood:
		clear_blood()
	_was_black = black


func _make_blood_spray() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0 # Q1 (see ArtilleryBarrage._burst)
	p.local_coords = false
	p.direction = Vector3.UP # turned to point along the bullet's way
	p.amount = 14
	p.lifetime = 0.45
	p.spread = 22.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, -9.8, 0)
	p.damping_min = 1.0
	p.damping_max = 2.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.06)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = _round_tex
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fade := Gradient.new()
	fade.set_color(0, Color(blood_color.r * 1.3, blood_color.g, blood_color.b, 1.0))
	fade.set_color(1, Color(blood_color.r, blood_color.g, blood_color.b, 0.0))
	p.color_ramp = fade
	web_fallback(p) # (particle colours draw black in browsers – see CLAUDE.md)
	return p


func _make_blood_stains() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(1.0, 1.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = blood_color.darkened(0.2)
	m.albedo_texture = _round_tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.roughness = 1.0
	m.metallic_specular = 0.0
	plane.material = m
	_stains = MultiMesh.new()
	_stains.transform_format = MultiMesh.TRANSFORM_3D
	_stains.mesh = plane
	_stains.instance_count = blood_stain_pool
	_stains.visible_instance_count = 0
	_stain_xf.resize(blood_stain_pool)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BloodStains"
	mmi.multimesh = _stains
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-300, -40, -300), Vector3(600, 100, 600))
	add_child(mmi)


func _make_blood_drops() -> void:
	var plane := PlaneMesh.new() # flat, facing up (1 × 1, scaled per drop)
	plane.size = Vector2(1.0, 1.0)
	var m := StandardMaterial3D.new()
	m.albedo_color = blood_color
	m.albedo_texture = _round_tex
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.roughness = 1.0
	m.metallic_specular = 0.0 # no shine: the low sun made wet-looking drops pale
	plane.material = m
	_drops = MultiMesh.new()
	_drops.transform_format = MultiMesh.TRANSFORM_3D
	_drops.mesh = plane
	_drops.instance_count = blood_drop_pool
	_drops.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "BloodDrops"
	mmi.multimesh = _drops
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-300, -40, -300), Vector3(600, 100, 600)) # never culled away
	add_child(mmi)


## A puff of gun smoke drifting away from a muzzle. `direction` = where the barrel points.
## `faint` = your own gun: a thinner puff that is blown away quicker, so you can still aim.
func spawn_smoke(pos: Vector3, direction: Vector3, big: bool = false, faint: bool = false) -> void:
	var s := _smoke[_next_smoke]
	_next_smoke = (_next_smoke + 1) % _smoke.size()
	s.global_position = pos
	s.direction = direction.normalized()
	s.amount = 10 if big else (4 if faint else 6)
	s.color = Color(1, 1, 1, 0.35 if faint else 1.0)
	var m := (s.mesh as PrimitiveMesh).material as StandardMaterial3D
	m.albedo_color.a = 0.1 if faint else 0.3 # thin: it must never hide what you aim at
	s.visible = true
	s.initial_velocity_min = 2.5 if faint else 1.0
	s.initial_velocity_max = 4.0 if faint else 2.5
	s.restart()


## MC4: a puff of breath steam in the cold (a slow, thin, small cloud from the smoke pool).
func spawn_breath(pos: Vector3, direction: Vector3) -> void:
	var s := _smoke[_next_smoke]
	_next_smoke = (_next_smoke + 1) % _smoke.size()
	s.global_position = pos
	s.direction = direction.normalized()
	s.amount = 3
	s.color = Color(1, 1, 1, 0.3)
	var m := (s.mesh as PrimitiveMesh).material as StandardMaterial3D
	m.albedo_color.a = 0.12
	s.visible = true
	s.initial_velocity_min = 0.25
	s.initial_velocity_max = 0.5
	s.restart()


## The sharp crack of a bullet passing close to this computer's player.
func play_crack(pos: Vector3) -> void:
	var a := _cracks[_next_crack]
	_next_crack = (_next_crack + 1) % _cracks.size()
	a.stream = _crack_streams[randi() % _crack_streams.size()]
	a.global_position = pos
	a.pitch_scale = randf_range(0.9, 1.15)
	a.play()
	cracks_played += 1


## Hide every spray and smoke puff at once (after the shader warm-up showed them).
func hide_all() -> void:
	for pool in _sprays.values():
		for p: CPUParticles3D in pool:
			p.visible = false
	for s in _smoke:
		s.visible = false
	for b in _blood_sprays:
		b.visible = false


## Surface type from the "surface" metadata of the hit object (or its parents).
static func surface_of(node: Node, normal: Vector3) -> String:
	var surface: String = "snow"
	var n: Node = node
	for i in 3:
		if n and n.has_meta("surface"):
			surface = n.get_meta("surface")
			break
		n = n.get_parent() if n else null
	if surface == "earthwork": # trench: snow on top, log walls on the sides
		surface = "snow" if normal.y > 0.7 else "wood"
	return surface


## Surfaces that count as "cover" for the machine-gun hit sound: the sandbag firing positions
## (group "fire_post") and the log bunker.
static func is_cover(node: Node) -> bool:
	return node != null and (node.is_in_group("fire_post") or node.name == &"Bunker")


## Machine-gun fire sends its surface as "cover:<surface>" when the bullet hit cover
## (so the RPCs keep their signature). Returns the plain surface; `cover` tells which it was.
static func split_cover(surface: String) -> Dictionary:
	var cover: bool = surface.begins_with("cover:")
	return {"surface": surface.trim_prefix("cover:"), "cover": cover}


## Machine-gun bullets hitting sandbags or the bunker: the recording "mg_cover…" in
## assets/audio/recorded/ holds a rapid series of hits. Every bullet that hits cover plays ONE
## of them, in order: the 1st hit of a burst plays the 1st thump, the 2nd the 2nd, … so a
## 3-round burst sounds like 3 hits and the tank's long burst plays the longer series.
## (Seconds into the recording where each hit starts; after the last, the series repeats
## from the 4th.) A pause of COVER_BURST_GAP seconds starts a new burst.
const COVER_HITS: Array[float] = [0.08, 0.185, 0.275, 0.355, 0.46, 0.58, 0.735, 0.815, 0.92, 1.01, 1.10]
const COVER_PREROLL: float = 0.015
const COVER_BURST_GAP: float = 0.4

func play_cover_hit(pos: Vector3) -> void:
	var stream: AudioStream = RecordedSounds.pick("mg_cover")
	if stream == null:
		return
	var now: float = Time.get_ticks_msec() / 1000.0
	if now - _last_cover_hit > COVER_BURST_GAP:
		_cover_seq = 0
	_last_cover_hit = now
	var n: int = COVER_HITS.size()
	var i: int = _cover_seq if _cover_seq < n else 3 + (_cover_seq - 3) % (n - 3)
	_cover_seq += 1
	var start: float = COVER_HITS[i] - COVER_PREROLL
	var end: float = (COVER_HITS[i + 1] + 0.02) if i + 1 < n else stream.get_length()
	var c := _cover_hits[_next_cover_hit]
	_next_cover_hit = (_next_cover_hit + 1) % _cover_hits.size()
	c.stream = stream
	c.pitch_scale = randf_range(0.97, 1.05)
	c.global_position = pos
	c.play(start)
	var token: int = _cover_seq
	get_tree().create_timer((end - start) / c.pitch_scale).timeout.connect(func() -> void:
		if c.playing and _cover_tokens.get(c, 0) == token:
			c.stop())
	_cover_tokens[c] = token


## A bullet glancing off armour: a recording named "ricochet…" in assets/audio/recorded/, if any.
func _play_ricochet(pos: Vector3) -> void:
	var stream: AudioStream = RecordedSounds.pick("ricochet")
	if stream == null:
		return
	var r := _ricochets[_next_ricochet]
	_next_ricochet = (_next_ricochet + 1) % _ricochets.size()
	r.stream = stream
	r.pitch_scale = randf_range(0.9, 1.15)
	r.global_position = pos
	r.play()


## A short flash at a muzzle (enemy soldiers, tanks, other players). In the dark it is a little
## bigger and brighter, and may briefly light the snow around it (V1).
func spawn_flash(pos: Vector3) -> void:
	if darkness != _flash_darkness:
		_update_flash_look()
	var f := _flashes[_next_flash]
	_next_flash = (_next_flash + 1) % _flashes.size()
	f.global_position = pos
	f.visible = true
	get_tree().create_timer(flash_duration).timeout.connect(func() -> void:
		if is_instance_valid(f):
			f.visible = false)
	if darkness >= flash_light_min_darkness:
		_light_flash(pos)


## Size and brightness of every flash for the current darkness (one shared quad + material,
## so this costs nothing per shot). Colours above 1.0 are "brighter than white": the flash core
## burns whiter and still shows through fog.
func _update_flash_look() -> void:
	_flash_darkness = darkness
	var size: float = flash_size * (1.0 + night_size_gain * darkness)
	_flash_quad.size = Vector2(size, size)
	var boost: float = 1.0 + night_brightness_gain * darkness
	_flash_mat.albedo_color = Color(FLASH_COLOR.r * boost, FLASH_COLOR.g * boost, FLASH_COLOR.b * boost)


## Briefly lights the surroundings of a flash with one of the few pooled lights. Skipped when
## the flash is far from this computer's camera or every light is busy (keeps the web build fast).
func _light_flash(pos: Vector3) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_to(pos) > flash_light_max_distance:
		return
	for l in _flash_lights:
		if l.visible:
			continue # still glowing for another shot
		l.global_position = pos
		l.light_energy = flash_light_energy * darkness
		l.visible = true
		get_tree().create_timer(flash_duration).timeout.connect(func() -> void: l.visible = false)
		return


## Particles for one kind of hit. Snow: a burst of powder that hangs in the air a moment.
## Earth: dark lumps of soil. Wood: small dark splinters that fall quickly. Cloth: a little dust.
## Metal (tank armour): a few bright sparks that fly off and drop.
func _make_spray(surface: String) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0 # Q1 (see ArtilleryBarrage._burst)
	p.local_coords = false
	p.direction = Vector3.UP # turned to point along the surface normal
	var q := QuadMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = _soft_tex if surface != "wood" else _round_tex
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fade := Gradient.new()
	match surface:
		"snow":
			p.amount = 24
			p.lifetime = 1.1
			p.spread = 40.0
			p.initial_velocity_min = 1.5
			p.initial_velocity_max = 4.5
			p.gravity = Vector3(0.3, -2.5, 0.1) # light powder, carried a little by the wind
			p.damping_min = 3.0
			p.damping_max = 5.0
			q.size = Vector2(0.1, 0.1)
			p.scale_amount_min = 1.0
			p.scale_amount_max = 3.0
			# A little darker and bluer than sunlit snow, or you couldn't see it against the ground.
			fade.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
			fade.colors = PackedColorArray([Color(0.72, 0.77, 0.86, 1.0), Color(0.78, 0.82, 0.9, 0.75), Color(0.84, 0.88, 0.94, 0.0)])
		"earth": # L5: lumps of frozen soil from the trench wall (no bullet hole: it wouldn't show)
			p.amount = 16
			p.lifetime = 0.9
			p.spread = 45.0
			p.initial_velocity_min = 1.0
			p.initial_velocity_max = 4.0
			p.gravity = Vector3(0, -8.0, 0)
			q.size = Vector2(0.065, 0.065)
			p.scale_amount_min = 0.5
			p.scale_amount_max = 1.8
			fade.set_color(0, Color(0.2, 0.17, 0.14, 1.0))
			fade.set_color(1, Color(0.25, 0.22, 0.18, 0.0))
		"wood":
			p.amount = 12
			p.lifetime = 0.8
			p.spread = 30.0
			p.initial_velocity_min = 2.0
			p.initial_velocity_max = 5.0
			p.gravity = Vector3(0, -9.8, 0)
			q.size = Vector2(0.025, 0.06)
			m.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED # splinters tumble, not face you
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			p.angle_min = 0.0
			p.angle_max = 360.0
			p.angular_velocity_min = -720.0
			p.angular_velocity_max = 720.0
			fade.set_color(0, Color(0.45, 0.32, 0.2, 1.0))
			fade.set_color(1, Color(0.35, 0.25, 0.15, 0.6))
		"metal":
			p.amount = 10
			p.lifetime = 0.35
			p.spread = 55.0
			p.initial_velocity_min = 4.0
			p.initial_velocity_max = 9.0
			p.gravity = Vector3(0, -9.8, 0)
			q.size = Vector2(0.03, 0.03)
			p.scale_amount_min = 0.7
			p.scale_amount_max = 1.4
			m.albedo_texture = _round_tex
			fade.set_color(0, Color(1.0, 0.78, 0.35, 1.0))
			fade.set_color(1, Color(1.0, 0.5, 0.15, 0.0))
		_: # cloth
			p.amount = 10
			p.lifetime = 0.6
			p.spread = 50.0
			p.initial_velocity_min = 0.5
			p.initial_velocity_max = 1.5
			p.gravity = Vector3(0, -1.0, 0)
			p.damping_min = 2.0
			p.damping_max = 3.0
			q.size = Vector2(0.06, 0.06)
			p.scale_amount_min = 0.8
			p.scale_amount_max = 1.8
			fade.set_color(0, Color(0.42, 0.4, 0.34, 0.8))
			fade.set_color(1, Color(0.42, 0.4, 0.34, 0.0))
	p.color_ramp = fade
	web_fallback(p)
	return p


## WORKAROUND: particles that take their colour from the particle system ("vertex colour",
## colour ramp) are drawn BLACK in browsers and on some graphics cards (Windows computers that
## run the Compatibility renderer through ANGLE/Direct3D). So every particle effect gets ONE
## fixed colour in its material instead, and the particles shrink away at the end instead of
## fading out. Call this after the particle system and its mesh material are set up.
static func web_fallback(p: CPUParticles3D, _force: bool = true) -> void:
	if p.color_ramp == null:
		return
	var m := (p.mesh as PrimitiveMesh).material as StandardMaterial3D
	m.vertex_color_use_as_albedo = false
	m.albedo_color = p.color_ramp.sample(0.1)
	p.color_ramp = null
	var old: Curve = p.scale_amount_curve
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, old.sample(0.0) if old else 1.0))
	shrink.add_point(Vector2(0.6, old.sample(0.6) if old else 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	p.scale_amount_curve = shrink


## Gun smoke: soft grey puffs that grow, rise slowly and drift with the wind.
## Static so the Maxim can make its own long-lasting emitter with the same look.
static func make_smoke_emitter(tex: Texture2D) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = 6
	p.lifetime = 1.8
	p.explosiveness = 1.0 # Q1 (see ArtilleryBarrage._burst)
	p.local_coords = false
	p.direction = Vector3.FORWARD
	p.spread = 12.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.5
	p.damping_min = 2.5
	p.damping_max = 3.5
	p.gravity = Vector3(0.45, 0.25, 0.2) # rises a little and drifts with the wind
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	p.scale_amount_min = 0.8
	p.scale_amount_max = 1.3
	var fade := Gradient.new()
	fade.set_color(0, Color(0.86, 0.87, 0.89, 0.3)) # light grey-white against the snow
	fade.set_color(1, Color(0.9, 0.91, 0.93, 0.0))
	p.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2(0.35, 0.35)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = tex
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	web_fallback(p)
	return p


## A very soft round blob (smoke, powder, breath).
static func make_soft_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 32
	t.height = 32
	return t


## A soft round white dot generated in code (no image file needed).
static func _make_round_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.55, Color(1, 1, 1, 1))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 32
	t.height = 32
	return t


static func _make_flash_material(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = FLASH_COLOR
	m.albedo_texture = tex
	return m
