extends SceneTree
## Helper (not part of the game): builds ui/main_menu.tscn – the UX5 main menu.
## Run on its own (build_scenes.gd can't run as a whole any more, and calls build() from here):
##   godot --headless --path . --script tools/build_main_menu.gd
## Look (owner-approved mockup, 11 Dec 2026): the SA-kuva field photo (144608) with a dark fade on
## the left, the menu in the left third, one big cream button (Continue / New campaign), dark
## panels with white Open Sans SemiBold text, FreeMonoBold for the small typed date lines.
## Logic: scripts/ui/main_menu.gd. If the owner edits main_menu.tscn in the editor, edit the
## .tscn from then on instead of running this again.

const PHOTO := "res://assets/photos/menu_sa_kuva_a_128.jpg" ## UX5c: the dugout comes first (owner); the others are in main_menu.gd
const SWEEP_SHADER := "res://resources/shaders/menu_sweep.gdshader"
const MONO_FONT := "res://assets/fonts/FreeMonoBold.ttf"
const WHITE := Color(1, 1, 1)
const CREAM := Color("e8dcc0")
const CREAM_LIGHT := Color("f4ead2")
const INK := Color("16130f")
const GOLD := Color("e6c27a")
const RED := Color("e0705f")
const PANEL_BG := Color("101317")
## Text of the three difficulty cards (Easy / Normal / Hard), owner-approved in the mockup.
const DIFFICULTY_LINES: PackedStringArray = [
	"Fewer riflemen in every attack. Officers, machine guns and barrages stay the same.",
	"The standard attacks.",
	"More riflemen in every attack.",
]


func _initialize() -> void:
	var theme: Theme = load("res://ui/winter_theme.tres")
	var root := build(theme)
	_own_all(root, root)
	var ps := PackedScene.new()
	assert(ps.pack(root) == OK)
	print("saved res://ui/main_menu.tscn: ", error_string(ResourceSaver.save(ps, "res://ui/main_menu.tscn")))
	root.free()
	quit()


static func _own_all(node: Node, owner: Node) -> void:
	for c in node.get_children():
		c.owner = owner
		if c.scene_file_path == "":
			_own_all(c, owner)


