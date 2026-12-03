extends CharacterBody3D
## Arcade car: works for the player (keyboard) and for AI drivers.

const GRAVITY := 28.0
const MAX_SPEED := 44.0
const MAX_REVERSE := 11.0
const ENGINE_ACCEL := 17.5
const BRAKE_ACCEL := 34.0
const STEER_RATE := 2.05
const DRAG_COEF := 0.0072
const ROLL_RESIST := 1.15
const GRIP := 9.2
const DRIFT_GRIP := 2.5
const WHEEL_RADIUS := 0.38

const ENGINE_STREAM = preload("res://assets/audio/engine_loop.wav")
const SKID_STREAM = preload("res://assets/audio/skid_loop.wav")
const CRASH_STREAM = preload("res://assets/audio/crash.wav")

var car_color := Color(0.9, 0.25, 0.2)
var display_name := "Player"
var is_ai := false
var can_drive := false

var ai_path := PackedVector3Array()
var ai_index := 0
var ai_speed := 26.0
var ai_lane := 0.0
var ai_stuck := 0.0

var engine_player
var skid_player: AudioStreamPlayer
var crash_player: AudioStreamPlayer
var _crash_cooldown := 0.0

var wheel_pivots: Array[Node3D] = []
var front_pivots: Array[Node3D] = []
var wheel_spin := 0.0
var body_root: Node3D
var _throttle_smooth := 0.0
var _steer_smooth := 0.0

var brake_mat: StandardMaterial3D
var reverse_mat: StandardMaterial3D
var smoke_emitters: Array[CPUParticles3D] = []
var _last_forward_speed := 0.0
var _body_pitch := 0.0
var _slope_pitch := 0.0

func _ready() -> void:
	collision_layer = 2
	# The player collides with the world and other cars; AI only with the world
	# so rivals never pile up on each other.
	collision_mask = 1 if is_ai else 3
	floor_snap_length = 0.8
	# Enough to climb the island's hills without treating cliffs as road.
	floor_max_angle = deg_to_rad(52.0)
	add_to_group("race_cars")
	_build_visuals()
	_setup_audio()

