extends RefCounted
## Builds the city, the street circuit, the river crossings and the countryside.

const PATH_STEP := 5.0
const GATE_COUNT := 16

const RIVER_NEAR := -280.0
const RIVER_FAR := -340.0
const BRIDGE_X := [110.0, -135.0]
const BRIDGE_HALF := 19.0

const SOUTH_JUNCTION := Vector2(26.0, 170.0)
const NORTH_JUNCTION := Vector2(26.0, -395.0)

const HOSPITAL_RECT := Rect2(-330.0, -40.0, 150.0, 170.0)
const FARM_RECT := Rect2(140.0, -560.0, 285.0, 220.0)
const FOREST_RECT := Rect2(-400.0, -560.0, 380.0, 210.0)

const Crowd = preload("res://scripts/crowd.gd")
const Wilds = preload("res://scripts/wilds.gd")
const Highways = preload("res://scripts/highways.gd")
const Interiors = preload("res://scripts/interiors.gd")

const SIGN_TEXTS := ["CAFE", "HOTEL", "MARKET", "BANK", "PIZZA", "RAMEN", "DELI", "CLUB"]

static var _facades: Array = []
static var _concrete_mat: StandardMaterial3D
static var _storefront_mats: Array = []
static var _sidewalk_mat: StandardMaterial3D
static var _curb_mat: StandardMaterial3D
static var _line_mat: StandardMaterial3D
static var _leaf_mats: Array = []
static var _blossom_mats: Array = []

static func build(parent: Node3D) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261202
	var path := _make_path()
	var highways := Highways.plan()
	Wilds.build(parent, highways)
	_make_ground(parent, rng)
	_make_river(parent)
	_make_bridges(parent)
	_make_road(parent, path, rng)
	_make_walkways(parent, path)
	_make_blocks(parent, rng, path)
	_make_frontage(parent, rng, path)
	_make_corner_parks(parent, rng)
	_make_hospital(parent, rng)
	_make_farm(parent, rng)
	_make_forest(parent, rng, path)
	Highways.build(parent, highways)
	Interiors.build(parent)
	var gates := _make_gates(parent, path)
	_make_props(parent, path, rng)
	_make_crowd(parent, path, rng)
	return {"path": path, "gates": gates, "bounds": Wilds.map_bounds(), "highways": highways}

# ---------------------------------------------------------------- ground

static func _make_ground(parent: Node3D, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.name = "Ground"
	parent.add_child(root)

	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color(0.32, 0.32, 0.34)
	asphalt.albedo_texture = _make_asphalt_texture(rng)
	asphalt.uv1_scale = Vector3(300, 300, 1)
	asphalt.roughness = 0.94
	asphalt.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(1.0, 1.0, 1.0)
	grass.albedo_texture = _make_grass_texture()
	grass.uv1_scale = Vector3(110, 110, 1)
	grass.roughness = 1.0
	grass.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	# City side (south of the river) and the northern countryside.
	_ground_slab(root, Vector3(0, -1.0, 45.0), Vector3(920, 2, 650), asphalt)
	_ground_slab(root, Vector3(0, -1.0, -475.0), Vector3(920, 2, 270), grass)

static func _ground_slab(parent: Node3D, center: Vector3, size: Vector3, material: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x, size.y, size.z)
	mi.mesh = mesh
	mi.material_override = material
	mi.position = center
	parent.add_child(mi)

	var body := StaticBody3D.new()
	body.position = center
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)

static func _make_asphalt_texture(_rng: RandomNumberGenerator) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
	for y in range(128):
		for x in range(128):
			var v := rng.randf_range(0.64, 0.95)
			if rng.randf() < 0.05:
				v = 0.42
			elif rng.randf() < 0.03:
				v = 1.0
			img.set_pixel(x, y, Color(v, v, v * 1.02))
	# Tar patches and worn seams.
	for i in range(4):
		var px := rng.randi_range(0, 104)
		var py := rng.randi_range(0, 104)
		img.fill_rect(Rect2i(px, py, rng.randi_range(10, 24), rng.randi_range(8, 20)), Color(0.55, 0.55, 0.57))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_paving_texture() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 24601
	var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
	img.fill(Color(0.33, 0.33, 0.34))
	for ty in range(4):
		for tx in range(4):
			var shade := rng.randf_range(0.84, 1.04)
			var col := Color(0.54 * shade, 0.54 * shade, 0.555 * shade)
			img.fill_rect(Rect2i(tx * 32 + 2, ty * 32 + 2, 28, 28), col)
			for i in range(26):
				var px := tx * 32 + rng.randi_range(3, 29)
				var py := ty * 32 + rng.randi_range(3, 29)
				var d := rng.randf_range(0.9, 1.06)
				img.set_pixel(px, py, Color(col.r * d, col.g * d, col.b * d))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_concrete_texture() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
	for y in range(128):
		for x in range(128):
			var v := rng.randf_range(0.86, 1.0) * (0.94 + 0.06 * sin(float(x) * 0.18))
			img.set_pixel(x, y, Color(0.56 * v, 0.56 * v, 0.57 * v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_grass_texture() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
	for y in range(128):
		for x in range(128):
			var g := rng.randf_range(0.72, 1.08)
			img.set_pixel(x, y, Color(0.20 * g, 0.34 * g, 0.15 * g))
	for i in range(1500):
		var x := rng.randi_range(0, 127)
		var y := rng.randi_range(0, 127)
		img.set_pixel(x, y, Color(0.31, 0.46, 0.19) if rng.randf() < 0.5 else Color(0.11, 0.21, 0.09))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_roof_texture() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31415
	var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
	img.fill(Color(0.27, 0.27, 0.28))
	for i in range(2600):
		var x := rng.randi_range(0, 127)
		var y := rng.randi_range(0, 127)
		var v := rng.randf_range(0.15, 0.42)
		img.set_pixel(x, y, Color(v, v, v * 1.03))
	for y in range(0, 128, 32):
		img.fill_rect(Rect2i(0, y, 128, 2), Color(0.17, 0.17, 0.18))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

static func _make_stripe_texture(a: Color, b: Color) -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(a)
	for y in range(0, 64, 8):
		img.fill_rect(Rect2i(0, y, 64, 4), b)
	return ImageTexture.create_from_image(img)

# ---------------------------------------------------------------- river

static func _make_river(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "River"
	parent.add_child(root)

	# The open sea continues up the river channel, so there is no separate
	# river surface to end abruptly at the edge of the city.

	# Concrete quays, with gaps where the bridges land.
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.52, 0.52, 0.53)
	stone.roughness = 0.9
	var segments := [[-460.0, -159.0], [-111.0, 86.0], [134.0, 460.0]]
	for seg in segments:
		var width: float = float(seg[1]) - float(seg[0])
		var cx: float = (float(seg[0]) + float(seg[1])) * 0.5
		for z in [RIVER_NEAR, RIVER_FAR]:
			var wall := MeshInstance3D.new()
			var mesh := BoxMesh.new()
			# Deep enough to reach below the sea surface that now fills the river.
			mesh.size = Vector3(width, 4.6, 1.6)
			wall.mesh = mesh
			wall.material_override = stone
			wall.position = Vector3(cx, -1.8, z)
			root.add_child(wall)

			var body := StaticBody3D.new()
			body.position = wall.position
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = mesh.size
			shape.shape = box
			body.add_child(shape)
			root.add_child(body)

static func _make_bridges(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Bridges"
	parent.add_child(root)

	var asphalt := StandardMaterial3D.new()
	asphalt.albedo_color = Color(0.24, 0.24, 0.26)
	asphalt.roughness = 0.9
	var rail := StandardMaterial3D.new()
	rail.albedo_color = Color(0.75, 0.76, 0.78)
	rail.metallic = 0.5
	rail.roughness = 0.4
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.45, 0.45, 0.47)
	concrete.roughness = 0.95

	for bx in BRIDGE_X:
		var x := float(bx)
		# Deck visuals only: the collision comes from one long support slab below.
		# A thin deck leaves real clearance under the bridge for boats, while
		# the invisible support slab below still carries the cars.
		var deck := MeshInstance3D.new()
		var deck_mesh := BoxMesh.new()
		deck_mesh.size = Vector3(BRIDGE_HALF * 2.0, 0.35, 78.0)
		deck.mesh = deck_mesh
		deck.material_override = asphalt
		deck.position = Vector3(x, -0.175, -310.0)
		root.add_child(deck)

		# A long invisible deck under the road, so anything that leaves the road
		# surface on the bridge still lands on the bridge and not in the river.
		var support := StaticBody3D.new()
		support.position = Vector3(x, -1.0, -310.0)
		var support_shape := CollisionShape3D.new()
		var support_box := BoxShape3D.new()
		support_box.size = Vector3(BRIDGE_HALF * 2.0, 2.0, 120.0)
		support_shape.shape = support_box
		support.add_child(support_shape)
		root.add_child(support)

		for side in [-1.0, 1.0]:
			_add_solid(root, Vector3(0.5, 1.1, 78.0), Vector3(x + float(side) * (BRIDGE_HALF - 0.4), 0.55, -310.0), rail)
		for pz in [-292.0, -328.0]:
			_add_solid(root, Vector3(BRIDGE_HALF * 1.8, 4.5, 4.0), Vector3(x, -2.6, pz), concrete)
		# Lamp standards at each end of the deck.
		for lz in [-274.0, -346.0]:
			_add_solid(root, Vector3(0.4, 5.0, 0.4), Vector3(x - BRIDGE_HALF + 1.6, 2.5, lz), rail)

# ---------------------------------------------------------------- road surface

# A thin asphalt ribbon follows the whole circuit so the road reads as road even
# where it crosses the grass countryside and the bridge decks.
static func _make_road(parent: Node3D, path: PackedVector3Array, rng: RandomNumberGenerator) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	var n := path.size()
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var prev_v := 0.0
	var traveled := 0.0

	for i in range(n + 1):
		var idx := i % n
		var p := path[idx]
		var right := _path_dir_at(path, idx).cross(Vector3.UP).normalized()
		var y := 0.025
		var l := p - right * 10.2 + Vector3(0, y, 0)
		var r := p + right * 10.2 + Vector3(0, y, 0)
		var v := traveled / 7.0
		if i > 0:
			faces.append(prev_l)
			faces.append(prev_r)
			faces.append(r)
			faces.append(prev_l)
			faces.append(r)
			faces.append(l)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0, prev_v))
			st.add_vertex(prev_l)
			st.set_uv(Vector2(3, prev_v))
			st.add_vertex(prev_r)
			st.set_uv(Vector2(3, v))
			st.add_vertex(r)
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0, prev_v))
			st.add_vertex(prev_l)
			st.set_uv(Vector2(3, v))
			st.add_vertex(r)
			st.set_uv(Vector2(0, v))
			st.add_vertex(l)
		prev_l = l
		prev_r = r
		prev_v = v
		traveled += p.distance_to(path[(idx + 1) % n])

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.30, 0.30, 0.32)
	mat.albedo_texture = _make_asphalt_texture(rng)
	mat.roughness = 0.94
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = "RoadSurface"
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

	# One continuous collision sheet for the whole loop, sitting just above the
	# ground and bridge decks. Without it, cars catch on the vertical edge where
	# two coplanar static slabs meet, and the whole road is full of those seams.
	var body := StaticBody3D.new()
	body.name = "RoadCollision"
	var shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(faces)
	shape.shape = concave
	body.add_child(shape)
	parent.add_child(body)

