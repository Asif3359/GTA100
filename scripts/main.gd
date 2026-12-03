extends Node3D
## City street race: builds the world, spawns the cars and runs the race.

const CityBuilder = preload("res://scripts/city.gd")
const RaceCar = preload("res://scripts/car.gd")
const ChaseCamera = preload("res://scripts/chase_camera.gd")
const RaceHud = preload("res://scripts/hud.gd")
const Pedestrian = preload("res://scripts/pedestrian.gd")
const Traffic = preload("res://scripts/traffic.gd")
const Boat = preload("res://scripts/boat.gd")
const Wilds = preload("res://scripts/wilds.gd")

const LAPS := 3
const GATE_RADIUS := 12.0
const COUNTDOWN_TIME := 4.0
const OWN_CAR_RANGE := 6.0
const STEAL_RANGE := 4.6
const BOAT_RANGE := 13.0
const INTERACT_RANGE := 3.2
const HINT_CAR := "W/S  drive  ·  A/D  steer  ·  MOUSE  look  ·  V  view  ·  F  get out  ·  SPACE  handbrake"
const HINT_FOOT := "W/S  move  ·  A/D  strafe  ·  MOUSE  look  ·  V  view  ·  F  car / boat  ·  E  doors & windows"
const HINT_BOAT := "W/S  throttle  ·  A/D  steer  ·  MOUSE  look  ·  V  view  ·  F  dock at shore"

const SND_BEEP = preload("res://assets/audio/countdown_beep.wav")
const SND_GO = preload("res://assets/audio/go.wav")
const SND_CHECK = preload("res://assets/audio/checkpoint.wav")
const SND_FINISH = preload("res://assets/audio/finish.wav")

var path := PackedVector3Array()
var gates: Array = []
var highways: Array = []
var cars: Array = []
var player = null
var player_info = null
var pedestrian = null
var boat = null
var on_foot := false
# The car the player is currently linked to: their race car, or a stolen
# civilian car. Gates, camera, HUD and resets all follow this node.
var active_vehicle = null
var bounds := Rect2(-2052.0, -2052.0, 4104.0, 4104.0)

var chase_camera
var hud
var ui_audio: AudioStreamPlayer

var state := "countdown"
var countdown := COUNTDOWN_TIME
var race_time := 0.0
var lap_time := 0.0
var best_lap := 0.0
var last_count := -1
var highlighted_gate := -1

func _ready() -> void:
	_setup_input()
	_setup_environment()

	var city := CityBuilder.build(self)
	path = city["path"]
	gates = city["gates"]
	highways = city["highways"]
	bounds = city["bounds"]

	_setup_ui_audio()
	_spawn_cars()
	active_vehicle = player
	_setup_traffic()
	_setup_boat()
	_setup_camera()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	hud = RaceHud.new()
	add_child(hud)
	hud.setup_minimap(path, gates, highways)
	hud.set_lap(1, LAPS)
	hud.set_position(1, cars.size())
	hud.set_time(0.0)
	hud.set_lap_time(0.0)
	hud.set_best(0.0)
	hud.set_speed(0.0)
	hud.set_hint(HINT_CAR)
	hud.set_next_gate(player_info["next_gate"], gates.size(), 0.0)
	hud.show_banner("GET READY", Color(0.7, 0.95, 1.0), 1.0)
	_update_gate_highlight()

func _process(delta: float) -> void:
	if on_foot and pedestrian and chase_camera:
		pedestrian.face_yaw = chase_camera.look_yaw

	# The world limit holds in every state, not only while racing.
	_check_bounds()

	if state == "countdown":
		countdown -= delta
		var c := int(ceil(countdown))
		if c >= 1 and c <= 3 and c != last_count:
			last_count = c
			hud.show_banner(str(c), Color(1.0, 0.88, 0.35), 1.0)
			_play_ui(SND_BEEP, -10.0)
		if countdown <= 0.0:
			state = "racing"
			race_time = 0.0
			lap_time = 0.0
			for info in cars:
				# The player's race car only starts if they are actually in it.
				info["node"].can_drive = info != player_info or (not on_foot and active_vehicle == player)
			hud.show_banner("GO!", Color(0.45, 1.0, 0.55), 1.0)
			_play_ui(SND_GO, -7.0)
		_update_hud()
	elif state == "racing":
		race_time += delta
		lap_time += delta
		_check_gates()
		_update_gate_highlight()
		_update_hud()
	else:
		_update_hud()

