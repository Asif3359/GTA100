extends RefCounted
## Builds the open world around the city: an island with rolling hills, a
## northern mountain range, an Amazon-style rainforest, beaches and the open
## sea. There are no walls or fences, so the world reads as endless.
##
## The city itself sits on a flat plateau; everything outside it is generated
## from a height field and is fully drivable.

const Water = preload("res://scripts/water.gd")

const OCEAN_Y := -2.4
const WORLD_HALF := 2100.0
const GRID := 176
# Invisible wall along the edge of the generated terrain. The land, hills and
# every off-road slope inside it stay freely drivable and walkable.
const BOUNDARY_THICKNESS := 48.0
const BOUNDARY_HEIGHT := 700.0

const RIVER_MID := -310.0
const CORE_LEFT := -470.0
const CORE_RIGHT := 470.0
const CORE_TOP := -620.0
const CORE_BOTTOM := 380.0

const TREE_TARGET := 2600
const TREE_TRIES := 12000

static var _detail_tex: ImageTexture
static var _road_cells: Dictionary = {}

static func build(parent: Node3D, roads: Array = []) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 515092
	_mark_roads(roads)
	_make_ocean(parent)
	_make_terrain(parent)
	_make_boundary(parent)
	_make_rainforest(parent, rng)
	_make_palms(parent, rng)
	_make_rocks(parent, rng)
	_make_lighthouse(parent)
	_make_boats(parent)

# ---------------------------------------------------------------- height field

static func _hash(ix: int, iz: int) -> float:
	var h: int = ix * 374761393 + iz * 668265263
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0x7fffffff) / 2147483647.0

static func _vnoise(x: float, z: float) -> float:
	var ix := floori(x)
	var iz := floori(z)
	var fx := x - float(ix)
	var fz := z - float(iz)
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uz := fz * fz * (3.0 - 2.0 * fz)
	var a := _hash(ix, iz)
	var b := _hash(ix + 1, iz)
	var c := _hash(ix, iz + 1)
	var d := _hash(ix + 1, iz + 1)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uz)

static func _fbm(x: float, z: float, octaves: int) -> float:
	var total := 0.0
	var weight := 0.0
	var amp := 0.5
	for i in range(octaves):
		total += _vnoise(x, z) * amp
		weight += amp
		x = x * 2.03 + 17.3
		z = z * 2.01 - 9.1
		amp *= 0.5
	return total / weight

## The coastline is an irregular ring so the island never reads as a circle.
## The north is pushed out further to leave room for the mountain range.
static func _edge_radius(angle: float) -> float:
	var north_boost := 430.0 * clampf(-sin(angle), 0.0, 1.0)
	return 1470.0 + 150.0 * sin(angle * 2.0 + 0.7) \
		+ 90.0 * sin(angle * 5.0 - 0.4) + 45.0 * sin(angle * 9.0 + 1.9) + north_boost

static func height_at(x: float, z: float) -> float:
	var r := sqrt(x * x + z * z)
	var edge := _edge_radius(atan2(z, x))

	# Distance outside the flat city plateau.
	var dx := maxf(maxf(CORE_LEFT - x, x - CORE_RIGHT), 0.0)
	var dz := maxf(maxf(CORE_TOP - z, z - CORE_BOTTOM), 0.0)
	var d_core := sqrt(dx * dx + dz * dz)
	# Leave a flat margin around the city before the ground starts rolling.
	var rise := smoothstep(0.0, 330.0, d_core - 70.0)

	var hills := pow(_fbm(x * 0.0019 + 5.0, z * 0.0019 - 3.0, 4), 1.4) * 115.0 * rise

	# The big range across the north of the island.
	var north := smoothstep(700.0, 1520.0, -z)
	var ridge := _fbm(x * 0.0011 + 21.0, z * 0.0011 + 8.0, 5)
	var ridged := 1.0 - absf(ridge * 2.0 - 1.0)
	var mountains := north * (55.0 + ridged * ridged * 365.0) * rise

	# Lower ridges east and west, so the skyline is not only in the north.
	var side := smoothstep(950.0, 1500.0, absf(x))
	hills += side * pow(_fbm(x * 0.0021 + 9.0, z * 0.0021 + 3.0, 4), 1.6) * 120.0 * rise

	# Southern coastal plain: flat enough that the sea is part of the view
	# from the city instead of hiding behind a wall of hills.
	var south := smoothstep(390.0, 520.0, z)
	hills *= 1.0 - 0.94 * south

	var h := -0.25 + hills + mountains

	# Drop the outer ring under the sea. The long slope makes wide beaches.
	var coast := smoothstep(edge - 170.0, edge + 40.0, r)
	h = h * (1.0 - coast) - 12.0 * coast

	# Carve the river corridor all the way out to both coasts.
	var band := 1.0 - smoothstep(22.0, 44.0, absf(z - RIVER_MID))
	h = lerpf(h, minf(h, -5.0), band)
	return h

