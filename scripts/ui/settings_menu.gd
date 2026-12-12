class_name SettingsMenu
extends Control
## Settings panel used by the main menu and the pause menu.
## Changes are applied and saved immediately (see the Settings autoload).

signal closed
## UX5: "Run benchmark" was pressed (only shown when `show_benchmark` is on – the main menu).
signal benchmark_requested

## UX5: what each quality level does (the line under the settings; Low / Medium / High).
const QUALITY_HELP: PackedStringArray = [
	"Low: no shadows, shorter view, less snow – best for older laptops and browsers.",
	"Medium: shadows close by, a longer view and more snow.",
	"High: shadows, the longest view and full snow – for a good graphics card.",
]
## UX5: gold section headings, put in front of these rows of the grid.
const SECTIONS: Array = [["QualityLabel", "GRAPHICS"], ["SensitivityLabel", "CONTROLS"],
		["VolumeLabel", "SOUND"], ["BreathLabel", "GAME"]]
const HEADING_COLOR := Color(0.9, 0.76, 0.48)

## UX5: the main menu shows "Run benchmark" here; the pause menu doesn't.
var show_benchmark: bool = false:
	set(value):
		show_benchmark = value
		if benchmark_button:
			benchmark_button.visible = value
var benchmark_button: Button

@onready var quality: OptionButton = $Panel/VBox/Grid/Quality
@onready var resolution: OptionButton = $Panel/VBox/Grid/Resolution
@onready var resolution_hint: Label = $Panel/VBox/Grid/ResolutionHint
@onready var sensitivity: HSlider = $Panel/VBox/Grid/Sensitivity
@onready var sensitivity_value: Label = $Panel/VBox/Grid/SensitivityValue
@onready var volume: HSlider = $Panel/VBox/Grid/Volume
@onready var volume_value: Label = $Panel/VBox/Grid/VolumeValue
@onready var ambience: HSlider = $Panel/VBox/Grid/Ambience
@onready var ambience_value: Label = $Panel/VBox/Grid/AmbienceValue
@onready var breath: CheckButton = $Panel/VBox/Grid/Breath
@onready var blood: CheckButton = $Panel/VBox/Grid/Blood
@onready var fullscreen: CheckButton = $Panel/VBox/Grid/Fullscreen
@onready var back: Button = $Panel/VBox/BackButton
@onready var grid: GridContainer = $Panel/VBox/Grid
@onready var note: Label = $Panel/VBox/Note


func _ready() -> void:
	quality.clear()
	for label in ["Low", "Medium", "High"]:
		quality.add_item(label)
	quality.item_selected.connect(func(i: int) -> void: Settings.set_quality(i as Settings.Quality))
	resolution.clear()
	for label in ["Auto", "Full"]:
		resolution.add_item(label)
	resolution.item_selected.connect(func(i: int) -> void: Settings.set_resolution(i as Settings.Resolution))
	Settings.render_size_changed.connect(_refresh_labels)
	sensitivity.value_changed.connect(func(v: float) -> void:
		Settings.set_mouse_sensitivity(v)
		_refresh_labels())
	volume.value_changed.connect(func(v: float) -> void:
		Settings.set_volume(v / 100.0)
		_refresh_labels())
	ambience.value_changed.connect(func(v: float) -> void:
		Settings.set_ambience_volume(v / 100.0)
		_refresh_labels())
	breath.toggled.connect(Settings.set_show_breath)
	blood.toggled.connect(Settings.set_show_blood)
	fullscreen.toggled.connect(Settings.set_fullscreen)
	back.pressed.connect(close)
	_add_sections()
	# UX5: the same dark panel as the main menu's (also in the pause menu).
	var box := StyleBoxFlat.new()
	box.bg_color = Color("101317")
	box.border_color = Color(Color("e8dcc0"), 0.25)
	box.set_border_width_all(1)
	box.set_corner_radius_all(2)
	box.content_margin_left = 36
	box.content_margin_right = 36
	box.content_margin_top = 22
	box.content_margin_bottom = 22
	($Panel as PanelContainer).add_theme_stylebox_override("panel", box)
	_add_benchmark_button()
	quality.item_selected.connect(func(_i: int) -> void: _refresh_labels())
	visibility_changed.connect(_on_visibility_changed)
	_on_visibility_changed()


