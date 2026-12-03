extends Node3D
## A hinged wooden door that swings open when the player interacts.

@export var open_angle := -1.45
@export var closed_prompt := "OPEN DOOR"
@export var open_prompt := "CLOSE DOOR"
@export var speed := 3.6

var is_open := false
var _closed_yaw := 0.0
var _t := 0.0

func _ready() -> void:
	_closed_yaw = rotation.y
	add_to_group("interactables")

func get_prompt() -> String:
	return open_prompt if is_open else closed_prompt

func interact() -> void:
	is_open = not is_open

func _process(delta: float) -> void:
	_t = move_toward(_t, 1.0 if is_open else 0.0, speed * delta)
	var eased := _t * _t * (3.0 - 2.0 * _t)
	rotation.y = _closed_yaw + open_angle * eased