func _setup_input() -> void:
	_add_action("accelerate", [KEY_W, KEY_UP])
	_add_action("reverse", [KEY_S, KEY_DOWN])
	_add_action("steer_left", [KEY_A, KEY_LEFT])
	_add_action("steer_right", [KEY_D, KEY_RIGHT])
	_add_action("handbrake", [KEY_SPACE])
	_add_action("reset_car", [KEY_R])
	_add_action("enter_vehicle", [KEY_F])
	_add_action("interact", [KEY_E])
	_add_action("toggle_view", [KEY_V])
	_add_action("restart_race", [KEY_ENTER])

func _add_action(action: StringName, keys: Array) -> void:
	if InputMap.has_action(action):
		return
	InputMap.add_action(action)
	for key in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = key
		InputMap.action_add_event(action, ev)

# ---------------------------------------------------------------- world

func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.15, 0.22, 0.52)
	sky_mat.sky_horizon_color = Color(1.0, 0.55, 0.34)
	sky_mat.ground_horizon_color = Color(0.48, 0.32, 0.32)
	sky_mat.ground_bottom_color = Color(0.05, 0.05, 0.07)
	sky_mat.sun_angle_max = 22.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.64, 0.70)
	# Light enough to see the mountains and the sea, deep enough that the
	# island dissolves into haze instead of showing a hard edge.
	env.fog_density = 0.00065
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.03

	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-28, -60, 0)
	sun.light_color = Color(1.0, 0.82, 0.62)
	sun.light_energy = 1.55
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 260.0
	add_child(sun)

func _spawn_cars() -> void:
	var n := path.size()
	var grid_index := posmod(n - 2, n)
	# Six-car grid: the player lines up alone at the back with rivals ahead.
	var specs := [
		{"name": "Viper", "color": Color(0.12, 0.55, 0.95), "offset": 4.0, "back": -2, "ai": true, "speed": 28.5, "lane": 0.0},
		{"name": "Nova", "color": Color(0.95, 0.78, 0.14), "offset": -4.0, "back": -2, "ai": true, "speed": 27.0, "lane": -3.0},
		{"name": "Rex", "color": Color(0.22, 0.78, 0.38), "offset": 4.0, "back": 0, "ai": true, "speed": 25.5, "lane": 3.0},
		{"name": "Bolt", "color": Color(0.66, 0.28, 0.92), "offset": -4.0, "back": 0, "ai": true, "speed": 24.0, "lane": -5.0},
		{"name": "Ghost", "color": Color(0.82, 0.85, 0.88), "offset": 4.0, "back": 2, "ai": true, "speed": 22.5, "lane": 5.0},
		{"name": "You", "color": Color(0.94, 0.26, 0.2), "offset": 0.0, "back": 4, "ai": false, "speed": 0.0, "lane": 0.0},
	]

	for spec in specs:
		var idx := posmod(grid_index - int(spec["back"]), n)
		var pos := path[idx]
		var dir := _path_dir(idx)
		var right := dir.cross(Vector3.UP).normalized()

		var car = RaceCar.new()
		car.car_color = spec["color"]
		car.display_name = spec["name"]
		car.is_ai = spec["ai"]
		add_child(car)
		car.global_position = pos + right * float(spec["offset"]) + Vector3(0, 0.8, 0)
		car.rotation.y = atan2(-dir.x, -dir.z)
		car.velocity = Vector3.ZERO

		var info := {
			"node": car,
			"name": spec["name"],
			"lap": 1,
			"next_gate": 1,
			"finished": false,
			"place": 0,
			"finish_time": 0.0,
		}

		if car.is_ai:
			car.ai_path = path
			car.ai_index = _nearest_path_index(car.global_position)
			car.ai_speed = spec["speed"]
			car.ai_lane = spec["lane"]
		else:
			player = car
			player_info = info

		cars.append(info)

func _setup_traffic() -> void:
	var traffic = Traffic.new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.build(path, player.global_position)

func _setup_boat() -> void:
	boat = Boat.new()
	boat.name = "RiverBoat"
	add_child(boat)

func _setup_camera() -> void:
	chase_camera = ChaseCamera.new()
	chase_camera.target = player
	chase_camera.relative_yaw = true
	chase_camera.eye_local = Vector3(0, 1.18, -0.95)
	add_child(chase_camera)