static func _mark_roads(roads: Array) -> void:
	_road_cells.clear()
	for road in roads:
		for p in road:
			_road_cells[Vector2i(floori(p.x / 9.0), floori(p.z / 9.0))] = true

## Keeps trees, bushes, palms and boulders out of the highway corridor.
static func is_near_road(x: float, z: float) -> bool:
	var cx := floori(x / 9.0)
	var cz := floori(z / 9.0)
	for ox in range(-1, 2):
		for oz in range(-1, 2):
			if _road_cells.has(Vector2i(cx + ox, cz + oz)):
				return true
	return false

## Dense rainforest patches, biased to the wet west and north.
static func is_jungle(x: float, z: float, h: float) -> bool:
	if h < 3.0 or h > 125.0:
		return false
	if x > CORE_LEFT - 40.0 and x < CORE_RIGHT + 40.0 and z > CORE_TOP - 40.0 and z < CORE_BOTTOM + 40.0:
		return false
	if absf(z - RIVER_MID) < 55.0:
		return false
	var wet := _fbm(x * 0.0022 + 40.0, z * 0.0022 - 17.0, 3)
	if x < 0.0:
		wet += 0.06
	if z < -300.0:
		wet += 0.06
	if x < -600.0 and z < -400.0:
		wet += 0.09
	return wet > 0.43

# ---------------------------------------------------------------- sea

static func _make_ocean(parent: Node3D) -> void:
	var sea := Water.new()
	sea.name = "Ocean"
	sea.size = Vector2(10000, 10000)
	sea.tiling = Vector2(1250, 1250)
	sea.position = Vector3(0, OCEAN_Y, -200)
	parent.add_child(sea)

# ---------------------------------------------------------------- terrain

static func _make_terrain(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Wilds"
	parent.add_child(root)

	var count := GRID + 1
	var step := (WORLD_HALF * 2.0) / float(GRID)

	var heights := PackedFloat32Array()
	heights.resize(count * count)
	for iz in range(count):
		var z := -WORLD_HALF + float(iz) * step
		for ix in range(count):
			var x := -WORLD_HALF + float(ix) * step
			heights[iz * count + ix] = height_at(x, z)

	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var faces := PackedVector3Array()
	verts.resize(count * count)
	normals.resize(count * count)
	colors.resize(count * count)
	uvs.resize(count * count)

	for iz in range(count):
		var z := -WORLD_HALF + float(iz) * step
		for ix in range(count):
			var x := -WORLD_HALF + float(ix) * step
			var i := iz * count + ix
			var h := heights[i]
			verts[i] = Vector3(x, h, z)
			uvs[i] = Vector2(x / 14.0, z / 14.0)
			var hl := heights[iz * count + maxi(ix - 1, 0)]
			var hr := heights[iz * count + mini(ix + 1, GRID)]
			var hu := heights[maxi(iz - 1, 0) * count + ix]
			var hd := heights[mini(iz + 1, GRID) * count + ix]
			var n := Vector3(hl - hr, 2.0 * step, hu - hd).normalized()
			normals[i] = n
			colors[i] = _terrain_color(x, z, h, n.y)

	for iz in range(GRID):
		for ix in range(GRID):
			var i00 := iz * count + ix
			var i10 := i00 + 1
			var i01 := i00 + count
			var i11 := i01 + 1
			# Counter-clockwise when seen from above: Godot treats these as the
			# front faces, so the ground is lit from the sky instead of reading
			# as a backface with an upside-down normal.
			indices.append(i00)
			indices.append(i10)
			indices.append(i01)
			indices.append(i10)
			indices.append(i11)
			indices.append(i01)
			faces.append(verts[i00])
			faces.append(verts[i10])
			faces.append(verts[i01])
			faces.append(verts[i10])
			faces.append(verts[i11])
			faces.append(verts[i01])

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _terrain_material())

	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	root.add_child(mi)

	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	var shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.backface_collision = true
	concave.set_faces(faces)
	shape.shape = concave
	body.add_child(shape)
	root.add_child(body)

