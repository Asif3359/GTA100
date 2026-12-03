extends CanvasLayer
## Race HUD: lap/position/time/speed plus a big center banner.

const Minimap = preload("res://scripts/minimap.gd")

var lap_label: Label
var lap_time_label: Label
var pos_label: Label
var time_label: Label
var best_label: Label
var next_label: Label
var hint_label: Label
var speed_label: Label
var speed_bar: ProgressBar
var banner_label: Label
var minimap

var _banner_timer := 0.0

static func format_time(t: float) -> String:
	var minutes := int(t / 60.0)
	var seconds := t - float(minutes) * 60.0
	return "%d:%05.2f" % [minutes, seconds]

func _ready() -> void:
	layer = 10
	_build_ui()

func _process(delta: float) -> void:
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			banner_label.visible = false

func _build_ui() -> void:
	lap_label = _make_label("LAP 1 / 3", 30, Color(0.55, 0.9, 1.0))
	lap_label.offset_left = 28
	lap_label.offset_top = 18
	lap_label.offset_right = 360
	lap_label.offset_bottom = 58
	add_child(lap_label)

	lap_time_label = _make_label("LAP  0:00.00", 21, Color(0.9, 0.94, 1.0))
	lap_time_label.offset_left = 30
	lap_time_label.offset_top = 58
	lap_time_label.offset_right = 360
	lap_time_label.offset_bottom = 86
	add_child(lap_time_label)

	pos_label = _make_label("POSITION 1 / 3", 21, Color(0.9, 0.94, 1.0))
	pos_label.offset_left = 30
	pos_label.offset_top = 88
	pos_label.offset_right = 360
	pos_label.offset_bottom = 116
	add_child(pos_label)

	time_label = _make_label("0:00.00", 40, Color(1.0, 1.0, 1.0))
	time_label.anchor_left = 0.5
	time_label.anchor_right = 0.5
	time_label.offset_left = -180
	time_label.offset_right = 180
	time_label.offset_top = 16
	time_label.offset_bottom = 64
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(time_label)

	minimap = Minimap.new()
	minimap.anchor_left = 1.0
	minimap.anchor_right = 1.0
	minimap.offset_left = -200
	minimap.offset_right = -28
	minimap.offset_top = 66
	minimap.offset_bottom = 238
	add_child(minimap)

	best_label = _make_label("BEST LAP  --:--.--", 21, Color(1.0, 0.82, 0.35))
	best_label.anchor_left = 1.0
	best_label.anchor_right = 1.0
	best_label.offset_left = -470
	best_label.offset_right = -28
	best_label.offset_top = 20
	best_label.offset_bottom = 48
	best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(best_label)

	next_label = _make_label("NEXT GATE 1 / 12", 22, Color(0.65, 0.95, 1.0))
	next_label.anchor_left = 0.5
	next_label.anchor_right = 0.5
	next_label.anchor_top = 1.0
	next_label.anchor_bottom = 1.0
	next_label.offset_left = -320
	next_label.offset_right = 320
	next_label.offset_top = -72
	next_label.offset_bottom = -34
	next_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(next_label)

	hint_label = _make_label("W/S  drive   ·   A/D  steer   ·   SPACE  handbrake   ·   F  get out   ·   R  reset", 16, Color(0.85, 0.88, 0.94, 0.85))
	hint_label.anchor_top = 1.0
	hint_label.anchor_bottom = 1.0
	hint_label.offset_left = 28
	hint_label.offset_right = 900
	hint_label.offset_top = -46
	hint_label.offset_bottom = -20
	add_child(hint_label)

	speed_bar = ProgressBar.new()
	speed_bar.anchor_left = 1.0
	speed_bar.anchor_right = 1.0
	speed_bar.anchor_top = 1.0
	speed_bar.anchor_bottom = 1.0
	speed_bar.offset_left = -300
	speed_bar.offset_right = -30
	speed_bar.offset_top = -176
	speed_bar.offset_bottom = -162
	speed_bar.show_percentage = false
	speed_bar.max_value = 100.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.45)
	bg.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.35, 0.85, 1.0, 0.9)
	fill.set_corner_radius_all(4)
	speed_bar.add_theme_stylebox_override("background", bg)
	speed_bar.add_theme_stylebox_override("fill", fill)
	add_child(speed_bar)

	speed_label = _make_label("0 KM/H", 50, Color(1.0, 1.0, 1.0))
	speed_label.anchor_left = 1.0
	speed_label.anchor_right = 1.0
	speed_label.anchor_top = 1.0
	speed_label.anchor_bottom = 1.0
	speed_label.offset_left = -330
	speed_label.offset_right = -30
	speed_label.offset_top = -160
	speed_label.offset_bottom = -78
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(speed_label)

	banner_label = _make_label("", 84, Color.WHITE)
	banner_label.anchor_right = 1.0
	banner_label.anchor_bottom = 1.0
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner_label.visible = false
	add_child(banner_label)

func _make_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 7)
	return label

func show_banner(text: String, color: Color, duration := 1.2) -> void:
	banner_label.text = text
	banner_label.add_theme_color_override("font_color", color)
	banner_label.visible = true
	_banner_timer = duration

func set_lap(lap: int, total: int) -> void:
	lap_label.text = "LAP %d / %d" % [lap, total]

func set_lap_time(t: float) -> void:
	lap_time_label.text = "LAP  " + format_time(t)

func set_position(pos: int, total: int) -> void:
	pos_label.text = "POSITION %d / %d" % [pos, total]

func set_time(t: float) -> void:
	time_label.text = format_time(t)

func set_best(t: float) -> void:
	best_label.text = "BEST LAP  " + ("--:--.--" if t <= 0.0 else format_time(t))

func set_next_gate(index: int, count: int, dist: float) -> void:
	var shown := count if index == 0 else index
	next_label.text = "NEXT GATE %d / %d   ·   %d m" % [shown, count, int(round(dist))]

func set_tracker(text: String) -> void:
	next_label.text = text

func set_hint(text: String) -> void:
	hint_label.text = text

func setup_minimap(path: PackedVector3Array, gates: Array, highways: Array = []) -> void:
	if minimap:
		minimap.map_path = path
		minimap.gates = gates
		minimap.roads = highways

func update_minimap(pos: Vector3, yaw: float) -> void:
	if minimap:
		minimap.update_player(pos, yaw)

func set_speed(kmh: float) -> void:
	speed_label.text = "%d KM/H" % int(round(kmh))
	speed_bar.value = clampf(kmh / 160.0 * 100.0, 0.0, 100.0)
