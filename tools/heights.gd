extends SceneTree

func _init() -> void:
	var Wilds = load("res://scripts/wilds.gd")
	for p in [Vector2(-900, 900), Vector2(-1600, 900), Vector2(700, 900), Vector2(-2040, 600), Vector2(-1200, 0), Vector2(-800, 0), Vector2(0, 900), Vector2(900, -900)]:
		print(p, " h=", Wilds.height_at(p.x, p.y))
	quit()