## The playable rectangle: the terrain minus the boundary wall's thickness, so
## the wall is always reached before a player can fall off the map.
static func map_bounds() -> Rect2:
	var half := WORLD_HALF - BOUNDARY_THICKNESS
	return Rect2(-half, -half, half * 2.0, half * 2.0)

## Four invisible collision walls around the whole island. They end the world
## without a visible fence and without stopping anyone inside it.
static func _make_boundary(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "WorldBoundary"
	parent.add_child(root)

	var span := WORLD_HALF * 2.0
	var half := WORLD_HALF - BOUNDARY_THICKNESS * 0.5
	var y := BOUNDARY_HEIGHT * 0.5 - 90.0
	var walls := [
		[Vector3(-half, y, 0.0), Vector3(BOUNDARY_THICKNESS, BOUNDARY_HEIGHT, span)],
		[Vector3(half, y, 0.0), Vector3(BOUNDARY_THICKNESS, BOUNDARY_HEIGHT, span)],
		[Vector3(0.0, y, -half), Vector3(span, BOUNDARY_HEIGHT, BOUNDARY_THICKNESS)],
		[Vector3(0.0, y, half), Vector3(span, BOUNDARY_HEIGHT, BOUNDARY_THICKNESS)],
	]
	for wall in walls:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.position = wall[0]
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = wall[1]
		shape.shape = box
		body.add_child(shape)
		root.add_child(body)

static func _terrain_color(x: float, z: float, h: float, ny: float) -> Color:
	var v := _fbm(x * 0.035 + 3.0, z * 0.035 - 8.0, 2)
	var slope := 1.0 - ny
	if h < -0.4:
		return Color(0.54, 0.52, 0.38).lerp(Color(0.30, 0.39, 0.37), clampf(-h / 10.0, 0.0, 1.0))
	if h < 2.8:
		return Color(0.80, 0.72, 0.52).lerp(Color(0.66, 0.59, 0.42), v)
	if h > 245.0:
		return Color(0.93, 0.95, 0.99)
	if h > 175.0:
		return Color(0.82, 0.85, 0.89).lerp(Color(0.45, 0.43, 0.41), v * 0.65)
	if slope > 0.55 or h > 132.0:
		return Color(0.43, 0.40, 0.36).lerp(Color(0.28, 0.26, 0.24), v)
	if is_jungle(x, z, h):
		return Color(0.075, 0.21, 0.095).lerp(Color(0.13, 0.31, 0.11), v)
	return Color(0.22, 0.36, 0.15).lerp(Color(0.33, 0.45, 0.20), v)

static func _detail_texture() -> ImageTexture:
	if _detail_tex != null:
		return _detail_tex
	var rng := RandomNumberGenerator.new()
	rng.seed = 66123
	var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
	for y in range(128):
		for x in range(128):
			var v := rng.randf_range(0.82, 1.0)
			img.set_pixel(x, y, Color(v, v, v))
	for i in range(700):
		var x := rng.randi_range(0, 127)
		var y := rng.randi_range(0, 127)
		var v := rng.randf_range(0.68, 1.02)
		img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	_detail_tex = ImageTexture.create_from_image(img)
	return _detail_tex

static func _terrain_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1)
	mat.albedo_texture = _detail_texture()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return mat

# ---------------------------------------------------------------- rainforest

static func _make_rainforest(parent: Node3D, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.name = "Rainforest"
	parent.add_child(root)

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.7
	trunk_mesh.bottom_radius = 1.0
	trunk_mesh.height = 1.0
	trunk_mesh.radial_segments = 5
	trunk_mesh.rings = 1

	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.27, 0.20, 0.14)
	trunk_mat.roughness = 0.95

	var canopy_mesh := SphereMesh.new()
	canopy_mesh.radius = 1.0
	canopy_mesh.height = 2.0
	canopy_mesh.radial_segments = 6
	canopy_mesh.rings = 3

	var canopy_mat := StandardMaterial3D.new()
	canopy_mat.albedo_color = Color(1, 1, 1)
	canopy_mat.vertex_color_use_as_albedo = true
	canopy_mat.roughness = 0.92

	var trunk_xf: Array[Transform3D] = []
	var canopy_xf: Array[Transform3D] = []
	var canopy_col: Array[Color] = []

	var placed := 0
	var tries := 0
	while placed < TREE_TARGET and tries < TREE_TRIES:
		tries += 1
		var x := rng.randf_range(-1780.0, 1780.0)
		var z := rng.randf_range(-1950.0, 1650.0)
		var h := height_at(x, z)
		if not is_jungle(x, z, h):
			continue
		if is_near_road(x, z):
			continue

		var height := rng.randf_range(16.0, 34.0)
		if rng.randf() < 0.07:
			height *= 1.55
		var yaw := rng.randf_range(0.0, TAU)
		var lean := rng.randf_range(-0.05, 0.05)

		var trunk_basis := Basis(Vector3.UP, yaw)
		trunk_basis = trunk_basis * Basis(Vector3.RIGHT, lean)
		trunk_basis = trunk_basis.scaled(Vector3(height * 0.023, height * 0.64, height * 0.023))
		trunk_xf.append(Transform3D(trunk_basis, Vector3(x, h + height * 0.32, z)))

		var tint := Color(0.085, 0.25, 0.10).lerp(Color(0.19, 0.40, 0.14), rng.randf())
		var crown := Basis(Vector3.UP, yaw).scaled(Vector3(height * 0.30, height * 0.165, height * 0.30))
		canopy_xf.append(Transform3D(crown, Vector3(x, h + height * 0.78, z)))
		canopy_col.append(tint)

		var crown2 := Basis(Vector3.UP, yaw + 1.3).scaled(Vector3(height * 0.20, height * 0.115, height * 0.20))
		canopy_xf.append(Transform3D(
			crown2,
			Vector3(x + rng.randf_range(-3.0, 3.0), h + height * 0.62, z + rng.randf_range(-3.0, 3.0))
		))
		canopy_col.append(tint.lightened(rng.randf_range(0.0, 0.13)))
		placed += 1

	# Low undergrowth fills the gaps between the big trees.
	var bushes := 0
	var bush_tries := 0
	while bushes < 1000 and bush_tries < 3200:
		bush_tries += 1
		var x := rng.randf_range(-1750.0, 1750.0)
		var z := rng.randf_range(-1900.0, 1600.0)
		var h := height_at(x, z)
		if not is_jungle(x, z, h):
			continue
		if is_near_road(x, z):
			continue
		var size := rng.randf_range(1.6, 4.2)
		var bush := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(size * 1.4, size * 0.55, size * 1.4))
		canopy_xf.append(Transform3D(bush, Vector3(x, h + size * 0.4, z)))
		canopy_col.append(Color(0.10, 0.30, 0.11).lerp(Color(0.22, 0.45, 0.16), rng.randf()))
		bushes += 1

	_add_multimesh(root, "Trunks", trunk_mesh, trunk_mat, trunk_xf, [])
	_add_multimesh(root, "Canopies", canopy_mesh, canopy_mat, canopy_xf, canopy_col)

# ---------------------------------------------------------------- beach palms