func _setup_ui_audio() -> void:
	ui_audio = AudioStreamPlayer.new()
	ui_audio.volume_db = -8.0
	add_child(ui_audio)

func _play_ui(stream: AudioStream, volume_db: float) -> void:
	if ui_audio == null:
		return
	ui_audio.stream = stream
	ui_audio.volume_db = volume_db
	ui_audio.play()

# ---------------------------------------------------------------- race

func _check_gates() -> void:
	for info in cars:
		if info["finished"]:
			continue
		var car = _drive_node(info)
		if info == player_info and (on_foot or _in_boat()):
			continue
		var next_index: int = info["next_gate"]
		var gate: Dictionary = gates[next_index]
		var gate_pos: Vector3 = gate["pos"]
		if car.global_position.distance_to(gate_pos) > GATE_RADIUS:
			continue

		if next_index == 0:
			info["lap"] += 1
			info["next_gate"] = 1
			if info == player_info and not info["finished"]:
				_complete_lap(info)
			if info["lap"] > LAPS:
				_finish_car(info)
		else:
			info["next_gate"] = (next_index + 1) % gates.size()
			if info == player_info and next_index == gates.size() - 1:
				_play_ui(SND_CHECK, -14.0)

func _complete_lap(info: Dictionary) -> void:
	if best_lap <= 0.0 or lap_time < best_lap:
		best_lap = lap_time
		hud.set_best(best_lap)
	var finished_lap: int = info["lap"]
	lap_time = 0.0
	if finished_lap <= LAPS:
		hud.show_banner("LAP %d / %d" % [finished_lap, LAPS], Color(0.55, 0.9, 1.0), 1.3)
		_play_ui(SND_CHECK, -9.0)

func _finish_car(info: Dictionary) -> void:
	info["finished"] = true
	info["finish_time"] = race_time

	var place := 1
	for other in cars:
		if other != info and other["finished"]:
			place += 1
	info["place"] = place

	if info["node"] != player:
		return

	state = "finished"
	for other in cars:
		other["node"].can_drive = false
	if active_vehicle != null and active_vehicle != player:
		active_vehicle.set_driven(false)

	_play_ui(SND_FINISH, -5.0)

	hud.set_lap(LAPS, LAPS)
	hud.set_position(place, cars.size())
	hud.set_time(race_time)
	hud.set_best(best_lap)
	var message := "FINISHED\n%s\n%s\n\nPress ENTER to race again" % [
		_place_label(place),
		RaceHud.format_time(race_time),
	]
	hud.show_banner(message, Color(1.0, 1.0, 1.0), 999.0)

func _place_label(place: int) -> String:
	match place:
		1:
			return "1st place"
		2:
			return "2nd place"
		3:
			return "3rd place"
		_:
			return "%dth place" % place

func _check_bounds() -> void:
	var actor = pedestrian if on_foot else active_vehicle
	if actor == null:
		return
	var pos: Vector3 = actor.global_position
	# Falling into the river or the sea, or driving beyond the island.
	if pos.y < -3.0 or not bounds.has_point(Vector2(pos.x, pos.z)):
		if on_foot:
			_return_walker()
		elif _in_boat():
			boat.reset_to_mooring()
			boat.set_driven(true)
			_set_driving_camera(boat, 10.5, 4.3, Vector3(0, 1.4, -1.2))
			if hud:
				hud.show_banner("BOAT RETURNED TO THE RIVER", Color(0.7, 0.92, 1.0), 1.4)
		else:
			_respawn_vehicle()

func _race_score(info: Dictionary) -> float:
	if info["finished"]:
		return 1000000.0 - float(info["place"]) * 1000.0
	var passed := (int(info["lap"]) - 1) * gates.size() + posmod(int(info["next_gate"]) - 1, gates.size())
	var gate_pos: Vector3 = gates[info["next_gate"]]["pos"]
	var dist: float = _drive_node(info).global_position.distance_to(gate_pos)
	return float(passed) * 1000.0 - clampf(dist, 0.0, 1000.0)

# The node racing for a given entry: the player's stolen car while they drive
# one, otherwise the entry's own car.
func _drive_node(info: Dictionary):
	if info == player_info and not on_foot and active_vehicle != null and not _in_boat():
		return active_vehicle
	return info["node"]

func _player_position() -> int:
	if player_info == null:
		return 1
	var my_score := _race_score(player_info)
	var place := 1
	for info in cars:
		if info == player_info:
			continue
		if _race_score(info) > my_score:
			place += 1
	return place