static func build(theme: Theme) -> Control:
	var mm := Control.new()
	mm.name = "MainMenu"
	mm.set_script(load("res://scripts/ui/main_menu.gd"))
	mm.theme = theme
	mm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# --- The photo (contrast + darkening baked into the picture), the fade and the vignette ---
	# UX5c: two photo layers – Backdrop2 fades the next photo in over Backdrop (main_menu.gd).
	for n in ["Backdrop", "Backdrop2"]:
		var bd: TextureRect = _add(mm, TextureRect.new(), n)
		bd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bd.texture = load(PHOTO)
		bd.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bd.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if n == "Backdrop2":
			bd.modulate.a = 0.0
	var fade: TextureRect = _add(mm, TextureRect.new(), "Fade")
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.texture = _gradient([[0.0, Color(0.024, 0.031, 0.04, 0.92)], [0.30, Color(0.024, 0.031, 0.04, 0.78)],
			[0.58, Color(0.024, 0.031, 0.04, 0.25)], [0.75, Color(0.024, 0.031, 0.04, 0.0)]], false)
	fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fade.stretch_mode = TextureRect.STRETCH_SCALE
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vig: TextureRect = _add(mm, TextureRect.new(), "Vignette")
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig.texture = _gradient([[0.45, Color(0, 0, 0, 0)], [1.0, Color(0, 0, 0, 0.6)]], true)
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# --- The menu, in the left third ---
	var left: VBoxContainer = _add(mm, VBoxContainer.new(), "Left")
	left.position = Vector2(72, 54)
	left.custom_minimum_size = Vector2(440, 0)
	left.add_theme_constant_override("separation", 0)
	var title: VBoxContainer = _add(left, VBoxContainer.new(), "Title")
	title.add_theme_constant_override("separation", -22)
	_text(title, "Top", "WINTER WAR", 56)
	_text(title, "Big", "SUMMA", 104)
	var rule: ColorRect = _add(left, ColorRect.new(), "Rule")
	rule.color = Color(CREAM, 0.35)
	rule.custom_minimum_size = Vector2(440, 1)
	_gap(left, "RuleGap", 2, rule.get_index())
	_gap(left, "SubGap", 12)
	_text(left, "Subtitle", "Battle of Summa · Mannerheim Line · 1939–40", 15)
	_gap(left, "ButtonsGap", 40)

	var buttons: VBoxContainer = _add(left, VBoxContainer.new(), "Buttons")
	buttons.add_theme_constant_override("separation", 12)
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN # 380 px wide, not the 440 of the title
	_big_button(buttons, "ContinueButton", "CONTINUE", "Battle 4 · 22 December 1939 · Normal")
	_big_button(buttons, "NewCampaignBig", "NEW CAMPAIGN", "10 battles · 30 November 1939 – 15 February 1940")
	_choice_style(_menu_button(buttons, "NewCampaignButton", "NEW CAMPAIGN"))
	_choice_style(_menu_button(buttons, "CoopButton", "CO-OP"))
	_gap(left, "LinksGap", 16)
	var links: HBoxContainer = _add(left, HBoxContainer.new(), "Links")
	links.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	links.add_theme_constant_override("separation", 26)
	for l in [["SettingsButton", "Settings"], ["ControlsButton", "Controls"], ["CreditsButton", "Credits"],
			["QuitButton", "Quit"], ["TestModeButton", "Test Mode"]]:
		_link(links, l[0], l[1])
	links.get_node("TestModeButton").tooltip_text = "Start at any battle (only shown in the Godot editor)"

	# --- Corners: version, photo credit, sound ---
	var ver := _text(mm, "Version", "Prototype", 12, Color(1, 1, 1, 0.8))
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	ver.offset_left = 72
	ver.offset_top = -46
	ver.offset_right = 472
	ver.offset_bottom = -26
	var credit := _text(mm, "PhotoCredit", "SA-Kuva", 12, Color(1, 1, 1, 0.8))
	credit.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	credit.offset_left = -228
	credit.offset_top = -46
	credit.offset_right = -28
	credit.offset_bottom = -26
	var snd: Button = _add(mm, Button.new(), "SoundButton")
	snd.text = "Sound on"
	snd.tooltip_text = "Menu sound on / off"
	snd.add_theme_font_size_override("font_size", 13)
	_style_button(snd, _box(Color(0.03, 0.04, 0.05, 0.45), Color(CREAM, 0.3), 1, 14, 0), _box(Color(CREAM, 0.16), Color(CREAM, 0.9), 1, 14, 0))
	snd.add_theme_stylebox_override("focus", _box(Color(0, 0, 0, 0), Color(1, 1, 1, 0.9), 1, 14, 0)) # UX5e: selected = white frame
	snd.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	snd.offset_left = -130
	snd.offset_top = 18
	snd.offset_right = -20
	snd.offset_bottom = 62

	# --- Panels (one at a time, over a dim layer) ---
	var dim: ColorRect = _add(mm, ColorRect.new(), "Dim")
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.016, 0.02, 0.027, 0.62)
	dim.visible = false
	_build_new_campaign(mm)
	_build_confirm(mm)
	_build_coop(mm)

	var sm: Control = _add(mm, load("res://ui/settings_menu.tscn").instantiate(), "SettingsMenu")
	sm.visible = false
	var cp: Control = _add(mm, load("res://ui/controls_panel.tscn").instantiate(), "ControlsPanel")
	cp.visible = false
	_build_credits(mm)
	_build_test_mode(mm)

	var music: AudioStreamPlayer = _add(mm, AudioStreamPlayer.new(), "MenuSound")
	music.bus = &"Ambience"
	music.volume_db = -10.0
	return mm


# ---------------------------------------------------------------- panels
static func _panel(mm: Control, n: String, width: float) -> VBoxContainer:
	var cc: CenterContainer = _add(mm, CenterContainer.new(), n)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.visible = false
	var p: PanelContainer = _add(cc, PanelContainer.new(), "Panel")
	p.custom_minimum_size = Vector2(width, 0)
	p.add_theme_stylebox_override("panel", _box(PANEL_BG, Color(CREAM, 0.25), 1, 36, 28))
	var vb: VBoxContainer = _add(p, VBoxContainer.new(), "VBox")
	vb.add_theme_constant_override("separation", 12)
	return vb


