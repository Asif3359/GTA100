extends Node3D
## A glass door or window that slides open when the player interacts.

@export var slide_offset := Vector3(1.6, 0.0, 0.0)
@export var closed_prompt := "SLIDE THE GLASS DOOR"
@export var open_prompt := "CLOSE THE GLASS DOOR"
@export var speed := 3.2

var is_open := false
var _closed_pos := Vector3.ZERO
var _t := 0.0

func _ready() -> void:
	_closed_pos = position
	add_to_group("interactables")

func get_prompt() -> String:
	return open_prompt if is_open else closed_prompt

func interact() -> void:
	is_open = not is_open

func _process(delta: float) -> void:
	_t = move_toward(_t, 1.0 if is_open else 0.0, speed * delta)
	position = _closed_pos + slide_offset * _t