func _update_hud() -> void:
	if player == null or hud == null:
		return
	hud.set_lap(mini(int(player_info["lap"]), LAPS), LAPS)
	hud.set_position(_player_position(), cars.size())
	hud.set_time(race_time)
	hud.set_lap_time(lap_time)
	hud.set_best(best_lap)
	var actor = pedestrian if on_foot else active_vehicle
	if actor == null:
		return
	hud.set_speed(actor.velocity.length() * 3.6)
	hud.update_minimap(actor.global_position, actor.rotation.y)
	if on_foot:
		_update_tracker()
	else:
		var next_index: int = player_info["next_gate"]
		var gate_pos: Vector3 = gates[next_index]["pos"]
		hud.set_next_gate(next_index, gates.size(), actor.global_position.distance_to(gate_pos))

func _update_tracker() -> void:
	if pedestrian == null or player == null:
		return
	var use = _nearest_interactable()
	if use != null:
		var gap: float = pedestrian.global_position.distance_to(use.global_position)
		hud.set_tracker("%s  ·  %d m  ·  E" % [String(use.get_prompt()), int(round(gap))])
		return
	var target = _nearest_enterable_vehicle()
	if target == null:
		var gap: float = pedestrian.global_position.distance_to(player.global_position)
		hud.set_tracker("YOUR CAR PARKED  ·  %d m  ·  F to drive" % int(round(gap)))
		return
	var gap: float = pedestrian.global_position.distance_to(target.global_position)
	if target == player:
		hud.set_tracker("YOUR CAR PARKED  ·  %d m  ·  F to drive" % int(round(gap)))
	elif target == boat:
		hud.set_tracker("RIVER BOAT MOORED  ·  %d m  ·  F to board" % int(round(gap)))
	else:
		hud.set_tracker("STEAL THE %s  ·  %d m  ·  F" % [_traffic_label(target), int(round(gap))])

func _nearest_enterable_vehicle():
	if pedestrian == null:
		return null
	var best = null
	var best_d := OWN_CAR_RANGE
	if player != null:
		var d: float = pedestrian.global_position.distance_to(player.global_position)
		if d <= best_d:
			best = player
			best_d = d
	for car in get_tree().get_nodes_in_group("traffic_cars"):
		var d: float = pedestrian.global_position.distance_to(car.global_position)
		if d <= STEAL_RANGE and d < best_d:
			best = car
			best_d = d
	if boat != null:
		var d: float = pedestrian.global_position.distance_to(boat.global_position)
		if d <= BOAT_RANGE and (best == null or d < best_d):
			best = boat
			best_d = d
	return best

func _traffic_label(car) -> String:
	if car == boat:
		return "BOAT"
	match car.body_style:
		"taxi":
			return "TAXI"
		"van":
			return "VAN"
		_:
			return "CAR"

func _update_gate_highlight() -> void:
	if player_info == null:
		return
	var next_index: int = player_info["next_gate"]
	if next_index == highlighted_gate:
		return
	highlighted_gate = next_index
	for i in range(gates.size()):
		var mat: StandardMaterial3D = gates[i]["material"]
		if i == next_index:
			mat.albedo_color = Color(1.0, 0.8, 0.2)
			mat.emission = Color(1.0, 0.72, 0.1)
			mat.emission_energy_multiplier = 1.8
		else:
			var base: Color = gates[i]["color"]
			mat.albedo_color = base
			mat.emission = base
			mat.emission_energy_multiplier = 0.65

# ---------------------------------------------------------------- helpers

func _path_dir(idx: int) -> Vector3:
	var n := path.size()
	return (path[(idx + 3) % n] - path[(idx - 3 + n) % n]).normalized()

func _nearest_path_index(pos: Vector3) -> int:
	var best := 0
	var best_dist := INF
	for i in range(path.size()):
		var d := pos.distance_squared_to(path[i])
		if d < best_dist:
			best_dist = d
			best = i
	return best

func _respawn_vehicle() -> void:
	var car = active_vehicle
	if car == null or _in_boat():
		return
	var idx := _nearest_path_index(car.global_position)
	var dir := _path_dir(idx)
	car.global_position = path[idx] + Vector3(0, 0.7, 0)
	car.rotation.y = atan2(-dir.x, -dir.z)
	car.velocity = Vector3.ZERO
	car.ai_index = idx
	if hud:
		hud.show_banner("RESET", Color(0.8, 0.9, 1.0), 0.8)