static func _build_new_campaign(mm: Control) -> void:
	var vb := _panel(mm, "NewCampaign", 700)
	_text(vb, "Title", "NEW CAMPAIGN", 26)
	_text(vb, "Info", "Choose the difficulty for this run. It stays the same for all 10 battles.", 15)
	var cards: HBoxContainer = _add(vb, HBoxContainer.new(), "Cards")
	cards.add_theme_constant_override("separation", 14)
	var group := ButtonGroup.new()
	var names := ["EASY", "NORMAL", "HARD"]
	for i in 3:
		var b: Button = _add(cards, Button.new(), names[i].capitalize() + "Card")
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(196, 136)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# UX5d (owner): no shade on the cards (white text reads better) – the chosen card has a bright
		# white border on a flat dark ground, the others a faint outline.
		var normal := _box(Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.18), 2, 16, 16)
		var hover := _box(Color(1, 1, 1, 0.04), Color(1, 1, 1, 0.6), 2, 16, 16)
		var on := _box(Color(1, 1, 1, 0.08), Color(1, 1, 1, 0.95), 2, 16, 16)
		_style_button(b, normal, hover, on)
		b.add_theme_stylebox_override("hover_pressed", on)
		var inner: VBoxContainer = _add(b, VBoxContainer.new(), "VBox")
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.offset_left = 16
		inner.offset_top = 14
		inner.offset_right = -16
		inner.offset_bottom = -14
		inner.add_theme_constant_override("separation", 6)
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_text(inner, "Name", names[i], 22).mouse_filter = Control.MOUSE_FILTER_IGNORE
		var line := _text(inner, "Line", DIFFICULTY_LINES[i], 13)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gap(vb, "Gap", 10)
	var row := _button_row(vb)
	_menu_button(row, "BackButton", "BACK", Vector2(110, 46), HORIZONTAL_ALIGNMENT_CENTER)
	_go_button(row, "StartButton", "START · BATTLE 1")


static func _build_confirm(mm: Control) -> void:
	var vb := _panel(mm, "ConfirmNew", 540)
	var stamp_holder: Control = _add(vb, Control.new(), "StampHolder")
	stamp_holder.custom_minimum_size = Vector2(0, 52)
	var stamp: PanelContainer = _add(stamp_holder, PanelContainer.new(), "Stamp")
	stamp.add_theme_stylebox_override("panel", _box(Color(0, 0, 0, 0), RED, 3, 14, 4))
	stamp.position = Vector2(0, 6)
	stamp.rotation = deg_to_rad(-3.0)
	_text(stamp, "Label", "RUN WILL BE LOST", 22, RED)
	var msg := _text(vb, "Message", "Start a new campaign? Your run at Battle 4 (22 December 1939, Normal) will be lost.", 16)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.custom_minimum_size = Vector2(468, 0)
	_gap(vb, "Gap", 10)
	var row := _button_row(vb)
	_primary_button(row, "KeepButton", "KEEP MY RUN")
	var anyway := _menu_button(row, "StartAnywayButton", "START ANYWAY", Vector2(0, 46), HORIZONTAL_ALIGNMENT_CENTER)
	_style_button(anyway, _box(Color(0, 0, 0, 0), RED, 2, 22, 0), _box(Color(RED, 0.15), RED, 2, 22, 0))
	anyway.add_theme_color_override("font_color", RED)
	anyway.add_theme_color_override("font_hover_color", RED)
	anyway.add_theme_color_override("font_focus_color", RED)
	anyway.add_theme_color_override("font_pressed_color", RED)


static func _build_coop(mm: Control) -> void:
	var vb := _panel(mm, "CoopChoice", 520)
	_text(vb, "Title", "CO-OP", 26)
	var info := _text(vb, "Info", "2–4 soldiers hold the line together. Desktop version only – in the browser co-op comes later.", 14)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(448, 0)
	_menu_button(vb, "HostButton", "HOST A GAME").tooltip_text = "Open a co-op game on this computer for 2–4 soldiers"
	_menu_button(vb, "JoinButton", "JOIN A GAME").tooltip_text = "Join a co-op game hosted on this or another computer"
	var row := _button_row(vb)
	_menu_button(row, "BackButton", "BACK", Vector2(110, 44), HORIZONTAL_ALIGNMENT_CENTER)


