extends CharacterBody3D
## A small motorboat moored in the city river. Drive it down the river and out
## to sea; it refuses to beach itself in shallow water.

const Wilds = preload("res://scripts/wilds.gd")
const ENGINE_STREAM = preload("res://assets/audio/engine_loop.wav")

const MAX_SPEED := 18.0
const MAX_REVERSE := 6.0
const ACCEL := 7.0
const BRAKE := 10.0
const TURN_RATE := 0.85

const MOORING := Vector3(82.0, Wilds.OCEAN_Y, -310.0)
const SHALLOW := 0.45

var can_drive := false
var driven := false
var is_boat := true
var _speed := 0.0
var _steer := 0.0
var _time := 0.0
var _visual: Node3D
var _engine: AudioStreamPlayer
var _wake: Array[CPUParticles3D] = []

func _ready() -> void:
	collision_layer = 2
	# The boat is steered directly and checks the water depth itself, so it
	# must not catch on the bridge's invisible car support slab.
	collision_mask = 0
	add_to_group("boats")
	_build_visuals()
	_build_audio()
	global_position = MOORING
	rotation.y = -PI * 0.5

func set_driven(on: bool) -> void:
	driven = on
	can_drive = on
	if not on:
		_steer = 0.0
	if _engine:
		if on:
			_engine.play()
		else:
			_engine.stop()

func reset_to_mooring() -> void:
	global_position = MOORING
	rotation.y = -PI * 0.5
	_speed = 0.0
	velocity = Vector3.ZERO
	set_driven(false)

func mooring_distance() -> float:
	return global_position.distance_to(MOORING)

func _physics_process(delta: float) -> void:
	_time += delta
	var throttle := 0.0
	var steer_in := 0.0
	if can_drive:
		throttle = Input.get_action_strength("accelerate") - Input.get_action_strength("reverse")
		steer_in = Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
	_steer = move_toward(_steer, steer_in, 2.2 * delta)

	var target := 0.0
	if throttle > 0.01:
		target = MAX_SPEED * throttle
	elif throttle < -0.01:
		target = MAX_REVERSE * throttle
	var rate := ACCEL if absf(target) > absf(_speed) else BRAKE
	_speed = move_toward(_speed, target, rate * delta)

	if absf(_speed) > 0.15:
		var authority := clampf(absf(_speed) / MAX_SPEED, 0.25, 1.0)
		rotate_y(-_steer * TURN_RATE * authority * delta)

	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var next := global_position + forward * _speed * delta
	if _water_ok(next.x, next.z):
		global_position.x = next.x
		global_position.z = next.z
	else:
		_speed = move_toward(_speed, 0.0, 14.0 * delta)

	global_position.y = Wilds.OCEAN_Y
	velocity = forward * _speed

	if _visual:
		_visual.position.y = sin(_time * 1.7) * 0.055
		_visual.rotation.z = sin(_time * 1.25) * 0.018
		_visual.rotation.x = sin(_time * 1.5 + 0.8) * 0.012
	var moving := absf(_speed) > 1.2
	for w in _wake:
		w.emitting = moving
	if _engine:
		_engine.pitch_scale = lerpf(0.62, 1.5, clampf(absf(_speed) / MAX_SPEED, 0.0, 1.0))

func _water_ok(x: float, z: float) -> bool:
	return Wilds.height_at(x, z) < Wilds.OCEAN_Y - SHALLOW

func _build_audio() -> void:
	var stream = ENGINE_STREAM.duplicate()
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = stream.data.size() / 2
	_engine = AudioStreamPlayer.new()
	_engine.stream = stream
	_engine.volume_db = -14.0
	_engine.pitch_scale = 0.62
	add_child(_engine)

