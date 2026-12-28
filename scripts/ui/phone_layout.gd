class_name PhoneLayout
extends Node
## UX8: the main menu on a phone or tablet (browser, touch screen, no mouse / touchpad).
## The game can't really be played there, so the menu tells the visitor (the owner's note) and is
## laid out for a small screen: everything centred, bigger text, the difficulty cards one under
## another. Held upright the menu is laid out for a 720 × 1280 screen (instead of 1280 × 720), so
## it fills the phone; held sideways it keeps 1280 × 720. Turning the phone switches between them.
## Laptops and desktops (any mouse or touchpad) never get any of this. Main menu child "PhoneLayout",
## made in code by main_menu.gd only on a phone; the screen size goes back to 1280 × 720 when the
## menu closes (the loading screen and the battle are untouched).

## The owner's note (12/2026) – don't reword.
const NOTE: String = "This game is designed for keyboard and mouse controls. Please switch to a desktop computer to play"
const DESKTOP_SIZE := Vector2i(1280, 720) ## project.godot's window size (the normal layout)
const UPRIGHT_SIZE := Vector2i(720, 1280) ## phone held upright
## UX10 (owner, 28 Dec): which part of a photo an upright phone shows, 0 = its left edge, 1 = its right edge (others: the
## middle, 0.5). The dugout photo is moved so that the soldiers are in the picture. web/shell_template.html has the same.
const UPRIGHT_FOCUS: Dictionary = {"res://assets/photos/menu_sa_kuva_a_128.jpg": 0.62}
const WIDE: float = 560.0 ## width of the big buttons and the note on a phone

## Tests / screenshots: 1 = act as a phone, 0 = act as a computer, -1 = ask the browser.
## (Launch option `--phone` sets 1, for screenshots on the desktop.)
static var forced: int = -1

var menu: MainMenu
var upright: bool = false ## the layout in use now (true = 720 × 1280)
var note_box: PanelContainer


## True on a phone or tablet: the browser says the only pointer is a finger (coarse) and there is
## no mouse or touchpad (no fine pointer). A laptop with a touch screen still has its touchpad.
static func is_phone() -> bool:
	if forced >= 0:
		return forced == 1
	if OS.get_cmdline_user_args().has("--phone") or OS.get_cmdline_args().has("--phone"):
		return true
	if not OS.has_feature("web"):
		return false
	var js: String = "(window.matchMedia && matchMedia('(pointer: coarse)').matches && !matchMedia('(any-pointer: fine)').matches) ? 'yes' : 'no'"
	return str(JavaScriptBridge.eval(js, true)) == "yes"


var battle_button: Button ## MB3: the mobile battle's big button.


func setup(m: MainMenu) -> void:
	menu = m
	_centre_menu()
	_battle_menu()
	_add_note()
	_phone_panels()
	get_tree().root.size_changed.connect(_fit)
	menu.resized.connect(place_photos)
	_fit()


func _exit_tree() -> void:
	if get_tree().root.size_changed.is_connected(_fit):
		get_tree().root.size_changed.disconnect(_fit)
	get_tree().root.content_scale_size = DESKTOP_SIZE # the loading screen and the battle as always


## Upright or sideways: the window's own shape decides (the phone turns → the window turns).
func _fit() -> void:
	fit_to(get_tree().root.size)


## (Also called by the test with a made-up window size.)
func fit_to(win: Vector2i) -> void:
	var want_upright: bool = win.y > win.x
	var size: Vector2i = UPRIGHT_SIZE if want_upright else DESKTOP_SIZE
	if get_tree().root.content_scale_size != size:
		get_tree().root.content_scale_size = size
	upright = want_upright
	var left: VBoxContainer = menu.menu_box
	if upright: # the menu in the upper half, the photo's soldiers below
		left.alignment = BoxContainer.ALIGNMENT_BEGIN
		left.offset_top = 150
		left.offset_bottom = -60
		left.get_node("ButtonsGap").custom_minimum_size.y = 40
		left.get_node("NoteGap").custom_minimum_size.y = 36
		note_box.custom_minimum_size.x = WIDE
	else: # sideways: everything has to fit in 720 lines – in the middle, smaller gaps, a wider note
		left.alignment = BoxContainer.ALIGNMENT_CENTER
		left.offset_top = 16
		left.offset_bottom = -50
		left.get_node("ButtonsGap").custom_minimum_size.y = 14
		left.get_node("NoteGap").custom_minimum_size.y = 14
		note_box.custom_minimum_size.x = 760
	place_photos()


