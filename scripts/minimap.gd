extends Control
## GTA-style local radar: track, gates and a player arrow, north-up.

var map_path := PackedVector3Array()
var roads: Array = []
var gates: Array = []
var player_pos := Vector3.ZERO
var player_yaw := 0.0
var view_range := 110.0

var _panel: StyleBoxFlat

func _ready() -> void:
	custom_minimum_size = Vector2(168, 168)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = StyleBoxFlat.new()
	_panel.bg_color = Color(0.02, 0.04, 0.06, 0.78)
	_panel.border_color = Color(0.75, 0.82, 0.9, 0.55)
	_panel.set_border_width_all(2)
	_panel.set_corner_radius_all(10)

func update_player(pos: Vector3, yaw: float) -> void:
	player_pos = pos
	player_yaw = yaw
	queue_redraw()

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_style_box(_panel, rect)

	var center := size * 0.5
	var scale := (minf(size.x, size.y) * 0.5 - 8.0) / view_range

	# Highways leading out into the wilds.
	for road in roads:
		var road_ok := false
		var road_prev := Vector2.ZERO
		for p in road:
			var rel := Vector2(p.x - player_pos.x, p.z - player_pos.z)
			if rel.length() > view_range:
				road_ok = false
				continue
			var pt := center + rel * scale
			if road_ok:
				draw_line(road_prev, pt, Color(0.5, 0.52, 0.48, 0.75), 2.4)
			road_prev = pt
			road_ok = true

	# Track ribbon.
	var prev_ok := false
	var prev := Vector2.ZERO
	for p in map_path:
		var rel := Vector2(p.x - player_pos.x, p.z - player_pos.z)
		if rel.length() > view_range:
			prev_ok = false
			continue
		var pt := center + rel * scale
		if prev_ok:
			draw_line(prev, pt, Color(0.62, 0.66, 0.72, 0.9), 3.2)
		prev = pt
		prev_ok = true

	# Checkpoints.
	for gate in gates:
		var gp: Vector3 = gate["pos"]
		var rel := Vector2(gp.x - player_pos.x, gp.z - player_pos.z)
		if rel.length() > view_range:
			continue
		var pt := center + rel * scale
		draw_circle(pt, 3.0, Color(0.95, 0.72, 0.25, 0.95))

	# Player arrow.
	var fwd := Vector2(-sin(player_yaw), -cos(player_yaw))
	var side := Vector2(-fwd.y, fwd.x)
	var tip := center + fwd * 9.0
	var left := center - fwd * 6.0 - side * 6.0
	var right := center - fwd * 6.0 + side * 6.0
	draw_colored_polygon(PackedVector2Array([tip, left, right]), Color(0.35, 0.85, 1.0))
	draw_polyline(PackedVector2Array([tip, left, right, tip]), Color(0.02, 0.05, 0.08), 1.5)

	# North marker.
	draw_circle(Vector2(size.x - 16.0, 16.0), 9.5, Color(0.02, 0.04, 0.06, 0.85))
	draw_string(ThemeDB.fallback_font, Vector2(size.x - 20.0, 20.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.82, 0.92, 1.0, 0.9))
