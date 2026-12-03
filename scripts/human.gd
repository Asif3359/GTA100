extends Node3D
## Articulated low-poly human: hips, knees, elbows, hair, clothing and a walk cycle.
## Used for the city crowd, the farmers and the on-foot player.

const SHIRTS := [
	Color(0.86, 0.28, 0.3), Color(0.24, 0.5, 0.86), Color(0.95, 0.78, 0.24),
	Color(0.3, 0.66, 0.46), Color(0.6, 0.34, 0.76), Color(0.9, 0.9, 0.9),
	Color(0.95, 0.55, 0.2), Color(0.18, 0.66, 0.7), Color(0.55, 0.55, 0.6),
]
const JACKETS := [
	Color(0.16, 0.19, 0.25), Color(0.28, 0.2, 0.16), Color(0.32, 0.38, 0.28),
	Color(0.45, 0.18, 0.2), Color(0.22, 0.3, 0.44), Color(0.55, 0.48, 0.36),
]
const PANTS := [
	Color(0.16, 0.2, 0.3), Color(0.11, 0.11, 0.13),
	Color(0.36, 0.31, 0.24), Color(0.2, 0.29, 0.44), Color(0.28, 0.28, 0.3),
]
const SKINS := [
	Color(0.95, 0.79, 0.64), Color(0.87, 0.68, 0.52),
	Color(0.72, 0.52, 0.36), Color(0.55, 0.38, 0.26), Color(0.4, 0.27, 0.19),
]
const HAIRS := [
	Color(0.07, 0.06, 0.06), Color(0.16, 0.1, 0.07), Color(0.35, 0.22, 0.12),
	Color(0.55, 0.42, 0.24), Color(0.7, 0.65, 0.6),
]

static var _mats := {}

var speed := 0.0
var body_root: Node3D
var torso: Node3D
var head: Node3D
var leg_l: Node3D
var leg_r: Node3D
var knee_l: Node3D
var knee_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var elbow_l: Node3D
var elbow_r: Node3D
var _phase := 0.0