static func _build_credits(mm: Control) -> void:
	# The text of CREDITS.md (the models' licence requires naming their authors).
	var vb := _panel(mm, "Credits", 840)
	_text(vb, "Title", "CREDITS", 26)
	var scroll: ScrollContainer = _add(vb, ScrollContainer.new(), "Scroll")
	scroll.custom_minimum_size = Vector2(768, 500)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var credits_text: String = FileAccess.get_file_as_string("res://CREDITS.md").replace("# ", "").replace("#", "")
	var cl := _text(scroll, "Text", credits_text.strip_edges(), 15)
	cl.custom_minimum_size = Vector2(740, 0)
	cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row := _button_row(vb)
	_menu_button(row, "BackButton", "BACK", Vector2(110, 44), HORIZONTAL_ALIGNMENT_CENTER)


static func _build_test_mode(mm: Control) -> void:
	# Test mode: pick the battle the run starts at (MatchDirector.test_start_wave). Editor only.
	var vb := _panel(mm, "TestMode", 420)
	_text(vb, "Title", "TEST MODE", 26)
	var trow: HBoxContainer = _add(vb, HBoxContainer.new(), "WaveRow")
	trow.add_theme_constant_override("separation", 12)
	_text(trow, "Label", "Start at battle", 18)
	var spin: SpinBox = _add(trow, SpinBox.new(), "WaveSpin")
	spin.min_value = 1
	spin.max_value = 10
	spin.step = 1
	spin.value = 1
	spin.custom_minimum_size = Vector2(120, 40)
	_text(vb, "Info", "Difficulty: Normal", 15)
	var row := _button_row(vb)
	_menu_button(row, "BackButton", "BACK", Vector2(110, 44), HORIZONTAL_ALIGNMENT_CENTER)
	_go_button(row, "StartButton", "START")


# ---------------------------------------------------------------- pieces
static func _add(parent: Node, child: Node, n: String) -> Node:
	child.name = n
	parent.add_child(child)
	return child


static func _text(parent: Node, n: String, text: String, size: int, color := WHITE) -> Label:
	var l: Label = _add(parent, Label.new(), n)
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 0) # the photo is dark behind the text: no outline
	return l


static func _gap(parent: Node, n: String, h: float, at: int = -1) -> void:
	var g: Control = _add(parent, Control.new(), n)
	g.custom_minimum_size = Vector2(0, h)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if at >= 0:
		parent.move_child(g, at)


static func _box(bg: Color, border: Color, bw: int, mx: float, my: float) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(2)
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = my
	s.content_margin_bottom = my
	return s


static func _focus_box() -> StyleBoxFlat:
	var s := _box(Color(0, 0, 0, 0), Color(1, 1, 1, 0.9), 2, 0, 0) # UX5e (owner): white, not gold
	s.draw_center = false
	s.expand_margin_left = 3
	s.expand_margin_right = 3
	s.expand_margin_top = 3
	s.expand_margin_bottom = 3
	return s


static func _style_button(b: Button, normal: StyleBox, hover: StyleBox, pressed: StyleBox = null) -> void:
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed if pressed else hover)
	b.add_theme_stylebox_override("disabled", normal)
	b.add_theme_stylebox_override("focus", _focus_box())


## A dark menu button with a thin cream border (New campaign, Co-op, Back…).
static func _menu_button(parent: Node, n: String, text: String, size := Vector2(380, 52),
		align := HORIZONTAL_ALIGNMENT_LEFT) -> Button:
	var b: Button = _add(parent, Button.new(), n)
	b.text = text
	b.alignment = align
	b.custom_minimum_size = size
	b.add_theme_font_size_override("font_size", 19 if size.y >= 52 else 17)
	# UX5d (owner, version B): white thin border; brighter border + a light tint on hover.
	_style_button(b, _box(Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.35), 1, 24, 0),
			_box(Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.9), 1, 24, 0))
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.35))
	return b


## UX5d (owner, version B): the panel's "go" button (START · BATTLE 1): a white border and the sliding
## white → black → white shade all the time (`Sweep` always on).
static func _go_button(parent: Node, n: String, text: String) -> Button:
	var b := _menu_button(parent, n, text, Vector2(0, 46), HORIZONTAL_ALIGNMENT_CENTER)
	b.add_theme_stylebox_override("normal", _box(Color(0, 0, 0, 0), Color(1, 1, 1, 0.9), 1, 28, 0))
	b.add_theme_stylebox_override("hover", _box(Color(1, 1, 1, 0.06), Color(1, 1, 1, 1), 1, 28, 0))
	b.add_theme_stylebox_override("pressed", _box(Color(1, 1, 1, 0.1), Color(1, 1, 1, 1), 1, 28, 0))
	var sweep: ColorRect = _add(b, ColorRect.new(), "Sweep")
	sweep.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sweep.show_behind_parent = true
	var mat := ShaderMaterial.new()
	mat.shader = load(SWEEP_SHADER)
	sweep.material = mat
	b.move_child(sweep, 0)
	return b