func _return_walker() -> void:
	if pedestrian == null:
		return
	var idx := _nearest_path_index(pedestrian.global_position)
	var dir := _path_dir(idx)
	pedestrian.global_position = path[idx] + Vector3(0, 0.6, 0)
	pedestrian.rotation.y = atan2(-dir.x, -dir.z)
	pedestrian.velocity = Vector3.ZERO

# ---------------------------------------------------------------- on foot

func _toggle_vehicle() -> void:
	if player == null or hud == null:
		return
	if on_foot:
		if pedestrian == null:
			return
		var target = _nearest_enterable_vehicle()
		if target == null:
			hud.show_banner("GET CLOSER TO A CAR OR BOAT", Color(1.0, 0.72, 0.4), 1.1)
			return
		if target == boat:
			_board_boat()
		elif target == player:
			_enter_car()
		else:
			_steal_car(target)
	else:
		if state == "finished":
			return
		if _in_boat():
			if active_vehicle.velocity.length() > 11.0:
				hud.show_banner("SLOW DOWN TO DOCK", Color(1.0, 0.72, 0.4), 1.1)
				return
			_leave_boat()
			return
		var speed: float = active_vehicle.velocity.length() if active_vehicle else 0.0
		if speed > 13.0:
			hud.show_banner("SLOW DOWN TO GET OUT", Color(1.0, 0.72, 0.4), 1.1)
			return
		_exit_vehicle()

func _exit_vehicle() -> void:
	var car = active_vehicle
	if car == null:
		return
	if _in_boat():
		_leave_boat()
		return
	on_foot = true
	var side: Vector3 = -car.global_transform.basis.x.normalized()
	if car == player:
		player.can_drive = false
		player.velocity = Vector3.ZERO
	else:
		car.set_driven(false)
	active_vehicle = null
	_place_pedestrian(car.global_position + side * 2.6 + Vector3(0, 0.4, 0), car.rotation.y + PI * 0.5)
	hud.set_hint(HINT_FOOT)
	hud.set_speed(0.0)
	if car == player:
		hud.show_banner("ON FOOT  ·  F to get back in", Color(0.72, 0.95, 1.0), 1.4)
	else:
		hud.show_banner("ON FOOT  ·  F to steal another", Color(0.72, 0.95, 1.0), 1.4)

func _place_pedestrian(pos: Vector3, yaw: float) -> void:
	if pedestrian == null:
		pedestrian = Pedestrian.new()
		add_child(pedestrian)
	pedestrian.visible = true
	pedestrian.set_physics_process(true)
	pedestrian.collision_layer = 4
	pedestrian.global_position = pos
	pedestrian.rotation.y = yaw
	pedestrian.velocity = Vector3.ZERO
	pedestrian.face_yaw = yaw
	chase_camera.target = pedestrian
	chase_camera.distance = 4.6
	chase_camera.height = 2.3
	chase_camera.relative_yaw = false
	chase_camera.eye_local = Vector3(0, 1.6, -0.06)
	chase_camera.look_yaw = yaw
	chase_camera.look_pitch = 0.0
	chase_camera.snap()
	pedestrian.human.visible = not chase_camera.first_person

# ---------------------------------------------------------------- boat

func _in_boat() -> bool:
	return boat != null and not on_foot and active_vehicle == boat

func _board_boat() -> void:
	if boat == null:
		return
	on_foot = false
	active_vehicle = boat
	player.can_drive = false
	_hide_pedestrian()
	boat.set_driven(true)
	_set_driving_camera(boat, 10.5, 4.3, Vector3(0, 1.4, -1.2))
	hud.set_hint(HINT_BOAT)
	hud.show_banner("RIVER RUNNER  ·  F to dock at shore", Color(0.7, 0.95, 1.0), 1.4)

func _leave_boat() -> void:
	if boat == null:
		return
	var shore = _find_shore()
	if shore == null:
		hud.show_banner("MOVE CLOSER TO SHORE TO DOCK", Color(1.0, 0.78, 0.42), 1.3)
		return
	on_foot = true
	boat.set_driven(false)
	active_vehicle = null
	_place_pedestrian(shore, boat.rotation.y)
	hud.set_hint(HINT_FOOT)
	hud.set_speed(0.0)
	hud.show_banner("ASHORE  ·  F to board the boat again", Color(0.72, 0.95, 1.0), 1.4)