func build(seed_value: int, shirt_override = null) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var skin: Color = SKINS[rng.randi_range(0, SKINS.size() - 1)]
	var hair: Color = HAIRS[rng.randi_range(0, HAIRS.size() - 1)]
	var pants: Color = PANTS[rng.randi_range(0, PANTS.size() - 1)]
	var shirt: Color = shirt_override if shirt_override != null else SHIRTS[rng.randi_range(0, SHIRTS.size() - 1)]
	var jacket: Color = JACKETS[rng.randi_range(0, JACKETS.size() - 1)]
	var shoe: Color = Color(0.09, 0.09, 0.1) if rng.randf() < 0.7 else Color(0.35, 0.24, 0.16)
	var wears_jacket := rng.randf() < 0.5
	var wears_cap := rng.randf() < 0.22
	var wears_bag := rng.randf() < 0.16
	var top: Color = jacket if wears_jacket else shirt

	body_root = Node3D.new()
	body_root.scale = Vector3(rng.randf_range(0.94, 1.1), rng.randf_range(0.95, 1.06), rng.randf_range(0.94, 1.1))
	add_child(body_root)

	# Legs: thigh pivot at the hip, knee pivot at the bottom of the thigh.
	leg_l = _pivot(body_root, Vector3(-0.13, 0.92, 0))
	leg_r = _pivot(body_root, Vector3(0.13, 0.92, 0))
	_add_box(leg_l, Vector3(0.19, 0.44, 0.22), Vector3(0, -0.22, 0), pants)
	_add_box(leg_r, Vector3(0.19, 0.44, 0.22), Vector3(0, -0.22, 0), pants)
	knee_l = _pivot(leg_l, Vector3(0, -0.44, 0))
	knee_r = _pivot(leg_r, Vector3(0, -0.44, 0))
	_add_box(knee_l, Vector3(0.165, 0.42, 0.19), Vector3(0, -0.21, 0), pants)
	_add_box(knee_r, Vector3(0.165, 0.42, 0.19), Vector3(0, -0.21, 0), pants)
	_add_box(knee_l, Vector3(0.18, 0.1, 0.3), Vector3(0, -0.44, -0.05), shoe)
	_add_box(knee_r, Vector3(0.18, 0.1, 0.3), Vector3(0, -0.44, -0.05), shoe)

	# Torso leans from the waist.
	torso = _pivot(body_root, Vector3(0, 0.92, 0))
	_add_box(torso, Vector3(0.36, 0.2, 0.24), Vector3(0, 0.1, 0), pants.darkened(0.1))
	_add_box(torso, Vector3(0.38, 0.22, 0.25), Vector3(0, 0.3, 0), top)
	_add_box(torso, Vector3(0.44, 0.24, 0.27), Vector3(0, 0.5, 0), top)
	_add_box(torso, Vector3(0.47, 0.1, 0.27), Vector3(0, 0.6, 0), top.darkened(0.08))
	if wears_jacket:
		# Open jacket front over a shirt.
		_add_box(torso, Vector3(0.16, 0.6, 0.02), Vector3(0, 0.38, -0.135), shirt)
		_add_box(torso, Vector3(0.1, 0.08, 0.12), Vector3(0, 0.62, -0.1), skin)

	# Neck and head.
	_add_box(torso, Vector3(0.12, 0.09, 0.12), Vector3(0, 0.66, 0), skin)
	head = _pivot(torso, Vector3(0, 0.7, 0))
	var skull := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.148
	sphere.height = 0.32
	sphere.radial_segments = 12
	sphere.rings = 7
	skull.mesh = sphere
	skull.material_override = _mat(skin)
	skull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skull.position = Vector3(0, 0.1, 0)
	head.add_child(skull)
	_add_box(head, Vector3(0.22, 0.12, 0.22), Vector3(0, 0.0, 0), skin.darkened(0.04))
	# Nose, eyes and brows.
	_add_box(head, Vector3(0.045, 0.06, 0.05), Vector3(0, 0.09, -0.15), skin)
	_add_box(head, Vector3(0.045, 0.028, 0.02), Vector3(-0.055, 0.125, -0.145), Color(0.08, 0.08, 0.1))
	_add_box(head, Vector3(0.045, 0.028, 0.02), Vector3(0.055, 0.125, -0.145), Color(0.08, 0.08, 0.1))
	_add_box(head, Vector3(0.13, 0.018, 0.02), Vector3(0, 0.16, -0.143), hair.darkened(0.2))

	if wears_cap:
		_add_box(head, Vector3(0.31, 0.11, 0.31), Vector3(0, 0.22, 0), top.darkened(0.15))
		_add_box(head, Vector3(0.26, 0.025, 0.16), Vector3(0, 0.17, -0.19), top.darkened(0.25))
	else:
		_add_box(head, Vector3(0.3, 0.1, 0.3), Vector3(0, 0.23, 0.01), hair)
		_add_box(head, Vector3(0.31, 0.16, 0.12), Vector3(0, 0.13, 0.12), hair)
		if rng.randf() < 0.3:
			_add_box(head, Vector3(0.09, 0.24, 0.2), Vector3(0, 0.02, 0.14), hair)

	# Arms with elbows.
	arm_l = _pivot(torso, Vector3(-0.3, 0.54, 0))
	arm_r = _pivot(torso, Vector3(0.3, 0.54, 0))
	_add_box(arm_l, Vector3(0.13, 0.32, 0.15), Vector3(0, -0.16, 0), top)
	_add_box(arm_r, Vector3(0.13, 0.32, 0.15), Vector3(0, -0.16, 0), top)
	elbow_l = _pivot(arm_l, Vector3(0, -0.32, 0))
	elbow_r = _pivot(arm_r, Vector3(0, -0.32, 0))
	_add_box(elbow_l, Vector3(0.11, 0.28, 0.13), Vector3(0, -0.14, 0), skin if not wears_jacket else top)
	_add_box(elbow_r, Vector3(0.11, 0.28, 0.13), Vector3(0, -0.14, 0), skin if not wears_jacket else top)
	_add_box(elbow_l, Vector3(0.09, 0.1, 0.11), Vector3(0, -0.31, 0), skin)
	_add_box(elbow_r, Vector3(0.09, 0.1, 0.11), Vector3(0, -0.31, 0), skin)

	if wears_bag:
		_add_box(torso, Vector3(0.26, 0.32, 0.14), Vector3(0, 0.38, 0.18), Color(0.2, 0.22, 0.26))
		_add_box(torso, Vector3(0.05, 0.5, 0.03), Vector3(-0.13, 0.42, -0.12), Color(0.16, 0.17, 0.2))
		_add_box(torso, Vector3(0.05, 0.5, 0.03), Vector3(0.13, 0.42, -0.12), Color(0.16, 0.17, 0.2))

func _process(delta: float) -> void:
	var amount := clampf(speed / 1.5, 0.0, 1.0)
	_phase += delta * (1.2 + speed * 1.85)
	var s := sin(_phase)
	var c := cos(_phase)

	var swing := s * 0.62 * amount
	leg_l.rotation.x = swing
	leg_r.rotation.x = -swing
	knee_l.rotation.x = -maxf(0.0, -c) * 0.95 * amount
	knee_r.rotation.x = -maxf(0.0, c) * 0.95 * amount

	arm_l.rotation.x = -swing * 0.8
	arm_r.rotation.x = swing * 0.8
	elbow_l.rotation.x = 0.08 + maxf(0.0, -s) * 0.45 * amount
	elbow_r.rotation.x = 0.08 + maxf(0.0, s) * 0.45 * amount
	arm_l.rotation.z = 0.06
	arm_r.rotation.z = -0.06

	torso.rotation.x = 0.02 + amount * 0.08
	torso.rotation.y = s * 0.05 * amount
	head.rotation.y = -torso.rotation.y * 0.7
	body_root.position.y = absf(sin(_phase)) * 0.035 * amount

	# Breathing when standing still.
	if amount < 0.15:
		torso.rotation.x += sin(_phase * 0.6) * 0.012

func set_shadow(enabled: bool) -> void:
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in body_root.get_children():
		if child is GeometryInstance3D:
			child.cast_shadow = mode
		for sub in child.get_children():
			if sub is GeometryInstance3D:
				sub.cast_shadow = mode

func _pivot(parent: Node3D, offset: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = offset
	parent.add_child(node)
	return node

func _add_box(parent: Node3D, size: Vector3, offset: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = _mat(color)
	mi.position = offset
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

static func _mat(color: Color) -> StandardMaterial3D:
	var key := color.to_rgba32()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.82
		_mats[key] = m
	return _mats[key]