func _physics_process(delta: float) -> void:
	var throttle := 0.0
	var steer := 0.0
	var handbrake := false

	if can_drive:
		if is_ai:
			var cmd := _ai_command(delta)
			throttle = cmd["throttle"]
			steer = cmd["steer"]
			handbrake = cmd["handbrake"]
			_throttle_smooth = throttle
			_steer_smooth = steer
		else:
			# Ramp keyboard input so the car eases into throttle and steering
			# instead of snapping between full lock and nothing.
			var raw_throttle := Input.get_action_strength("accelerate") - Input.get_action_strength("reverse")
			var raw_steer := Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
			_throttle_smooth = move_toward(_throttle_smooth, raw_throttle, 5.5 * delta)
			_steer_smooth = move_toward(_steer_smooth, raw_steer, 7.0 * delta)
			throttle = _throttle_smooth
			steer = _steer_smooth
			handbrake = Input.is_action_pressed("handbrake")
	else:
		_throttle_smooth = move_toward(_throttle_smooth, 0.0, 6.0 * delta)
		_steer_smooth = move_toward(_steer_smooth, 0.0, 8.0 * delta)

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -2.0

	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var forward_speed := flat.dot(forward)

	if can_drive and absf(forward_speed) > 0.5:
		var speed_ratio := clampf(absf(forward_speed) / MAX_SPEED, 0.0, 1.0)
		var rate := lerpf(STEER_RATE, STEER_RATE * 0.4, speed_ratio)
		rotate_y(-steer * rate * delta)

	if throttle > 0.01:
		if forward_speed < MAX_SPEED:
			flat += forward * ENGINE_ACCEL * throttle * delta
	elif throttle < -0.01:
		if forward_speed > 1.0:
			flat = flat.move_toward(Vector3.ZERO, BRAKE_ACCEL * -throttle * delta)
		elif forward_speed > -MAX_REVERSE:
			flat += forward * ENGINE_ACCEL * 0.55 * throttle * delta

	if handbrake:
		flat = flat.move_toward(Vector3.ZERO, 9.0 * delta)

	# Lateral grip keeps the car planted; the handbrake lets the tail slide.
	var lateral := flat.dot(right)
	var grip := DRIFT_GRIP if handbrake else GRIP
	flat -= right * lateral * clampf(grip * delta, 0.0, 1.0)

	var drag := ROLL_RESIST + DRAG_COEF * flat.length_squared()
	flat = flat.move_toward(Vector3.ZERO, drag * delta)
	if flat.length() > MAX_SPEED:
		flat = flat.normalized() * MAX_SPEED

	velocity.x = flat.x
	velocity.z = flat.z
	var pre_impact_speed := flat.length()
	move_and_slide()

	# Pitch the whole car to the slope, so the hull follows the hill instead of
	# catching its leading edge on the ground.
	var target_pitch := 0.0
	if is_on_floor():
		var normal := get_floor_normal()
		target_pitch = asin(clampf(-forward.dot(normal), -0.82, 0.82))
	_slope_pitch = lerpf(_slope_pitch, target_pitch, clampf((10.0 if is_on_floor() else 2.5) * delta, 0.0, 1.0))
	rotation.x = _slope_pitch

	_crash_cooldown = maxf(0.0, _crash_cooldown - delta)
	if not is_ai and _crash_cooldown <= 0.0 and pre_impact_speed > 8.0 and get_slide_collision_count() > 0:
		var post_speed := Vector3(velocity.x, 0.0, velocity.z).length()
		if pre_impact_speed - post_speed > 2.5:
			crash_player.play()
			_crash_cooldown = 0.7

	_update_wheels(delta, steer, forward_speed)
	_update_lights(throttle, forward_speed, handbrake)
	_update_effects(lateral, forward_speed, handbrake)
	_update_audio(forward_speed, lateral, handbrake)

func _update_wheels(delta: float, steer: float, forward_speed: float) -> void:
	wheel_spin -= forward_speed * delta / WHEEL_RADIUS
	for p in wheel_pivots:
		p.rotation.x = wheel_spin
	for p in front_pivots:
		p.rotation.y = -steer * 0.45
	if body_root:
		var target_roll := -steer * clampf(absf(forward_speed) / 30.0, 0.0, 1.0) * 0.06
		body_root.rotation.z = lerpf(body_root.rotation.z, target_roll, clampf(8.0 * delta, 0.0, 1.0))
		var accel := (forward_speed - _last_forward_speed) / maxf(delta, 0.001)
		var target_pitch := clampf(accel * 0.0035, -0.055, 0.055)
		_body_pitch = lerpf(_body_pitch, target_pitch, clampf(6.0 * delta, 0.0, 1.0))
		body_root.rotation.x = _body_pitch
	_last_forward_speed = forward_speed

func _update_lights(throttle: float, forward_speed: float, handbrake: bool) -> void:
	if brake_mat:
		var braking := forward_speed > 1.0 and (throttle < -0.05 or handbrake)
		brake_mat.emission_energy_multiplier = lerpf(brake_mat.emission_energy_multiplier, 4.5 if braking else 0.8, 0.25)
	if reverse_mat:
		reverse_mat.emission_energy_multiplier = 2.2 if forward_speed < -0.5 else 0.0

func _update_effects(lateral: float, forward_speed: float, handbrake: bool) -> void:
	var slipping := can_drive and absf(forward_speed) > 5.0 and (handbrake or absf(lateral) > 5.5)
	for smoke in smoke_emitters:
		smoke.emitting = slipping

