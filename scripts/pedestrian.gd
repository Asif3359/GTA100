extends CharacterBody3D
## The player on foot. Camera-relative movement with strafe, like a modern
## third/first-person game.

const Human = preload("res://scripts/human.gd")

const WALK_SPEED := 4.2
const RUN_SPEED := 8.2
const ACCEL := 30.0
const GRAVITY := 24.0

var human
var face_yaw := 0.0

func _ready() -> void:
	collision_layer = 4
	# World plus vehicles, so the player cannot walk through parked or moving cars.
	collision_mask = 3
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(50.0)

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.7
	shape.shape = capsule
	shape.position.y = 0.85
	add_child(shape)

	human = Human.new()
	human.build(4242, Color(0.94, 0.26, 0.2))
	add_child(human)
	human.set_shadow(true)

func _physics_process(delta: float) -> void:
	rotation.y = face_yaw

	var run := Input.is_action_pressed("handbrake")
	var forward_input := Input.get_action_strength("accelerate") - Input.get_action_strength("reverse")
	var strafe := Input.get_action_strength("steer_right") - Input.get_action_strength("steer_left")

	var speed := RUN_SPEED if run else WALK_SPEED
	if forward_input < 0.0:
		speed *= 0.6
	var direction := Vector3(strafe, 0.0, -forward_input)
	if direction.length() > 1.0:
		direction = direction.normalized()
	var wanted := global_transform.basis * direction * speed

	velocity.x = move_toward(velocity.x, wanted.x, ACCEL * delta)
	velocity.z = move_toward(velocity.z, wanted.z, ACCEL * delta)

	if is_on_floor():
		velocity.y = -1.0
	else:
		velocity.y -= GRAVITY * delta

	move_and_slide()

	if human:
		human.speed = Vector3(velocity.x, 0.0, velocity.z).length()
