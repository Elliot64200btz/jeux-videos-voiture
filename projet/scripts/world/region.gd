class_name Region
extends Node3D
## La région autour du village : relief, forêts, routes de campagne, col, horizon.
## Les données sont calculées à l'avance par outils/monde.py et lues telles quelles.

const DIR := "res://assets/region/"
const KINDS := ["tree_a", "tree_b", "poplar", "fir", "bush"]
const LEAVES := ["leaves_a", "leaves_b", "leaves_a", "needles", "leaves_b"]
const TINTS := [Color(0.9, 0.93, 0.88), Color(0.9, 0.93, 0.88), Color(0.9, 0.93, 0.88), Color(0.86, 0.92, 0.84), Color(0.78, 0.84, 0.74)]
const SIDE := 64                       # cases de 32 m par côté
const CASE := 32.0
const TILE := 128.0
const MID_SPAN := 4                      # arbres moyens : lots de 4 x 4 cases
const FAR_SPAN := 8                      # arbres lointains : lots de 8 x 8 cases
const ROW := 16                        # nombres par plante
const DETAIL := [[26.0, 78.0], [38.0, 105.0], [55.0, 150.0]]  # distances selon la qualité

var world: World
var origin := Vector2.ZERO
var cell := 2.0
var n := 1025
var heights: PackedFloat32Array
var roads := {}
var pads := {}

var _plants: PackedFloat32Array
var _index: PackedInt32Array
var _added := {}                       # plantes ajoutées par le village : case * 5 + espèce -> nombres
var _tiles: Array = []
var _tile_range: Array = []
var _grids: Array = []
var _near := {}
var _pool := {}
var _limits: Array = DETAIL[1]
var _meshes := {}
var _shared: Array = [[], [], []]      # matériaux de près, de mi-distance, de loin
var _last := Vector3(INF, 0, INF)
var _trunks: Array = []
var _trunk_at := Vector3(INF, 0, INF)
var _road_faces := PackedVector3Array()
var _dirt_faces := PackedVector3Array()
var _height_map: Texture2D
var _ground_map: Texture2D
var _parcel_map: Texture2D


func setup(owner_world: World) -> void:
	world = owner_world
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "region.json"))
	origin = Vector2(data.x0, data.z0)
	cell = data.cell
	n = int(data.n)
	pads = data.pads
	_tile_range = data.tiles
	heights = FileAccess.get_file_as_bytes(DIR + "relief.bin").to_float32_array()
	_plants = FileAccess.get_file_as_bytes(DIR + "plantes.bin").to_float32_array()
	_index = FileAccess.get_file_as_bytes(DIR + "plantes_index.bin").to_int32_array()
	for id: String in data.roads:
		var source: Dictionary = data.roads[id]
		var road := {"label": source.label, "width": float(source.width), "surface": source.surface, "line": int(source.line),
			"points": PackedVector3Array(), "camber": PackedFloat32Array(), "fade": PackedFloat32Array(), "curve": PackedFloat32Array()}
		for p: Array in source.points:
			road.points.append(Vector3(p[0], p[1], p[2]))
			road.camber.append(p[3])
			road.fade.append(p[4])
			road.curve.append(p[5])
		roads[id] = road
	_textures()
	_terrain()
	_roads()
	_rails(data.rails)
	_posts(data.posts)
	_horizon()
	_limits_walls()


# --- Mesures ------------------------------------------------------------------------

func inside_village(x: float, z: float) -> bool:
	return absf(x) < Scenery.HALF.x and absf(z) < Scenery.HALF.y


## Altitude du terrain naturel (sans la chaussée).
func height(x: float, z: float) -> float:
	if inside_village(x, z):
		return 0.0
	var u := clampf((x - origin.x) / cell, 0.0, n - 1.001)
	var v := clampf((z - origin.y) / cell, 0.0, n - 1.001)
	var i := int(u)
	var j := int(v)
	var f := u - i
	var g := v - j
	var k := j * n + i
	return lerpf(lerpf(heights[k], heights[k + 1], f), lerpf(heights[k + n], heights[k + n + 1], f), g)