# ---------------------------------------------------------------- walkways

static func _make_walkways(parent: Node3D, path: PackedVector3Array) -> void:
	var root := Node3D.new()
	root.name = "Walkways"
	parent.add_child(root)

	var top_st := SurfaceTool.new()
	top_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var curb_st := SurfaceTool.new()
	curb_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var line_st := SurfaceTool.new()
	line_st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var n := path.size()
	for side in [-1.0, 1.0]:
		var dist := 0.0
		for i in range(n):
			var j := (i + 1) % n
			var p1 := path[i]
			var p2 := path[j]
			var r1 := _path_dir_at(path, i).cross(Vector3.UP).normalized() * float(side)
			var r2 := _path_dir_at(path, j).cross(Vector3.UP).normalized() * float(side)

			var seg := p1.distance_to(p2)
			var v0 := dist / 2.4
			var v1 := (dist + seg) / 2.4
			var cv0 := dist / 0.7
			var cv1 := (dist + seg) / 0.7
			dist += seg

			# Leave a gap in the pavement where a highway branches off.
			if side > 0.0 and _junction_gap(p1.x, p1.z):
				continue

			var inner1 := p1 + r1 * 10.2
			var inner2 := p2 + r2 * 10.2
			var outer1 := p1 + r1 * 16.0
			var outer2 := p2 + r2 * 16.0
			_st_quad_uv(
				top_st,
				inner1 + Vector3.UP * 0.22, outer1 + Vector3.UP * 0.22,
				outer2 + Vector3.UP * 0.22, inner2 + Vector3.UP * 0.22,
				Vector3.UP,
				Vector2(0.0, v0), Vector2(2.42, v0), Vector2(2.42, v1), Vector2(0.0, v1)
			)
			_st_quad_uv(
				curb_st,
				inner1, inner1 + Vector3.UP * 0.22,
				inner2 + Vector3.UP * 0.22, inner2,
				-r1,
				Vector2(0.0, cv0), Vector2(0.32, cv0), Vector2(0.32, cv1), Vector2(0.0, cv1)
			)
			var line1 := p1 + r1 * 9.35 + Vector3.UP * 0.06
			var line2 := p2 + r2 * 9.35 + Vector3.UP * 0.06
			var line3 := p2 + r2 * 9.58 + Vector3.UP * 0.06
			var line4 := p1 + r1 * 9.58 + Vector3.UP * 0.06
			_st_quad(line_st, line1, line2, line3, line4, Vector3.UP)

	_add_strip(root, top_st, "SidewalkTop", _get_sidewalk_mat())
	_add_strip(root, curb_st, "Curb", _get_curb_mat())
	_add_strip(root, line_st, "EdgeLines", _get_line_mat())

static func _add_strip(parent: Node3D, st: SurfaceTool, name: String, material: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = st.commit()
	mi.material_override = material
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

static func _st_quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2) -> void:
	st.set_normal(normal)
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_uv(uvb)
	st.add_vertex(b)
	st.set_uv(uvc)
	st.add_vertex(c)
	st.set_normal(normal)
	st.set_uv(uva)
	st.add_vertex(a)
	st.set_uv(uvc)
	st.add_vertex(c)
	st.set_uv(uvd)
	st.add_vertex(d)

static func _st_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3) -> void:
	st.set_normal(normal)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	st.set_normal(normal)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(d)

static func _get_sidewalk_mat() -> StandardMaterial3D:
	if _sidewalk_mat == null:
		_sidewalk_mat = StandardMaterial3D.new()
		_sidewalk_mat.albedo_color = Color(0.95, 0.95, 0.96)
		_sidewalk_mat.albedo_texture = _make_paving_texture()
		_sidewalk_mat.roughness = 0.95
		_sidewalk_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_sidewalk_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _sidewalk_mat

static func _get_curb_mat() -> StandardMaterial3D:
	if _curb_mat == null:
		_curb_mat = StandardMaterial3D.new()
		_curb_mat.albedo_color = Color(1.0, 1.0, 1.0)
		_curb_mat.albedo_texture = _make_concrete_texture()
		_curb_mat.roughness = 0.9
		_curb_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_curb_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _curb_mat

static var _roof_mat: StandardMaterial3D

static func _get_roof_mat() -> StandardMaterial3D:
	if _roof_mat == null:
		_roof_mat = StandardMaterial3D.new()
		_roof_mat.albedo_color = Color(1.0, 1.0, 1.0)
		_roof_mat.albedo_texture = _make_roof_texture()
		_roof_mat.uv1_scale = Vector3(3, 3, 1)
		_roof_mat.roughness = 0.98
		_roof_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return _roof_mat

static func _get_line_mat() -> StandardMaterial3D:
	if _line_mat == null:
		_line_mat = StandardMaterial3D.new()
		_line_mat.albedo_color = Color(0.9, 0.9, 0.86)
		_line_mat.emission_enabled = true
		_line_mat.emission = Color(0.5, 0.5, 0.45)
		_line_mat.emission_energy_multiplier = 0.2
		_line_mat.roughness = 0.7
		_line_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _line_mat

# ---------------------------------------------------------------- blocks

static func _dist_to_path(pos: Vector3, path: PackedVector3Array) -> float:
	var best := INF
	for point in path:
		var d := Vector2(pos.x - point.x, pos.z - point.z).length_squared()
		if d < best:
			best = d
	return sqrt(best)

static func _make_blocks(parent: Node3D, rng: RandomNumberGenerator, path: PackedVector3Array) -> void:
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.46, 0.46, 0.48)
	pad_mat.roughness = 0.95

	var pads := Node3D.new()
	pads.name = "Sidewalks"
	parent.add_child(pads)
	var buildings := Node3D.new()
	buildings.name = "Buildings"
	parent.add_child(buildings)

	for gx in range(-7, 8):
		for gz in range(-7, 8):
			var center := Vector2(gx * 52.0, gz * 52.0)
			var pos := Vector3(center.x, 0, center.y)
			if center.y < -258.0 or center.y > 272.0:
				continue
			if _dist_to_path(pos, path) < 46.0:
				continue
			var pad_rect := Rect2(center - Vector2(13, 13), Vector2(26, 26))
			if pad_rect.intersects(HOSPITAL_RECT):
				continue
			var pad := MeshInstance3D.new()
			var pad_mesh := BoxMesh.new()
			pad_mesh.size = Vector3(26, 0.24, 26)
			pad.mesh = pad_mesh
			pad.material_override = pad_mat
			pad.position = Vector3(center.x, 0.12, center.y)
			pads.add_child(pad)
			_make_block_buildings(buildings, center, rng)

