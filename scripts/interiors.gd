extends RefCounted
## Two enterable show houses: a beach house on the south apron and a forest
## lodge on the northern grass. Each has a glass front that slides open, side
## windows that slide, a wooden back door, furniture, and a staircase up to a
## mezzanine bedroom.

const SlidingPanel = preload("res://scripts/sliding_panel.gd")
const HingedDoor = preload("res://scripts/hinged_door.gd")

const W := 14.0
const D := 11.0
const T := 0.3
const GROUND_H := 3.2
const FLOOR2 := 3.4
const UPPER_H := 3.0
const ROOF_Y := 6.4

const STAIR_X := -4.9
const STAIR_W := 1.5
const STAIR_BOTTOM_Z := -4.0
const STAIR_TOP_Z := 0.5
const STAIR_RISE := FLOOR2 / 16.0
const STAIR_RUN := (STAIR_TOP_Z - STAIR_BOTTOM_Z) / 16.0

static var _glass_mat: StandardMaterial3D
static var _frame_mat: StandardMaterial3D
static var _wood_tex: ImageTexture

static func build(parent: Node3D) -> void:
	_make_house(
		parent, Vector3(78.0, 0.0, 322.0), PI * 0.5, "BeachHouse",
		Color(0.82, 0.76, 0.63), Color(0.16, 0.36, 0.36), Color(0.20, 0.21, 0.23),
		Color(0.84, 0.80, 0.70), 38.5, "22 SEAVIEW"
	)
	_make_house(
		parent, Vector3(90.0, 0.0, -555.0), PI * 0.5, "ForestLodge",
		Color(0.46, 0.34, 0.24), Color(0.20, 0.36, 0.22), Color(0.16, 0.20, 0.16),
		Color(0.78, 0.71, 0.58), 64.0, "FOREST LODGE"
	)

