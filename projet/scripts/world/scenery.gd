class_name Scenery
extends Node3D
## Végétation, campagne lointaine et objets du décor. Tout est posé au chargement.

const HALF := Vector2(220, 170)       # le terrain où l'on peut aller
const CELL := 0.5                     # finesse du masque « pas d'herbe ici »
## Arbres : feuillage, largeur et hauteur en mètres.
const TREES := {"tree_a": ["leaves_a", Vector2(6.97, 8.68)], "tree_b": ["leaves_b", Vector2(5.47, 6.64)],
	"poplar": ["leaves_a", Vector2(4.26, 10.76)]}
## Herbe selon la qualité : [touffes par côté, écart en mètres] pour la grille proche puis la lointaine.
const GRASS := [[[92, 0.33], [104, 0.78]], [[78, 0.36], [88, 0.82]], [[52, 0.44], [60, 0.95]]]

var world: World

var _rng := RandomNumberGenerator.new()
var _shapes: Array = []
var _wild: Array = []
var _mask: Image
var _meshes := {}
var _materials := {}
var _ground_mat: ShaderMaterial
var _grass: Array = []
var _grass_level := 1
var _noise_tex: ImageTexture


func setup(owner_world: World) -> void:
	world = owner_world
	_rng.seed = 77


func noise() -> ImageTexture:
	if _noise_tex == null:
		_noise_tex = _noise_texture(3, 0.02)
	return _noise_tex


# --- Sol ------------------------------------------------------------------------------

func ground_material() -> ShaderMaterial:
	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = load("res://scripts/world/ground.gdshader")
	_ground_mat.set_shader_parameter("lawn", load("res://assets/textures/lawn_diff.jpg"))
	_ground_mat.set_shader_parameter("lawn_nor", load("res://assets/textures/lawn_nor.jpg"))
	_ground_mat.set_shader_parameter("dry", load("res://assets/textures/grass_diff.jpg"))
	_ground_mat.set_shader_parameter("dirt", load("res://assets/textures/gravel_diff.jpg"))
	_ground_mat.set_shader_parameter("noise", noise())
	return _ground_mat


## Surface au sol où l'herbe ne pousse pas (route, dalle, maison...).
func footprint(points: Array) -> void:
	var poly := PackedVector2Array()
	for p: Vector3 in points:
		poly.append(Vector2(p.x, p.z))
	_shapes.append(poly)


