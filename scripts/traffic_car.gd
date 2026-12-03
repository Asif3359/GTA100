extends CharacterBody3D
## A civilian car: cruises the city loop in the outer lane, keeps its distance
## from whatever is ahead and physically blocks the player's car.

const GRAVITY := 28.0
const ACCEL := 7.5
const BRAKE := 20.0
const STEER_RATE := 1.55
const GRIP := 11.0
const WHEEL_RADIUS := 0.36
const STUCK_TIME := 2.5
const REVERSE_TIME := 1.3

# Driven-by-player tuning. A stolen sedan is no race car, but it needs enough
# punch to be fun to throw around the city.
const PLAYER_MAX_SPEED := 34.0
const PLAYER_MAX_REVERSE := 9.0
const ENGINE_ACCEL := 16.0
const BRAKE_ACCEL := 30.0
const DRAG_COEF := 0.0065
const ROLL_RESIST := 1.05
const DRIFT_GRIP := 2.6

var path := PackedVector3Array()
var ai_index := 0
var lane := 6.4
var cruise_speed := 11.0
var car_color := Color(0.8, 0.8, 0.82)
var body_style := "sedan"

var body_root: Node3D
var wheel_pivots: Array[Node3D] = []
var front_pivots: Array[Node3D] = []
var wheel_spin := 0.0
var brake_mat: StandardMaterial3D
var track := 0.93
var wheelbase := 1.38

var _stuck := 0.0
var _reverse_time := 0.0
var _slope_pitch := 0.0

# Set while the player has taken this car over. An abandoned car sits where it
# was left (still stealeable) until someone drives it again.
var driven := false
var abandoned := false
var _throttle_smooth := 0.0
var _steer_smooth := 0.0

func _ready() -> void:
	collision_layer = 2
	# World, other vehicles and the player on foot.
	collision_mask = 7
	floor_snap_length = 0.8
	floor_max_angle = deg_to_rad(52.0)
	add_to_group("traffic_cars")
	_build_visuals()

func set_driven(on: bool) -> void:
	driven = on
	abandoned = not on
	_throttle_smooth = 0.0
	_steer_smooth = 0.0
	_stuck = 0.0
	_reverse_time = 0.0
	# A driven car collides with the world and other vehicles, but not with the
	# hidden pedestrian body the player left behind.
	collision_mask = 3 if on else 7
	if brake_mat:
		brake_mat.emission_energy_multiplier = 0.5

func _physics_process(delta: float) -> void:
	if driven:
		_drive(delta)
		return
	if abandoned:
		_coast(delta)
		return

	_apply_gravity(delta)

	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var forward_speed := flat.dot(forward)

	var steer := 0.0
	var want := 0.0
	var braking := false
	if path.size() > 1:
		var nav := _navigate()
		steer = nav["steer"]
		want = nav["speed"]
		braking = nav["braking"]

	# Wedged against the player or another car: back up briefly, then retry.
	if absf(forward_speed) < 0.7 and _reverse_time <= 0.0:
		_stuck += delta
	else:
		_stuck = 0.0
	if _stuck > STUCK_TIME:
		_stuck = 0.0
		_reverse_time = REVERSE_TIME
	if _reverse_time > 0.0:
		_reverse_time -= delta
		want = -3.0
		steer = 0.0
		braking = false

	if absf(forward_speed) > 0.4:
		var ratio := clampf(absf(forward_speed) / maxf(cruise_speed, 1.0), 0.0, 1.0)
		rotate_y(-steer * STEER_RATE * (1.0 - 0.3 * ratio) * delta)

	var diff := want - forward_speed
	flat += forward * clampf(diff, -BRAKE * delta, ACCEL * delta)

	# Lateral grip keeps the car pointing where it rolls.
	var lateral := flat.dot(right)
	flat -= right * lateral * clampf(GRIP * delta, 0.0, 1.0)
	flat = flat.move_toward(Vector3.ZERO, 0.55 * delta)

	velocity.x = flat.x
	velocity.z = flat.z
	move_and_slide()
	_pitch_to_slope(delta, forward)

	wheel_spin -= forward_speed * delta / WHEEL_RADIUS
	for p in wheel_pivots:
		p.rotation.x = wheel_spin
	for p in front_pivots:
		p.rotation.y = -steer * 0.4
	if brake_mat:
		brake_mat.emission_energy_multiplier = 3.4 if braking else 0.5