static func _make_block_buildings(parent: Node3D, center: Vector2, rng: RandomNumberGenerator) -> void:
	var placed := 0
	for ix in range(2):
		for iz in range(2):
			if rng.randf() > 0.55:
				continue
			var offset := Vector2(float(ix) - 0.5, float(iz) - 0.5) * 12.0
			_spawn_building(parent, center + offset, rng.randf_range(8.5, 11.5), rng.randf_range(8.5, 11.5), rng)
			placed += 1
	if placed == 0:
		_spawn_building(parent, center, rng.randf_range(18, 24), rng.randf_range(18, 24), rng)

static func _spawn_building(parent: Node3D, pos: Vector2, w: float, d: float, rng: RandomNumberGenerator) -> void:
	var downtown := clampf(1.0 - Vector2(pos.x, pos.y - 40.0).length() / 420.0, 0.0, 1.0)
	var h := rng.randf_range(11.0, 26.0) + downtown * rng.randf_range(15.0, 75.0)
	h = minf(h, 112.0)

	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(w, h, d)
	mi.mesh = box

	var variants := _get_facades()
	var variant: Dictionary = variants[rng.randi_range(0, variants.size() - 1)]
	mi.material_override = _make_facade_material(variant, w, d, h)
	mi.position = Vector3(pos.x, h * 0.5 + 0.24, pos.y)
	parent.add_child(mi)
	_add_roof_cap(parent, Vector3(pos.x, 0.24 + h, pos.y), Vector3(w, 0, d))

	var body := StaticBody3D.new()
	body.position = mi.position
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(w, h, d)
	shape.shape = box_shape
	body.add_child(shape)
	parent.add_child(body)

	var unit := MeshInstance3D.new()
	var unit_mesh := BoxMesh.new()
	unit_mesh.size = Vector3(rng.randf_range(1.5, 3.5), rng.randf_range(0.8, 1.8), rng.randf_range(1.5, 3.5))
	unit.mesh = unit_mesh
	unit.material_override = _get_concrete()
	unit.position = Vector3(
		pos.x + rng.randf_range(-w * 0.28, w * 0.28),
		0.24 + h + 0.45 + unit_mesh.size.y * 0.5,
		pos.y + rng.randf_range(-d * 0.28, d * 0.28)
	)
	parent.add_child(unit)

	if h > 55.0 and rng.randf() < 0.35:
		_make_antenna(parent, Vector3(pos.x, 0.24 + h + 0.45, pos.y), rng)

static func _add_roof_cap(parent: Node3D, base: Vector3, footprint: Vector3) -> void:
	var cap := MeshInstance3D.new()
	var cap_mesh := BoxMesh.new()
	cap_mesh.size = Vector3(footprint.x + 0.3, 0.45, footprint.z + 0.3)
	cap.mesh = cap_mesh
	cap.material_override = _get_roof_mat()
	cap.position = base + Vector3(0, 0.225, 0)
	parent.add_child(cap)

static func _make_antenna(parent: Node3D, base: Vector3, rng: RandomNumberGenerator) -> void:
	var antenna := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.06
	cyl.bottom_radius = 0.06
	cyl.height = rng.randf_range(4.0, 7.0)
	cyl.radial_segments = 6
	antenna.mesh = cyl
	antenna.material_override = _get_concrete()
	antenna.position = base + Vector3(0, cyl.height * 0.5, 0)
	parent.add_child(antenna)

	var tip := MeshInstance3D.new()
	var tip_mesh := SphereMesh.new()
	tip_mesh.radius = 0.17
	tip_mesh.height = 0.34
	tip.mesh = tip_mesh
	var tip_mat := StandardMaterial3D.new()
	tip_mat.albedo_color = Color(1, 0.2, 0.15)
	tip_mat.emission_enabled = true
	tip_mat.emission = Color(1, 0.15, 0.1)
	tip_mat.emission_energy_multiplier = 2.0
	tip.material_override = tip_mat
	tip.position = base + Vector3(0, cyl.height, 0)
	parent.add_child(tip)

# ---------------------------------------------------------------- frontage

static func _straight_here(path: PackedVector3Array, i: int) -> bool:
	var n := path.size()
	var a := path[i] - path[(i - 2 + n) % n]
	var b := path[(i + 2) % n] - path[i]
	if a.length() < 0.01 or b.length() < 0.01:
		return false
	return a.normalized().dot(b.normalized()) > 0.999

static func _make_frontage(parent: Node3D, rng: RandomNumberGenerator, path: PackedVector3Array) -> void:
	var root := Node3D.new()
	root.name = "Frontage"
	parent.add_child(root)

	var n := path.size()
	for side in [-1.0, 1.0]:
		var traveled := 0.0
		var next_at := rng.randf_range(0.0, 8.0)
		for i in range(n):
			traveled += path[i].distance_to(path[(i + 1) % n])
			if traveled < next_at:
				continue
			if not _straight_here(path, i):
				continue
			var p := path[i]
			if p.z < RIVER_NEAR + 18.0 and p.z > RIVER_FAR - 18.0:
				continue
			if HOSPITAL_RECT.has_point(Vector2(p.x, p.z)):
				continue
			# Keep the buildings clear of the highway junctions.
			if side > 0.0 and _frontage_junction(p.x, p.z):
				next_at = traveled + 26.0
				continue
			var dir := _path_dir_at(path, i)
			var right := dir.cross(Vector3.UP).normalized() * float(side)
			var width := rng.randf_range(12.5, 16.5)
			var depth := rng.randf_range(11.0, 15.5)
			var h := rng.randf_range(14.0, 46.0)
			if p.z < -340.0:
				# Country village: shorter buildings along the far road.
				h = rng.randf_range(8.0, 16.0)
			var front := p + right * 16.1
			var yaw := atan2(-right.x, -right.z)
			_spawn_frontage(root, Vector3(front.x, 0.24, front.z), yaw, width, depth, h, rng)
			next_at = traveled + width + rng.randf_range(2.0, 4.0)

static func _spawn_frontage(parent: Node3D, pos: Vector3, yaw: float, w: float, depth: float, h: float, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)

	var podium_h := rng.randf_range(4.6, 5.8)
	var shops := _get_storefront_variants()
	var storefront: StandardMaterial3D = shops[rng.randi_range(0, shops.size() - 1)].duplicate()
	storefront.uv1_scale = Vector3(maxf(1.0, w / 7.0), 1.0, 1.0)
	_add_box(root, Vector3(w, podium_h, depth), Vector3(0, podium_h * 0.5, -depth * 0.5), storefront)
	_add_roof_cap(root, Vector3(0, podium_h, -depth * 0.5), Vector3(w, 0, depth))

	var tower_w := w * rng.randf_range(0.68, 0.86)
	var tower_d := depth * rng.randf_range(0.7, 0.9)
	var setback := rng.randf_range(0.3, 1.4)
	var tower_h := maxf(h - podium_h, 7.0)
	var variants := _get_facades()
	var variant: Dictionary = variants[rng.randi_range(0, variants.size() - 1)]
	_add_box(
		root,
		Vector3(tower_w, tower_h, tower_d),
		Vector3(0, podium_h + tower_h * 0.5, -setback - tower_d * 0.5),
		_make_facade_material(variant, tower_w, tower_d, tower_h)
	)
	_add_roof_cap(root, Vector3(0, podium_h + tower_h, -setback - tower_d * 0.5), Vector3(tower_w, 0, tower_d))

	# Rooftop details.
	for i in range(rng.randi_range(1, 2)):
		var unit := MeshInstance3D.new()
		var unit_mesh := BoxMesh.new()
		unit_mesh.size = Vector3(rng.randf_range(1.2, 3.0), rng.randf_range(0.7, 1.6), rng.randf_range(1.2, 3.0))
		unit.mesh = unit_mesh
		unit.material_override = _get_concrete()
		unit.position = Vector3(
			rng.randf_range(-tower_w * 0.25, tower_w * 0.25),
			podium_h + tower_h + 0.45 + unit_mesh.size.y * 0.5,
			-setback - tower_d * 0.5 + rng.randf_range(-tower_d * 0.25, tower_d * 0.25)
		)
		root.add_child(unit)

	# Shop sign over the doorway.
	if rng.randf() < 0.55:
		var sign := Label3D.new()
		sign.text = SIGN_TEXTS[rng.randi_range(0, SIGN_TEXTS.size() - 1)]
		sign.font_size = 56
		sign.pixel_size = 0.016
		var sign_colors := [
			Color(1.0, 0.78, 0.4), Color(0.55, 0.9, 1.0), Color(1.0, 0.52, 0.68),
			Color(0.6, 1.0, 0.55), Color(0.8, 0.6, 1.0),
		]
		sign.modulate = sign_colors[rng.randi_range(0, sign_colors.size() - 1)]
		sign.outline_size = 14
		sign.outline_modulate = Color(0, 0, 0, 0.85)
		sign.position = Vector3(rng.randf_range(-w * 0.24, w * 0.24), 3.6, 0.1)
		root.add_child(sign)

	# A little awning over some shopfronts.
	if rng.randf() < 0.45:
		var awning_mat := StandardMaterial3D.new()
		var awning_colors := [
			Color(0.74, 0.24, 0.24), Color(0.12, 0.45, 0.4), Color(0.85, 0.64, 0.2),
			Color(0.46, 0.27, 0.62), Color(0.16, 0.36, 0.56), Color(0.3, 0.55, 0.28),
		]
		awning_mat.albedo_color = awning_colors[rng.randi_range(0, awning_colors.size() - 1)]
		awning_mat.roughness = 0.85
		_add_box(root, Vector3(w * 0.8, 0.12, 1.1), Vector3(0, 4.15, 0.55), awning_mat)

	var body := StaticBody3D.new()
	body.position = Vector3(0, h * 0.5, -depth * 0.5)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(w, h, depth)
	shape.shape = box_shape
	body.add_child(shape)
	root.add_child(body)