static func _make_house(parent: Node3D, pos: Vector3, yaw: float, house_name: String, wall_col: Color, accent_col: Color, roof_col: Color, interior_col: Color, path_len: float, sign_text: String) -> void:
	var root := Node3D.new()
	root.name = house_name
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)

	var wall := _mat(wall_col, 0.85)
	var accent := _mat(accent_col, 0.7)
	var interior := _mat(interior_col, 0.9)
	var roof := _mat(roof_col, 0.8)
	var floor_mat := _wood_floor()
	var lawn := _mat(Color(0.18, 0.34, 0.16), 1.0)
	var path_mat := _mat(Color(0.53, 0.52, 0.48), 0.95)
	var wood := _mat(Color(0.37, 0.24, 0.15), 0.8)
	var white := _mat(Color(0.88, 0.86, 0.8), 0.8)

	# Lot, front path and porch.
	_add_box(root, Vector3(30, 0.06, 22), Vector3(0, 0.03, 0), lawn)
	_add_box(root, Vector3(4.0, 0.06, path_len), Vector3(0, 0.035, -D * 0.5 - path_len * 0.5), path_mat)
	_add_box(root, Vector3(7.0, 0.08, 3.2), Vector3(0, 0.04, -D * 0.5 - 1.6), path_mat)

	# Interior ground floor.
	_add_box(root, Vector3(W - T * 2.0, 0.06, D - T * 2.0), Vector3(0, 0.03, 0), floor_mat)

	# Ground floor solid walls, with window holes and a back doorway.
	_wall_x(root, D * 0.5, W, GROUND_H, T, 0.0, wall, 3.2, 1.2, 0.0, 2.2)
	_wall_z(root, -W * 0.5, D, GROUND_H, T, 0.0, wall, 1.4, 2.4, 1.0, 1.3)
	_wall_z(root, W * 0.5, D, GROUND_H, T, 0.0, wall, -1.2, 2.4, 1.0, 1.3)

	# Upper floor walls and windows.
	_wall_x(root, D * 0.5, W, UPPER_H, T, FLOOR2, wall, -2.0, 2.0, 1.2, 1.1)
	_wall_z(root, -W * 0.5, D, UPPER_H, T, FLOOR2, wall, 2.5, 2.2, 1.0, 1.2)
	_wall_z(root, W * 0.5, D, UPPER_H, T, FLOOR2, wall, 2.5, 2.2, 1.0, 1.2)

	# Perimeter plinth and floor band (strips, not full slabs).
	for side in [-1.0, 1.0]:
		_add_box(root, Vector3(W + 0.2, 0.3, 0.3), Vector3(0, 0.15, side * (D * 0.5 + 0.05)), accent)
		_add_box(root, Vector3(0.3, 0.3, D + 0.2), Vector3(side * (W * 0.5 + 0.05), 0.15, 0), accent)
		_add_box(root, Vector3(W + 0.2, 0.22, 0.25), Vector3(0, GROUND_H + 0.03, side * (D * 0.5 + 0.05)), accent)
		_add_box(root, Vector3(0.25, 0.22, D + 0.2), Vector3(side * (W * 0.5 + 0.05), GROUND_H + 0.03, 0), accent)

	# Glass front: fixed panes either side of a sliding door.
	_add_box(root, Vector3(W, 0.16, T * 0.7), Vector3(0, 0.08, -D * 0.5), accent)
	_add_box(root, Vector3(W, 0.18, T * 0.7), Vector3(0, GROUND_H - 0.09, -D * 0.5), accent)
	for mx in [-W * 0.5 + T * 0.5, -1.1, 1.1, W * 0.5 - T * 0.5]:
		_add_box(root, Vector3(0.12, GROUND_H, 0.12), Vector3(mx, GROUND_H * 0.5, -D * 0.5), _frame())
	_add_glass(root, Vector3(5.7, 2.86, 0.08), Vector3(-4.0, 1.58, -D * 0.5), true)
	_add_glass(root, Vector3(5.7, 2.86, 0.08), Vector3(4.0, 1.58, -D * 0.5), true)

	var door := SlidingPanel.new()
	door.name = "GlassDoor"
	door.position = Vector3(0, 1.58, -D * 0.5 - 0.09)
	door.slide_offset = Vector3(2.12, 0, 0)
	door.closed_prompt = "SLIDE THE GLASS DOOR"
	door.open_prompt = "CLOSE THE GLASS DOOR"
	root.add_child(door)
	_add_glass(door, Vector3(2.16, 2.86, 0.08), Vector3.ZERO, false)
	_add_box(door, Vector3(2.24, 0.08, 0.11), Vector3(0, 1.47, 0), _frame())
	_add_box(door, Vector3(2.24, 0.08, 0.11), Vector3(0, -1.47, 0), _frame())
	_add_box(door, Vector3(0.08, 2.9, 0.11), Vector3(-1.1, 0, 0), _frame())
	_add_box(door, Vector3(0.08, 2.9, 0.11), Vector3(1.1, 0, 0), _frame())
	_add_box(door, Vector3(0.06, 0.7, 0.06), Vector3(0.92, 0.2, 0.1), _frame())
	_add_collider(door, Vector3(2.16, 2.86, 0.12), Vector3.ZERO)

	# Upper front glass band.
	for mx in [-4.6, 0.0, 4.6]:
		_add_box(root, Vector3(0.1, UPPER_H, 0.1), Vector3(mx, FLOOR2 + UPPER_H * 0.5, -D * 0.5), _frame())
	_add_glass(root, Vector3(13.4, UPPER_H - 0.2, 0.08), Vector3(0, FLOOR2 + UPPER_H * 0.5, -D * 0.5), true)

	# Openable ground-floor windows.
	_make_window(root, "z", -W * 0.5 - 0.18, 1.4, 1.0, 2.4, 1.3, true, "OPEN WINDOW")
	_make_window(root, "z", W * 0.5 + 0.18, -1.2, 1.0, 2.4, 1.3, false, "OPEN WINDOW")
	# Fixed upper windows light the bedroom and the tall living room.
	_fixed_window(root, "z", -W * 0.5, 2.5, FLOOR2 + 1.0, 2.2, 1.2)
	_fixed_window(root, "z", W * 0.5, 2.5, FLOOR2 + 1.0, 2.2, 1.2)
	_fixed_window(root, "x", D * 0.5, -2.0, FLOOR2 + 1.2, 2.0, 1.1)

	# Hinged wooden back door.
	var hinge := HingedDoor.new()
	hinge.name = "BackDoor"
	hinge.position = Vector3(2.6, 0, D * 0.5 - 0.17)
	hinge.open_angle = -1.45
	hinge.closed_prompt = "OPEN WOODEN DOOR"
	hinge.open_prompt = "CLOSE WOODEN DOOR"
	root.add_child(hinge)
	_add_box(hinge, Vector3(1.14, 2.14, 0.1), Vector3(0.6, 1.1, 0), wood)
	_add_box(hinge, Vector3(0.7, 0.06, 0.12), Vector3(0.6, 1.5, 0.02), _frame())
	_add_box(hinge, Vector3(0.7, 0.06, 0.12), Vector3(0.6, 0.7, 0.02), _frame())
	_add_box(hinge, Vector3(0.06, 0.2, 0.14), Vector3(1.0, 1.05, 0.0), _frame())
	_add_collider(hinge, Vector3(1.14, 2.14, 0.12), Vector3(0.6, 1.1, 0))
	_add_box(root, Vector3(3.2, 0.08, 2.2), Vector3(2.6, 0.04, D * 0.5 + 1.1), path_mat)

	# Mezzanine bedroom over the rear half, with the front left open double height.
	var mez := StaticBody3D.new()
	mez.position = Vector3(0, FLOOR2 - 0.1, 3.0)
	var mez_shape := CollisionShape3D.new()
	var mez_box := BoxShape3D.new()
	mez_box.size = Vector3(W - T * 2.0, 0.2, 5.0)
	mez_shape.shape = mez_box
	mez.add_child(mez_shape)
	root.add_child(mez)
	_add_box(root, Vector3(W - T * 2.0, 0.18, 5.0), Vector3(0, FLOOR2 - 0.1, 3.0), floor_mat)

	# Staircase, with a smooth collision ramp under the visible steps.
	_add_stairs(root, wood)
	_add_mezzanine_rails(root)

	# Roof.
	_add_box(root, Vector3(W + 0.5, 0.3, D + 0.5), Vector3(0, ROOF_Y + 0.15, 0), roof)
	for side in [-1.0, 1.0]:
		_add_box(root, Vector3(W + 0.5, 0.45, 0.2), Vector3(0, ROOF_Y + 0.4, side * (D * 0.5 + 0.25)), accent)
		_add_box(root, Vector3(0.2, 0.45, D + 0.5), Vector3(side * (W * 0.5 + 0.25), ROOF_Y + 0.4, 0), accent)

	_add_furniture(root, floor_mat, white)
	_add_lights(root)

	# Porch light and house sign.
	var lamp := _emissive(Color(1.0, 0.82, 0.55), 2.0)
	var bulb := MeshInstance3D.new()
	var bulb_mesh := SphereMesh.new()
	bulb_mesh.radius = 0.14
	bulb_mesh.height = 0.28
	bulb.mesh = bulb_mesh
	bulb.material_override = lamp
	bulb.position = Vector3(-1.7, 2.8, -D * 0.5 - 0.18)
	root.add_child(bulb)
	var glow := OmniLight3D.new()
	glow.position = Vector3(-1.7, 2.7, -D * 0.5 - 0.6)
	glow.light_color = Color(1.0, 0.78, 0.5)
	glow.light_energy = 1.6
	glow.omni_range = 10.0
	glow.shadow_enabled = false
	root.add_child(glow)

	var label := Label3D.new()
	label.text = sign_text
	label.font_size = 52
	label.pixel_size = 0.014
	label.modulate = Color(0.92, 0.94, 0.92)
	label.outline_size = 12
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(-1.7, 3.5, -D * 0.5 - 0.2)
	root.add_child(label)