func _build_visuals() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	var hull := StandardMaterial3D.new()
	hull.albedo_color = Color(0.90, 0.91, 0.92)
	hull.metallic = 0.35
	hull.roughness = 0.35
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.72, 0.16, 0.14)
	red.roughness = 0.5
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.55, 0.38, 0.22)
	wood.roughness = 0.8
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.07, 0.08, 0.09)
	dark.roughness = 0.6
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.35, 0.6, 0.75, 0.5)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.metallic = 0.6
	glass.roughness = 0.05
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.75, 0.78, 0.82)
	chrome.metallic = 0.9
	chrome.roughness = 0.2

	# Hull and waterline stripe.
	_add_box(_visual, Vector3(2.5, 0.72, 6.6), Vector3(0, 0.22, 0), hull)
	_add_box(_visual, Vector3(2.56, 0.12, 5.2), Vector3(0, 0.02, 0.2), red)
	_add_box(_visual, Vector3(2.0, 0.12, 5.4), Vector3(0, 0.62, 0), wood)

	# Open cockpit, console, seat and a low windscreen.
	_add_box(_visual, Vector3(1.9, 0.5, 2.2), Vector3(0, 0.82, -0.7), dark)
	_add_box(_visual, Vector3(0.9, 0.55, 0.5), Vector3(0, 1.0, -1.45), hull)
	var screen := _add_box(_visual, Vector3(1.75, 0.42, 0.05), Vector3(0, 1.22, -1.95), glass)
	screen.rotation.x = -0.25
	_add_box(_visual, Vector3(1.5, 0.16, 0.7), Vector3(0, 0.82, 0.4), red)
	_add_box(_visual, Vector3(0.5, 0.14, 0.5), Vector3(-0.55, 0.95, 0.4), red)
	_add_box(_visual, Vector3(0.5, 0.14, 0.5), Vector3(0.55, 0.95, 0.4), red)

	# Stern motor and bow rails.
	_add_box(_visual, Vector3(0.6, 0.9, 0.5), Vector3(0, 0.9, 3.05), dark)
	_add_box(_visual, Vector3(0.12, 0.5, 0.35), Vector3(0, 0.45, 3.35), chrome)
	for side in [-1.0, 1.0]:
		_add_rail(side, chrome)

	# Navigation lights.
	var port := _emissive(Color(1.0, 0.12, 0.08), 2.0)
	var starboard := _emissive(Color(0.15, 1.0, 0.35), 2.0)
	var stern := _emissive(Color(1.0, 0.9, 0.55), 2.0)
	var p := MeshInstance3D.new()
	var p_mesh := SphereMesh.new()
	p_mesh.radius = 0.09
	p_mesh.height = 0.18
	p.mesh = p_mesh
	p.material_override = port
	p.position = Vector3(-1.2, 0.62, -2.85)
	_visual.add_child(p)
	var s := MeshInstance3D.new()
	s.mesh = p.mesh
	s.material_override = starboard
	s.position = Vector3(1.2, 0.62, -2.85)
	_visual.add_child(s)
	var st := MeshInstance3D.new()
	st.mesh = p.mesh
	st.material_override = stern
	st.position = Vector3(0, 0.82, 3.1)
	_visual.add_child(st)

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.5, 1.1, 6.6)
	shape.shape = box
	shape.position = Vector3(0, 0.35, 0)
	add_child(shape)

	# Twin wakes at the stern.
	for side in [-0.8, 0.8]:
		var wake := _make_wake()
		wake.position = Vector3(side, 0.02, 3.2)
		add_child(wake)
		_wake.append(wake)

func _add_rail(side: float, material: StandardMaterial3D) -> void:
	var rail := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.03
	cyl.bottom_radius = 0.03
	cyl.height = 2.8
	cyl.radial_segments = 6
	rail.mesh = cyl
	rail.rotation.x = PI * 0.5
	rail.material_override = material
	rail.position = Vector3(side * 1.05, 0.72, -1.9)
	_visual.add_child(rail)

func _make_wake() -> CPUParticles3D:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(0.92, 0.96, 0.98, 0.35)
	mat.vertex_color_use_as_albedo = true
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 0.45)
	quad.material = mat
	var wake := CPUParticles3D.new()
	wake.mesh = quad
	wake.amount = 22
	wake.lifetime = 1.3
	wake.local_coords = false
	wake.direction = Vector3(0, 0.15, 1)
	wake.spread = 18.0
	wake.initial_velocity_min = 1.2
	wake.initial_velocity_max = 2.6
	wake.gravity = Vector3(0, 0, 0)
	wake.scale_amount_min = 0.5
	wake.scale_amount_max = 1.4
	wake.color = Color(0.9, 0.95, 1.0, 0.4)
	wake.emitting = false
	return wake

func _add_box(parent: Node3D, size: Vector3, offset: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = offset
	parent.add_child(mi)
	return mi

func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat
