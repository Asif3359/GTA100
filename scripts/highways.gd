extends RefCounted
## Two-lane highways that leave the race circuit and run out into the wilds:
## one south to the beach and lighthouse, one north into the rainforest hills.
##
## The road surface samples the terrain at both edges so it sits on the land
## instead of floating or cutting through it, and carries its own collision.

const Wilds = preload("res://scripts/wilds.gd")

const HALF_WIDTH := 8.0
const SURFACE_LIFT := 0.32

# The flat city slab the highways start on.
const SLAB_LEFT := -460.0
const SLAB_RIGHT := 460.0
const SLAB_TOP := -610.0
const SLAB_BOTTOM := 370.0
const SLAB_ROAD_Y := 0.07

const SOUTH_JUNCTION := Vector2(26.0, 170.0)
const NORTH_JUNCTION := Vector2(26.0, -395.0)

static var _asphalt_tex: ImageTexture

## Centre lines only (no terrain sampling): used to keep plants off the road
## before the world is generated.
static func plan() -> Array:
	var roads: Array = []
	roads.append(_chaikin([
		Vector2(26.0, 170.0),
		Vector2(26.0, 235.0),
		Vector2(19.0, 320.0),
		Vector2(22.0, 390.0),
		Vector2(2.0, 480.0),
		Vector2(-24.0, 575.0),
		Vector2(-26.0, 690.0),
		Vector2(-2.0, 805.0),
		Vector2(28.0, 925.0),
		Vector2(36.0, 1050.0),
		Vector2(24.0, 1160.0),
		Vector2(0.0, 1240.0),
	]))
	roads.append(_chaikin([
		Vector2(26.0, -395.0),
		Vector2(26.0, -465.0),
		Vector2(20.0, -540.0),
		Vector2(-10.0, -615.0),
		Vector2(-85.0, -685.0),
		Vector2(-175.0, -750.0),
		Vector2(-265.0, -820.0),
		Vector2(-305.0, -865.0),
		Vector2(-330.0, -905.0),
		Vector2(-345.0, -945.0),
		Vector2(-350.0, -965.0),
	]))
	return roads

static func build(parent: Node3D, roads: Array) -> void:
	var root := Node3D.new()
	root.name = "Highways"
	parent.add_child(root)
	var names := ["CoastalHighway", "RainforestHighway"]
	for i in range(roads.size()):
		_build_road(root, roads[i], names[i] if i < names.size() else "Highway%d" % i)

static func _chaikin(controls: Array) -> PackedVector3Array:
	var pts: Array[Vector2] = []
	for c in controls:
		pts.append(c)
	for pass_i in range(3):
		var next: Array[Vector2] = []
		next.append(pts[0])
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			next.append(a.lerp(b, 0.25))
			next.append(a.lerp(b, 0.75))
		next.append(pts[pts.size() - 1])
		pts = next
	var out := PackedVector3Array()
	for p in pts:
		out.append(Vector3(p.x, 0.0, p.y))
	return out

static func _road_y(x: float, z: float) -> float:
	if x > SLAB_LEFT and x < SLAB_RIGHT and z > SLAB_TOP and z < SLAB_BOTTOM:
		return SLAB_ROAD_Y
	return Wilds.height_at(x, z) + SURFACE_LIFT