static func _add_stairs(parent: Node3D, wood: StandardMaterial3D) -> void:
	for i in range(16):
		var tread_z: float = STAIR_BOTTOM_Z + (float(i) + 0.5) * STAIR_RUN
		var h: float = (float(i) + 1.0) * STAIR_RISE
		_add_box(parent, Vector3(STAIR_W, h, STAIR_RUN), Vector3(STAIR_X, h * 0.5, tread_z), wood)
	# Steep but walkable ramp hidden under the steps.
	var ramp_len := sqrt(pow(STAIR_TOP_Z - STAIR_BOTTOM_Z, 2.0) + pow(FLOOR2, 2.0))
	var angle := atan2(FLOOR2, STAIR_TOP_Z - STAIR_BOTTOM_Z)
	_add_collider(
		parent, Vector3(STAIR_W, 0.18, ramp_len),
		Vector3(STAIR_X, FLOOR2 * 0.5 - 0.075, (STAIR_BOTTOM_Z + STAIR_TOP_Z) * 0.5),
		Vector3(-angle, 0, 0)
	)
	# Handrail on the open side.
	for i in range(0, 17, 2):
		var z: float = STAIR_BOTTOM_Z + float(i) * STAIR_RUN
		var y: float = float(i) * STAIR_RISE
		var post := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.035
		cyl.bottom_radius = 0.035
		cyl.height = 1.0
		cyl.radial_segments = 6
		post.mesh = cyl
		post.material_override = _frame()
		post.position = Vector3(STAIR_X + STAIR_W * 0.5 + 0.03, y + 0.5, z)
		parent.add_child(post)