func _find_shore() -> Variant:
	if boat == null:
		return null
	var p: Vector3 = boat.global_position
	var best = null
	var best_d := 66.0
	for i in range(36):
		var ang := TAU * float(i) / 36.0
		for r in [4.0, 8.0, 13.0, 20.0, 30.0, 42.0, 55.0, 66.0]:
			var x: float = p.x + cos(ang) * float(r)
			var z: float = p.z + sin(ang) * float(r)
			var h: float = Wilds.height_at(x, z)
			if h > Wilds.OCEAN_Y + 0.45:
				if r < best_d:
					best = Vector3(x, h + 0.55, z)
					best_d = r
				break
	return best

func _nearest_interactable():
	if pedestrian == null:
		return null
	var best = null
	var best_d := INTERACT_RANGE
	for node in get_tree().get_nodes_in_group("interactables"):
		if not node is Node3D:
			continue
		var d: float = pedestrian.global_position.distance_to(node.global_position)
		if d < best_d:
			best = node
			best_d = d
	return best

func _interact() -> void:
	var target = _nearest_interactable()
	if target == null:
		if hud:
			hud.show_banner("NOTHING TO OPEN HERE", Color(0.8, 0.85, 0.9), 1.0)
		return
	target.interact()
	if hud:
		hud.show_banner(String(target.get_prompt()), Color(0.7, 0.95, 1.0), 0.9)

func _enter_car() -> void:
	on_foot = false
	active_vehicle = player
	_hide_pedestrian()
	player.can_drive = state == "racing"
	_set_driving_camera(player, 7.4, 3.2, Vector3(0, 1.18, -0.95))
	hud.set_hint(HINT_CAR)
	hud.show_banner("BACK IN THE CAR", Color(0.7, 1.0, 0.78), 0.9)

func _steal_car(car) -> void:
	on_foot = false
	active_vehicle = car
	player.can_drive = false
	_hide_pedestrian()
	car.set_driven(true)
	_set_driving_camera(car, 7.0, 3.0, Vector3(0, 1.25, -0.9))
	hud.set_hint(HINT_CAR)
	hud.show_banner("STOLEN %s  ·  F to get out" % _traffic_label(car), Color(1.0, 0.84, 0.42), 1.3)

func _hide_pedestrian() -> void:
	if pedestrian == null:
		return
	pedestrian.visible = false
	pedestrian.velocity = Vector3.ZERO
	# Park the hidden body: no input, no collision with traffic.
	pedestrian.set_physics_process(false)
	pedestrian.collision_layer = 0

func _set_driving_camera(car, dist: float, cam_height: float, eye: Vector3) -> void:
	chase_camera.target = car
	chase_camera.distance = dist
	chase_camera.height = cam_height
	chase_camera.relative_yaw = true
	chase_camera.eye_local = eye
	chase_camera.look_yaw = wrapf(chase_camera.look_yaw - car.rotation.y, -PI, PI)
	chase_camera.look_pitch = 0.0
	chase_camera.snap()
	if pedestrian:
		pedestrian.human.visible = true

func _toggle_view() -> void:
	if chase_camera == null:
		return
	chase_camera.first_person = not chase_camera.first_person
	chase_camera.snap()
	if pedestrian:
		pedestrian.human.visible = not (on_foot and chase_camera.first_person)
	if hud:
		hud.show_banner("FIRST PERSON" if chase_camera.first_person else "THIRD PERSON", Color(0.72, 0.92, 1.0), 0.8)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if chase_camera:
			chase_camera.add_look(event.relative.x, event.relative.y)
		return
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		return
	if event.is_action_pressed("toggle_view"):
		_toggle_view()
	elif event.is_action_pressed("enter_vehicle"):
		_toggle_vehicle()
	elif event.is_action_pressed("interact"):
		if on_foot:
			_interact()
	elif event.is_action_pressed("reset_car"):
		if _in_boat():
			boat.reset_to_mooring()
			boat.set_driven(true)
			_set_driving_camera(boat, 10.5, 4.3, Vector3(0, 1.4, -1.2))
			if hud:
				hud.show_banner("BOAT RESET", Color(0.8, 0.9, 1.0), 0.9)
		elif not on_foot:
			_respawn_vehicle()
	elif event.is_action_pressed("restart_race") and state == "finished":
		get_tree().reload_current_scene()