func _apply_gravity(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -2.0

func _drive(delta: float) -> void:
	var raw_throttle := Input.get_action_strength("accelerate") - Input.get_action_strength("reverse")
	var raw_steer := Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")
	_throttle_smooth = move_toward(_throttle_smooth, raw_throttle, 5.5 * delta)
	_steer_smooth = move_toward(_steer_smooth, raw_steer, 7.0 * delta)
	var throttle := _throttle_smooth
	var steer := _steer_smooth
	var handbrake := Input.is_action_pressed("handbrake")

	_apply_gravity(delta)

	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := global_transform.basis.x
	right.y = 0.0
	right = right.normalized()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var forward_speed := flat.dot(forward)

	if absf(forward_speed) > 0.5:
		var ratio := clampf(absf(forward_speed) / PLAYER_MAX_SPEED, 0.0, 1.0)
		var rate := lerpf(STEER_RATE, STEER_RATE * 0.45, ratio)
		rotate_y(-steer * rate * delta)

	if throttle > 0.01:
		if forward_speed < PLAYER_MAX_SPEED:
			flat += forward * ENGINE_ACCEL * throttle * delta
	elif throttle < -0.01:
		if forward_speed > 1.0:
			flat = flat.move_toward(Vector3.ZERO, BRAKE_ACCEL * -throttle * delta)
		elif forward_speed > -PLAYER_MAX_REVERSE:
			flat += forward * ENGINE_ACCEL * 0.55 * throttle * delta

	if handbrake:
		flat = flat.move_toward(Vector3.ZERO, 9.0 * delta)

	var lateral := flat.dot(right)
	var grip := DRIFT_GRIP if handbrake else GRIP
	flat -= right * lateral * clampf(grip * delta, 0.0, 1.0)

	var drag := ROLL_RESIST + DRAG_COEF * flat.length_squared()
	flat = flat.move_toward(Vector3.ZERO, drag * delta)
	if flat.length() > PLAYER_MAX_SPEED:
		flat = flat.normalized() * PLAYER_MAX_SPEED

	velocity.x = flat.x
	velocity.z = flat.z
	move_and_slide()
	_pitch_to_slope(delta, forward)

	wheel_spin -= forward_speed * delta / WHEEL_RADIUS
	for p in wheel_pivots:
		p.rotation.x = wheel_spin
	for p in front_pivots:
		p.rotation.y = -steer * 0.4
	if brake_mat:
		var braking := forward_speed > 1.0 and (throttle < -0.05 or handbrake)
		brake_mat.emission_energy_multiplier = 3.4 if braking else 0.5

func _coast(delta: float) -> void:
	_apply_gravity(delta)
	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var forward_speed := flat.dot(forward)
	flat = flat.move_toward(Vector3.ZERO, (ROLL_RESIST + 0.45 * flat.length()) * delta)
	velocity.x = flat.x
	velocity.z = flat.z
	move_and_slide()
	_pitch_to_slope(delta, forward)
	wheel_spin -= forward_speed * delta / WHEEL_RADIUS
	for p in wheel_pivots:
		p.rotation.x = wheel_spin
	for p in front_pivots:
		p.rotation.y = 0.0
	if brake_mat:
		brake_mat.emission_energy_multiplier = 0.5

func _pitch_to_slope(delta: float, forward: Vector3) -> void:
	var target := 0.0
	if is_on_floor():
		target = asin(clampf(-forward.dot(get_floor_normal()), -0.82, 0.82))
	_slope_pitch = lerpf(_slope_pitch, target, clampf((9.0 if is_on_floor() else 2.5) * delta, 0.0, 1.0))
	rotation.x = _slope_pitch

func _navigate() -> Dictionary:
	var n := path.size()

	# Re-sync to the nearest path point just ahead so a shunt can never leave
	# the car chasing a stale waypoint.
	var nearest := ai_index
	var nearest_d := global_position.distance_squared_to(path[ai_index])
	for k in range(1, 10):
		var idx := (ai_index + k) % n
		var d := global_position.distance_squared_to(path[idx])
		if d < nearest_d:
			nearest_d = d
			nearest = idx
	ai_index = nearest

	var guard := 0
	while guard < 5 and global_position.distance_to(path[ai_index]) < 5.0:
		ai_index = (ai_index + 1) % n
		guard += 1

	var speed := Vector3(velocity.x, 0.0, velocity.z).length()
	# Short lookahead: the circuit's corners are only 25 m round, and a long
	# aim point would cut across the inside of the bend.
	var look := clampi(int(2.0 + speed * 0.2), 2, 5)
	var ti := (ai_index + look) % n
	var tdir := (path[(ti + 1) % n] - path[(ti - 1 + n) % n]).normalized()
	var target := path[ti] + tdir.cross(Vector3.UP).normalized() * lane
	var local := to_local(target)
	var angle := atan2(local.x, -local.z)
	var steer := clampf(angle * 2.0, -1.0, 1.0)

	var want := cruise_speed * clampf(1.0 - absf(angle) * 0.55, 0.35, 1.0)
	var braking := false
	var ahead := _vehicle_ahead()
	if ahead["gap"] < 30.0:
		var follow: float = float(ahead["speed"]) * 0.92
		if float(ahead["gap"]) < 7.0:
			follow = 0.0
		if follow < want:
			want = follow
			braking = true
	return {"steer": steer, "speed": want, "braking": braking}

func _vehicle_ahead() -> Dictionary:
	var best_gap := 40.0
	var best_speed := cruise_speed
	for group in ["race_cars", "traffic_cars"]:
		for other in get_tree().get_nodes_in_group(group):
			if other == self:
				continue
			var other_local := to_local(other.global_position)
			if other_local.z > -1.0 or other_local.z < -26.0:
				continue
			if absf(other_local.x) > 2.4:
				continue
			var gap := -other_local.z
			if gap < best_gap:
				best_gap = gap
				if other is CharacterBody3D:
					best_speed = Vector3(other.velocity.x, 0.0, other.velocity.z).length()
				else:
					best_speed = 0.0
	return {"gap": best_gap, "speed": best_speed}

# ---------------------------------------------------------------- visuals

func _build_visuals() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = car_color
	paint.metallic = 0.55
	paint.roughness = 0.33

	var trim := StandardMaterial3D.new()
	trim.albedo_color = car_color.darkened(0.55)
	trim.roughness = 0.6

	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color(0.05, 0.05, 0.06)
	rubber.roughness = 0.92

	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.72, 0.74, 0.78)
	chrome.metallic = 0.9
	chrome.roughness = 0.25

	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.07, 0.11, 0.16)
	glass.metallic = 0.85
	glass.roughness = 0.08

	var head := StandardMaterial3D.new()
	head.albedo_color = Color(1.0, 0.97, 0.86)
	head.emission_enabled = true
	head.emission = Color(1.0, 0.95, 0.78)
	head.emission_energy_multiplier = 1.7

	var tail := StandardMaterial3D.new()
	tail.albedo_color = Color(0.8, 0.08, 0.06)
	tail.emission_enabled = true
	tail.emission = Color(1.0, 0.1, 0.06)
	tail.emission_energy_multiplier = 1.0

	brake_mat = StandardMaterial3D.new()
	brake_mat.albedo_color = Color(1.0, 0.12, 0.08)
	brake_mat.emission_enabled = true
	brake_mat.emission = Color(1.0, 0.08, 0.04)
	brake_mat.emission_energy_multiplier = 0.5

	var plate := StandardMaterial3D.new()
	plate.albedo_color = Color(0.86, 0.86, 0.8)
	plate.roughness = 0.65

	body_root = Node3D.new()
	body_root.name = "Body"
	add_child(body_root)

	if body_style == "van":
		_build_van(paint, trim, glass, head, tail, rubber, plate)
	else:
		_build_sedan(paint, trim, glass, head, tail, rubber, chrome, plate)
		if body_style == "taxi":
			_build_taxi_sign(paint)

	_build_wheels(rubber, chrome)

	# Rounded hulls climb the island's hills; a flat box snags on the slope.
	var hitbox := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	if body_style == "van":
		capsule.radius = 0.72
		capsule.height = 2.6
		hitbox.position = Vector3(0, 0.78, 0)
	else:
		capsule.radius = 0.62
		capsule.height = 2.1
		hitbox.position = Vector3(0, 0.64, 0)
	hitbox.shape = capsule
	hitbox.rotation.x = PI * 0.5
	add_child(hitbox)