func footprint_box(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var hx := basis * Vector3(size.x * 0.5, 0, 0)
	var hz := basis * Vector3(0, 0, size.z * 0.5)
	footprint([center - hx - hz, center + hx - hz, center + hx + hz, center - hx + hz])


## Friche : l'herbe haute y repousse, même sur une surface où elle ne pousse pas.
func wild(points: Array) -> void:
	var poly := PackedVector2Array()
	for p: Vector3 in points:
		poly.append(Vector2(p.x, p.z))
	_wild.append(poly)


func _build_mask() -> Image:
	var w := int(HALF.x * 2.0 / CELL)
	var h := int(HALF.y * 2.0 / CELL)
	var img := Image.create(w, h, false, Image.FORMAT_L8)
	img.fill(Color.BLACK)
	for poly: PackedVector2Array in _shapes:
		_fill(img, poly, Color.WHITE)
	return img


func _fill(img: Image, poly: PackedVector2Array, ink: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for p in poly:
		low = low.min(p)
		high = high.max(p)
	var y0 := maxi(0, int((low.y + HALF.y) / CELL))
	var y1 := mini(h - 1, int((high.y + HALF.y) / CELL))
	for y in range(y0, y1 + 1):
		var wz := (y + 0.5) * CELL - HALF.y
		var cuts: Array = []
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			if (a.y <= wz and b.y > wz) or (b.y <= wz and a.y > wz):
				cuts.append(a.x + (wz - a.y) / (b.y - a.y) * (b.x - a.x))
		cuts.sort()
		for k in range(0, cuts.size() - 1, 2):
			var x0 := maxi(0, int(ceil((cuts[k] + HALF.x) / CELL - 0.5)))
			var x1 := mini(w - 1, int(floor((cuts[k + 1] + HALF.x) / CELL - 0.5)))
			if x1 >= x0:
				img.fill_rect(Rect2i(x0, y, x1 - x0 + 1, 1), ink)


func _blocked(x: float, z: float, margin: float) -> bool:
	for d in [Vector2.ZERO, Vector2(margin, 0), Vector2(-margin, 0), Vector2(0, margin), Vector2(0, -margin)]:
		var px := int((x + d.x + HALF.x) / CELL)
		var py := int((z + d.y + HALF.y) / CELL)
		if px < 0 or py < 0 or px >= _mask.get_width() or py >= _mask.get_height():
			return true
		if _mask.get_pixel(px, py).r > 0.3:
			return true
	return false


## À appeler quand tout le reste est construit.
func finish() -> void:
	_mask = _build_mask()
	var soft: Image = _mask.duplicate()
	for i in 3:
		soft.resize(soft.get_width() / 2, soft.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	soft.resize(_mask.get_width(), _mask.get_height(), Image.INTERPOLATE_BILINEAR)
	var edges := ImageTexture.create_from_image(soft)
	_ground_mat.set_shader_parameter("soft_mask", edges)
	_wild_bushes()
	for poly: PackedVector2Array in _wild:
		_fill(_mask, poly, Color(0.1, 0.1, 0.1))          # lu par grass.gdshader
	world.region.finish()
	_build_grass(ImageTexture.create_from_image(_mask), edges)


# --- Herbe en 3D ----------------------------------------------------------------------

## Quatre volants penchés chacun vers l'extérieur : vus d'en haut, les brins s'ouvrent au lieu de dessiner une étoile.
## La normale des sommets du haut donne le côté où le volant penche (voir grass.gdshader).
func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 4:
		var turn: float = TAU * k / 4.0 + [0.0, 0.35, -0.25, 0.2][k]
		var out := Vector3(cos(turn), 0, sin(turn))
		var r := Vector3(-out.z, 0, out.x) * 0.17
		var at: Vector3 = out * [0.10, 0.03, 0.12, 0.06][k] + r * [0.35, -0.5, -0.2, 0.45][k]
		var up := Vector3(0, 0.30, 0)
		var corners := [at - r, at + r, at + r + up, at - r + up]
		var u: float = [0.0, 0.36, 0.18, 0.0][k]
		var uvs := [Vector2(u, 1), Vector2(u + 0.64, 1), Vector2(u + 0.64, 0), Vector2(u, 0)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uvs[i])
			st.set_normal(out if i >= 2 else Vector3.UP)
			st.add_vertex(corners[i])
	st.index()
	return st.commit()


## Deux grilles : une serrée autour de la caméra, une plus large et plus lâche au-delà.
func _build_grass(mask: Texture2D, edges: Texture2D) -> void:
	var mesh := _tuft_mesh()
	for ring in 2:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://scripts/world/grass.gdshader")
		mat.set_shader_parameter("tuft", load("res://assets/world/grass_tuft.png"))
		mat.set_shader_parameter("lawn", load("res://assets/textures/lawn_diff.jpg"))
		mat.set_shader_parameter("dry", load("res://assets/textures/grass_diff.jpg"))
		mat.set_shader_parameter("mask", mask)
		mat.set_shader_parameter("soft_mask", edges)
		mat.set_shader_parameter("noise", noise())
		world.region.feed_grass(mat)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.layers = 2  # ignorée par les reflets
		mmi.custom_aabb = AABB(Vector3(-1100, -10, -1300), Vector3(2200, 260, 2200))
		add_child(mmi)
		_grass.append(mmi)
	_fill_grass()


func _fill_grass() -> void:
	var sizes: Array = GRASS[_grass_level]
	for ring in 2:
		var mm: MultiMesh = _grass[ring].multimesh
		var side: int = sizes[ring][0]
		var spacing: float = sizes[ring][1]
		mm.instance_count = side * side
		for i in mm.instance_count:
			mm.set_instance_transform(i, Transform3D.IDENTITY)
		var mat: ShaderMaterial = _grass[ring].material_override
		mat.set_shader_parameter("side", side)
		mat.set_shader_parameter("spacing", spacing)
		mat.set_shader_parameter("inner", 0.0 if ring == 0 else sizes[0][0] * sizes[0][1] * 0.5)
		mat.set_shader_parameter("grow", 1.0 if ring == 0 else 1.75)


func set_quality(level: int) -> void:
	level = Graphics.tier(level)
	world.region.set_quality(level)
	if level != _grass_level:
		_grass_level = level
		if not _grass.is_empty():
			_fill_grass()


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _grass.is_empty():
		return
	# les grilles sont avancées dans la direction du regard : moins d'herbe perdue dans le dos
	var ahead := -cam.global_basis.z
	var sizes: Array = GRASS[_grass_level]
	var reach: float = sizes[0][0] * sizes[0][1] * 0.26
	var at := cam.global_position + Vector3(ahead.x, 0, ahead.z) * reach
	var pressed := PackedVector4Array()
	for car: Node3D in get_tree().get_nodes_in_group("roulants"):
		if pressed.size() < 6 and car.global_position.distance_squared_to(at) < 500.0:
			var p := car.global_position
			var f := car.global_basis.z
			pressed.append(Vector4(p.x, p.z, f.x, f.z))
	while pressed.size() < 6:
		pressed.append(Vector4(1e6, 1e6, 0, 1))
	for mmi: MultiMeshInstance3D in _grass:
		var mat: ShaderMaterial = mmi.material_override
		mat.set_shader_parameter("center", Vector2(at.x, at.z))
		mat.set_shader_parameter("cars", pressed)


# --- Arbres et haies ------------------------------------------------------------------

func _noise_texture(seed_value: int, frequency: float) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = frequency
	var img := noise.get_seamless_image(256, 256)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Un arbre avec son tronc infranchissable.
func tree(kind: String, pos: Vector3, size: float) -> void:
	if world.region.road_distance(pos.x, pos.z) < 2.6:
		return
	world.region.add_plant(kind, pos, size, _rng.randf_range(0.0, TAU), _rng.randf_range(0.85, 1.08))
	var trunk := 0.5 * size
	world._solid_box(pos + Vector3(0, 1.5 * size, 0), Vector3(trunk, 3.0 * size, trunk))


func bush(pos: Vector3, size: float) -> void:
	world.region.add_plant("bush", pos, size, _rng.randf_range(0.0, TAU), _rng.randf_range(0.9, 1.08))


func hedge(a: Vector3, b: Vector3, height := 1.15) -> void:
	var length := a.distance_to(b)
	var count := int(length / 0.7) + 1
	for i in count:
		var p := a.lerp(b, (i + 0.5) / count) + Vector3(_rng.randf_range(-0.07, 0.07), 0, _rng.randf_range(-0.07, 0.07))
		bush(p, _rng.randf_range(0.9, 1.12) * height)
	var yaw := atan2(-(b.z - a.z), b.x - a.x)
	world._solid_box((a + b) / 2 + Vector3(0, height * 0.45, 0), Vector3(length, height * 0.9, 0.7), yaw)
	footprint_box((a + b) / 2, Vector3(length, 1.0, 0.9), yaw)


## Buissons semés au hasard dans les terrains vagues, loin des routes et des bâtiments.
func _wild_bushes() -> void:
	var placed := 0
	var tries := 0
	while placed < 90 and tries < 1500:
		tries += 1
		var x := _rng.randf_range(-HALF.x + 8, HALF.x - 8)
		var z := _rng.randf_range(-HALF.y + 8, HALF.y - 8)
		if _blocked(x, z, 4.0) or World.Homes.ZONE.has_point(Vector2(x, z)) or World.GARAGE_ZONE.grow(8).has_point(Vector2(x, z)):
			continue
		placed += 1
		for k in _rng.randi_range(1, 3):
			bush(Vector3(x + _rng.randf_range(-1.2, 1.2), 0, z + _rng.randf_range(-1.2, 1.2)), _rng.randf_range(0.6, 1.5))


# --- Objets ---------------------------------------------------------------------------

## Objet 3D prêt à poser (Poly Haven). "tilt" couche l'objet, "solid" le rend infranchissable.
func prop(id: String, pos: Vector3, yaw := 0.0, tilt := Vector3.ZERO, size := 1.0, solid := false) -> Node3D:
	if not _meshes.has(id):
		_meshes[id] = load("res://assets/props/%s/%s_1k.gltf" % [id, id])
	var node: Node3D = (_meshes[id] as PackedScene).instantiate()
	node.position = pos
	node.rotation = Vector3(tilt.x, yaw, tilt.z)
	node.scale = Vector3.ONE * size
	add_child(node)
	var total := AABB()
	var first := true
	for m: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var reach := m.mesh.get_aabb().get_longest_axis_size() * size
		m.visibility_range_end = clampf(reach * 70.0, 35.0, 130.0)
		m.lod_bias = 0.55
		if reach < 0.6:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var t := Transform3D()
		var cur: Node = m
		while cur != node:
			t = (cur as Node3D).transform * t
			cur = cur.get_parent()
		var box: AABB = t * m.mesh.get_aabb()
		total = box if first else total.merge(box)
		first = false
	if solid:
		var center := node.transform * total.get_center()
		var extent := (Basis.from_euler(Vector3(tilt.x, 0, tilt.z)) * total.size).abs() * size
		world._solid_box(center, extent, yaw)
		footprint_box(Vector3(center.x, 0, center.z), extent, yaw)
	return node
