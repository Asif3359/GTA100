extends Camera3D
## GTA-style player camera.
## Third person: smoothed chase camera that can orbit with the mouse.
## First person: hood camera in cars, eye-level view on foot.

var target: Node3D
var first_person := false
var look_yaw := 0.0
var look_pitch := 0.0
var relative_yaw := true
var eye_local := Vector3(0, 1.15, -1.05)
var distance := 7.4
var height := 3.2
var smooth := 6.5

var _initialized := false
var _look_idle := 10.0
var _pos := Vector3.ZERO

func _ready() -> void:
	near = 0.1
	# Far enough to see the mountain range and the sea horizon.
	far = 6500.0
	fov = 68.0

func snap() -> void:
	_initialized = false

func add_look(dx: float, dy: float) -> void:
	look_yaw -= dx * 0.0032
	look_pitch = clampf(look_pitch - dy * 0.0024, -0.8, 0.6)
	_look_idle = 0.0

func look_direction() -> float:
	if relative_yaw and target != null:
		return target.rotation.y + look_yaw
	return look_yaw

func _process(delta: float) -> void:
	if target == null:
		return

	_look_idle += delta
	var speed := 0.0
	if target is CharacterBody3D:
		speed = (target as CharacterBody3D).velocity.length()

	# While driving, the camera eases back behind the car if you stop moving it.
	if relative_yaw and speed > 2.0 and _look_idle > 1.3:
		look_yaw = lerp_angle(look_yaw, 0.0, clampf(1.5 * delta, 0.0, 1.0))
		look_pitch = lerpf(look_pitch, 0.0, clampf(1.1 * delta, 0.0, 1.0))

	var base_yaw := look_direction()

	if first_person:
		var pos := target.global_transform * eye_local
		var b := Basis.from_euler(Vector3(look_pitch, base_yaw, 0.0), EULER_ORDER_YXZ)
		global_transform = Transform3D(b, pos)
		_pos = pos
		_initialized = true
		fov = lerpf(fov, 74.0, 1.0 - exp(-6.0 * delta))
		return

	var back := Vector3(sin(base_yaw), 0.0, cos(base_yaw))
	var lift := clampf(look_pitch, -0.55, 0.6)
	var wanted_distance := distance + clampf(speed * 0.045, 0.0, 2.0)
	var desired := target.global_position + back * wanted_distance * (1.0 - absf(lift) * 0.3)
	desired += Vector3.UP * (height + lift * 3.4)

	# Keep the camera out of buildings and bridge railings.
	var pivot := target.global_position + Vector3.UP * 1.25
	var space := get_world_3d().direct_space_state
	if space:
		var query := PhysicsRayQueryParameters3D.create(pivot, desired, 1)
		var hit := space.intersect_ray(query)
		if hit:
			desired = hit["position"] + (pivot - desired).normalized() * 0.5

	if not _initialized:
		_initialized = true
		_pos = desired
	_pos = _pos.lerp(desired, 1.0 - exp(-smooth * delta))
	global_position = _pos

	var forward := -target.global_transform.basis.z
	var look_point := target.global_position + Vector3.UP * 1.25 + forward * 2.0
	look_at(look_point, Vector3.UP)

	var wanted_fov := 66.0 + 13.0 * clampf(speed / 44.0, 0.0, 1.0)
	fov = lerpf(fov, wanted_fov, 1.0 - exp(-3.5 * delta))