## Distance au bord de la route la plus proche (négative sur la chaussée).
func road_distance(x: float, z: float) -> float:
	var best := INF
	for id: String in roads:
		var road: Dictionary = roads[id]
		for p: Vector3 in road.points:
			var dx := p.x - x
			var dz := p.z - z
			if absf(dx) < 40.0 and absf(dz) < 40.0:
				best = minf(best, sqrt(dx * dx + dz * dz) - road.width * 0.5)
	return best


# --- Matériaux ------------------------------------------------------------------------

func _raw(file: String, format: Image.Format) -> Texture2D:
	return ImageTexture.create_from_image(Image.create_from_data(n, n, false, format, FileAccess.get_file_as_bytes(DIR + file)))


func _textures() -> void:
	_height_map = _raw("relief.bin", Image.FORMAT_RF)
	_ground_map = _raw("sols.bin", Image.FORMAT_RGBA8)
	_parcel_map = _raw("parcelles.bin", Image.FORMAT_R8)


## Donne au matériau de l'herbe les cartes de la région.
func feed_grass(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("heights", _height_map)
	mat.set_shader_parameter("ground", _ground_map)
	mat.set_shader_parameter("parcels", _parcel_map)
	mat.set_shader_parameter("origin", origin)


func _texture(path: String) -> Texture2D:
	return load("res://assets/" + path)


func road_material(earth := false) -> ShaderMaterial:
	var key := "earth" if earth else "road"
	if not _meshes.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/world/road.gdshader")
		m.set_shader_parameter("asphalt", _texture("textures/road_diff.jpg"))
		m.set_shader_parameter("asphalt_pbr", _texture("textures/road_pbr.png"))
		m.set_shader_parameter("dirt", _texture("textures/gravel_diff.jpg"))
		m.set_shader_parameter("noise", world.scenery.noise())
		m.set_shader_parameter("earth", earth)
		_meshes[key] = m
	return _meshes[key]


func verge_material() -> ShaderMaterial:
	if not _meshes.has("verge"):
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/world/verge.gdshader")
		m.set_shader_parameter("lawn", _texture("textures/lawn_diff.jpg"))
		m.set_shader_parameter("dirt", _texture("textures/gravel_diff.jpg"))
		m.set_shader_parameter("noise", world.scenery.noise())
		_meshes["verge"] = m
	return _meshes["verge"]


# --- Relief -----------------------------------------------------------------------------

func _grid(step: float) -> ArrayMesh:
	var side := int(TILE / step)
	var verts := PackedVector3Array()
	var index := PackedInt32Array()
	for j in side + 1:
		for i in side + 1:
			verts.append(Vector3(i * step, 0, j * step))
	for j in side:
		for i in side:
			var a := j * (side + 1) + i
			var b := a + side + 1
			index.append_array(PackedInt32Array([a, a + 1, b + 1, a, b + 1, b]))
	# jupe : un rideau vertical tout autour de la tuile
	var rim := PackedInt32Array()
	for i in side:
		rim.append(i)
	for j in side:
		rim.append(j * (side + 1) + side)
	for i in side:
		rim.append(side * (side + 1) + side - i)
	for j in side:
		rim.append((side - j) * (side + 1))
	var first := verts.size()
	for k in rim:
		verts.append(verts[k] + Vector3(0, -1, 0))
	for k in rim.size():
		var m := (k + 1) % rim.size()
		index.append_array(PackedInt32Array([rim[k], first + k, first + m, rim[k], first + m, rim[m]]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _terrain() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/world/terrain.gdshader")
	mat.set_shader_parameter("heights", _height_map)
	mat.set_shader_parameter("slopes", _raw("pentes.bin", Image.FORMAT_RGH))
	mat.set_shader_parameter("ground", _ground_map)
	mat.set_shader_parameter("parcels", _parcel_map)
	for pair in [["lawn", "lawn_diff"], ["lawn_nor", "lawn_nor"], ["dry", "grass_diff"], ["dirt", "gravel_diff"], ["litter", "forest_diff"], ["rock", "rock_diff"]]:
		mat.set_shader_parameter(pair[0], _texture("textures/%s.jpg" % pair[1]))
	mat.set_shader_parameter("rock_pbr", _texture("textures/rock_pbr.png"))
	mat.set_shader_parameter("noise", world.scenery.noise())
	mat.set_shader_parameter("origin", origin)
	for step in [2.0, 4.0, 8.0, 16.0]:
		_grids.append(_grid(step))
	for j in 16:
		for i in 16:
			var low: float = _tile_range[(j * 16 + i) * 2]
			var high: float = _tile_range[(j * 16 + i) * 2 + 1]
			var mi := MeshInstance3D.new()
			mi.mesh = _grids[3]
			mi.material_override = mat
			mi.position = Vector3(origin.x + i * TILE, 0, origin.y + j * TILE)
			mi.custom_aabb = AABB(Vector3(0, low - 9.0, 0), Vector3(TILE, high - low + 9.5, TILE))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_tiles.append(mi)
	var body := StaticBody3D.new()
	body.add_to_group("Grass")
	var shape := HeightMapShape3D.new()
	shape.map_width = n
	shape.map_depth = n
	shape.map_data = heights
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3(cell, 1, cell)
	cs.position = Vector3(origin.x + (n - 1) * cell * 0.5, 0, origin.y + (n - 1) * cell * 0.5)
	body.add_child(cs)
	add_child(body)


func _limits_walls() -> void:
	var size := (n - 1) * cell
	var mid := Vector3(origin.x + size * 0.5, 150, origin.y + size * 0.5)
	for side in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		world._solid_box(mid + side * (size * 0.5 - 12.0), Vector3(1.0 if side.x != 0 else size, 420, 1.0 if side.z != 0 else size))


func _horizon() -> void:
	var raw := FileAccess.get_file_as_bytes(DIR + "lointain.bin").to_float32_array()
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in range(0, raw.size(), 6):
		verts.append(Vector3(raw[i], raw[i + 1], raw[i + 2]))
		normals.append(Vector3(raw[i + 3], raw[i + 4], raw[i + 5]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = FileAccess.get_file_as_bytes(DIR + "lointain_faces.bin").to_int32_array()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/world/far.gdshader")
	mat.set_shader_parameter("noise", world.scenery.noise())
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# --- Routes ---------------------------------------------------------------------------------

func _roads() -> void:
	for id: String in roads:
		var road: Dictionary = roads[id]
		var earth: bool = road.surface == "dirt"
		RoadMesh.build(self, road.points, road.width, road.line, false, road_material(earth), verge_material(),
			_dirt_faces if earth else _road_faces, _dirt_faces, road)
		var line := PackedVector2Array()
		var side := RoadMesh.rights(road.points, false)
		for i in road.points.size():
			var p: Vector3 = road.points[i]
			line.append(Vector2(p.x, p.z))
			if i and inside_village(p.x, p.z):
				var q: Vector3 = road.points[i - 1]
				var w: float = road.width * 0.5 + 0.7
				world.scenery.footprint([q - side[i - 1] * w, p - side[i] * w, p + side[i] * w, q + side[i - 1] * w])
		world.minimap_roads.append([line, road.width])
	world._commit_surface(_road_faces, "Road")
	world._commit_surface(_dirt_faces, "Dirt")


## Glissières de sécurité au bord des ravins.
func _rails(runs: Array) -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.46, 0.48, 0.50)
	steel.metallic = 0.75
	steel.roughness = 0.42
	steel.cull_mode = BaseMaterial3D.CULL_DISABLED
	var body := StaticBody3D.new()
	var slick := PhysicsMaterial.new()
	slick.friction = 0.18
	slick.bounce = 0.05
	body.physics_material_override = slick
	add_child(body)
	var profile := [Vector2(0.0, 0.44), Vector2(0.05, 0.50), Vector2(0.05, 0.545), Vector2(0.0, 0.595), Vector2(0.0, 0.625),
		Vector2(0.05, 0.675), Vector2(0.05, 0.72), Vector2(0.0, 0.78)]
	for run: Array in runs:
		var points := PackedVector3Array()
		for p: Array in run:
			points.append(Vector3(p[0], p[1], p[2]))
		var side := RoadMesh.rights(points, false)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in points.size() - 1:
			for k in profile.size() - 1:
				var u: Vector2 = profile[k]
				var v: Vector2 = profile[k + 1]
				var a := points[i] + side[i] * u.x + Vector3(0, u.y, 0)
				var b := points[i + 1] + side[i + 1] * u.x + Vector3(0, u.y, 0)
				var c := points[i + 1] + side[i + 1] * v.x + Vector3(0, v.y, 0)
				var d := points[i] + side[i] * v.x + Vector3(0, v.y, 0)
				var normal := (b - a).cross(d - a).normalized()
				for q: Vector3 in [a, b, c, a, c, d]:
					st.set_normal(normal)
					st.add_vertex(q)
			var length := points[i].distance_to(points[i + 1])
			var cs := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(0.14, 0.9, length + 0.1)
			cs.shape = box
			cs.transform = Transform3D(Basis.looking_at(points[i + 1] - points[i], Vector3.UP), (points[i] + points[i + 1]) * 0.5 + Vector3(0, 0.40, 0))
			body.add_child(cs)
		var mi := MeshInstance3D.new()
		st.index()
		mi.mesh = st.commit()
		mi.material_override = steel
		mi.visibility_range_end = 700.0
		add_child(mi)
		var post := BoxMesh.new()
		post.size = Vector3(0.10, 0.95, 0.06)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = post
		mm.instance_count = points.size() * 2 - 1
		for i in mm.instance_count:
			var at := points[i / 2] if i % 2 == 0 else (points[i / 2] + points[i / 2 + 1]) * 0.5
			var r := side[i / 2]
			mm.set_instance_transform(i, Transform3D(Basis(r, Vector3.UP, r.cross(Vector3.UP)), at + Vector3(0, 0.28, 0) - r * 0.06))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = steel
		mmi.visibility_range_end = 220.0
		add_child(mmi)


## Balises blanches à bande rouge au bord des virages et des lignes droites.
func _posts(list: Array) -> void:
	var img := Image.create(4, 32, false, Image.FORMAT_RGB8)
	img.fill(Color(0.88, 0.88, 0.86))
	img.fill_rect(Rect2i(0, 6, 4, 7), Color(0.42, 0.05, 0.04))
	img.fill_rect(Rect2i(1, 8, 2, 3), Color(0.95, 0.95, 0.92))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.roughness = 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: Array = []
	for k in 7:
		var a := TAU * k / 6.0
		ring.append(Vector3(cos(a) * 0.075, 0, sin(a) * 0.055))
	for k in 6:
		var a: Vector3 = ring[k]
		var b: Vector3 = ring[k + 1]
		var up := Vector3(0, 1.05, 0)
		for q in [[a, 1.0], [b + up, 0.0], [b, 1.0], [a, 1.0], [a + up, 0.0], [b + up, 0.0]]:
			st.set_normal(Vector3(q[0].x, 0, q[0].z).normalized())
			st.set_uv(Vector2(float(k % 3) / 3.0 + 0.17, q[1]))
			st.add_vertex(q[0])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = list.size()
	for i in list.size():
		var p: Array = list[i]
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, p[3]), Vector3(p[0], p[1] - 0.05, p[2])))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


# --- Forêts ---------------------------------------------------------------------------------

## Le village plante ses propres arbres dans les mêmes listes.
func add_plant(kind: String, pos: Vector3, size: float, turn: float, shade: float) -> void:
	var i := clampi(int((pos.x - origin.x) / CASE), 0, SIDE - 1)
	var j := clampi(int((pos.z - origin.y) / CASE), 0, SIDE - 1)
	var k := KINDS.find(kind)
	var key := (j * SIDE + i) * 5 + k
	var c := cos(turn) * size
	var s := sin(turn) * size
	var list: PackedFloat32Array = _added.get(key, PackedFloat32Array())
	list.append_array(PackedFloat32Array([c, 0, s, pos.x, 0, size, 0, pos.y, -s, 0, c, pos.z, shade, k, fposmod(turn * 7.3, 1.0), size]))
	_added[key] = list


func _case(i: int, j: int, kind: int) -> PackedFloat32Array:
	var key := (j * SIDE + i) * 5 + kind
	var out := _plants.slice(_index[key] * ROW, _index[key + 1] * ROW)
	if _added.has(key):
		out.append_array(_added[key])
	return out


func _leaf_material(kind: int, level: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/world/region_leaves.gdshader")
	m.set_shader_parameter("leaf", _texture("world/%s.png" % LEAVES[kind]))
	m.set_shader_parameter("tint", TINTS[kind])
	if kind == 3:
		m.set_shader_parameter("glow", 0.22)
		m.set_shader_parameter("cut", 0.30)
		m.set_shader_parameter("gain", 0.24)
	_shared[level].append(m)
	return m


func _bark_material(level: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/world/region_bark.gdshader")
	m.set_shader_parameter("bark", _texture("world/bark.jpg"))
	m.set_shader_parameter("bark_nor", _texture("world/bark_nor.jpg"))
	_shared[level].append(m)
	return m


func _plant_mesh(kind: int, level: int) -> Mesh:
	var file: String = KINDS[kind] + ("_light" if level == 1 and kind != 4 else "")
	var key := "%s_%d" % [file, level]
	if not _meshes.has(key):
		var root: Node = (load("res://assets/world/%s.glb" % file) as PackedScene).instantiate()
		var mesh: Mesh = (root.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.duplicate()
		root.free()
		for i in mesh.get_surface_count():
			var source := mesh.surface_get_material(i)
			mesh.surface_set_material(i, _bark_material(level) if source and source.resource_name == "bark" else _leaf_material(kind, level))
		_meshes[key] = mesh
	return _meshes[key]


## À appeler quand le village a planté ses arbres.
func finish() -> void:
	for level in 2:
		for kind in 5:
			_plant_mesh(kind, level)
	var quad := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0, 0), Vector3(-0.5, 1, 0), Vector3(0.5, 1, 0), Vector3(0.5, 0, 0)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(0, 0), Vector2(1, 0), Vector2(1, 1)])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var far := ShaderMaterial.new()
	far.shader = load("res://scripts/world/region_far_trees.gdshader")
	far.set_shader_parameter("atlas", _texture("world/arbres_loin.png"))
	quad.surface_set_material(0, far)
	_shared[2].append(far)
	for tj in SIDE / FAR_SPAN:
		for ti in SIDE / FAR_SPAN:
			var data := PackedFloat32Array()
			for j in range(tj * FAR_SPAN, (tj + 1) * FAR_SPAN):
				var first := (j * SIDE + ti * FAR_SPAN) * 5
				data.append_array(_plants.slice(_index[first] * ROW, _index[first + FAR_SPAN * 5] * ROW))
				for key in range(first, first + FAR_SPAN * 5):
					if _added.has(key):
						data.append_array(_added[key])
			if data.is_empty():
				continue
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = _crowd(quad, data)
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.custom_aabb = _box(ti * FAR_SPAN, tj * FAR_SPAN, FAR_SPAN)
			mmi.layers = 2
			add_child(mmi)
	set_quality(1)
	for i in 36:
		var body := StaticBody3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = 0.24
		shape.height = 5.0
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		body.position = Vector3(0, -500, 0)
		add_child(body)
		_trunks.append(body)


func _crowd(mesh: Mesh, data: PackedFloat32Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = data.size() / ROW
	mm.buffer = data
	return mm


func _box(i: int, j: int, span: int) -> AABB:
	var low := INF
	var high := -INF
	for tj in range(j / 4, (j + span - 1) / 4 + 1):
		for ti in range(i / 4, (i + span - 1) / 4 + 1):
			low = minf(low, _tile_range[(tj * 16 + ti) * 2])
			high = maxf(high, _tile_range[(tj * 16 + ti) * 2 + 1])
	low = minf(low, 0.0) if absf(origin.x + i * CASE) < 260.0 else low
	return AABB(Vector3(origin.x + i * CASE - 5.0, low - 1.0, origin.y + j * CASE - 5.0), Vector3(span * CASE + 10.0, high - low + 22.0, span * CASE + 10.0))


func set_quality(level: int) -> void:
	_limits = DETAIL[clampi(level, 0, 2)]
	for m: ShaderMaterial in _shared[0]:
		m.set_shader_parameter("reach", Vector2(0, _limits[0]))
	for m: ShaderMaterial in _shared[1]:
		m.set_shader_parameter("reach", Vector2(_limits[0], _limits[1]))
	for m: ShaderMaterial in _shared[2]:
		m.set_shader_parameter("near_limit", _limits[1])
		m.set_shader_parameter("thin_out", [300.0, 420.0, 650.0][clampi(level, 0, 2)])
	_last = Vector3(INF, 0, INF)


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := cam.global_position
	if absf(p.x - _last.x) + absf(p.z - _last.z) > 7.0:
		_last = p
		_refresh(p)


static func _away(p: Vector3, x0: float, z0: float, size: float) -> float:
	return Vector2(maxf(maxf(x0 - p.x, p.x - x0 - size), 0.0), maxf(maxf(z0 - p.z, p.z - z0 - size), 0.0)).length()


func _refresh(p: Vector3) -> void:
	for j in 16:
		for i in 16:
			var d := _away(p, origin.x + i * TILE, origin.y + j * TILE, TILE)
			var level := 0 if d < 130.0 else (1 if d < 520.0 else (2 if d < 1000.0 else 3))
			var mi: MeshInstance3D = _tiles[j * 16 + i]
			if mi.mesh != _grids[level]:
				mi.mesh = _grids[level]
	# arbres proches : cases de 32 m en détail complet, puis de 128 m en version légère : moins d'envois à la carte graphique
	var wanted := {}
	for level in 2:
		var span := 1 if level == 0 else MID_SPAN
		var size := CASE * span
		var reach: float = _limits[level] + 9.0
		var i0 := clampi(int(floor((p.x - reach - origin.x) / size)), 0, SIDE / span - 1)
		var i1 := clampi(int(floor((p.x + reach - origin.x) / size)), 0, SIDE / span - 1)
		var j0 := clampi(int(floor((p.z - reach - origin.y) / size)), 0, SIDE / span - 1)
		var j1 := clampi(int(floor((p.z + reach - origin.y) / size)), 0, SIDE / span - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				if _away(p, origin.x + i * size, origin.y + j * size, size) < reach:
					wanted[level * 100000 + j * 1000 + i] = true
	for key: int in _near.keys():
		if not wanted.has(key):
			for mmi: MultiMeshInstance3D in _near[key]:
				mmi.visible = false
				(_pool.get_or_add(mmi.get_meta("mesh"), []) as Array).append(mmi)
			_near.erase(key)
	for key: int in wanted:
		if _near.has(key):
			continue
		var level := key / 100000
		var span := 1 if level == 0 else MID_SPAN
		var j: int = (key % 100000) / 1000 * span
		var i: int = key % 1000 * span
		var list: Array = []
		for kind in 5:
			var data := PackedFloat32Array()
			for dj in span:
				for di in span:
					data.append_array(_case(i + di, j + dj, kind))
			if data.is_empty():
				continue
			var id := level * 10 + kind
			var spare: Array = _pool.get_or_add(id, [])
			var mmi: MultiMeshInstance3D
			if spare.is_empty():
				mmi = MultiMeshInstance3D.new()
				mmi.set_meta("mesh", id)
				mmi.multimesh = _crowd(_plant_mesh(kind, level), data)
				add_child(mmi)
			else:
				mmi = spare.pop_back()
				mmi.multimesh.instance_count = data.size() / ROW
				mmi.multimesh.buffer = data
				mmi.visible = true
			mmi.custom_aabb = _box(i, j, span)
			list.append(mmi)
		_near[key] = list


## Troncs solides autour du joueur (les autres arbres n'ont pas besoin d'exister pour la physique).
func track(p: Vector3) -> void:
	if absf(p.x - _trunk_at.x) + absf(p.z - _trunk_at.z) < 4.0:
		return
	_trunk_at = p
	var found: Array = []
	var ci := int(floor((p.x - origin.x) / CASE))
	var cj := int(floor((p.z - origin.y) / CASE))
	for j in range(maxi(cj - 1, 0), mini(cj + 2, SIDE)):
		for i in range(maxi(ci - 1, 0), mini(ci + 2, SIDE)):
			for kind in 4:
				var key := (j * SIDE + i) * 5 + kind
				for row in range(_index[key] * ROW, _index[key + 1] * ROW, ROW):
					var dx := _plants[row + 3] - p.x
					var dz := _plants[row + 11] - p.z
					var d := dx * dx + dz * dz
					if d < 900.0:
						found.append([d, Vector3(_plants[row + 3], _plants[row + 7], _plants[row + 11]), _plants[row + 15]])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for k in _trunks.size():
		var body: StaticBody3D = _trunks[k]
		if k < found.size():
			body.position = found[k][1] + Vector3(0, 2.2, 0)
		else:
			body.position = Vector3(0, -500, 0)
