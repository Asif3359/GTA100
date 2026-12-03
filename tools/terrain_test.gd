extends Node3D

const N := 40
const HALF := 100.0

func _ready() -> void:
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 9000.0
	add_child(cam)
	cam.current = true
	cam.global_position = Vector3(0, 300, 300)
	cam.look_at(Vector3(0, 0, 0), Vector3.UP)

	# variant A: exactly like wilds (mesh set before add_child)
	var a := _make(0.0)
	a.position = Vector3(-260, 0, 0)
	add_child(a)

	# variant B: mesh set after add_child
	var b := MeshInstance3D.new()
	b.material_override = _green()
	b.position = Vector3(0, 0, 0)
	add_child(b)
	b.mesh = _mesh()

	# variant C: mesh set before add_child, override added too
	var c := _make(0.0)
	c.position = Vector3(260, 0, 0)
	add_child(c)

	await get_tree().create_timer(0.5).timeout
	await _shot("res://tools/t_repro.png")
	get_tree().quit()

func _make(y: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh()
	mi.material_override = _green()
	mi.position.y = y
	return mi

func _green() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.2, 0.9, 0.3)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _mesh() -> ArrayMesh:
	var count := N + 1
	var step := (HALF * 2.0) / float(N)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	verts.resize(count * count)
	normals.resize(count * count)
	colors.resize(count * count)
	uvs.resize(count * count)
	for iz in range(count):
		var z := -HALF + float(iz) * step
		for ix in range(count):
			var x := -HALF + float(ix) * step
			var i := iz * count + ix
			verts[i] = Vector3(x, sin(x * 0.05) * 12.0 + cos(z * 0.05) * 12.0, z)
			normals[i] = Vector3.UP
			colors[i] = Color(0.8, 0.7, 0.4)
			uvs[i] = Vector2(x / 14.0, z / 14.0)
	for iz in range(N):
		for ix in range(N):
			var i00 := iz * count + ix
			var i10 := i00 + 1
			var i01 := i00 + count
			var i11 := i01 + 1
			indices.append(i00)
			indices.append(i01)
			indices.append(i10)
			indices.append(i10)
			indices.append(i01)
			indices.append(i11)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