# ---------------------------------------------------------------- parks

static func _make_corner_parks(parent: Node3D, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.name = "CornerParks"
	parent.add_child(root)

	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.55, 0.55, 0.56)
	stone.roughness = 0.9
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.17, 0.37, 0.19)
	grass.roughness = 1.0
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.10, 0.30, 0.45)
	water.metallic = 0.35
	water.roughness = 0.12

	for park in [Vector3(85, 0, 145), Vector3(-110, 0, 145)]:
		var center: Vector3 = park
		var border := MeshInstance3D.new()
		var border_mesh := CylinderMesh.new()
		border_mesh.top_radius = 8.6
		border_mesh.bottom_radius = 8.6
		border_mesh.height = 0.24
		border_mesh.radial_segments = 28
		border.mesh = border_mesh
		border.material_override = stone
		border.position = center + Vector3(0, 0.12, 0)
		root.add_child(border)

		var lawn := MeshInstance3D.new()
		var lawn_mesh := CylinderMesh.new()
		lawn_mesh.top_radius = 8.0
		lawn_mesh.bottom_radius = 8.0
		lawn_mesh.height = 0.3
		lawn_mesh.radial_segments = 28
		lawn.mesh = lawn_mesh
		lawn.material_override = grass
		lawn.position = center + Vector3(0, 0.27, 0)
		root.add_child(lawn)

		var basin := MeshInstance3D.new()
		var basin_mesh := CylinderMesh.new()
		basin_mesh.top_radius = 1.5
		basin_mesh.bottom_radius = 1.7
		basin_mesh.height = 0.55
		basin_mesh.radial_segments = 24
		basin.mesh = basin_mesh
		basin.material_override = stone
		basin.position = center + Vector3(0, 0.69, 0)
		root.add_child(basin)

		var pool := MeshInstance3D.new()
		var pool_mesh := CylinderMesh.new()
		pool_mesh.top_radius = 1.25
		pool_mesh.bottom_radius = 1.25
		pool_mesh.height = 0.06
		pool_mesh.radial_segments = 24
		pool.mesh = pool_mesh
		pool.material_override = water
		pool.position = center + Vector3(0, 0.99, 0)
		root.add_child(pool)

		for i in range(4):
			var angle := rng.randf_range(0.0, TAU)
			var radius := rng.randf_range(4.5, 6.0)
			var base := center + Vector3(cos(angle) * radius, 0.42, sin(angle) * radius)
			_make_tree(root, base, rng)

# ---------------------------------------------------------------- landmarks

static func _make_hospital(parent: Node3D, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.name = "Hospital"
	parent.add_child(root)
	var base := Vector3(-260, 0, 40)

	var plaza := StandardMaterial3D.new()
	plaza.albedo_color = Color(0.58, 0.59, 0.6)
	plaza.roughness = 0.95
	_add_box(root, Vector3(104, 0.28, 82), base + Vector3(0, 0.14, 0), plaza)

	var variants := _get_facades()
	var body_mat := _make_facade_material(variants[5], 62.0, 42.0, 30.0)
	var body := Vector3(62, 30, 42)
	_add_solid(root, body, base + Vector3(0, 15.2, 0), body_mat)

	var roof := StandardMaterial3D.new()
	roof.albedo_color = Color(0.64, 0.65, 0.66)
	roof.roughness = 0.9
	_add_box(root, Vector3(63, 0.8, 43), base + Vector3(0, 30.6, 0), roof)

	# Helipad with a big H.
	var pad := MeshInstance3D.new()
	var pad_mesh := CylinderMesh.new()
	pad_mesh.top_radius = 10.0
	pad_mesh.bottom_radius = 10.0
	pad_mesh.height = 0.3
	pad_mesh.radial_segments = 32
	pad.mesh = pad_mesh
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.2, 0.2, 0.22)
	pad_mat.roughness = 0.9
	pad.material_override = pad_mat
	pad.position = base + Vector3(-6, 31.1, 0)
	root.add_child(pad)

	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.92, 0.92, 0.95)
	paint.emission_enabled = true
	paint.emission = Color(0.35, 0.35, 0.38)
	_add_box(root, Vector3(1.0, 0.06, 7.0), base + Vector3(-8.2, 31.3, 0), paint)
	_add_box(root, Vector3(1.0, 0.06, 7.0), base + Vector3(-3.8, 31.3, 0), paint)
	_add_box(root, Vector3(5.4, 0.06, 1.0), base + Vector3(-6, 31.3, 0), paint)

	# Red cross on the street-facing wall.
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.85, 0.12, 0.14)
	red.emission_enabled = true
	red.emission = Color(0.85, 0.1, 0.12)
	red.emission_energy_multiplier = 1.2
	red.roughness = 0.6
	_add_box(root, Vector3(0.6, 10.0, 2.6), base + Vector3(31.3, 25.0, 0), red)
	_add_box(root, Vector3(0.6, 2.6, 10.0), base + Vector3(31.3, 25.0, 0), red)

	# Entrance canopy and steps.
	var canopy_mat := StandardMaterial3D.new()
	canopy_mat.albedo_color = Color(0.3, 0.42, 0.55)
	canopy_mat.roughness = 0.7
	_add_box(root, Vector3(16, 1.0, 16), base + Vector3(39.0, 4.6, 0), canopy_mat)
	_add_solid(root, Vector3(0.7, 4.4, 0.7), base + Vector3(32.0, 2.2, -6.4), canopy_mat)
	_add_solid(root, Vector3(0.7, 4.4, 0.7), base + Vector3(32.0, 2.2, 6.4), canopy_mat)

	var sign := Label3D.new()
	sign.text = "ST. MARY HOSPITAL"
	sign.font_size = 96
	sign.pixel_size = 0.022
	sign.modulate = Color(1.0, 0.55, 0.55)
	sign.outline_size = 20
	sign.outline_modulate = Color(0, 0, 0, 0.85)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = base + Vector3(34.0, 14.0, 0)
	root.add_child(sign)

	# Parking apron and a couple of vehicles, including an ambulance.
	var apron := StandardMaterial3D.new()
	apron.albedo_color = Color(0.18, 0.18, 0.2)
	apron.roughness = 0.95
	_add_box(root, Vector3(30, 0.3, 46), base + Vector3(40, 0.15, -34), apron)
	_make_vehicle(root, base + Vector3(38, 0.3, -40), PI * 0.5, Color(0.85, 0.86, 0.88), true)
	_make_vehicle(root, base + Vector3(46, 0.3, -30), PI * 0.5, Color(0.22, 0.4, 0.72), false)
	_make_vehicle(root, base + Vector3(38, 0.3, -22), PI * 0.5, Color(0.6, 0.2, 0.2), false)

	# A few trees along the plaza edge.
	for i in range(5):
		_make_tree(root, base + Vector3(48, 0.28, 26 - i * 12), rng)

static func _make_vehicle(parent: Node3D, pos: Vector3, yaw: float, color: Color, ambulance: bool) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = color
	body_mat.metallic = 0.35
	body_mat.roughness = 0.35
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.05, 0.06)
	dark.roughness = 0.5
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.08, 0.12, 0.18)
	glass.metallic = 0.8
	glass.roughness = 0.1

	_add_box(root, Vector3(2.2, 1.7, 5.2), Vector3(0, 1.35, 0), body_mat)
	_add_box(root, Vector3(2.0, 0.9, 1.4), Vector3(0, 1.55, -2.9), body_mat)
	_add_box(root, Vector3(1.85, 0.7, 0.1), Vector3(0, 1.65, -3.55), glass)
	_add_box(root, Vector3(0.1, 0.6, 1.6), Vector3(-1.11, 1.65, -1.4), glass)
	_add_box(root, Vector3(0.1, 0.6, 1.6), Vector3(1.11, 1.65, -1.4), glass)
	for x in [-0.95, 0.95]:
		for z in [-1.7, 1.7]:
			var wheel := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.42
			cyl.bottom_radius = 0.42
			cyl.height = 0.3
			cyl.radial_segments = 12
			wheel.mesh = cyl
			wheel.rotation.z = PI * 0.5
			wheel.material_override = dark
			wheel.position = Vector3(x, 0.42, z)
			root.add_child(wheel)

	if ambulance:
		var red := StandardMaterial3D.new()
		red.albedo_color = Color(0.9, 0.1, 0.12)
		red.emission_enabled = true
		red.emission = Color(0.9, 0.1, 0.12)
		red.emission_energy_multiplier = 1.0
		_add_box(root, Vector3(0.05, 1.0, 3.4), Vector3(-1.12, 1.35, 0.2), red)
		_add_box(root, Vector3(0.05, 1.0, 3.4), Vector3(1.12, 1.35, 0.2), red)
		var blue := StandardMaterial3D.new()
		blue.albedo_color = Color(0.2, 0.5, 1.0)
		blue.emission_enabled = true
		blue.emission = Color(0.2, 0.5, 1.0)
		blue.emission_energy_multiplier = 2.0
		_add_box(root, Vector3(1.2, 0.22, 0.4), Vector3(0, 2.32, 0.4), blue)

