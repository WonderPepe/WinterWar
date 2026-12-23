extends Node
## MB4 lab (not part of the game): the dip-finder. Watches the mobile battle from the outside
## (it only READS the game's state – no game code is changed) and writes down every slow frame
## (> SLOW_MS) together with what happened in the half-second before it: a wave or a group
## starting, soldiers falling, a fallen soldier taken by the BodyKeeper / baked into a batch,
## artillery, grenades, the first burst, the Maxim boiling over, a Soviet getting past.
## When the battle ends, the list goes onto the end screen with a Copy button (lab build only).

const SLOW_MS: float = 60.0
const LOOK_BACK: float = 0.5 ## seconds of events shown with a slow frame
const MAX_LISTED: int = 25

var _clock: float = 0.0
var _events: Array = [] ## [time, text]
var _dips: Array = [] ## {t, ms, events}
var _frames: int = 0
var _frame_time: float = 0.0
var _sec_frames: int = 0
var _sec_time: float = 0.0
var _lowest_second: float = 999.0
var _seconds: PackedFloat32Array = []
var _shown: bool = false
# what was seen last frame
var _wave: int = -1
var _alive: int = -1
var _bodies: int = -1
var _batches: int = -1
var _art_phase: int = -1
var _shells: int = -1
var _thrown: int = -1
var _exploded: int = -1
var _shots: int = -1
var _overheated: bool = false
var _got_past: int = -1
var _loading: bool = true
var _body_job: String = "" # MP2b
var _body_text: String = ""
var _kinds: Dictionary = {} # MP2b: kinds of soldiers seen (first officer, first machine gunner)
var _flyover: bool = false
# MP2c: where a frame's time went (ms): physics, scripts, drawing, and the rest = the browser / the phone itself
var _t_start: int = 0
var _t_scripts: int = 0
var _t_draw: int = 0
var _t_end: int = 0
var _parts: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0] ## the frame before this one
var _parts_sum: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]
var _links: int = 0 ## shaders the browser has prepared so far
var _enemy_fired: bool = false
var _health: float = -1.0
static var _battles: int = 0 ## battles since the page was opened (the first one is the coldest)
var _director_id: int = 0 ## MB4e: a new battle (Play again, MB2 again) starts a fresh list


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# The order inside one frame: physics steps -> scripts -> drawing -> back to the browser.
	get_tree().physics_frame.connect(_frame_starts)
	get_tree().process_frame.connect(func() -> void:
		_frame_starts()
		_t_scripts = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(func() -> void: _t_draw = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func() -> void: _t_end = Time.get_ticks_usec())


## The first signal of a new frame closes the books of the one before.
func _frame_starts() -> void:
	if _t_end == 0:
		if _t_start == 0:
			_t_start = Time.get_ticks_usec()
		return # still the same frame (a later physics step, or the scripts)
	var now: int = Time.get_ticks_usec()
	_parts[0] = (_t_scripts - _t_start) / 1000.0
	_parts[1] = (_t_draw - _t_scripts) / 1000.0
	_parts[2] = (_t_end - _t_draw) / 1000.0
	_parts[3] = (now - _t_end) / 1000.0
	_t_start = now
	_t_end = 0


func _process(delta: float) -> void:
	var director := get_tree().get_first_node_in_group("match_director") as MatchDirector
	if director == null:
		return
	var scene: Node = director.get_parent()
	if director.get_instance_id() != _director_id:
		_reset()
		_director_id = director.get_instance_id()
		_battles += 1
	var loading_now: bool = get_tree().root.has_node("LoadingScreen")
	if loading_now:
		_loading = true
		return
	if _loading:
		_loading = false
		_note("battle on screen (after START)")
		_links = _shader_count()
		return # the first frame after the loading screen is not counted
	if director.is_over():
		_show_results(scene)
		return
	if get_tree().paused:
		return
	_clock += delta
	_watch()
	var ms: float = delta * 1000.0
	_frames += 1
	_frame_time += delta
	for i in 4:
		_parts_sum[i] += _parts[i]
	_sec_frames += 1
	_sec_time += delta
	if _sec_time >= 1.0:
		var fps: float = _sec_frames / _sec_time
		_seconds.append(fps)
		_lowest_second = minf(_lowest_second, fps)
		_sec_frames = 0
		_sec_time = 0.0
	if ms > SLOW_MS:
		var what := PackedStringArray()
		for e: Array in _events:
			if _clock - float(e[0]) <= LOOK_BACK + delta:
				what.append(e[1])
		var links: int = _shader_count()
		if links > _links:
			what.append("%d new shader(s): %s" % [links - _links, str(JavaScriptBridge.eval("window.LAB_LAST()", true))])
		_links = links
		_dips.append({"t": _clock, "ms": ms, "events": what, "parts": _parts.duplicate()})
	while _events.size() > 0 and _clock - float(_events[0][0]) > 5.0:
		_events.pop_front()


func _reset() -> void:
	_clock = 0.0
	_events.clear()
	_dips.clear()
	_frames = 0
	_frame_time = 0.0
	_sec_frames = 0
	_sec_time = 0.0
	_lowest_second = 999.0
	_seconds = PackedFloat32Array()
	_shown = false
	_wave = -1
	_alive = -1
	_bodies = -1
	_batches = -1
	_art_phase = -1
	_shells = -1
	_thrown = -1
	_exploded = -1
	_shots = -1
	_overheated = false
	_got_past = -1
	_loading = true
	_body_job = ""
	_body_text = ""
	_kinds.clear()
	_flyover = false
	_parts_sum = [0.0, 0.0, 0.0, 0.0]
	_enemy_fired = false
	_health = -1.0


## Shaders the browser has prepared since the page was opened (counted by the lab page).
func _shader_count() -> int:
	return int(JavaScriptBridge.eval("window.LAB_LINKS || 0", true)) if OS.has_feature("web") else 0


func _parts_text(parts: PackedFloat32Array) -> String:
	return "physics %.0f, scripts %.0f, drawing %.0f, browser %.0f" % [parts[0], parts[1], parts[2], parts[3]]


func _note(text: String) -> void:
	_events.append([_clock, text])


## Reads the game's state and notes what changed since the last frame.
func _watch() -> void:
	var spawner := get_tree().get_first_node_in_group("wave_spawner") as WaveSpawner
	if spawner:
		if spawner.wave_number != _wave:
			if _wave >= 0:
				_note("wave %d starts" % spawner.wave_number)
			_wave = spawner.wave_number
		if _alive >= 0 and spawner.alive_count > _alive:
			_note("%d Soviet(s) came out" % (spawner.alive_count - _alive))
		elif _alive >= 0 and spawner.alive_count < _alive:
			_note("%d Soviet(s) fell / got past" % (_alive - spawner.alive_count))
		_alive = spawner.alive_count
	var keeper := get_tree().get_first_node_in_group("body_keeper") as BodyKeeper
	if keeper:
		var n: int = keeper.get_bodies().size()
		if _bodies >= 0 and n > _bodies:
			_note("a fallen soldier taken by the BodyKeeper (%d kept)" % n)
		_bodies = n
		var b: int = keeper.batch_count()
		if _batches >= 0 and b != _batches:
			_note("body batches %d -> %d (baked)" % [_batches, b])
		_batches = b
		if keeper.last_job != "" and keeper.last_job != _body_job:
			_note("body work: %s" % keeper.last_job)
		_body_job = keeper.last_job
		_body_text = "Body work, longest: pose %.1f ms, glue %.1f ms, sink %.1f ms" % [keeper.worst_pose_ms, keeper.worst_glue_ms, keeper.worst_sink_ms]
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Enemy
		if e and e.data and not _kinds.has(e.data.kind):
			_kinds[e.data.kind] = true
			_note("first " + ["rifleman", "officer", "machine gunner"][clampi(e.data.kind, 0, 2)])
		if e and not _enemy_fired and e.shot_audio.playing:
			_enemy_fired = true
			_note("first Soviet shot")
	var plane: bool = get_tree().current_scene != null and get_tree().current_scene.get_node_or_null("BackgroundSounds/Flyover0") != null
	if plane and not _flyover:
		_note("the plane's sound starts")
	_flyover = plane
	var art := get_tree().get_first_node_in_group("artillery") as ArtilleryBarrage
	if art:
		if int(art.phase) != _art_phase:
			if _art_phase >= 0:
				_note("artillery: %s" % ArtilleryBarrage.Phase.keys()[art.phase])
			_art_phase = int(art.phase)
		if _shells >= 0 and art.shells_fired > _shells:
			_note("artillery shell #%d" % art.shells_fired)
		_shells = art.shells_fired
	var gm := get_tree().get_first_node_in_group("grenades") as GrenadeManager
	if gm:
		if _thrown >= 0 and gm.thrown_count > _thrown:
			_note("grenade thrown")
		if _exploded >= 0 and gm.exploded_count > _exploded:
			_note("grenade exploded")
		_thrown = gm.thrown_count
		_exploded = gm.exploded_count
	var p := get_tree().get_first_node_in_group("players") as Player
	if p:
		var s: int = p.weapons.shots_fired
		if _shots == 0 and s > 0:
			_note("first burst of the Maxim")
		_shots = s
		if _health >= 0.0 and p.health < _health:
			_note("you were hit")
		_health = p.health
		var gun := p.get_mounted_gun()
		var hot: bool = gun != null and gun.is_overheated
		if hot and not _overheated:
			_note("the Maxim boils over")
		_overheated = hot
	var director := get_tree().get_first_node_in_group("match_director") as MatchDirector
	if director:
		if _got_past >= 0 and director.got_past > _got_past:
			_note("a Soviet got past")
		_got_past = director.got_past


func results_text() -> String:
	var lines := PackedStringArray()
	var build: Variant = JavaScriptBridge.eval("window.LAB_BUILD || ''", true) if OS.has_feature("web") else ""
	lines.append("Build: %s" % (str(build) if build else "not named"))
	lines.append("Battle %d since the page was opened" % _battles)
	var avg: float = _frames / maxf(_frame_time, 0.001)
	lines.append("MB4 dip-finder – %d frames, average %.1f fps, lowest second %.1f fps, %d slow frames (> %d ms)" % [
		_frames, avg, _lowest_second if _lowest_second < 999.0 else 0.0, _dips.size(), int(SLOW_MS)])
	var below20: int = 0
	for f in _seconds:
		if f < 20.0:
			below20 += 1
	lines.append("Seconds below 20 fps: %d of %d" % [below20, _seconds.size()])
	var mean := PackedFloat32Array()
	for sum in _parts_sum:
		mean.append(sum / maxf(_frames, 1.0))
	lines.append("Average frame, ms: %s" % _parts_text(mean))
	if _body_text != "":
		lines.append(_body_text)
	# what shows up most often around a slow frame
	var counts := {}
	for d: Dictionary in _dips:
		var seen := {}
		for e: String in d.events:
			var key: String = e.get_slice("(", 0).strip_edges()
			for digit in "0123456789#":
				key = key.replace(digit, "")
			key = key.strip_edges()
			if not seen.has(key):
				seen[key] = true
				counts[key] = counts.get(key, 0) + 1
	var keys: Array = counts.keys()
	keys.sort_custom(func(a, b) -> bool: return counts[a] > counts[b])
	var with_nothing: int = 0
	for d: Dictionary in _dips:
		if (d.events as PackedStringArray).is_empty():
			with_nothing += 1
	var common := PackedStringArray()
	for k in keys.slice(0, 8):
		common.append("%s ×%d" % [k, counts[k]])
	lines.append("Around slow frames: " + (", ".join(common) if common.size() > 0 else "-") + ("; nothing noted ×%d" % with_nothing))
	var worst: Array = _dips.duplicate()
	worst.sort_custom(func(a, b) -> bool: return a.ms > b.ms)
	for d: Dictionary in worst.slice(0, MAX_LISTED):
		lines.append("%4.0f ms at %5.1f s (%s): %s" % [d.ms, d.t, _parts_text(d.parts), "; ".join(d.events) if (d.events as PackedStringArray).size() > 0 else "-"])
	lines.append("Godot %s – %s / %s" % [Engine.get_version_info().string, RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name()])
	return "\n".join(lines)


## The list onto the end screen, with Copy (once).
func _show_results(scene: Node) -> void:
	if _shown:
		return
	var es := scene.get_node_or_null("HUD/EndScreen") as Control
	if es == null or not es.visible:
		return
	_shown = true
	var text: String = results_text()
	print("LAB DIPS\n", text)
	var panel := PanelContainer.new()
	panel.name = "LabDips"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.02, 0.03, 0.92)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)
	panel.position = Vector2(12, 12)
	panel.size = Vector2(520, 560)
	es.add_child(panel)
	var col := VBoxContainer.new()
	panel.add_child(col)
	var title := Label.new()
	title.text = "LAB – slow moments (copy them into the chat)"
	title.add_theme_font_size_override("font_size", 16)
	col.add_child(title)
	var box := TextEdit.new()
	box.text = text
	box.editable = false
	box.custom_minimum_size = Vector2(500, 450)
	box.add_theme_font_size_override("font_size", 12)
	col.add_child(box)
	var copy := Button.new()
	copy.text = "Copy"
	copy.custom_minimum_size = Vector2(160, 56)
	copy.add_theme_font_size_override("font_size", 22)
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(text)
		copy.text = "Copied")
	col.add_child(copy)
	if OS.has_feature("web"):
		_show_in_page(text)