func _build_sedan(paint, trim, glass, head, tail, rubber, chrome, plate) -> void:
	track = 0.93
	wheelbase = 1.38

	_add_box(body_root, Vector3(1.82, 0.5, 4.28), Vector3(0, 0.6, 0), paint)
	_add_box(body_root, Vector3(1.86, 0.16, 4.3), Vector3(0, 0.34, 0), trim)
	_add_box(body_root, Vector3(1.76, 0.14, 1.25), Vector3(0, 0.88, -1.42), paint)
	_add_box(body_root, Vector3(1.76, 0.16, 0.95), Vector3(0, 0.89, 1.55), paint)
	_add_box(body_root, Vector3(1.66, 0.12, 2.35), Vector3(0, 0.98, 0.08), paint)
	_add_box(body_root, Vector3(1.52, 0.1, 1.35), Vector3(0, 1.32, 0.15), paint)

	# Glasshouse.
	var windshield := _add_box(body_root, Vector3(1.5, 0.05, 0.95), Vector3(0, 1.12, -0.95), glass)
	windshield.rotation.x = -0.55
	var rear_glass := _add_box(body_root, Vector3(1.48, 0.05, 0.8), Vector3(0, 1.12, 1.05), glass)
	rear_glass.rotation.x = 0.5
	_add_box(body_root, Vector3(0.05, 0.3, 1.5), Vector3(-0.77, 1.1, 0.15), glass)
	_add_box(body_root, Vector3(0.05, 0.3, 1.5), Vector3(0.77, 1.1, 0.15), glass)

	# Bumpers, grille, mirrors and plates.
	_add_box(body_root, Vector3(1.86, 0.22, 0.2), Vector3(0, 0.52, -2.18), trim)
	_add_box(body_root, Vector3(1.86, 0.22, 0.2), Vector3(0, 0.52, 2.18), trim)
	_add_box(body_root, Vector3(0.95, 0.14, 0.05), Vector3(0, 0.78, -2.16), rubber)
	_add_box(body_root, Vector3(0.12, 0.08, 0.22), Vector3(-1.0, 1.05, -0.6), paint)
	_add_box(body_root, Vector3(0.12, 0.08, 0.22), Vector3(1.0, 1.05, -0.6), paint)
	_add_box(body_root, Vector3(0.4, 0.11, 0.03), Vector3(0, 0.44, -2.29), plate)
	_add_box(body_root, Vector3(0.4, 0.11, 0.03), Vector3(0, 0.44, 2.29), plate)
	for x in [-0.6, 0.6]:
		_add_box(body_root, Vector3(0.42, 0.13, 0.06), Vector3(x, 0.72, -2.15), head)
		_add_box(body_root, Vector3(0.42, 0.12, 0.06), Vector3(x, 0.75, 2.15), tail)
	_add_box(body_root, Vector3(0.9, 0.06, 0.04), Vector3(0, 0.85, 2.16), brake_mat)
	for x in [-0.42, 0.42]:
		_add_box(body_root, Vector3(0.14, 0.14, 0.24), Vector3(x, 0.32, 2.2), chrome)