static func _make_farm(parent: Node3D, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.name = "Farm"
	parent.add_child(root)

	var wheat := _make_stripe_texture(Color(0.76, 0.63, 0.26), Color(0.86, 0.75, 0.34))
	var soil := _make_stripe_texture(Color(0.4, 0.29, 0.19), Color(0.29, 0.2, 0.13))
	var crop := _make_stripe_texture(Color(0.27, 0.47, 0.22), Color(0.19, 0.37, 0.16))
	var mats: Array[StandardMaterial3D] = []
	for texture in [wheat, soil, crop]:
		var m := StandardMaterial3D.new()
		m.albedo_texture = texture
		m.uv1_scale = Vector3(7, 6, 1)
		m.roughness = 1.0
		mats.append(m)

	var plot_mat := StandardMaterial3D.new()
	plot_mat.albedo_color = Color(0.36, 0.28, 0.18)
	plot_mat.roughness = 1.0
	for ix in range(3):
		for iz in range(2):
			var pos := Vector3(190.0 + float(ix) * 74.0, 0.09, -380.0 - float(iz) * 62.0)
			_add_box(root, Vector3(66, 0.18, 52), pos, mats[(ix + iz) % mats.size()])
			_add_box(root, Vector3(66.6, 0.1, 52.6), pos - Vector3(0, 0.06, 0), plot_mat)

	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.72, 0.62, 0.48)
	wood.roughness = 0.9
	var barn_red := StandardMaterial3D.new()
	barn_red.albedo_color = Color(0.66, 0.24, 0.2)
	barn_red.roughness = 0.85
	var snow := StandardMaterial3D.new()
	snow.albedo_color = Color(0.34, 0.3, 0.28)
	snow.roughness = 0.9
	var door_mat := StandardMaterial3D.new()
	door_mat.albedo_color = Color(0.33, 0.22, 0.16)
	door_mat.roughness = 0.9
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.92, 0.92, 0.9)
	trim_mat.roughness = 0.7

	# Farmhouse.
	var house := Vector3(172, 0, -505)
	_add_solid(root, Vector3(14, 6.5, 11), house + Vector3(0, 3.25, 0), wood)
	_add_box(root, Vector3(15, 0.6, 12), house + Vector3(0, 6.8, 0), snow)
	var house_roof := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(15, 4.0, 12)
	house_roof.mesh = prism
	house_roof.material_override = snow
	house_roof.position = house + Vector3(0, 8.9, 0)
	root.add_child(house_roof)
	_add_box(root, Vector3(0.3, 2.4, 4.0), house + Vector3(7.1, 1.2, 0), barn_red)

	# Barn.
	var barn := Vector3(330, 0, -505)
	_add_solid(root, Vector3(20, 9, 15), barn + Vector3(0, 4.5, 0), barn_red)
	var barn_roof := MeshInstance3D.new()
	var barn_prism := PrismMesh.new()
	barn_prism.size = Vector3(21, 5.5, 16)
	barn_roof.mesh = barn_prism
	barn_roof.material_override = snow
	barn_roof.position = barn + Vector3(0, 11.7, 0)
	root.add_child(barn_roof)
	_add_box(root, Vector3(0.4, 5.0, 6.0), barn + Vector3(10.1, 2.5, 0), door_mat)
	_add_box(root, Vector3(0.42, 0.3, 6.4), barn + Vector3(10.2, 2.5, 0), trim_mat)
	_add_box(root, Vector3(0.42, 6.4, 0.3), barn + Vector3(10.2, 2.5, 0), trim_mat)

	# Silo.
	var silo := MeshInstance3D.new()
	var silo_mesh := CylinderMesh.new()
	silo_mesh.top_radius = 3.4
	silo_mesh.bottom_radius = 3.4
	silo_mesh.height = 20
	silo_mesh.radial_segments = 16
	silo.mesh = silo_mesh
	var silo_mat := StandardMaterial3D.new()
	silo_mat.albedo_color = Color(0.72, 0.73, 0.75)
	silo_mat.roughness = 0.7
	silo.material_override = silo_mat
	silo.position = barn + Vector3(18, 10, 4)
	root.add_child(silo)

	# Fence around the property.
	var fence_mat := StandardMaterial3D.new()
	fence_mat.albedo_color = Color(0.5, 0.4, 0.3)
	fence_mat.roughness = 0.95
	var area := Rect2(150, -540, 250, 195)
	_fence_line(root, Vector3(area.position.x, 0, area.position.y), Vector3(area.position.x + area.size.x, 0, area.position.y), fence_mat)
	_fence_line(root, Vector3(area.position.x, 0, area.position.y + area.size.y), Vector3(area.position.x + area.size.x, 0, area.position.y + area.size.y), fence_mat)
	_fence_line(root, Vector3(area.position.x, 0, area.position.y), Vector3(area.position.x, 0, area.position.y + area.size.y), fence_mat)
	_fence_line(root, Vector3(area.position.x + area.size.x, 0, area.position.y), Vector3(area.position.x + area.size.x, 0, area.position.y + area.size.y), fence_mat)

	_make_tractor(root, Vector3(252, 0, -455), 0.4, Color(0.24, 0.5, 0.28))
	_make_tractor(root, Vector3(228, 0, -420), -1.1, Color(0.78, 0.42, 0.16))
	for i in range(6):
		var hay := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.2
		cyl.bottom_radius = 1.2
		cyl.height = 1.6
		cyl.radial_segments = 12
		hay.mesh = cyl
		hay.rotation.z = PI * 0.5
		var hay_mat := StandardMaterial3D.new()
		hay_mat.albedo_color = Color(0.82, 0.72, 0.36)
		hay.material_override = hay_mat
		hay.position = barn + Vector3(-16 + float(i) * 2.8, 1.2, 12)
		root.add_child(hay)

static func _fence_line(parent: Node3D, a: Vector3, b: Vector3, material: StandardMaterial3D) -> void:
	var length := a.distance_to(b)
	var mid := (a + b) * 0.5
	var dir := (b - a).normalized()
	var yaw := atan2(-dir.x, -dir.z)
	var rail := MeshInstance3D.new()
	var rail_mesh := BoxMesh.new()
	rail_mesh.size = Vector3(0.12, 0.12, length)
	rail.mesh = rail_mesh
	rail.material_override = material
	rail.position = mid + Vector3(0, 1.1, 0)
	rail.rotation.y = yaw
	parent.add_child(rail)

	var posts := int(length / 11.0)
	for i in range(posts + 1):
		var post := MeshInstance3D.new()
		var post_mesh := BoxMesh.new()
		post_mesh.size = Vector3(0.22, 1.5, 0.22)
		post.mesh = post_mesh
		post.material_override = material
		post.position = a.lerp(b, float(i) / float(maxi(1, posts))) + Vector3(0, 0.75, 0)
		parent.add_child(post)

static func _make_tractor(parent: Node3D, pos: Vector3, yaw: float, color: Color) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	parent.add_child(root)

	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = color
	body_mat.roughness = 0.6
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.09, 0.09, 0.1)
	dark.roughness = 0.7
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.2, 0.32, 0.42)
	glass.metallic = 0.5
	glass.roughness = 0.2

	_add_box(root, Vector3(1.5, 1.1, 3.0), Vector3(0, 1.1, 0), body_mat)
	_add_box(root, Vector3(1.3, 1.3, 1.3), Vector3(0, 2.15, 0.7), body_mat)
	_add_box(root, Vector3(1.1, 0.8, 0.08), Vector3(0, 2.3, 0.04), glass)
	_add_box(root, Vector3(0.9, 0.5, 0.1), Vector3(0, 1.5, -1.5), dark)
	for x in [-0.95, 0.95]:
		var big := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.85
		cyl.bottom_radius = 0.85
		cyl.height = 0.42
		cyl.radial_segments = 14
		big.mesh = cyl
		big.rotation.z = PI * 0.5
		big.material_override = dark
		big.position = Vector3(x, 0.85, 1.0)
		root.add_child(big)

		var small := MeshInstance3D.new()
		var small_cyl := CylinderMesh.new()
		small_cyl.top_radius = 0.45
		small_cyl.bottom_radius = 0.45
		small_cyl.height = 0.3
		small_cyl.radial_segments = 12
		small.mesh = small_cyl
		small.rotation.z = PI * 0.5
		small.material_override = dark
		small.position = Vector3(x * 0.8, 0.45, -1.1)
		root.add_child(small)