func _ai_command(delta: float) -> Dictionary:
	if ai_path.is_empty():
		return {"throttle": 0.0, "steer": 0.0, "handbrake": false}

	var n := ai_path.size()
	# Re-sync to the nearest point ahead so a bump or a spin can never leave
	# the car chasing a stale point behind it.
	var nearest := ai_index
	var nearest_d := global_position.distance_squared_to(ai_path[ai_index])
	for k in range(1, 13):
		var idx := (ai_index + k) % n
		var d := global_position.distance_squared_to(ai_path[idx])
		if d < nearest_d:
			nearest_d = d
			nearest = idx
	ai_index = nearest

	var guard := 0
	while guard < 4 and global_position.distance_to(ai_path[ai_index]) < 6.5:
		ai_index = (ai_index + 1) % n
		guard += 1

	var speed := velocity.length()
	var look := clampi(int(2.0 + speed / 12.0), 2, 5)
	var target: Vector3 = ai_path[(ai_index + look) % n]
	var path_dir := (ai_path[(ai_index + 1) % n] - ai_path[(ai_index - 1 + n) % n]).normalized()
	var path_right := path_dir.cross(Vector3.UP).normalized()
	if nearest_d > 169.0:
		target = ai_path[(ai_index + 1) % n]
	target += path_right * ai_lane

	# Nudge around slower cars directly ahead instead of driving through them.
	var avoid := 0.0
	var slow := 1.0
	var others: Array = get_tree().get_nodes_in_group("race_cars")
	others.append_array(get_tree().get_nodes_in_group("traffic_cars"))
	for other in others:
		if other == self:
			continue
		var gap: float = global_position.distance_to(other.global_position)
		if gap > 18.0:
			continue
		var other_local := to_local(other.global_position)
		if other_local.z < -0.5 and other_local.z > -16.0 and absf(other_local.x) < 3.6:
			var side := 1.0 if other_local.x <= 0.05 else -1.0
			avoid += side * 0.85 * (1.0 - gap / 18.0)
			slow = minf(slow, 0.7)

	var local := to_local(target)
	var angle := atan2(local.x, -local.z)
	var steer := clampf(angle * 2.2 + avoid, -1.0, 1.0)

	var corner := clampf(1.0 - absf(angle) * 0.5, 0.45, 1.0)
	var target_speed := ai_speed * corner * slow
	var throttle := 0.0
	if speed < target_speed:
		throttle = 1.0
	elif speed > target_speed + 5.0:
		throttle = -0.6

	var handbrake := absf(angle) > 0.9 and speed > 20.0

	if speed < 1.5:
		ai_stuck += delta
	else:
		ai_stuck = 0.0
	if ai_stuck > 1.2:
		ai_stuck = 0.0
		_reset_to_path()

	return {"throttle": throttle, "steer": steer, "handbrake": handbrake}

func _reset_to_path() -> void:
	if ai_path.is_empty():
		return
	var n := ai_path.size()
	var dir := (ai_path[(ai_index + 2) % n] - ai_path[(ai_index - 2 + n) % n]).normalized()
	global_position = ai_path[ai_index] + Vector3(0, 0.6, 0)
	rotation.y = atan2(-dir.x, -dir.z)
	velocity = Vector3.ZERO

# ---------------------------------------------------------------- audio

func _setup_audio() -> void:
	var engine_stream: AudioStreamWAV = (ENGINE_STREAM as AudioStreamWAV).duplicate()
	engine_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	engine_stream.loop_begin = 0
	engine_stream.loop_end = engine_stream.data.size() / 2

	if is_ai:
		var spatial := AudioStreamPlayer3D.new()
		spatial.stream = engine_stream
		spatial.volume_db = -23.0
		spatial.max_distance = 70.0
		spatial.unit_size = 9.0
		spatial.pitch_scale = 0.75
		add_child(spatial)
		engine_player = spatial
	else:
		var flat_player := AudioStreamPlayer.new()
		flat_player.stream = engine_stream
		flat_player.volume_db = -13.0
		flat_player.pitch_scale = 0.75
		add_child(flat_player)
		engine_player = flat_player

		var skid_stream: AudioStreamWAV = (SKID_STREAM as AudioStreamWAV).duplicate()
		skid_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		skid_stream.loop_begin = 0
		skid_stream.loop_end = skid_stream.data.size() / 2
		skid_player = AudioStreamPlayer.new()
		skid_player.stream = skid_stream
		skid_player.volume_db = -20.0
		add_child(skid_player)

		crash_player = AudioStreamPlayer.new()
		crash_player.stream = CRASH_STREAM
		crash_player.volume_db = -7.0
		add_child(crash_player)

	engine_player.play()