## The cream button: the one thing to do on the screen (now only KEEP MY RUN – the safe choice).
static func _primary_button(parent: Node, n: String, text: String) -> Button:
	var b: Button = _add(parent, Button.new(), n)
	b.text = text
	b.custom_minimum_size = Vector2(0, 46)
	b.add_theme_font_size_override("font_size", 17)
	_style_button(b, _box(CREAM, CREAM, 0, 26, 0), _box(CREAM_LIGHT, CREAM_LIGHT, 0, 26, 0))
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(c, INK)
	return b


## UX5c (owner's "version B"): the menu's choices have no border and no fill; the selected one (mouse
## or keyboard – main_menu.gd gives the hovered button the focus) gets a thin white border and the
## sliding white → black → white shade (`Sweep`, behind the text, shown only while selected).
static func _choice_style(b: Button) -> void:
	var empty := StyleBoxEmpty.new()
	empty.content_margin_left = 24
	empty.content_margin_right = 24
	for s in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(s, empty)
	var focus := _box(Color(0, 0, 0, 0), Color(1, 1, 1, 0.9), 1, 24, 0)
	focus.draw_center = false
	b.add_theme_stylebox_override("focus", focus)
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, WHITE)
	var sweep: ColorRect = _add(b, ColorRect.new(), "Sweep")
	sweep.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sweep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sweep.show_behind_parent = true # under the button's own text
	sweep.visible = false
	var mat := ShaderMaterial.new()
	mat.shader = load(SWEEP_SHADER)
	sweep.material = mat
	b.move_child(sweep, 0)


## The big button with a typed line under its name (Continue / New campaign) – white text, the
## version-B choice style (UX5c; was cream).
static func _big_button(parent: Node, n: String, title: String, line: String) -> Button:
	var b: Button = _add(parent, Button.new(), n)
	b.custom_minimum_size = Vector2(380, 78)
	_choice_style(b)
	var vb: VBoxContainer = _add(b, VBoxContainer.new(), "VBox")
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 24
	vb.offset_right = -24
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 0)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text(vb, "Name", title, 26, WHITE).mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _text(vb, "Line", line, 14, Color(1, 1, 1, 0.85))
	l.add_theme_font_override("font", load(MONO_FONT))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return b


## A plain text button (Settings · Controls · Credits · Quit).
static func _link(parent: Node, n: String, text: String) -> Button:
	var b: Button = _add(parent, Button.new(), n)
	b.text = text
	b.flat = true
	b.custom_minimum_size = Vector2(0, 44)
	b.add_theme_font_size_override("font_size", 15)
	var empty := StyleBoxEmpty.new()
	for s in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		b.add_theme_stylebox_override(s, empty)
	# UX5e (owner): the selected link = white text + a thin white underline under the word.
	var line := StyleBoxFlat.new()
	line.draw_center = false
	line.border_color = WHITE
	line.border_width_bottom = 1
	line.expand_margin_bottom = -8.0 # up from the bottom of the 44 px button, just under the text
	b.add_theme_stylebox_override("focus", line)
	b.add_theme_color_override("font_color", Color(1, 1, 1, 0.88))
	for c in ["font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(c, WHITE)
	return b


static func _button_row(parent: Node) -> HBoxContainer:
	var row: HBoxContainer = _add(parent, HBoxContainer.new(), "Buttons")
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 12)
	return row


## Horizontal (left → right) or radial gradient texture; stops = [[offset, colour], …].
static func _gradient(stops: Array, radial: bool) -> GradientTexture2D:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for s: Array in stops:
		offs.append(s[0])
		cols.append(s[1])
	g.offsets = offs
	g.colors = cols
	var t := GradientTexture2D.new()
	t.gradient = g
	if radial:
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.62, 0.45)
		t.fill_to = Vector2(0.62 + 0.83, 0.45)
		t.width = 256
		t.height = 256
	else:
		t.fill_from = Vector2(0, 0)
		t.fill_to = Vector2(1, 0)
		t.width = 256
		t.height = 4
	return t