static func _make_palms(parent: Node3D, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.name = "Palms"
	parent.add_child(root)

	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.55
	trunk_mesh.bottom_radius = 0.9
	trunk_mesh.height = 1.0
	trunk_mesh.radial_segments = 6
	trunk_mesh.rings = 1

	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color(0.45, 0.35, 0.22)
	trunk_mat.roughness = 0.95

	var frond_mesh := SphereMesh.new()
	frond_mesh.radius = 1.0
	frond_mesh.height = 2.0
	frond_mesh.radial_segments = 5
	frond_mesh.rings = 2

	var frond_mat := StandardMaterial3D.new()
	frond_mat.albedo_color = Color(1, 1, 1)
	frond_mat.vertex_color_use_as_albedo = true
	frond_mat.roughness = 0.9

	var trunk_xf: Array[Transform3D] = []
	var frond_xf: Array[Transform3D] = []
	var frond_col: Array[Color] = []

	var palms := 0
	var tries := 0
	while palms < 60 and tries < 6000:
		tries += 1
		var angle := rng.randf_range(0.0, TAU)
		var radius := _edge_radius(angle) - rng.randf_range(30.0, 240.0)
		var x := cos(angle) * radius
		var z := sin(angle) * radius
		var h := height_at(x, z)
		if h < 1.0 or h > 9.0:
			continue
		if is_near_road(x, z):
			continue
		var height := rng.randf_range(6.5, 11.5)
		var yaw := rng.randf_range(0.0, TAU)
		var lean := rng.randf_range(-0.16, 0.16)
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, lean)
		basis = basis.scaled(Vector3(0.2, height, 0.2))
		trunk_xf.append(Transform3D(basis, Vector3(x, h + height * 0.48, z)))

		var top := Vector3(x, h + height * 0.94, z)
		for f in range(8):
			var fa := TAU * float(f) / 8.0 + rng.randf_range(-0.16, 0.16)
			var fb := Basis(Vector3.UP, fa) * Basis(Vector3.RIGHT, -0.28)
			fb = fb.scaled(Vector3(2.5, 0.09, 0.55))
			var dir := Vector3(cos(fa), 0.0, sin(fa)) * 1.9
			frond_xf.append(Transform3D(fb, top + dir))
			frond_col.append(Color(0.16, 0.42, 0.14).lerp(Color(0.30, 0.55, 0.18), rng.randf()))
		palms += 1

	_add_multimesh(root, "PalmTrunks", trunk_mesh, trunk_mat, trunk_xf, [])
	_add_multimesh(root, "PalmFronds", frond_mesh, frond_mat, frond_xf, frond_col)

# ---------------------------------------------------------------- rocks

static func _make_rocks(parent: Node3D, rng: RandomNumberGenerator) -> void:
	var root := Node3D.new()
	root.name = "Rocks"
	parent.add_child(root)

	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 1.0
	rock_mesh.height = 1.4
	rock_mesh.radial_segments = 6
	rock_mesh.rings = 3

	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(1, 1, 1)
	rock_mat.vertex_color_use_as_albedo = true
	rock_mat.roughness = 1.0

	var xfs: Array[Transform3D] = []
	var cols: Array[Color] = []
	var placed := 0
	var tries := 0
	while placed < 420 and tries < 4000:
		tries += 1
		var x := rng.randf_range(-1800.0, 1800.0)
		var z := rng.randf_range(-1950.0, 1650.0)
		var h := height_at(x, z)
		if h < 6.0:
			continue
		if is_near_road(x, z):
			continue
		if h < 40.0 and rng.randf() < 0.82:
			continue
		var size := rng.randf_range(1.2, 7.5)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU))
		basis = basis * Basis(Vector3.RIGHT, rng.randf_range(-0.4, 0.4))
		basis = basis.scaled(Vector3(size * rng.randf_range(0.8, 1.4), size * rng.randf_range(0.6, 1.1), size))
		xfs.append(Transform3D(basis, Vector3(x, h + size * 0.25, z)))
		cols.append(Color(0.36, 0.35, 0.33).lerp(Color(0.52, 0.5, 0.46), rng.randf()))
		placed += 1

	_add_multimesh(root, "Boulders", rock_mesh, rock_mat, xfs, cols)

# ---------------------------------------------------------------- multimesh

static func _add_multimesh(parent: Node3D, name: String, mesh: Mesh, material: Material, xfs: Array[Transform3D], cols: Array[Color]) -> void:
	if xfs.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not cols.is_empty()
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in range(xfs.size()):
		mm.set_instance_transform(i, xfs[i])
		if mm.use_colors:
			mm.set_instance_color(i, cols[i])
	mm.custom_aabb = AABB(Vector3(-2200, -40, -2200), Vector3(4400, 520, 4400))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = name
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)

# ---------------------------------------------------------------- landmarks