func _update_audio(forward_speed: float, lateral: float, handbrake: bool) -> void:
	if engine_player:
		var ratio := clampf(absf(forward_speed) / MAX_SPEED, 0.0, 1.0)
		engine_player.pitch_scale = lerpf(0.72, 1.95, ratio)

	if skid_player == null:
		return
	var slipping := can_drive and absf(forward_speed) > 6.0 and (handbrake or absf(lateral) > 7.0)
	if slipping and not skid_player.playing:
		skid_player.play()
	elif not slipping and skid_player.playing:
		skid_player.stop()
	if slipping:
		skid_player.volume_db = lerpf(-22.0, -10.0, clampf(absf(lateral) / 12.0, 0.0, 1.0))

# ---------------------------------------------------------------- visuals

func _build_visuals() -> void:
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = car_color
	body_mat.metallic = 0.6
	body_mat.roughness = 0.28

	var body_dark := body_mat.duplicate()
	body_dark.albedo_color = car_color.darkened(0.4)
	body_dark.roughness = 0.35

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.045, 0.05, 0.06)
	dark_mat.metallic = 0.4
	dark_mat.roughness = 0.45

	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.06, 0.10, 0.16)
	glass_mat.metallic = 0.9
	glass_mat.roughness = 0.05

	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(1, 0.97, 0.85)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1, 0.95, 0.75)
	head_mat.emission_energy_multiplier = 2.2

	var tail_mat := StandardMaterial3D.new()
	tail_mat.albedo_color = Color(0.9, 0.08, 0.06)
	tail_mat.emission_enabled = true
	tail_mat.emission = Color(1, 0.1, 0.06)
	tail_mat.emission_energy_multiplier = 1.4

	brake_mat = StandardMaterial3D.new()
	brake_mat.albedo_color = Color(1, 0.12, 0.08)
	brake_mat.emission_enabled = true
	brake_mat.emission = Color(1, 0.08, 0.04)
	brake_mat.emission_energy_multiplier = 0.8

	reverse_mat = StandardMaterial3D.new()
	reverse_mat.albedo_color = Color(0.9, 0.95, 1.0)
	reverse_mat.emission_enabled = true
	reverse_mat.emission = Color(0.8, 0.9, 1.0)
	reverse_mat.emission_energy_multiplier = 0.0

	var stripe_mat := StandardMaterial3D.new()
	stripe_mat.albedo_color = Color(0.95, 0.95, 0.9)
	stripe_mat.roughness = 0.4

	var rim_mat := StandardMaterial3D.new()
	rim_mat.albedo_color = Color(0.72, 0.74, 0.78)
	rim_mat.metallic = 0.9
	rim_mat.roughness = 0.25

	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = car_color.lightened(0.25)
	glow_mat.emission_enabled = true
	glow_mat.emission = car_color.lightened(0.2)
	glow_mat.emission_energy_multiplier = 1.2

	body_root = Node3D.new()
	body_root.name = "Body"
	add_child(body_root)

	# Main chassis, hood, trunk, roof.
	_add_box(body_root, Vector3(1.96, 0.4, 4.25), Vector3(0, 0.54, 0), body_mat)
	_add_box(body_root, Vector3(1.82, 0.16, 1.2), Vector3(0, 0.79, -1.42), body_mat)
	_add_box(body_root, Vector3(1.82, 0.16, 0.8), Vector3(0, 0.8, 1.6), body_mat)
	_add_box(body_root, Vector3(1.52, 0.1, 1.5), Vector3(0, 1.22, 0.14), body_dark)

	# Slanted windscreen, rear glass and side windows.
	var windshield := _add_box(body_root, Vector3(1.44, 0.06, 1.05), Vector3(0, 1.02, -0.72), glass_mat)
	windshield.rotation.x = -0.5
	var rear_glass := _add_box(body_root, Vector3(1.4, 0.06, 0.82), Vector3(0, 1.03, 0.92), glass_mat)
	rear_glass.rotation.x = 0.5
	_add_box(body_root, Vector3(0.05, 0.35, 1.55), Vector3(-0.77, 1.0, 0.12), glass_mat)
	_add_box(body_root, Vector3(0.05, 0.35, 1.55), Vector3(0.77, 1.0, 0.12), glass_mat)

	# Body trim.
	_add_box(body_root, Vector3(0.12, 0.2, 1.0), Vector3(-1.0, 0.58, -1.35), body_dark)
	_add_box(body_root, Vector3(0.12, 0.2, 1.0), Vector3(1.0, 0.58, -1.35), body_dark)
	_add_box(body_root, Vector3(0.12, 0.2, 1.0), Vector3(-1.0, 0.58, 1.35), body_dark)
	_add_box(body_root, Vector3(0.12, 0.2, 1.0), Vector3(1.0, 0.58, 1.35), body_dark)
	_add_box(body_root, Vector3(0.1, 0.15, 1.9), Vector3(-0.99, 0.34, 0), dark_mat)
	_add_box(body_root, Vector3(0.1, 0.15, 1.9), Vector3(0.99, 0.34, 0), dark_mat)
	_add_box(body_root, Vector3(1.98, 0.07, 0.55), Vector3(0, 0.29, -2.16), dark_mat)
	_add_box(body_root, Vector3(1.9, 0.1, 0.45), Vector3(0, 0.3, 2.17), dark_mat)
	_add_box(body_root, Vector3(1.15, 0.15, 0.05), Vector3(0, 0.56, -2.14), dark_mat)
	_add_box(body_root, Vector3(1.7, 0.03, 3.4), Vector3(0, 0.3, 0), glow_mat)

	# Racing stripes.
	_add_box(body_root, Vector3(0.18, 0.012, 1.16), Vector3(-0.2, 0.876, -1.42), stripe_mat)
	_add_box(body_root, Vector3(0.18, 0.012, 1.16), Vector3(0.2, 0.876, -1.42), stripe_mat)
	_add_box(body_root, Vector3(0.18, 0.012, 1.45), Vector3(-0.2, 1.276, 0.14), stripe_mat)
	_add_box(body_root, Vector3(0.18, 0.012, 1.45), Vector3(0.2, 1.276, 0.14), stripe_mat)
	_add_box(body_root, Vector3(0.18, 0.012, 0.76), Vector3(-0.2, 0.886, 1.6), stripe_mat)
	_add_box(body_root, Vector3(0.18, 0.012, 0.76), Vector3(0.2, 0.886, 1.6), stripe_mat)

	# Lights.
	_add_box(body_root, Vector3(0.42, 0.12, 0.08), Vector3(-0.58, 0.68, -2.14), head_mat)
	_add_box(body_root, Vector3(0.42, 0.12, 0.08), Vector3(0.58, 0.68, -2.14), head_mat)
	_add_box(body_root, Vector3(0.36, 0.035, 0.06), Vector3(-0.58, 0.6, -2.15), head_mat)
	_add_box(body_root, Vector3(0.36, 0.035, 0.06), Vector3(0.58, 0.6, -2.15), head_mat)
	_add_box(body_root, Vector3(0.5, 0.12, 0.07), Vector3(-0.6, 0.68, 2.14), tail_mat)
	_add_box(body_root, Vector3(0.5, 0.12, 0.07), Vector3(0.6, 0.68, 2.14), tail_mat)
	_add_box(body_root, Vector3(1.15, 0.07, 0.05), Vector3(0, 0.84, 2.16), brake_mat)
	_add_box(body_root, Vector3(0.3, 0.07, 0.05), Vector3(0, 0.55, 2.16), reverse_mat)

	# Spoiler, mirrors, plate and exhausts.
	_add_box(body_root, Vector3(1.9, 0.07, 0.55), Vector3(0, 1.05, 2.0), body_dark)
	_add_box(body_root, Vector3(0.08, 0.26, 0.08), Vector3(-0.72, 0.92, 2.0), dark_mat)
	_add_box(body_root, Vector3(0.08, 0.26, 0.08), Vector3(0.72, 0.92, 2.0), dark_mat)
	_add_box(body_root, Vector3(0.14, 0.09, 0.24), Vector3(-1.03, 0.98, -0.5), body_dark)
	_add_box(body_root, Vector3(0.14, 0.09, 0.24), Vector3(1.03, 0.98, -0.5), body_dark)
	_add_box(body_root, Vector3(0.4, 0.12, 0.03), Vector3(0, 0.52, 2.2), stripe_mat)
	_add_box(body_root, Vector3(0.14, 0.14, 0.24), Vector3(-0.45, 0.32, 2.2), dark_mat)
	_add_box(body_root, Vector3(0.14, 0.14, 0.24), Vector3(0.45, 0.32, 2.2), dark_mat)

	for x in [-0.95, 0.95]:
		for z in [-1.35, 1.35]:
			var pivot := Node3D.new()
			pivot.position = Vector3(x, WHEEL_RADIUS, z)
			add_child(pivot)
			var wheel := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = WHEEL_RADIUS
			cyl.bottom_radius = WHEEL_RADIUS
			cyl.height = 0.32
			cyl.radial_segments = 16
			wheel.mesh = cyl
			wheel.rotation.z = PI * 0.5
			wheel.material_override = dark_mat
			pivot.add_child(wheel)

			var rim := MeshInstance3D.new()
			var rim_mesh := CylinderMesh.new()
			rim_mesh.top_radius = 0.2
			rim_mesh.bottom_radius = 0.2
			rim_mesh.height = 0.34
			rim_mesh.radial_segments = 12
			rim.mesh = rim_mesh
			rim.rotation.z = PI * 0.5
			rim.material_override = rim_mat
			pivot.add_child(rim)

			wheel_pivots.append(pivot)
			if z < 0.0:
				front_pivots.append(pivot)

	# A rounded hull climbs slopes that a flat box would catch on. The car is
	# 1.9 m wide visually, but the narrower capsule slides along walls instead
	# of snagging the whole body.
	var hitbox := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.62
	capsule.height = 2.0
	hitbox.shape = capsule
	hitbox.rotation.x = PI * 0.5
	hitbox.position = Vector3(0, 0.62, 0)
	add_child(hitbox)

	if not is_ai:
		_setup_smoke()

func _setup_smoke() -> void:
	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smoke_mat.albedo_color = Color(0.8, 0.8, 0.85, 0.22)
	smoke_mat.vertex_color_use_as_albedo = true

	var quad := QuadMesh.new()
	quad.size = Vector2(1.3, 1.3)
	quad.material = smoke_mat

	for x in [-0.8, 0.8]:
		var smoke := CPUParticles3D.new()
		smoke.mesh = quad
		smoke.amount = 16
		smoke.lifetime = 0.85
		smoke.local_coords = false
		smoke.direction = Vector3(0, 1, 0)
		smoke.spread = 30.0
		smoke.initial_velocity_min = 0.5
		smoke.initial_velocity_max = 1.4
		smoke.gravity = Vector3(0, 0.35, 0)
		smoke.scale_amount_min = 0.35
		smoke.scale_amount_max = 1.0
		smoke.color = Color(0.78, 0.78, 0.82, 0.3)
		smoke.emitting = false
		smoke.position = Vector3(x, 0.16, 1.5)
		add_child(smoke)
		smoke_emitters.append(smoke)

func _add_box(parent: Node3D, size: Vector3, offset: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = offset
	parent.add_child(mi)
	return mi