func open() -> void:
	visible = true
	back.grab_focus()


func close() -> void:
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()


func _on_visibility_changed() -> void:
	if not visible:
		return
	# Show the current values (without triggering a save).
	quality.select(Settings.quality)
	resolution.select(Settings.resolution)
	sensitivity.set_value_no_signal(Settings.mouse_sensitivity)
	volume.set_value_no_signal(Settings.volume * 100.0)
	ambience.set_value_no_signal(Settings.ambience_volume * 100.0)
	breath.set_pressed_no_signal(Settings.show_breath)
	blood.set_pressed_no_signal(Settings.show_blood)
	fullscreen.set_pressed_no_signal(Settings.fullscreen)
	_refresh_labels()


func _refresh_labels() -> void:
	# The real size of the 3D picture (Auto keeps it small enough on big screens).
	var size_3d: Vector2i = Settings.render_size()
	resolution_hint.text = "3D picture: %d × %d" % [size_3d.x, size_3d.y]
	sensitivity_value.text = "%.2f×" % sensitivity.value
	volume_value.text = "%d %%" % int(volume.value)
	ambience_value.text = "%d %%" % int(ambience.value)
	note.text = QUALITY_HELP[clampi(quality.selected, 0, QUALITY_HELP.size() - 1)]


## UX5d (owner, version B): the menus' secondary buttons – a thin white border, brighter with a light
## tint on hover (Settings, Controls; the main menu's panels are built the same way).
static func white_button(b: Button) -> void:
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var box := StyleBoxFlat.new()
		var hot: bool = st != "normal"
		box.bg_color = Color(1, 1, 1, 0.1 if hot else 0.02)
		box.border_color = Color(1, 1, 1, 0.9 if hot else 0.35)
		box.set_border_width_all(1)
		box.set_corner_radius_all(2)
		box.content_margin_left = 22
		box.content_margin_right = 22
		b.add_theme_stylebox_override(st, box)
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, Color.WHITE)


## UX5: a gold heading row (heading + two empty cells, the grid has 3 columns) before each group.
func _add_sections() -> void:
	grid.add_theme_constant_override("v_separation", 8)
	for sec: Array in SECTIONS:
		var first: Node = grid.get_node_or_null(sec[0] as String)
		if first == null:
			continue
		var at: int = first.get_index()
		var head := Label.new()
		head.name = "Section" + (sec[1] as String).capitalize()
		head.text = sec[1]
		head.add_theme_font_size_override("font_size", 13)
		head.add_theme_color_override("font_color", HEADING_COLOR)
		head.add_theme_constant_override("outline_size", 0)
		head.custom_minimum_size = Vector2(0, 26)
		head.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		var cells: Array[Control] = [head, Control.new(), Control.new()]
		for i in cells.size():
			grid.add_child(cells[i])
			grid.move_child(cells[i], at + i)


## UX5: Benchmark moved here from the main menu – a button left of Back.
func _add_benchmark_button() -> void:
	var vbox: VBoxContainer = back.get_parent()
	var row := HBoxContainer.new()
	row.name = "BottomRow"
	row.add_theme_constant_override("separation", 16)
	vbox.add_child(row)
	vbox.move_child(row, back.get_index())
	benchmark_button = Button.new()
	benchmark_button.name = "BenchmarkButton"
	benchmark_button.text = "Run benchmark"
	benchmark_button.tooltip_text = "A 60-second performance test: how fast the game runs on this computer"
	benchmark_button.custom_minimum_size = Vector2(220, 44)
	benchmark_button.visible = show_benchmark
	benchmark_button.pressed.connect(benchmark_requested.emit)
	row.add_child(benchmark_button)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	back.reparent(row)
	white_button(back)
	white_button(benchmark_button)