static func _add_mezzanine_rails(parent: Node3D) -> void:
	# Glass balustrade along the open edge, leaving the stair landing clear.
	for seg in [[-6.85, -5.7], [-4.1, 6.85]]:
		var x0: float = seg[0]
		var x1: float = seg[1]
		var width: float = x1 - x0
		if width <= 0.0:
			continue
		_add_glass(parent, Vector3(width, 0.95, 0.05), Vector3((x0 + x1) * 0.5, FLOOR2 + 0.48, 0.5), false)
		_add_box(parent, Vector3(width, 0.06, 0.1), Vector3((x0 + x1) * 0.5, FLOOR2 + 0.98, 0.5), _frame())
		_add_collider(parent, Vector3(width, 1.0, 0.1), Vector3((x0 + x1) * 0.5, FLOOR2 + 0.5, 0.5))

static func _add_furniture(parent: Node3D, floor_mat: StandardMaterial3D, white: StandardMaterial3D) -> void:
	var dark := _mat(Color(0.14, 0.14, 0.15), 0.7)
	var fabric := _mat(Color(0.18, 0.28, 0.36), 0.95)
	var green := _mat(Color(0.16, 0.38, 0.18), 0.9)
	var rug := _mat(Color(0.34, 0.20, 0.18), 1.0)
	var counter := _mat(Color(0.30, 0.31, 0.33), 0.6)

	# Living room.
	_add_box(parent, Vector3(6.5, 0.02, 4.0), Vector3(1.2, 0.05, -1.9), rug)
	_add_box(parent, Vector3(3.2, 0.45, 1.0), Vector3(1.2, 0.32, -3.1), fabric)
	_add_box(parent, Vector3(3.2, 0.75, 0.24), Vector3(1.2, 0.62, -2.62), fabric)
	_add_box(parent, Vector3(0.25, 0.6, 1.0), Vector3(-0.45, 0.4, -3.1), fabric)
	_add_box(parent, Vector3(0.25, 0.6, 1.0), Vector3(2.85, 0.4, -3.1), fabric)
	_add_box(parent, Vector3(1.7, 0.34, 0.9), Vector3(1.2, 0.24, -1.3), dark)
	_add_box(parent, Vector3(1.8, 0.04, 1.0), Vector3(1.2, 0.43, -1.3), white)

	# TV and shelf against the right wall.
	_add_box(parent, Vector3(0.35, 0.6, 2.6), Vector3(6.3, 0.4, -3.4), dark)
	_add_box(parent, Vector3(0.08, 1.15, 2.0), Vector3(6.3, 1.7, -3.4), dark)
	_add_box(parent, Vector3(0.1, 1.0, 1.8), Vector3(6.24, 1.7, -3.4), _emissive(Color(0.12, 0.2, 0.3), 0.4))

	# Kitchen along the right wall.
	_add_box(parent, Vector3(0.65, 0.92, 3.4), Vector3(6.1, 0.48, 2.4), counter)
	_add_box(parent, Vector3(0.75, 0.06, 3.5), Vector3(6.08, 0.96, 2.4), white)
	_add_box(parent, Vector3(0.6, 2.0, 0.85), Vector3(6.1, 1.0, 4.5), white)
	_add_box(parent, Vector3(0.55, 0.6, 2.6), Vector3(6.2, 2.5, 2.4), counter)
	for z in [1.3, 2.2, 3.1]:
		_add_box(parent, Vector3(0.05, 0.4, 0.55), Vector3(5.76, 1.6, z), _frame())

	# Dining table and chairs.
	_add_box(parent, Vector3(1.9, 0.09, 1.0), Vector3(2.8, 0.75, 1.9), floor_mat)
	for offset in [Vector3(-0.65, 0, -0.85), Vector3(0.65, 0, -0.85), Vector3(-0.65, 0, 0.85), Vector3(0.65, 0, 0.85)]:
		_add_box(parent, Vector3(0.45, 0.45, 0.45), Vector3(2.8, 0.24, 1.9) + offset, dark)
	for side in [-1.0, 1.0]:
		_add_box(parent, Vector3(0.45, 0.6, 0.45), Vector3(2.8 + side * 0.55, 0.3, 1.9), fabric)

	# Plants.
	for p in [Vector3(-6.0, 0.0, -0.8), Vector3(5.7, 0.0, -2.4)]:
		var pot := MeshInstance3D.new()
		var pot_mesh := CylinderMesh.new()
		pot_mesh.top_radius = 0.34
		pot_mesh.bottom_radius = 0.42
		pot_mesh.height = 0.6
		pot_mesh.radial_segments = 10
		pot.mesh = pot_mesh
		pot.material_override = dark
		pot.position = p + Vector3(0, 0.32, 0)
		parent.add_child(pot)
		var bush := MeshInstance3D.new()
		var bush_mesh := SphereMesh.new()
		bush_mesh.radius = 0.6
		bush_mesh.height = 1.0
		bush_mesh.radial_segments = 7
		bush_mesh.rings = 4
		bush.mesh = bush_mesh
		bush.material_override = green
		bush.position = p + Vector3(0, 1.0, 0)
		parent.add_child(bush)

	# Upstairs loft bedroom over the rear half.
	var up := FLOOR2 + 0.02
	_add_box(parent, Vector3(4.6, 0.02, 3.4), Vector3(1.0, up + 0.01, 3.0), rug)
	_add_box(parent, Vector3(2.0, 0.35, 2.3), Vector3(2.7, up + 0.2, 4.05), white)
	_add_box(parent, Vector3(1.9, 0.18, 2.1), Vector3(2.7, up + 0.4, 4.05), _mat(Color(0.30, 0.44, 0.58), 0.9))
	_add_box(parent, Vector3(1.6, 0.18, 0.5), Vector3(2.7, up + 0.55, 4.85), white)
	_add_box(parent, Vector3(2.1, 1.0, 0.14), Vector3(2.7, up + 0.55, 5.2), floor_mat)
	_add_box(parent, Vector3(1.5, 0.08, 0.7), Vector3(-2.6, up + 0.78, 4.4), floor_mat)
	_add_box(parent, Vector3(0.5, 0.5, 0.5), Vector3(-2.6, up + 0.26, 3.85), dark)
	_add_box(parent, Vector3(1.4, 2.1, 0.6), Vector3(5.8, up + 1.05, 1.4), floor_mat)