static func _make_lighthouse(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Lighthouse"
	parent.add_child(root)

	var angle := PI * 0.5
	var radius := _edge_radius(angle) - 160.0
	var x := cos(angle) * radius
	var z := sin(angle) * radius
	var base_y := height_at(x, z)
	root.position = Vector3(x, base_y, z)

	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.52, 0.51, 0.48)
	stone.roughness = 0.95
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.90, 0.90, 0.88)
	white.roughness = 0.7
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.66, 0.16, 0.14)
	red.roughness = 0.7
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(1.0, 0.86, 0.45)
	glass.emission_enabled = true
	glass.emission = Color(1.0, 0.78, 0.35)
	glass.emission_energy_multiplier = 3.0
	var roof_mat := StandardMaterial3D.new()
	roof_mat.albedo_color = Color(0.15, 0.16, 0.18)
	roof_mat.roughness = 0.7

	var foundation := MeshInstance3D.new()
	var fmesh := CylinderMesh.new()
	fmesh.top_radius = 5.0
	fmesh.bottom_radius = 6.0
	fmesh.height = 6.0
	fmesh.radial_segments = 16
	foundation.mesh = fmesh
	foundation.material_override = stone
	foundation.position = Vector3(0, -1.2, 0)
	root.add_child(foundation)

	# Alternating red and white bands, tapering toward the lamp room.
	for i in range(4):
		var seg := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 2.4 - float(i) * 0.32
		cyl.bottom_radius = 2.72 - float(i) * 0.32
		cyl.height = 6.0
		cyl.radial_segments = 14
		seg.mesh = cyl
		seg.material_override = red if i % 2 == 0 else white
		seg.position = Vector3(0, 4.6 + float(i) * 6.0, 0)
		root.add_child(seg)

	var gallery := MeshInstance3D.new()
	var gallery_mesh := CylinderMesh.new()
	gallery_mesh.top_radius = 3.3
	gallery_mesh.bottom_radius = 3.3
	gallery_mesh.height = 0.5
	gallery_mesh.radial_segments = 16
	gallery.mesh = gallery_mesh
	gallery.material_override = roof_mat
	gallery.position = Vector3(0, 29.4, 0)
	root.add_child(gallery)

	var lamp := MeshInstance3D.new()
	var lamp_mesh := CylinderMesh.new()
	lamp_mesh.top_radius = 1.7
	lamp_mesh.bottom_radius = 1.7
	lamp_mesh.height = 2.6
	lamp_mesh.radial_segments = 12
	lamp.mesh = lamp_mesh
	lamp.material_override = glass
	lamp.position = Vector3(0, 31.0, 0)
	root.add_child(lamp)

	var cap := MeshInstance3D.new()
	var cap_mesh := CylinderMesh.new()
	cap_mesh.top_radius = 0.2
	cap_mesh.bottom_radius = 2.4
	cap_mesh.height = 2.2
	cap_mesh.radial_segments = 12
	cap.mesh = cap_mesh
	cap.material_override = roof_mat
	cap.position = Vector3(0, 33.3, 0)
	root.add_child(cap)

	var light := OmniLight3D.new()
	light.position = Vector3(0, 31.0, 0)
	light.light_color = Color(1.0, 0.82, 0.45)
	light.light_energy = 4.0
	light.omni_range = 70.0
	light.shadow_enabled = false
	root.add_child(light)