func _build_van(paint, trim, glass, head, tail, rubber, plate) -> void:
	track = 0.98
	wheelbase = 1.62

	_add_box(body_root, Vector3(1.98, 1.62, 4.9), Vector3(0, 1.1, 0), paint)
	_add_box(body_root, Vector3(2.0, 0.2, 5.0), Vector3(0, 0.34, 0), trim)
	_add_box(body_root, Vector3(1.9, 0.08, 4.7), Vector3(0, 1.95, 0), paint)
	_add_box(body_root, Vector3(2.04, 0.18, 0.24), Vector3(0, 0.52, -2.5), trim)
	_add_box(body_root, Vector3(2.04, 0.18, 0.24), Vector3(0, 0.52, 2.5), trim)

	var windshield := _add_box(body_root, Vector3(1.7, 0.06, 0.8), Vector3(0, 1.5, -2.32), glass)
	windshield.rotation.x = -0.28
	for x in [-0.99, 0.99]:
		_add_box(body_root, Vector3(0.05, 0.55, 0.9), Vector3(x, 1.5, -1.35), glass)
		_add_box(body_root, Vector3(0.05, 0.5, 0.8), Vector3(x, 1.5, -0.25), glass)
		_add_box(body_root, Vector3(0.12, 0.08, 0.28), Vector3(x * 1.1, 1.5, -1.9), paint)
	_add_box(body_root, Vector3(1.5, 0.45, 0.05), Vector3(0, 1.55, 2.46), glass)

	_add_box(body_root, Vector3(1.1, 0.2, 0.05), Vector3(0, 0.8, -2.47), rubber)
	_add_box(body_root, Vector3(0.4, 0.11, 0.03), Vector3(0, 0.44, -2.55), plate)
	_add_box(body_root, Vector3(0.4, 0.11, 0.03), Vector3(0, 0.44, 2.55), plate)
	for x in [-0.68, 0.68]:
		_add_box(body_root, Vector3(0.4, 0.18, 0.06), Vector3(x, 0.92, -2.47), head)
		_add_box(body_root, Vector3(0.34, 0.3, 0.06), Vector3(x, 1.0, 2.47), tail)
	_add_box(body_root, Vector3(1.2, 0.06, 0.04), Vector3(0, 1.18, 2.48), brake_mat)

