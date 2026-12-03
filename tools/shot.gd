extends Node3D

var sun: DirectionalLight3D

func _ready() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(1.5).timeout
	var Wilds = load("res://scripts/wilds.gd")
	var h: float = Wilds.height_at(700, 900)
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 9000.0
	add_child(cam)
	cam.current = true
	cam.global_position = Vector3(700, h + 30, 900)
	cam.look_at(Vector3(700, h, 890), Vector3.UP)

	for c in main.get_children():
		if c is DirectionalLight3D:
			sun = c
	print("sun visible=", sun.visible, " energy=", sun.light_energy, " dir=", -sun.global_transform.basis.z, " inside=", sun.is_inside_tree())

	var m := StandardMaterial3D.new()
	m.albedo_color = Color.WHITE
	m.roughness = 1.0
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(30, 1, 30)
	box.mesh = bm
	box.material_override = m
	box.position = Vector3(700, h + 0.6, 890)
	add_child(box)

	await _shot("res://tools/qa_sun_on.png")
	sun.visible = false
	await _shot("res://tools/qb_sun_off.png")
	sun.visible = true
	sun.rotation_degrees = Vector3(-70, -60, 0)
	await _shot("res://tools/qc_sun_steep.png")
	print("steep dir=", -sun.global_transform.basis.z)
	get_tree().quit()

func _shot(name: String) -> void:
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(name)
	print(name, " box=", img.get_pixel(400, 600), " mid=", img.get_pixel(200, 600))