static func _add_lights(parent: Node3D) -> void:
	for p in [Vector3(1.0, 2.7, -1.5), Vector3(0.0, 5.7, -2.5), Vector3(-3.0, 2.4, 2.5)]:
		var light := OmniLight3D.new()
		light.position = p
		light.light_color = Color(1.0, 0.78, 0.52)
		light.light_energy = 1.5
		light.omni_range = 12.0
		light.shadow_enabled = false
		parent.add_child(light)

# ---------------------------------------------------------------- walls / glass

static func _wall_x(parent: Node3D, z: float, length: float, height: float, thickness: float, y_base: float, material: Material, hole_x: float, hole_w: float, hole_bottom: float, hole_h: float) -> void:
	var left_w := length * 0.5 + hole_x - hole_w * 0.5
	var right_w := length * 0.5 - hole_x - hole_w * 0.5
	if left_w > 0.0:
		_add_solid(parent, Vector3(left_w, height, thickness), Vector3(-length * 0.5 + left_w * 0.5, y_base + height * 0.5, z), material)
	if right_w > 0.0:
		_add_solid(parent, Vector3(right_w, height, thickness), Vector3(length * 0.5 - right_w * 0.5, y_base + height * 0.5, z), material)
	if hole_w > 0.0:
		if hole_bottom > 0.0:
			_add_solid(parent, Vector3(hole_w, hole_bottom, thickness), Vector3(hole_x, y_base + hole_bottom * 0.5, z), material)
		var above := height - hole_bottom - hole_h
		if above > 0.0:
			_add_solid(parent, Vector3(hole_w, above, thickness), Vector3(hole_x, y_base + height - above * 0.5, z), material)

static func _wall_z(parent: Node3D, x: float, length: float, height: float, thickness: float, y_base: float, material: Material, hole_z: float, hole_w: float, hole_bottom: float, hole_h: float) -> void:
	var left_w := length * 0.5 + hole_z - hole_w * 0.5
	var right_w := length * 0.5 - hole_z - hole_w * 0.5
	if left_w > 0.0:
		_add_solid(parent, Vector3(thickness, height, left_w), Vector3(x, y_base + height * 0.5, -length * 0.5 + left_w * 0.5), material)
	if right_w > 0.0:
		_add_solid(parent, Vector3(thickness, height, right_w), Vector3(x, y_base + height * 0.5, length * 0.5 - right_w * 0.5), material)
	if hole_w > 0.0:
		if hole_bottom > 0.0:
			_add_solid(parent, Vector3(thickness, hole_bottom, hole_w), Vector3(x, y_base + hole_bottom * 0.5, hole_z), material)
		var above := height - hole_bottom - hole_h
		if above > 0.0:
			_add_solid(parent, Vector3(thickness, above, hole_w), Vector3(x, y_base + height - above * 0.5, hole_z), material)