static func _make_forest(parent: Node3D, rng: RandomNumberGenerator, path: PackedVector3Array) -> void:
	var root := Node3D.new()
	root.name = "Forest"
	parent.add_child(root)

	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.16, 0.26, 0.15)
	floor_mat.roughness = 1.0
	_add_box(root, Vector3(380, 0.12, 210), Vector3(-215, 0.06, -450), floor_mat)

	for gx in range(-17, -1):
		for gz in range(-24, -15):
			var x := float(gx) * 22.0
			var z := float(gz) * 22.0
			var p := Vector2(x, z)
			if not FOREST_RECT.has_point(p):
				continue
			if FARM_RECT.has_point(p):
				continue
			if rng.randf() < 0.3:
				continue
			if path.size() > 0:
				var d := _dist_to_path(Vector3(x, 0, z), path)
				if d < 24.0:
					continue
			_make_tree(root, Vector3(x + rng.randf_range(-6, 6), 0.12, z + rng.randf_range(-6, 6)), rng)

	for i in range(12):
		var rock := MeshInstance3D.new()
		var rock_mesh := SphereMesh.new()
		rock_mesh.radius = rng.randf_range(0.8, 2.2)
		rock_mesh.height = rock_mesh.radius * 1.2
		rock_mesh.radial_segments = 6
		rock_mesh.rings = 4
		rock.mesh = rock_mesh
		var grey := StandardMaterial3D.new()
		grey.albedo_color = Color(0.35, 0.36, 0.36)
		grey.roughness = 1.0
		rock.material_override = grey
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rock.position = Vector3(rng.randf_range(-380, -40), 0.2, rng.randf_range(-530, -352))
		root.add_child(rock)

# ---------------------------------------------------------------- textures

static func _get_storefront_variants() -> Array:
	if not _storefront_mats.is_empty():
		return _storefront_mats
	var pairs := [
		[Color(0.92, 0.72, 0.44), Color(0.28, 0.5, 0.68)],
		[Color(0.95, 0.5, 0.62), Color(0.3, 0.72, 0.62)],
		[Color(1.0, 0.6, 0.3), Color(0.55, 0.8, 0.35)],
		[Color(0.72, 0.45, 0.9), Color(0.35, 0.6, 0.95)],
	]
	for v in range(pairs.size()):
		var pair: Array = pairs[v]
		_storefront_mats.append(_make_storefront_material(pair[0], pair[1], 4242 + v * 31))
	return _storefront_mats

static func _make_storefront_material(warm: Color, cool: Color, seed_value: int) -> StandardMaterial3D:
	var albedo := Image.create(128, 128, true, Image.FORMAT_RGBA8)
	albedo.fill(Color(0.13, 0.14, 0.16))
	var emission := Image.create(128, 128, true, Image.FORMAT_RGBA8)
	emission.fill(Color.BLACK)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var frames := Color(0.07, 0.075, 0.085)
	for i in range(4):
		var x := i * 32
		albedo.fill_rect(Rect2i(x, 0, 5, 128), frames)
		var gx := x + 8
		var gy := 30
		var gw := 21
		var gh := 68
		var glow: Color = warm if i % 2 == 0 else cool
		albedo.fill_rect(Rect2i(gx - 2, gy - 2, gw + 4, gh + 4), frames)
		albedo.fill_rect(Rect2i(gx, gy, gw, gh), glow)
		emission.fill_rect(Rect2i(gx, gy, gw, gh), glow)
		albedo.fill_rect(Rect2i(gx + gw / 2, gy, 1, gh), frames)
		albedo.fill_rect(Rect2i(gx, gy + 16, gw, 2), frames)
		albedo.fill_rect(Rect2i(gx - 2, gy + gh + 2, gw + 4, 3), Color(0.5, 0.5, 0.48))
		if rng.randf() < 0.6:
			albedo.fill_rect(Rect2i(gx + 3, gy + 24, 6, 11), warm.darkened(0.1))
		albedo.fill_rect(Rect2i(x + 5, 108, 24, 20), Color(0.24, 0.24, 0.25))
		if i == 2:
			albedo.fill_rect(Rect2i(gx + 4, 60, 13, 48), Color(0.07, 0.08, 0.09))
			albedo.fill_rect(Rect2i(gx + 13, 82, 2, 4), Color(0.6, 0.58, 0.5))
	albedo.fill_rect(Rect2i(0, 0, 128, 14), Color(0.05, 0.055, 0.065))
	albedo.fill_rect(Rect2i(0, 16, 128, 2), Color(0.5, 0.42, 0.3))

	albedo.generate_mipmaps()
	emission.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(albedo)
	mat.emission_enabled = true
	mat.emission_texture = ImageTexture.create_from_image(emission)
	mat.emission_energy_multiplier = 0.85
	mat.metallic = 0.2
	mat.roughness = 0.35
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