static func _make_boats(parent: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Boats"
	parent.add_child(root)

	var spots := [
		{"angle": 0.35, "extra": 320.0, "yaw": 0.7, "scale": 1.0},
		{"angle": 2.55, "extra": 420.0, "yaw": -0.9, "scale": 1.25},
		{"angle": -2.1, "extra": 280.0, "yaw": 2.1, "scale": 0.9},
	]
	for spot in spots:
		var angle: float = spot["angle"]
		var radius := _edge_radius(angle) + float(spot["extra"])
		var boat := Node3D.new()
		boat.position = Vector3(cos(angle) * radius, OCEAN_Y, sin(angle) * radius)
		boat.rotation.y = float(spot["yaw"])
		boat.scale = Vector3.ONE * float(spot["scale"])
		root.add_child(boat)
		_make_sailboat(boat)

	# A cargo ship on the horizon, anchored offshore.
	var angle := 1.85
	var radius := _edge_radius(angle) + 850.0
	var ship := Node3D.new()
	ship.name = "CargoShip"
	ship.position = Vector3(cos(angle) * radius, OCEAN_Y, sin(angle) * radius)
	ship.rotation.y = -0.35
	root.add_child(ship)
	_make_cargo_ship(ship)

static func _make_sailboat(parent: Node3D) -> void:
	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.88, 0.89, 0.90)
	hull_mat.roughness = 0.5
	var deck_mat := StandardMaterial3D.new()
	deck_mat.albedo_color = Color(0.55, 0.40, 0.24)
	deck_mat.roughness = 0.85
	var sail_mat := StandardMaterial3D.new()
	sail_mat.albedo_color = Color(0.95, 0.94, 0.90)
	sail_mat.roughness = 0.9
	sail_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.16, 0.22, 0.34)
	trim_mat.roughness = 0.6

	_boat_box(parent, Vector3(2.0, 1.0, 6.4), Vector3(0, 0.3, 0), hull_mat)
	_boat_box(parent, Vector3(2.2, 0.12, 6.8), Vector3(0, 0.85, 0), deck_mat)
	_boat_box(parent, Vector3(1.5, 0.9, 1.8), Vector3(0, 1.25, 1.2), hull_mat)
	_boat_box(parent, Vector3(1.55, 0.28, 0.06), Vector3(0, 1.45, 2.12), trim_mat)

	var mast := MeshInstance3D.new()
	var mast_mesh := CylinderMesh.new()
	mast_mesh.top_radius = 0.05
	mast_mesh.bottom_radius = 0.09
	mast_mesh.height = 8.5
	mast_mesh.radial_segments = 6
	mast.mesh = mast_mesh
	mast.material_override = deck_mat
	mast.position = Vector3(0, 5.0, -0.5)
	parent.add_child(mast)

	var sail := MeshInstance3D.new()
	var sail_mesh := PrismMesh.new()
	sail_mesh.size = Vector3(2.8, 6.4, 0.06)
	sail.mesh = sail_mesh
	sail.material_override = sail_mat
	sail.position = Vector3(0, 6.2, -0.35)
	sail.rotation.y = PI * 0.5
	parent.add_child(sail)

	var jib := MeshInstance3D.new()
	var jib_mesh := PrismMesh.new()
	jib_mesh.size = Vector3(1.7, 4.2, 0.05)
	jib.mesh = jib_mesh
	jib.material_override = sail_mat
	jib.position = Vector3(0, 4.6, -2.15)
	jib.rotation.y = -PI * 0.5
	parent.add_child(jib)

static func _make_cargo_ship(parent: Node3D) -> void:
	var hull_mat := StandardMaterial3D.new()
	hull_mat.albedo_color = Color(0.20, 0.24, 0.30)
	hull_mat.roughness = 0.75
	var deck_mat := StandardMaterial3D.new()
	deck_mat.albedo_color = Color(0.44, 0.47, 0.50)
	deck_mat.roughness = 0.9
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.86, 0.87, 0.86)
	white.roughness = 0.7
	var container_colors := [
		Color(0.62, 0.18, 0.15), Color(0.16, 0.32, 0.52),
		Color(0.24, 0.44, 0.28), Color(0.72, 0.58, 0.18),
	]

	_boat_box(parent, Vector3(8.0, 4.0, 30.0), Vector3(0, 0.6, 0), hull_mat)
	_boat_box(parent, Vector3(8.4, 0.3, 30.4), Vector3(0, 2.6, 0), deck_mat)
	_boat_box(parent, Vector3(7.0, 7.0, 5.0), Vector3(0, 6.2, 12.0), white)
	_boat_box(parent, Vector3(6.0, 3.2, 3.0), Vector3(0, 11.2, 12.0), white)
	_boat_box(parent, Vector3(7.2, 0.6, 5.2), Vector3(0, 9.9, 12.0), deck_mat)

	for i in range(18):
		var col: Color = container_colors[i % container_colors.size()]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col
		mat.roughness = 0.85
		var cx := -2.8 + float(i % 3) * 2.8
		var cz := -12.5 + float(i / 3) * 4.4
		_boat_box(parent, Vector3(2.5, 2.5, 4.0), Vector3(cx, 4.0, cz), mat)

static func _boat_box(parent: Node3D, size: Vector3, offset: Vector3, material: Material) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = material
	mi.position = offset
	parent.add_child(mi)