static func _make_window(parent: Node3D, axis: String, wall_pos: float, hole_center: float, sill: float, win_w: float, win_h: float, slide_positive: bool, prompt: String) -> void:
	var panel := SlidingPanel.new()
	panel.closed_prompt = prompt
	panel.open_prompt = "CLOSE WINDOW"
	if axis == "x":
		panel.position = Vector3(hole_center, sill + win_h * 0.5, wall_pos)
		panel.slide_offset = Vector3(win_w * (0.94 if slide_positive else -0.94), 0, 0)
		_add_glass(panel, Vector3(win_w, win_h, 0.06), Vector3.ZERO, false)
		_add_box(panel, Vector3(win_w + 0.08, 0.06, 0.1), Vector3(0, win_h * 0.5, 0), _frame())
		_add_box(panel, Vector3(win_w + 0.08, 0.06, 0.1), Vector3(0, -win_h * 0.5, 0), _frame())
	else:
		panel.position = Vector3(wall_pos, sill + win_h * 0.5, hole_center)
		panel.slide_offset = Vector3(0, 0, win_w * (0.94 if slide_positive else -0.94))
		_add_glass(panel, Vector3(0.06, win_h, win_w), Vector3.ZERO, false)
		_add_box(panel, Vector3(0.1, 0.06, win_w + 0.08), Vector3(0, win_h * 0.5, 0), _frame())
		_add_box(panel, Vector3(0.1, 0.06, win_w + 0.08), Vector3(0, -win_h * 0.5, 0), _frame())
	parent.add_child(panel)

static func _fixed_window(parent: Node3D, axis: String, wall_pos: float, hole_center: float, sill: float, win_w: float, win_h: float) -> void:
	if axis == "x":
		_add_glass(parent, Vector3(win_w, win_h, 0.06), Vector3(hole_center, sill + win_h * 0.5, wall_pos), false)
	else:
		_add_glass(parent, Vector3(0.06, win_h, win_w), Vector3(wall_pos, sill + win_h * 0.5, hole_center), false)

static func _add_glass(parent: Node3D, size: Vector3, pos: Vector3, collide: bool) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = _glass()
	mi.position = pos
	parent.add_child(mi)
	if collide:
		_add_collider(parent, size, pos)

# ---------------------------------------------------------------- primitives

static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi

static func _add_solid(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> void:
	_add_box(parent, size, pos, material)
	_add_collider(parent, size, pos)

static func _add_collider(parent: Node3D, size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation = rot
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)

static func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	return mat

static func _frame() -> StandardMaterial3D:
	if _frame_mat == null:
		_frame_mat = _mat(Color(0.13, 0.14, 0.15), 0.45)
		_frame_mat.metallic = 0.6
	return _frame_mat

static func _glass() -> StandardMaterial3D:
	if _glass_mat == null:
		_glass_mat = StandardMaterial3D.new()
		_glass_mat.albedo_color = Color(0.60, 0.78, 0.88, 0.26)
		_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass_mat.metallic = 0.55
		_glass_mat.roughness = 0.05
		_glass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _glass_mat

static func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat

static func _wood_floor() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.45, 0.29)
	mat.albedo_texture = _wood_texture()
	mat.uv1_scale = Vector3(2.0, 2.0, 1.0)
	mat.roughness = 0.8
	return mat

static func _wood_texture() -> ImageTexture:
	if _wood_tex != null:
		return _wood_tex
	var rng := RandomNumberGenerator.new()
	rng.seed = 44119
	var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	for y in range(64):
		var plank := y / 8
		var base := 0.82 + float(plank % 2) * 0.08
		for x in range(64):
			var grain := sin(float(x) * 0.7 + float(plank) * 2.1) * 0.06
			var v := base + grain + rng.randf_range(-0.03, 0.03)
			img.set_pixel(x, y, Color(v * 0.72, v * 0.52, v * 0.32))
		if y % 8 == 0:
			img.fill_rect(Rect2i(0, y, 64, 1), Color(0.34, 0.23, 0.14))
	img.generate_mipmaps()
	_wood_tex = ImageTexture.create_from_image(img)
	return _wood_tex