## MB4e (owner: "no results to copy" on the phone): Godot's own copy can't reach a phone's clipboard (it isn't
## called from the tap itself) – so the list also goes into the web page, above the game: a real text box (long
## press selects) and a real Copy button (the browser's clipboard, inside the tap) + Close.
func _show_in_page(text: String) -> void:
	var js := """(function(t){
var d=document.getElementById('labdips'); if(d){d.remove();}
d=document.createElement('div'); d.id='labdips';
d.style.cssText='position:fixed;left:8px;top:8px;right:8px;max-height:70%%;z-index:99999;background:rgba(0,0,0,0.92);color:#eee;font:12px monospace;padding:8px;border:1px solid #fff;display:flex;flex-direction:column;gap:6px;';
var h=document.createElement('div'); h.textContent='LAB – slow moments: Copy, then paste into the chat'; h.style.cssText='font:bold 14px sans-serif;';
var ta=document.createElement('textarea'); ta.value=t; ta.readOnly=true; ta.style.cssText='flex:1;min-height:150px;background:#111;color:#eee;font:11px monospace;';
var row=document.createElement('div');
var c=document.createElement('button'); c.textContent='Copy'; c.style.cssText='font-size:20px;padding:10px 28px;margin-right:12px;';
c.onclick=function(){ ta.focus(); ta.select(); try{ta.setSelectionRange(0,ta.value.length);}catch(e){}
  var ok=false; try{ok=document.execCommand('copy');}catch(e){}
  if(navigator.clipboard&&navigator.clipboard.writeText){navigator.clipboard.writeText(t).then(function(){c.textContent='Copied';},function(){c.textContent=ok?'Copied':'Hold the text, Select all, Copy';});}
  else{c.textContent=ok?'Copied':'Hold the text, Select all, Copy';} };
var x=document.createElement('button'); x.textContent='Close'; x.style.cssText='font-size:20px;padding:10px 28px;';
x.onclick=function(){d.remove();};
row.appendChild(c); row.appendChild(x); d.appendChild(h); d.appendChild(ta); d.appendChild(row);
document.body.appendChild(d);
})(%s)""" % JSON.stringify(text)
	JavaScriptBridge.eval(js, true)