static func _build_road(parent: Node3D, path: PackedVector3Array, road_name: String) -> void:
	var n := path.size()
	if n < 2:
		return
	var lefts := PackedVector3Array()
	var centers := PackedVector3Array()
	var rights := PackedVector3Array()
	var normals := PackedVector3Array()
	lefts.resize(n)
	centers.resize(n)
	rights.resize(n)
	normals.resize(n)

	for i in range(n):
		var p := path[i]
		var prev := path[maxi(i - 1, 0)]
		var next := path[mini(i + 1, n - 1)]
		var dir := Vector2(next.x - prev.x, next.z - prev.z)
		if dir.length() < 0.001:
			dir = Vector2(0.0, 1.0)
		dir = dir.normalized()
		var across := Vector2(-dir.y, dir.x)
		var lp := Vector2(p.x, p.z) - across * HALF_WIDTH
		var rp := Vector2(p.x, p.z) + across * HALF_WIDTH
		lefts[i] = Vector3(lp.x, _road_y(lp.x, lp.y), lp.y)
		centers[i] = Vector3(p.x, _road_y(p.x, p.z), p.z)
		rights[i] = Vector3(rp.x, _road_y(rp.x, rp.y), rp.y)

	# Surface normals follow the local bank of the road.
	for i in range(n):
		var a := centers[maxi(i - 1, 0)]
		var b := centers[mini(i + 1, n - 1)]
		normals[i] = (b - a).cross(rights[i] - lefts[i]).normalized()

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var travelled := 0.0
	for i in range(n - 1):
		var j := i + 1
		var seg := centers[i].distance_to(centers[j])
		var v0 := travelled / 7.0
		var v1 := (travelled + seg) / 7.0
		travelled += seg
		var ni := normals[i]
		var nj := normals[j]

		# Left lane strip.
		_add_quad(st, lefts[i], centers[i], centers[j], lefts[j], ni, nj, Vector2(0.0, v0), Vector2(1.0, v0), Vector2(1.0, v1), Vector2(0.0, v1))
		# Right lane strip.
		_add_quad(st, centers[i], rights[i], rights[j], centers[j], ni, nj, Vector2(1.0, v0), Vector2(2.0, v0), Vector2(2.0, v1), Vector2(1.0, v1))

		faces.append(lefts[i])
		faces.append(centers[i])
		faces.append(centers[j])
		faces.append(lefts[i])
		faces.append(centers[j])
		faces.append(lefts[j])
		faces.append(centers[i])
		faces.append(rights[i])
		faces.append(rights[j])
		faces.append(centers[i])
		faces.append(rights[j])
		faces.append(centers[j])

	var mi := MeshInstance3D.new()
	mi.name = road_name
	mi.mesh = st.commit()
	mi.material_override = _asphalt_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

	var body := StaticBody3D.new()
	body.name = road_name + "Collision"
	var shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(faces)
	shape.shape = concave
	body.add_child(shape)
	parent.add_child(body)

	_build_skirt(parent, road_name + "Skirt", lefts, rights, normals)
	_build_lane_markings(parent, road_name + "Paint", lefts, centers, rights)
	_build_signs(parent, path, road_name)

static func _add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2) -> void:
	st.set_normal(na)
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_uv(uvb)
	st.add_vertex(b)
	st.set_normal(nb)
	st.set_uv(uvc)
	st.add_vertex(c)
	st.set_uv(uvd)
	st.add_vertex(d)

static func _build_skirt(parent: Node3D, name: String, lefts: PackedVector3Array, rights: PackedVector3Array, normals: PackedVector3Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(lefts.size() - 1):
		var j := i + 1
		_add_vertical_quad(st, lefts[i], lefts[j], normals[i], normals[j])
		_add_vertical_quad(st, rights[i], rights[j], normals[i], normals[j])
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.18, 0.18, 0.19)
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

static func _add_vertical_quad(st: SurfaceTool, top_a: Vector3, top_b: Vector3, _na: Vector3, _nb: Vector3) -> void:
	var down := Vector3(0, -0.5, 0)
	var norm := Vector3.UP
	st.set_normal(norm)
	st.add_vertex(top_a)
	st.add_vertex(top_a + down)
	st.add_vertex(top_b + down)
	st.set_normal(norm)
	st.add_vertex(top_a)
	st.add_vertex(top_b + down)
	st.add_vertex(top_b)

