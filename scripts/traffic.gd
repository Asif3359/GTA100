extends Node3D
## Civilian traffic: a ring of cars cruising the city loop.

const TrafficCar = preload("res://scripts/traffic_car.gd")

const COLORS := [
	Color(0.84, 0.85, 0.87),
	Color(0.11, 0.12, 0.14),
	Color(0.68, 0.14, 0.13),
	Color(0.16, 0.34, 0.58),
	Color(0.24, 0.40, 0.28),
	Color(0.62, 0.60, 0.55),
	Color(0.75, 0.75, 0.72),
	Color(0.40, 0.22, 0.50),
	Color(0.90, 0.90, 0.92),
	Color(0.30, 0.31, 0.34),
	Color(0.42, 0.26, 0.18),
	Color(0.20, 0.44, 0.46),
]

func build(path: PackedVector3Array, avoid: Vector3, count := 18) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77123
	var n := path.size()
	var step := float(n) / float(count)

	for i in range(count):
		var jitter := rng.randf_range(-2.0, 2.0)
		var idx := posmod(int(round(float(i) * step + jitter)), n)
		var p := path[idx]
		# Leave the start grid free for the race.
		if p.distance_to(avoid) < 90.0:
			continue

		var car = TrafficCar.new()
		car.name = "Traffic%d" % i
		car.path = path
		car.ai_index = idx
		car.lane = 6.2 + rng.randf_range(-0.3, 0.4)
		car.cruise_speed = rng.randf_range(9.5, 14.0)
		car.car_color = COLORS[rng.randi_range(0, COLORS.size() - 1)]
		car.body_style = _pick_style(rng)
		if car.body_style == "taxi":
			car.car_color = Color(0.93, 0.72, 0.12)
		add_child(car)

		var dir := (path[(idx + 2) % n] - path[(idx - 2 + n) % n]).normalized()
		var right := dir.cross(Vector3.UP).normalized()
		car.global_position = p + right * car.lane + Vector3(0, 0.35, 0)
		car.rotation.y = atan2(-dir.x, -dir.z)

func _pick_style(rng: RandomNumberGenerator) -> String:
	var roll := rng.randf()
	if roll < 0.16:
		return "van"
	if roll < 0.28:
		return "taxi"
	return "sedan"
