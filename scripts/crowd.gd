extends Node3D
## Decorative city life: pedestrians strolling the pavements and farmers in the fields.

const Human = preload("res://scripts/human.gd")

const FARM_AREA := Rect2(160.0, -545.0, 230.0, 185.0)

var walkers: Array = []

func build(path: PackedVector3Array, rng: RandomNumberGenerator) -> void:
	var n := path.size()

	for i in range(30):
		var h := Human.new()
		h.build(rng.randi())
		add_child(h)
		var walker := {
			"node": h,
			"path": path,
			"idx": rng.randi_range(0, n - 1),
			"dir": 1 if rng.randf() < 0.5 else -1,
			"lane": rng.randf_range(11.1, 12.5) * (1.0 if rng.randf() < 0.5 else -1.0),
			"speed": rng.randf_range(1.0, 1.7),
			"field": Rect2(),
			"target": Vector3.ZERO,
		}
		_place_on_sidewalk(walker)
		walkers.append(walker)

	# Farm hands wandering the plots.
	for i in range(6):
		var h := Human.new()
		h.build(rng.randi())
		add_child(h)
		var field_walker := {
			"node": h,
			"path": path,
			"idx": 0,
			"dir": 1,
			"lane": 0.0,
			"speed": rng.randf_range(0.8, 1.3),
			"field": FARM_AREA,
			"target": Vector3.ZERO,
		}
		h.position = _field_point(field_walker["field"], rng)
		h.rotation.y = rng.randf_range(0.0, TAU)
		field_walker["target"] = _field_point(field_walker["field"], rng)
		walkers.append(field_walker)

func _place_on_sidewalk(walker: Dictionary) -> void:
	var path: PackedVector3Array = walker["path"]
	var n := path.size()
	var idx: int = walker["idx"]
	var dir: int = walker["dir"]
	var p := path[idx]
	var q := path[(idx + dir + n) % n]
	var d := (q - p).normalized()
	var right := d.cross(Vector3.UP).normalized()
	walker["node"].position = p + right * float(walker["lane"]) + Vector3(0, 0.24, 0)
	walker["node"].rotation.y = atan2(-d.x, -d.z)

func _field_point(area: Rect2, rng: RandomNumberGenerator) -> Vector3:
	return Vector3(
		area.position.x + rng.randf() * area.size.x,
		0.22,
		area.position.y + rng.randf() * area.size.y
	)

func _process(delta: float) -> void:
	for walker in walkers:
		var node: Node3D = walker["node"]
		var field: Rect2 = walker["field"]
		var target: Vector3
		if field.size.x > 0.0:
			target = walker["target"]
			if node.global_position.distance_to(target) < 0.9:
				var rng := RandomNumberGenerator.new()
				rng.seed = int(Time.get_ticks_usec()) + node.get_instance_id()
				target = _field_point(field, rng)
				walker["target"] = target
		else:
			var path: PackedVector3Array = walker["path"]
			var n := path.size()
			var idx: int = walker["idx"]
			var dir: int = walker["dir"]
			var p := path[idx]
			var q := path[(idx + dir + n) % n]
			var d := (q - p).normalized()
			var right := d.cross(Vector3.UP).normalized()
			target = q + right * float(walker["lane"]) + Vector3(0, 0.24, 0)
			if node.global_position.distance_to(target) < 1.4:
				walker["idx"] = (idx + dir + n) % n

		_move(node, target, float(walker["speed"]), delta)

func _move(node: Node3D, target: Vector3, speed: float, delta: float) -> void:
	var to := target - node.global_position
	to.y = 0.0
	if to.length() > 0.05:
		node.global_position += to.normalized() * speed * delta
		var yaw := atan2(-to.x, -to.z)
		node.rotation.y = lerp_angle(node.rotation.y, yaw, clampf(6.0 * delta, 0.0, 1.0))
	node.speed = speed