static func _make_facade_material(variant: Dictionary, w: float, d: float, h: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = variant["albedo"]
	mat.emission_enabled = true
	mat.emission_texture = variant["emission"]
	mat.emission_energy_multiplier = 0.9
	mat.metallic = variant["metallic"]
	mat.roughness = variant["roughness"]
	mat.uv1_scale = Vector3(maxf(w, d) / 13.0, h / 13.0, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

static func _get_concrete() -> StandardMaterial3D:
	if _concrete_mat == null:
		_concrete_mat = StandardMaterial3D.new()
		_concrete_mat.albedo_color = Color(0.38, 0.39, 0.41)
		_concrete_mat.roughness = 0.9
	return _concrete_mat

static func _get_facades() -> Array:
	if not _facades.is_empty():
		return _facades
	var specs := [
		{"wall": Color(0.86, 0.47, 0.36), "win": Color(0.10, 0.12, 0.16), "lit": Color(1.0, 0.85, 0.55), "glass": false, "metallic": 0.15, "roughness": 0.72},
		{"wall": Color(0.9, 0.72, 0.36), "win": Color(0.09, 0.10, 0.13), "lit": Color(1.0, 0.82, 0.5), "glass": false, "metallic": 0.1, "roughness": 0.78},
		{"wall": Color(0.3, 0.62, 0.57), "win": Color(0.08, 0.11, 0.14), "lit": Color(1.0, 0.86, 0.6), "glass": false, "metallic": 0.15, "roughness": 0.7},
		{"wall": Color(0.42, 0.53, 0.78), "win": Color(0.08, 0.10, 0.14), "lit": Color(1.0, 0.84, 0.58), "glass": false, "metallic": 0.2, "roughness": 0.68},
		{"wall": Color(0.64, 0.5, 0.73), "win": Color(0.12, 0.13, 0.17), "lit": Color(1.0, 0.8, 0.52), "glass": false, "metallic": 0.1, "roughness": 0.76},
		{"wall": Color(0.85, 0.79, 0.62), "win": Color(0.09, 0.12, 0.14), "lit": Color(1.0, 0.86, 0.62), "glass": false, "metallic": 0.15, "roughness": 0.75},
		{"wall": Color(0.64, 0.34, 0.27), "win": Color(0.10, 0.12, 0.16), "lit": Color(1.0, 0.82, 0.52), "glass": false, "metallic": 0.1, "roughness": 0.8},
		{"wall": Color(0.42, 0.68, 0.46), "win": Color(0.08, 0.12, 0.14), "lit": Color(1.0, 0.85, 0.55), "glass": false, "metallic": 0.15, "roughness": 0.72},
		{"wall": Color(0.8, 0.45, 0.56), "win": Color(0.11, 0.12, 0.17), "lit": Color(1.0, 0.82, 0.52), "glass": false, "metallic": 0.15, "roughness": 0.7},
		{"wall": Color(0.13, 0.3, 0.4), "win": Color(0.34, 0.6, 0.7), "lit": Color(0.95, 0.72, 0.45), "glass": true, "metallic": 0.75, "roughness": 0.12},
		{"wall": Color(0.24, 0.24, 0.4), "win": Color(0.42, 0.55, 0.78), "lit": Color(1.0, 0.78, 0.5), "glass": true, "metallic": 0.7, "roughness": 0.18},
		{"wall": Color(0.16, 0.34, 0.36), "win": Color(0.32, 0.62, 0.58), "lit": Color(0.95, 0.75, 0.5), "glass": true, "metallic": 0.65, "roughness": 0.2},
	]
	for i in range(specs.size()):
		var spec: Dictionary = specs[i]
		var rng := RandomNumberGenerator.new()
		rng.seed = 7000 + i * 37
		var albedo := Image.create(64, 64, true, Image.FORMAT_RGBA8)
		albedo.fill(spec["wall"])
		var emission := Image.create(64, 64, true, Image.FORMAT_RGBA8)
		emission.fill(Color.BLACK)
		if spec["glass"]:
			for row in range(8):
				var y := row * 8 + 2
				var lit := rng.randf() < 0.16
				var color: Color = spec["lit"] if lit else spec["win"]
				albedo.fill_rect(Rect2i(0, y, 64, 5), color)
				if lit:
					emission.fill_rect(Rect2i(0, y, 64, 5), color)
				var mullion: Color = (spec["wall"] as Color).darkened(0.35)
				albedo.fill_rect(Rect2i(0, y + 5, 64, 2), mullion)
				for col in range(8):
					albedo.fill_rect(Rect2i(col * 8, y, 1, 5), mullion)
		else:
			var frame: Color = (spec["wall"] as Color).darkened(0.35)
			var sill: Color = (spec["wall"] as Color).lightened(0.08)
			for row in range(4):
				for col in range(4):
					var x := 5 + col * 14
					var y := 5 + row * 14
					albedo.fill_rect(Rect2i(x - 1, y - 1, 11, 11), frame)
					if rng.randf() < 0.26:
						var lit: Color = spec["lit"]
						albedo.fill_rect(Rect2i(x, y, 9, 8), lit)
						emission.fill_rect(Rect2i(x, y, 9, 8), lit)
					else:
						albedo.fill_rect(Rect2i(x, y, 9, 8), spec["win"])
					albedo.fill_rect(Rect2i(x + 4, y, 1, 8), frame)
					albedo.fill_rect(Rect2i(x - 1, y + 9, 11, 1), sill)
		albedo.generate_mipmaps()
		emission.generate_mipmaps()
		_facades.append({
			"albedo": ImageTexture.create_from_image(albedo),
			"emission": ImageTexture.create_from_image(emission),
			"metallic": spec["metallic"],
			"roughness": spec["roughness"],
		})
	return _facades

static func _add_box(parent: Node3D, size: Vector3, offset: Vector3, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	mi.position = offset
	parent.add_child(mi)
	return mi

static func _add_solid(parent: Node3D, size: Vector3, offset: Vector3, material: Material) -> MeshInstance3D:
	var mi := _add_box(parent, size, offset, material)
	var body := StaticBody3D.new()
	body.position = offset
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	return mi

# ---------------------------------------------------------------- circuit

static func _make_path() -> PackedVector3Array:
	var flat: Array[Vector2] = []
	var pos := Vector2(-110, 170)
	var heading := 0.0

	# South straight, heading east.
	_seg_line(flat, pos, heading, 195.0)
	pos += _v2(heading) * 195.0

	# East side: turns north and crosses the river on the east bridge.
	heading = _seg_turn(flat, pos, heading, -1.0, 90.0, 25.0)
	pos = flat[flat.size() - 1]
	_seg_line(flat, pos, heading, 515.0)
	pos += _v2(heading) * 515.0

	# Country road running west past the forest and the farm.
	heading = _seg_turn(flat, pos, heading, -1.0, 90.0, 25.0)
	pos = flat[flat.size() - 1]
	_seg_line(flat, pos, heading, 195.0)
	pos += _v2(heading) * 195.0

	# West side: turns south and crosses back over the west bridge.
	heading = _seg_turn(flat, pos, heading, -1.0, 90.0, 25.0)
	pos = flat[flat.size() - 1]
	_seg_line(flat, pos, heading, 515.0)
	pos += _v2(heading) * 515.0

	# Final turn back onto the start/finish straight.
	heading = _seg_turn(flat, pos, heading, -1.0, 90.0, 25.0)

	var out := PackedVector3Array()
	for p in flat:
		out.append(Vector3(p.x, 0.0, p.y))
	return out

static func _v2(heading: float) -> Vector2:
	return Vector2(cos(heading), sin(heading))

static func _seg_line(arr: Array[Vector2], start: Vector2, heading: float, dist: float) -> void:
	var steps := maxi(1, int(ceil(dist / PATH_STEP)))
	for i in range(steps):
		arr.append(start + _v2(heading) * (dist * float(i) / float(steps)))

static func _seg_turn(arr: Array[Vector2], start: Vector2, heading: float, side: float, degrees: float, radius: float) -> float:
	var rad := deg_to_rad(degrees)
	var center := start + Vector2(cos(heading + side * PI * 0.5), sin(heading + side * PI * 0.5)) * radius
	var start_angle := heading - side * PI * 0.5
	var steps := maxi(3, int(ceil(absf(rad) * radius / PATH_STEP)))
	for i in range(1, steps + 1):
		var a := start_angle + side * rad * float(i) / float(steps)
		arr.append(center + Vector2(cos(a), sin(a)) * radius)
	return heading + side * rad

static func _junction_gap(x: float, z: float) -> bool:
	var p := Vector2(x, z)
	return p.distance_to(SOUTH_JUNCTION) < 18.0 or p.distance_to(NORTH_JUNCTION) < 18.0

static func _frontage_junction(x: float, z: float) -> bool:
	if absf(z - SOUTH_JUNCTION.y) < 30.0 and absf(x - SOUTH_JUNCTION.x) < 26.0:
		return true
	return absf(z - NORTH_JUNCTION.y) < 30.0 and absf(x - NORTH_JUNCTION.x) < 26.0

static func _path_dir_at(path: PackedVector3Array, idx: int) -> Vector3:
	var n := path.size()
	return (path[(idx + 1) % n] - path[(idx - 1 + n) % n]).normalized()

static func _gate_index(i: int, n: int) -> int:
	return int(round(float(i) * float(n) / float(GATE_COUNT))) % n

static func _make_gates(parent: Node3D, path: PackedVector3Array) -> Array:
	var out: Array = []
	var root := Node3D.new()
	root.name = "Gates"
	parent.add_child(root)
	var n := path.size()

	for i in range(GATE_COUNT):
		var idx := _gate_index(i, n)
		var pos := path[idx]
		var dir := (path[(idx + 3) % n] - path[(idx - 3 + n) % n]).normalized()

		var gate_colors := [
			Color(0.85, 0.87, 0.92), Color(0.15, 0.75, 0.8), Color(1.0, 0.48, 0.18),
			Color(0.92, 0.3, 0.62), Color(0.55, 0.85, 0.2), Color(0.35, 0.55, 1.0),
			Color(0.7, 0.35, 0.95),
		]
		var base_color: Color = gate_colors[i % gate_colors.size()]
		var material := StandardMaterial3D.new()
		material.albedo_color = base_color
		material.emission_enabled = true
		material.emission = base_color
		material.emission_energy_multiplier = 0.65
		material.metallic = 0.3
		material.roughness = 0.3

		var gate := Node3D.new()
		gate.name = "Gate%d" % i
		gate.position = pos
		gate.rotation.y = atan2(-dir.x, -dir.z)
		root.add_child(gate)

		for side in [-1.0, 1.0]:
			var post := MeshInstance3D.new()
			var post_mesh := BoxMesh.new()
			post_mesh.size = Vector3(0.5, 7.4, 0.5)
			post.mesh = post_mesh
			post.material_override = material
			post.position = Vector3(side * 10.7, 3.7, 0)
			gate.add_child(post)

		var bar := MeshInstance3D.new()
		var bar_mesh := BoxMesh.new()
		bar_mesh.size = Vector3(21.9, 0.5, 0.5)
		bar.mesh = bar_mesh
		bar.material_override = material
		bar.position = Vector3(0, 7.4, 0)
		gate.add_child(bar)

		if i != 0:
			var label := Label3D.new()
			label.text = str(i)
			label.font_size = 80
			label.pixel_size = 0.011
			label.modulate = Color(0.70, 0.95, 1.0)
			label.outline_size = 24
			label.outline_modulate = Color(0, 0, 0, 0.8)
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.position = Vector3(0, 8.7, 0)
			gate.add_child(label)

		out.append({"pos": pos, "dir": dir, "material": material, "color": base_color, "index": i})
	return out

# ---------------------------------------------------------------- props

static func _on_river(z: float) -> bool:
	return z < RIVER_NEAR + 12.0 and z > RIVER_FAR - 12.0

static func _make_props(parent: Node3D, path: PackedVector3Array, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.name = "StreetProps"
	parent.add_child(root)
	var n := path.size()

	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.16, 0.17, 0.19)
	pole_mat.metallic = 0.6
	pole_mat.roughness = 0.45
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color(1.0, 0.85, 0.6)
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color(1.0, 0.75, 0.4)
	lamp_mat.emission_energy_multiplier = 2.0

	var white_mat := StandardMaterial3D.new()
	white_mat.albedo_color = Color(0.9, 0.9, 0.88)
	white_mat.emission_enabled = true
	white_mat.emission = Color(0.6, 0.6, 0.55)
	white_mat.emission_energy_multiplier = 0.25
	var black_mat := StandardMaterial3D.new()
	black_mat.albedo_color = Color(0.04, 0.04, 0.04)
	var amber_mat := StandardMaterial3D.new()
	amber_mat.albedo_color = Color(0.95, 0.7, 0.2)
	amber_mat.emission_enabled = true
	amber_mat.emission = Color(0.95, 0.62, 0.15)
	amber_mat.emission_energy_multiplier = 0.6
	var steel_mat := StandardMaterial3D.new()
	steel_mat.albedo_color = Color(0.34, 0.35, 0.37)
	steel_mat.metallic = 0.6
	steel_mat.roughness = 0.5

	# Center dashes.
	for i in range(0, n, 3):
		var p := path[i]
		var dir := _path_dir_at(path, i)
		var dash := MeshInstance3D.new()
		var dash_mesh := BoxMesh.new()
		dash_mesh.size = Vector3(0.28, 0.02, 2.6)
		dash.mesh = dash_mesh
		dash.material_override = amber_mat
		dash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dash.position = p + Vector3(0, 0.06, 0)
		dash.rotation.y = atan2(-dir.x, -dir.z)
		root.add_child(dash)

	# Checkered start line.
	var start := path[0]
	var start_dir := _path_dir_at(path, 0)
	var start_right := start_dir.cross(Vector3.UP).normalized()
	var start_yaw := atan2(-start_dir.x, -start_dir.z)
	for i in range(10):
		for j in range(2):
			var tile := MeshInstance3D.new()
			var tile_mesh := BoxMesh.new()
			tile_mesh.size = Vector3(1.95, 0.02, 1.95)
			tile.mesh = tile_mesh
			tile.material_override = white_mat if (i + j) % 2 == 0 else black_mat
			tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tile.position = start + start_right * (float(i) - 4.5) * 2.0 + start_dir * (float(j) - 0.5) * 2.0 + Vector3(0, 0.075, 0)
			tile.rotation.y = start_yaw
			root.add_child(tile)

	# Street lamps along both pavements.
	for i in range(0, n, 10):
		var p := path[i]
		if _on_river(p.z) or _junction_gap(p.x, p.z):
			continue
		var dir := _path_dir_at(path, i)
		var right := dir.cross(Vector3.UP).normalized()
		for side in [-1.0, 1.0]:
			var base: Vector3 = p + right * float(side) * 15.0 + Vector3(0, 0.2, 0)
			var pole := MeshInstance3D.new()
			var pole_mesh := CylinderMesh.new()
			pole_mesh.top_radius = 0.09
			pole_mesh.bottom_radius = 0.12
			pole_mesh.height = 6.2
			pole_mesh.radial_segments = 8
			pole.mesh = pole_mesh
			pole.material_override = pole_mat
			pole.position = base + Vector3(0, 3.1, 0)
			root.add_child(pole)

			var arm := MeshInstance3D.new()
			var arm_mesh := BoxMesh.new()
			arm_mesh.size = Vector3(0.9, 0.08, 0.08)
			arm.mesh = arm_mesh
			arm.material_override = pole_mat
			arm.position = base + Vector3(0, 6.2, 0) - right * float(side) * 0.45
			root.add_child(arm)

			var head := MeshInstance3D.new()
			var head_mesh := SphereMesh.new()
			head_mesh.radius = 0.3
			head_mesh.height = 0.5
			head.mesh = head_mesh
			head.material_override = lamp_mat
			head.position = base + Vector3(0, 6.15, 0) - right * float(side) * 0.9
			root.add_child(head)

	# Traffic lights at the corners.
	for gi in [1, 3, 5]:
		var idx := _gate_index(gi, n)
		var p := path[idx]
		if _junction_gap(p.x, p.z):
			continue
		var dir := _path_dir_at(path, idx)
		var right := dir.cross(Vector3.UP).normalized()
		for side in [-1.0, 1.0]:
			var base: Vector3 = p + right * float(side) * 12.2 + Vector3(0, 0.2, 0)
			if _on_river(base.z):
				continue
			var post := MeshInstance3D.new()
			var post_mesh := CylinderMesh.new()
			post_mesh.top_radius = 0.1
			post_mesh.bottom_radius = 0.13
			post_mesh.height = 4.4
			post_mesh.radial_segments = 8
			post.mesh = post_mesh
			post.material_override = steel_mat
			post.position = base + Vector3(0, 2.2, 0)
			root.add_child(post)

			var box := MeshInstance3D.new()
			var box_mesh := BoxMesh.new()
			box_mesh.size = Vector3(0.5, 1.2, 0.4)
			box.mesh = box_mesh
			box.material_override = steel_mat
			box.position = base + Vector3(0, 4.9, 0)
			root.add_child(box)

			var light := MeshInstance3D.new()
			var light_mesh := SphereMesh.new()
			light_mesh.radius = 0.16
			light_mesh.height = 0.3
			light.mesh = light_mesh
			light.material_override = amber_mat
			light.position = base + Vector3(0, 5.2, 0.22)
			root.add_child(light)

	# Trees on the pavements.
	for i in range(0, n, 12):
		var p := path[i]
		if _on_river(p.z) or _junction_gap(p.x, p.z):
			continue
		var dir := _path_dir_at(path, i)
		var right := dir.cross(Vector3.UP).normalized()
		for side in [-1.0, 1.0]:
			if rng.randf() < 0.25:
				continue
			var base: Vector3 = p + right * float(side) * 13.2 + Vector3(0, 0.22, 0)
			_make_tree(root, base, rng)

	# Street name signs at a few junctions.
	for gi in [2, 6, 10, 14]:
		var idx := _gate_index(gi, n)
		var p := path[idx]
		var dir := _path_dir_at(path, idx)
		var right := dir.cross(Vector3.UP).normalized()
		if _on_river(p.z) or _junction_gap(p.x, p.z):
			continue
		var base: Vector3 = p + right * 12.6 + Vector3(0, 0.2, 0)
		var post := MeshInstance3D.new()
		var post_mesh := CylinderMesh.new()
		post_mesh.top_radius = 0.08
		post_mesh.bottom_radius = 0.1
		post_mesh.height = 2.9
		post_mesh.radial_segments = 6
		post.mesh = post_mesh
		post.material_override = steel_mat
		post.position = base + Vector3(0, 1.45, 0)
		root.add_child(post)

		var plate := Label3D.new()
		plate.text = ["HARBOUR RD", "BRIDGE ST", "FOREST WAY", "MARKET ST"][[2, 6, 10, 14].find(gi) % 4]
		plate.font_size = 40
		plate.pixel_size = 0.014
		plate.modulate = Color(0.9, 0.95, 1.0)
		plate.outline_size = 10
		plate.outline_modulate = Color(0, 0, 0, 0.8)
		plate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		plate.position = base + Vector3(0, 3.1, 0)
		root.add_child(plate)

	# Real lights for warmth around the track.
	for gi in [0, 4, 8, 12]:
		var idx := _gate_index(gi, n)
		var gp := path[idx]
		var light := OmniLight3D.new()
		light.position = gp + Vector3(0, 7.5, 0)
		light.light_color = Color(1.0, 0.72, 0.45)
		light.light_energy = 3.0
		light.omni_range = 34.0
		light.shadow_enabled = false
		root.add_child(light)

static func _make_tree(parent: Node3D, base: Vector3, rng: RandomNumberGenerator) -> void:
	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.09
	trunk_mesh.bottom_radius = 0.16
	trunk_mesh.height = 2.6
	trunk_mesh.radial_segments = 6
	trunk.mesh = trunk_mesh
	trunk.material_override = _get_concrete()
	trunk.position = base + Vector3(0, 1.3, 0)
	trunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(trunk)

	if _leaf_mats.is_empty():
		for shade in [Color(0.16, 0.44, 0.2), Color(0.22, 0.55, 0.24), Color(0.33, 0.62, 0.25)]:
			var leaf := StandardMaterial3D.new()
			leaf.albedo_color = shade
			leaf.roughness = 0.9
			_leaf_mats.append(leaf)
		for shade in [Color(0.86, 0.52, 0.66), Color(0.94, 0.7, 0.78), Color(0.98, 0.86, 0.88)]:
			var blossom := StandardMaterial3D.new()
			blossom.albedo_color = shade
			blossom.roughness = 0.9
			_blossom_mats.append(blossom)

	var palette := _leaf_mats
	if rng.randf() < 0.25:
		palette = _blossom_mats

	var crown := rng.randi_range(2, 3)
	for i in range(crown):
		var leaf_mesh := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = rng.randf_range(0.9, 1.3)
		sphere.height = sphere.radius * 1.7
		sphere.radial_segments = 8
		sphere.rings = 5
		leaf_mesh.mesh = sphere
		leaf_mesh.material_override = palette[rng.randi_range(0, palette.size() - 1)]
		leaf_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		leaf_mesh.position = base + Vector3(
			rng.randf_range(-0.5, 0.5),
			2.7 + i * 0.75 + rng.randf_range(-0.1, 0.1),
			rng.randf_range(-0.5, 0.5)
		)
		parent.add_child(leaf_mesh)

static func _make_crowd(parent: Node3D, path: PackedVector3Array, rng: RandomNumberGenerator) -> void:
	var crowd := Crowd.new()
	crowd.name = "Crowd"
	parent.add_child(crowd)
	crowd.build(path, rng)