## Held upright the photo is much wider than the screen: slide it to its UPRIGHT_FOCUS. (The picture keeps covering
## the screen: the layer gets exactly the size the photo has when it covers it, and sticks out left and right.)
func place_photos() -> void:
	for layer: TextureRect in [menu.backdrop, menu.backdrop2]:
		var extra: float = 0.0
		var focus: float = 0.5
		if upright and layer.texture:
			focus = UPRIGHT_FOCUS.get(layer.texture.resource_path, 0.5)
			var photo: Vector2 = layer.texture.get_size()
			extra = maxf(0.0, photo.x * maxf(menu.size.x / photo.x, menu.size.y / photo.y) - menu.size.x)
		layer.offset_left = -focus * extra
		layer.offset_right = (1.0 - focus) * extra


## The menu over the whole width, every line centred, bigger text; the dark fade from the top.
func _centre_menu() -> void:
	var fade: TextureRect = menu.get_node("Fade")
	var t := GradientTexture2D.new()
	var g := Gradient.new()
	var ink := Color(0.024, 0.031, 0.04)
	g.offsets = PackedFloat32Array([0.0, 0.45, 0.7, 1.0])
	g.colors = PackedColorArray([Color(ink, 0.9), Color(ink, 0.75), Color(ink, 0.35), Color(ink, 0.55)])
	t.gradient = g
	t.fill_from = Vector2(0, 0)
	t.fill_to = Vector2(0, 1) # top → bottom
	t.width = 4
	t.height = 256
	fade.texture = t
	var left: VBoxContainer = menu.menu_box
	left.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	left.offset_left = 40
	left.offset_right = -40
	left.custom_minimum_size = Vector2.ZERO
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE # (the empty space doesn't catch touches)
	centre_labels(left)
	left.get_node("Title").size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	left.get_node("Rule").size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	(left.get_node("Subtitle") as Label).add_theme_font_size_override("font_size", 22)
	var buttons: VBoxContainer = left.get_node("Buttons")
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for b: Button in [menu.new_button, menu.coop_button]:
		b.custom_minimum_size.x = WIDE
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_font_size_override("font_size", 26)
	for b: Button in [menu.continue_button, menu.new_big_button]:
		b.custom_minimum_size = Vector2(WIDE, 96) # wide enough for the typed date line
		(b.get_node("VBox/Name") as Label).add_theme_font_size_override("font_size", 32)
		(b.get_node("VBox/Line") as Label).add_theme_font_size_override("font_size", 18)
	var links: HBoxContainer = left.get_node("Links")
	links.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	links.add_theme_constant_override("separation", 40)
	for l in links.get_children():
		(l as Button).add_theme_font_size_override("font_size", 22)
	menu.version_label.add_theme_font_size_override("font_size", 18)
	(menu.get_node("PhotoCredit") as Label).add_theme_font_size_override("font_size", 18)
	menu.sound_button.add_theme_font_size_override("font_size", 20)
	menu.sound_button.offset_left = -170
	menu.sound_button.offset_bottom = 74


## MB3: on a phone the campaign and co-op are hidden; one big button starts the mobile battle.
func _battle_menu() -> void:
	for b: Button in [menu.continue_button, menu.new_big_button, menu.new_button, menu.coop_button]:
		b.visible = false
	battle_button = menu.new_big_button.duplicate() as Button
	battle_button.name = "BattleButton"
	battle_button.visible = true
	(battle_button.get_node("VBox/Name") as Label).text = MobileBattle.NAME.to_upper()
	(battle_button.get_node("VBox/Name") as Label).add_theme_font_size_override("font_size", 22)
	(battle_button.get_node("VBox/Line") as Label).text = "%s · 5 waves on the Maxim" % MobileBattle.DATE
	battle_button.custom_minimum_size = Vector2(WIDE, 110)
	var buttons: Node = menu.menu_box.get_node("Buttons")
	buttons.add_child(battle_button)
	buttons.move_child(battle_button, 0)
	battle_button.pressed.connect(menu.start_mobile_battle)
	battle_button.grab_focus.call_deferred()