static func _build_lane_markings(parent: Node3D, name: String, lefts: PackedVector3Array, centers: PackedVector3Array, rights: PackedVector3Array) -> void:
	var edge_st := SurfaceTool.new()
	edge_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dash_st := SurfaceTool.new()
	dash_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lift := Vector3(0, 0.025, 0)

	for i in range(centers.size() - 1):
		var j := i + 1
		# Continuous white edge lines, just inside the asphalt.
		var ldir := (centers[i] - lefts[i]).normalized()
		var rdir := (centers[i] - rights[i]).normalized()
		var l0 := lefts[i] + ldir * 0.45 + lift
		var l1 := lefts[i] + ldir * 0.63 + lift
		var l0j := lefts[j] + ldir * 0.45 + lift
		var l1j := lefts[j] + ldir * 0.63 + lift
		var r0 := rights[i] + rdir * 0.45 + lift
		var r1 := rights[i] + rdir * 0.63 + lift
		var r0j := rights[j] + rdir * 0.45 + lift
		var r1j := rights[j] + rdir * 0.63 + lift
		_flat_quad(edge_st, l0, l0j, l1j, l1)
		_flat_quad(edge_st, r0, r1, r1j, r0j)

		# Dashed yellow centre line.
		if i % 3 == 0:
			var side := (rights[i] - centers[i]).normalized() * 0.09
			var d0 := centers[i] - side + lift
			var d1 := centers[i] + side + lift
			var d2 := centers[j] + side + lift
			var d3 := centers[j] - side + lift
			_flat_quad(dash_st, d0, d1, d2, d3)

	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.92, 0.92, 0.88)
	white.emission_enabled = true
	white.emission = Color(0.45, 0.45, 0.4)
	white.emission_energy_multiplier = 0.2
	white.roughness = 0.7
	white.cull_mode = BaseMaterial3D.CULL_DISABLED
	var yellow := StandardMaterial3D.new()
	yellow.albedo_color = Color(0.95, 0.72, 0.2)
	yellow.emission_enabled = true
	yellow.emission = Color(0.85, 0.6, 0.12)
	yellow.emission_energy_multiplier = 0.35
	yellow.roughness = 0.7
	yellow.cull_mode = BaseMaterial3D.CULL_DISABLED

	var edges := MeshInstance3D.new()
	edges.name = name + "Edges"
	edges.mesh = edge_st.commit()
	edges.material_override = white
	edges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(edges)

	var dashes := MeshInstance3D.new()
	dashes.name = name + "Dashes"
	dashes.mesh = dash_st.commit()
	dashes.material_override = yellow
	dashes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(dashes)

static func _flat_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	st.set_normal(Vector3.UP)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.set_normal(Vector3.UP)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)

static func _build_signs(parent: Node3D, path: PackedVector3Array, road_name: String) -> void:
	if path.size() < 8:
		return
	var p := path[4]
	var dir := (path[8] - path[0]).normalized()
	var across := Vector3(-dir.z, 0.0, dir.x).normalized()
	var base := Vector3(p.x, 0.0, p.z) + across * 10.5
	base.y = _road_y(base.x, base.z)

	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.28, 0.3, 0.32)
	steel.metallic = 0.6
	steel.roughness = 0.5
	var post := MeshInstance3D.new()
	var post_mesh := CylinderMesh.new()
	post_mesh.top_radius = 0.08
	post_mesh.bottom_radius = 0.11
	post_mesh.height = 3.0
	post_mesh.radial_segments = 6
	post.mesh = post_mesh
	post.material_override = steel
	post.position = base + Vector3(0, 1.5, 0)
	parent.add_child(post)

	var board_mat := StandardMaterial3D.new()
	board_mat.albedo_color = Color(0.08, 0.34, 0.22)
	board_mat.roughness = 0.65
	var board := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(3.6, 0.9, 0.1)
	board.mesh = box
	board.material_override = board_mat
	board.position = base + Vector3(0, 3.2, 0)
	parent.add_child(board)

	var label := Label3D.new()
	label.text = "COASTAL HWY" if road_name.begins_with("Coastal") else "RAINFOREST HWY"
	label.font_size = 40
	label.pixel_size = 0.012
	label.modulate = Color(0.92, 0.98, 0.94)
	label.outline_size = 10
	label.outline_modulate = Color(0, 0, 0, 0.85)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = base + Vector3(0, 3.2, 0)
	parent.add_child(label)

static func _asphalt_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.30, 0.30, 0.32)
	mat.albedo_texture = _asphalt_texture()
	mat.roughness = 0.94
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

static func _asphalt_texture() -> ImageTexture:
	if _asphalt_tex != null:
		return _asphalt_tex
	var rng := RandomNumberGenerator.new()
	rng.seed = 81573
	var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
	for y in range(128):
		for x in range(128):
			var v := rng.randf_range(0.66, 0.96)
			if rng.randf() < 0.05:
				v = 0.42
			elif rng.randf() < 0.03:
				v = 1.0
			img.set_pixel(x, y, Color(v, v, v * 1.02))
	for i in range(4):
		var px := rng.randi_range(0, 104)
		var py := rng.randi_range(0, 104)
		img.fill_rect(Rect2i(px, py, rng.randi_range(10, 24), rng.randi_range(8, 20)), Color(0.55, 0.55, 0.57))
	img.generate_mipmaps()
	_asphalt_tex = ImageTexture.create_from_image(img)
	return _asphalt_tex