func _build_taxi_sign(paint) -> void:
	var sign_mat := StandardMaterial3D.new()
	sign_mat.albedo_color = Color(1.0, 0.96, 0.75)
	sign_mat.emission_enabled = true
	sign_mat.emission = Color(1.0, 0.9, 0.55)
	sign_mat.emission_energy_multiplier = 1.6
	var housing := StandardMaterial3D.new()
	housing.albedo_color = Color(0.08, 0.08, 0.09)
	housing.roughness = 0.6
	_add_box(body_root, Vector3(0.72, 0.1, 0.3), Vector3(0, 1.42, 0.15), housing)
	_add_box(body_root, Vector3(0.6, 0.18, 0.24), Vector3(0, 1.54, 0.15), sign_mat)
	_add_box(body_root, Vector3(0.1, 0.12, 0.05), Vector3(-0.75, 0.95, 0.75), paint)

func _build_wheels(rubber, chrome) -> void:
	for x in [-track, track]:
		for z in [-wheelbase, wheelbase]:
			var pivot := Node3D.new()
			pivot.position = Vector3(x, WHEEL_RADIUS, z)
			add_child(pivot)

			var tyre := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = WHEEL_RADIUS
			cyl.bottom_radius = WHEEL_RADIUS
			cyl.height = 0.3
			cyl.radial_segments = 14
			tyre.mesh = cyl
			tyre.rotation.z = PI * 0.5
			tyre.material_override = rubber
			pivot.add_child(tyre)

			var hub := MeshInstance3D.new()
			var hub_mesh := CylinderMesh.new()
			hub_mesh.top_radius = 0.19
			hub_mesh.bottom_radius = 0.19
			hub_mesh.height = 0.32
			hub_mesh.radial_segments = 10
			hub.mesh = hub_mesh
			hub.rotation.z = PI * 0.5
			hub.material_override = chrome
			pivot.add_child(hub)

			wheel_pivots.append(pivot)
			if z < 0.0:
				front_pivots.append(pivot)

func _add_box(parent: Node3D, size: Vector3, offset: Vector3, material: StandardMaterial3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = offset
	parent.add_child(mi)
	return mi