## The owner's note under the menu, in a thin white frame like the menu's other frames.
func _add_note() -> void:
	var left: VBoxContainer = menu.menu_box
	var gap := Control.new()
	gap.name = "NoteGap"
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left.add_child(gap)
	note_box = PanelContainer.new()
	note_box.name = "PhoneNote"
	note_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	note_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.09, 0.8)
	sb.border_color = Color(1, 1, 1, 0.9)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(22)
	note_box.add_theme_stylebox_override("panel", sb)
	left.add_child(note_box)
	var lines := VBoxContainer.new()
	lines.name = "Lines"
	lines.add_theme_constant_override("separation", 12)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note_box.add_child(lines)
	var note := Label.new()
	note.name = "Text"
	note.text = NOTE
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 24)
	note.add_theme_color_override("font_color", Color.WHITE)
	note.add_theme_constant_override("outline_size", 0)
	lines.add_child(note)
	# MB3: the second line (owner OK 19 Dec).
	var line2 := note.duplicate() as Label
	line2.name = "Line2"
	line2.text = MobileBattle.NOTE_LINE_2
	line2.add_theme_font_size_override("font_size", 20)
	line2.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	lines.add_child(line2)


## The panels: New campaign with the cards one under another; everything narrow enough for the
## upright 720-wide layout; texts centred.
func _phone_panels() -> void:
	var nvb: VBoxContainer = menu.get_node("NewCampaign/Panel/VBox")
	(menu.get_node("NewCampaign/Panel") as Control).custom_minimum_size.x = 640
	var cards: HBoxContainer = nvb.get_node("Cards")
	var column := VBoxContainer.new()
	column.name = "CardColumn"
	column.add_theme_constant_override("separation", 14)
	nvb.add_child(column)
	nvb.move_child(column, cards.get_index())
	for c: Button in menu.cards:
		c.reparent(column)
		c.custom_minimum_size = Vector2(0, 118)
		(c.get_node("VBox") as VBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
		(c.get_node("VBox/Name") as Label).add_theme_font_size_override("font_size", 28)
		(c.get_node("VBox/Line") as Label).add_theme_font_size_override("font_size", 20)
	cards.queue_free()
	(nvb.get_node("Title") as Label).add_theme_font_size_override("font_size", 32)
	var info: Label = nvb.get_node("Info")
	info.add_theme_font_size_override("font_size", 20)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_centre_panel(nvb, 22)
	centre_labels(column) # the cards' name + line
	# Confirm, Co-op: centred.
	_centre_panel(menu.get_node("ConfirmNew/Panel/VBox"), 22)
	menu.confirm_message.add_theme_font_size_override("font_size", 20)
	var cvb: VBoxContainer = menu.get_node("CoopChoice/Panel/VBox")
	_centre_panel(cvb, 22)
	menu.coop_info.add_theme_font_size_override("font_size", 18)
	for b: Button in [menu.host_button, menu.join_button]:
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Credits and Controls were wider than an upright phone (840 / 760).
	(menu.get_node("Credits/Panel") as Control).custom_minimum_size.x = 640
	(menu.credits_scroll as Control).custom_minimum_size.x = 568
	(menu.get_node("Credits/Panel/VBox/Scroll/Text") as Control).custom_minimum_size.x = 540
	_centre_panel(menu.get_node("Credits/Panel/VBox"), 0)
	# Controls: 600 wide, the long descriptions (right column) wrap onto a second line.
	menu.controls_panel.scroll.custom_minimum_size.x = 600
	var grid: GridContainer = menu.controls_panel.grid
	for i in grid.get_child_count():
		if i % 2 == 1:
			var l := grid.get_child(i) as Label
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = 330
	# Settings: the "3D picture: w × h" hint stuck out of the panel – and means nothing on a phone.
	# (Not hidden: it is a cell of the settings grid, and the rows would shift. It takes no width.)
	var hint: Label = menu.settings_menu.resolution_hint
	hint.clip_text = true
	hint.modulate.a = 0.0


static func centre_labels(n: Node) -> void:
	for c in n.get_children():
		if c is Label:
			(c as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		centre_labels(c)


func _centre_panel(vb: VBoxContainer, button_font: int) -> void:
	for c in vb.get_children():
		if c is Label:
			(c as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := vb.get_node_or_null("Buttons") as HBoxContainer
	if row:
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		if button_font > 0:
			for b in row.get_children():
				(b as Button).add_theme_font_size_override("font_size", button_font)
				(b as Button).custom_minimum_size = Vector2(maxf((b as Button).custom_minimum_size.x, 150), 60)
