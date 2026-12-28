class_name Places
extends Node3D
## Les lieux de la région : zone d'activité, station-service, belvédère, carrière, hameau,
## panneaux routiers, affiches et bottes de paille.

const CityPlan := preload("res://scripts/world/city_plan.gd")
const Ruins := preload("res://scripts/world/ruins.gd")

var world: World
var region: Region
var lamps: Array = []                   # têtes de lampadaires [position, portée]
var drift_center := Vector3(790, 14.03, -497)
var station_point := Vector3(320, 0.6, 426)
var shop_point := Vector3(706, 14.05, -388)
var quarry_center := Vector3(-300, 1.65, 262)
var ruins: Ruins                         # les lieux abandonnés
var belvedere_point := Vector3(-474, 121.05, -900)

var _mb: MeshBuilder
var _root: Node3D
var _solid: StaticBody3D
var _flat_faces := PackedVector3Array()
var _soft_faces := PackedVector3Array()
var _materials := {}
var _rng := RandomNumberGenerator.new()


func setup(owner_world: World) -> void:
	world = owner_world
	region = world.region
	_rng.seed = 404
	_solid = StaticBody3D.new()
	add_child(_solid)
	_place("Zone", _activity_zone)
	_place("Station", _station)
	_place("Belvedere", _belvedere)
	_place("Carriere", _quarry)
	_place("Granges", _hamlet)
	_place("Casse", _scrapyard)
	_place("Bords", _roadside)
	_bales()
	ruins = Ruins.new()
	add_child(ruins)
	ruins.setup(world, self)
	world._commit_surface(_flat_faces, "Road")
	world._commit_surface(_soft_faces, "Dirt")


# --- Outils ------------------------------------------------------------------------------

## Chaque lieu a sa propre géométrie : le moteur ne dessine que celui qu'on voit.
func _place(label: String, builder: Callable) -> void:
	_mb = MeshBuilder.new()
	_root = Node3D.new()
	_root.name = label
	add_child(_root)
	var village := world._mb
	world._mb = _mb
	builder.call()
	world._mb = village
	_mb.commit(_root)


func _mat(id: String) -> Material:
	if world._mats.has(id):
		return world._mats[id]
	if not _materials.has(id):
		var made: Material
		match id:
			"floor":
				made = world._textured("concrete", 0.12, Color(0.80, 0.80, 0.78), 0.8)
			"cladding":
				made = world._textured("metal", 0.35, Color(0.72, 0.76, 0.80), 0.5)
			"cladding_dark":
				made = world._textured("metal", 0.35, Color(0.30, 0.33, 0.37), 0.5)
			"rock":
				made = world._textured("rock", 0.18, Color(0.95, 0.93, 0.88), 0.95)
			"box_red":
				made = world._textured("metal", 0.5, Color(0.55, 0.12, 0.08), 0.6)
			"box_blue":
				made = world._textured("metal", 0.5, Color(0.10, 0.22, 0.42), 0.6)
			"box_green":
				made = world._textured("metal", 0.5, Color(0.12, 0.32, 0.20), 0.6)
			"box_orange":
				made = world._textured("metal", 0.5, Color(0.70, 0.32, 0.07), 0.6)
			"straw":
				made = world._textured("grass", 0.9, Color(1.72, 1.62, 1.36), 1.0)
			"old_rust":
				made = world._textured("rust", 0.35, Color(0.40, 0.33, 0.30), 0.95)
			"light":
				made = world._glowing(Color(1.0, 0.95, 0.85), 1.2)
			_:
				made = world._flat(Color.MAGENTA)
		_materials[id] = made
	return _materials[id]


func box(mat: String, center: Vector3, size: Vector3, yaw := 0.0, solid := true) -> void:
	_mb.box(_mat(mat), center, size, yaw)
	if solid:
		solid_box(center, size, yaw)


func solid_box(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = center
	cs.rotation.y = yaw
	_solid.add_child(cs)


func slab(mat: String, x0: float, x1: float, z0: float, z1: float, y: float, soft := false) -> void:
	var a := Vector3(x0, y, z0)
	var b := Vector3(x0, y, z1)
	var c := Vector3(x1, y, z1)
	var d := Vector3(x1, y, z0)
	# découpée : une grande dalle d'un seul tenant s'éclaire mal
	var nx := maxi(1, int((x1 - x0) / 32.0))
	var nz := maxi(1, int((z1 - z0) / 32.0))
	for j in nz:
		for i in nx:
			var u0 := lerpf(x0, x1, float(i) / nx)
			var u1 := lerpf(x0, x1, float(i + 1) / nx)
			var v0 := lerpf(z0, z1, float(j) / nz)
			var v1 := lerpf(z0, z1, float(j + 1) / nz)
			_mb.quad(_mat(mat), Vector3(u0, y, v0), Vector3(u0, y, v1), Vector3(u1, y, v1), Vector3(u1, y, v0))
	(_soft_faces if soft else _flat_faces).append_array(PackedVector3Array([a, c, b, a, d, c]))


func disc(mat: String, center: Vector3, radius: float, soft := true, segments := 40) -> void:
	for i in segments:
		var p := center + Vector3(cos(TAU * i / segments), 0, sin(TAU * i / segments)) * radius
		var q := center + Vector3(cos(TAU * (i + 1) / segments), 0, sin(TAU * (i + 1) / segments)) * radius
		_mb.tri(_mat(mat), center, q, p)
		(_soft_faces if soft else _flat_faces).append_array(PackedVector3Array([center, p, q]))


func line(x0: float, z0: float, x1: float, z1: float, y: float, width := 0.12) -> void:
	var a := Vector3(x0, y + 0.012, z0)
	var b := Vector3(x1, y + 0.012, z1)
	var r := (b - a).cross(Vector3.UP).normalized() * width * 0.5
	_mb.quad(_mat("line"), a - r, a + r, b + r, b - r)


func image(id: String, at: Vector3, size: Vector2, yaw: float, lit := false, range_end := 500.0) -> MeshInstance3D:
	var key := "img_" + id + ("_lit" if lit else "")
	if not _materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/panneaux/%s.png" % id)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.roughness = 0.45
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if lit:
			m.emission_enabled = true
			m.emission_texture = m.albedo_texture
			m.emission_energy_multiplier = 0.35
		_materials[key] = m
	var quad := QuadMesh.new()
	quad.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = _materials[key]
	mi.position = at
	mi.rotation.y = yaw
	mi.visibility_range_end = range_end
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## Panneau routier au bord d'une route : "forward" = tourné vers ceux qui avancent dans le sens de la route.
func sign_post(road_id: String, meters: float, forward: bool, images: Array, height := 1.5, out := 1.5) -> void:
	var road: Dictionary = region.roads[road_id]
	var i := clampi(int(meters / 4.0), 1, road.points.size() - 2)
	var d: Vector3 = (road.points[i + 1] - road.points[i - 1]).normalized()
	if not forward:
		d = -d
	d.y = 0
	d = d.normalized()
	var right := d.cross(Vector3.UP)
	var at: Vector3 = road.points[i] + right * (road.width * 0.5 + out)
	post(at + Vector3(0, -0.2, 0), atan2(-d.x, -d.z), images, height)


func post(at: Vector3, yaw: float, images: Array, height := 1.5) -> void:
	var facing := Basis(Vector3.UP, yaw)
	var y := height
	var top := height
	for entry in images:
		var id: String = entry if entry is String else entry[0]
		var size: Vector2 = Vector2(0.85, 0.85) if entry is String else entry[1]
		if id.begins_with("danger") or id == "cedez":
			size.y *= 0.906
		image(id, at + Vector3(0, y + size.y * 0.5, 0) + facing * Vector3(0, 0, 0.045), size, yaw, false, 260.0)
		_mb.box(_mat("zinc"), at + Vector3(0, y + size.y * 0.5, 0) + facing * Vector3(0, 0, 0.022), Vector3(size.x * 0.55, size.y * 0.5, 0.02), yaw)
		top = y + size.y
		y += size.y + 0.06
	_mb.box(_mat("zinc"), at + Vector3(0, top * 0.5, 0), Vector3(0.06, top, 0.035), yaw)


func mast(at: Vector3, height := 9.0, solid := true) -> void:
	_mb.cylinder(_mat("steel"), at, 0.11, height, 8)
	_mb.box(_mat("black"), at + Vector3(0, height, 0), Vector3(1.9, 0.16, 0.5))
	_mb.box(_mat("lamp_glass"), at + Vector3(0, height - 0.09, 0), Vector3(1.7, 0.03, 0.4))
	lamps.append([at + Vector3(0, height - 0.3, 0), 26.0])
	if solid:
		solid_box(at + Vector3(0, 1.5, 0), Vector3(0.26, 3.0, 0.26))


func hall(center: Vector3, size: Vector3, wall: String, doors: int, sign_id := "", face := 1.0) -> void:
	box(wall, center + Vector3(0, size.y * 0.5, 0), size)
	_mb.box(_mat("cladding_dark"), center + Vector3(0, size.y + 0.15, 0), Vector3(size.x + 0.5, 0.3, size.z + 0.5))
	_mb.box(_mat("floor"), center + Vector3(0, 0.45, 0), Vector3(size.x + 0.12, 0.9, size.z + 0.12))
	var z: float = center.z + face * (size.z * 0.5 + 0.03)
	for k in doors:
		var x := center.x - size.x * 0.5 + size.x * (k + 0.5) / doors
		_mb.box(_mat("white"), Vector3(x, center.y + 2.1, z), Vector3(4.2, 4.2, 0.08))
		for r in 7:
			_mb.box(_mat("steel"), Vector3(x, center.y + 0.4 + r * 0.6, z + face * 0.05), Vector3(4.1, 0.03, 0.03))
	var bands := int(size.x / 5.0)
	for k in bands:
		_mb.box(_mat("window"), Vector3(center.x - size.x * 0.5 + size.x * (k + 0.5) / bands, center.y + size.y - 1.3, z), Vector3(3.2, 0.9, 0.06))
	if sign_id != "":
		image(sign_id, Vector3(center.x, center.y + size.y - 2.9, z + face * 0.1), Vector2(minf(size.x * 0.5, 14.0), minf(size.x * 0.5, 14.0) * 0.156), 0.0 if face > 0 else PI)


func container(at: Vector3, yaw: float, color: String) -> void:
	box(color, at + Vector3(0, 1.3, 0), Vector3(2.44, 2.59, 6.06), yaw)
	var b := Basis(Vector3.UP, yaw)
	for s in [-1.0, 1.0]:
		for k in 14:
			_mb.box(_mat(color), at + b * Vector3(s * 1.24, 1.3, -2.8 + k * 0.43), Vector3(0.05, 2.35, 0.2), yaw)
	for e in [-1.0, 1.0]:
		_mb.box(_mat("steel"), at + b * Vector3(-0.4, 1.3, e * 3.05), Vector3(0.05, 2.3, 0.05), yaw)
		_mb.box(_mat("steel"), at + b * Vector3(0.4, 1.3, e * 3.05), Vector3(0.05, 2.3, 0.05), yaw)


func fence(a: Vector3, b: Vector3) -> void:
	var length := a.distance_to(b)
	var yaw := atan2(-(b.z - a.z), b.x - a.x)
	var count := int(length / 2.5)
	for i in count + 1:
		_mb.box(_mat("zinc"), a.lerp(b, float(i) / count) + Vector3(0, 1.0, 0), Vector3(0.06, 2.0, 0.06), yaw)
	for h in [0.25, 0.7, 1.15, 1.6, 1.95]:
		_mb.beam(_mat("zinc"), a + Vector3(0, h, 0), b + Vector3(0, h, 0), 0.025)
	solid_box((a + b) * 0.5 + Vector3(0, 1.0, 0), Vector3(length, 2.0, 0.12), yaw)


# --- Zone d'activité des Quatre-Vents -------------------------------------------------------

func _activity_zone() -> void:
	var y := 14.0
	slab("asphalt", 632, 888, -548, -332, y)
	# Rue centrale : entrée ouest, sortie sud vers la nationale
	for x in range(640, 792, 13):
		line(x, -448, x + 3.0, -448, y)
	for z in range(-436, -336, 13):
		line(800, z, 800, z + 3.0, y)
	hall(Vector3(676, y, -404), Vector3(52, 9, 30), "cladding", 4, "halle", 1.0)
	hall(Vector3(742, y, -404), Vector3(44, 7, 26), "cladding_dark", 3, "pieces", 1.0)
	hall(Vector3(850, y, -392), Vector3(50, 10, 64), "cladding", 5, "fonderie", 1.0)
	hall(Vector3(676, y, -352), Vector3(46, 7, 20), "brick", 3, "", -1.0)
	# Cheminée et cuves de la fonderie
	_mb.cylinder(_mat("brick"), Vector3(868, y, -432), 1.7, 26.0, 18)
	solid_box(Vector3(868, y + 3, -432), Vector3(3.2, 6, 3.2))
	for k in 3:
		_mb.cylinder(_mat("white"), Vector3(836 + k * 6.5, y, -431), 2.6, 8.0, 20)
		solid_box(Vector3(836 + k * 6.5, y + 2, -431), Vector3(4.6, 4, 4.6))
	# Conteneurs
	var colors := ["box_red", "box_blue", "box_green", "box_orange"]
	for k in 7:
		for level in (2 if k % 3 != 1 else 1):
			container(Vector3(646 + k * 3.0, y + level * 2.6, -536), 0.0, colors[(k + level) % 4])
	for k in 4:
		container(Vector3(882, y, -470 - k * 7.0), 0.0, colors[k])
	container(Vector3(720, y, -356), 0.6, "box_orange")
	container(Vector3(727, y, -350), 1.5, "box_blue")
	# Places de parking devant le magasin de pièces
	for k in 13:
		line(722 + k * 2.6, -387, 722 + k * 2.6, -382, y)
	# Grand parking vide : l'endroit rêvé pour glisser
	for row in 3:
		for k in 27:
			line(712 + k * 5.4, -528 + row * 28.0, 712 + k * 5.4, -523 + row * 28.0, y)
		line(712, -528 + row * 28.0, 852.4, -528 + row * 28.0, y)
	for p in [Vector3(700, y, -544), Vector3(760, y, -544), Vector3(820, y, -544), Vector3(884, y, -544), Vector3(884, y, -500),
			Vector3(660, y, -470), Vector3(806, y, -420), Vector3(794, y, -362), Vector3(706, y, -372)]:
		mast(p)
	fence(Vector3(632.5, y, -547.5), Vector3(887.5, y, -547.5))
	fence(Vector3(887.5, y, -547.5), Vector3(887.5, y, -332.5))
	fence(Vector3(632.5, y, -547.5), Vector3(632.5, y, -460))
	fence(Vector3(632.5, y, -434), Vector3(632.5, y, -332.5))
	fence(Vector3(632.5, y, -332.5), Vector3(788, y, -332.5))
	fence(Vector3(814, y, -332.5), Vector3(887.5, y, -332.5))
	for p in [Vector3(657, y, -386), Vector3(702.5, y, -386.5), Vector3(703.4, y, -385.8), Vector3(822, y, -356)]:
		world.scenery.prop("barrel_03" if _rng.randf() < 0.5 else "Barrel_01", p, _rng.randf() * TAU, Vector3.ZERO, 1.0, true)
	for k in 5:
		world.scenery.prop("wooden_crate_02", Vector3(648 + k * 1.3, y, -386.3), _rng.randf() * 0.4, Vector3.ZERO, 1.0, true)


# --- Relais 107 --------------------------------------------------------------------------------

func _station() -> void:
	var y := 0.55
	slab("asphalt", 274, 366, 404.6, 456, y)
	# Auvent et pompes
	for px in [310.0, 330.0]:
		for pz in [421.0, 429.0]:
			box("white", Vector3(px, y + 2.5, pz), Vector3(0.35, 5.0, 0.35))
	_mb.box(_mat("white"), Vector3(320, y + 5.3, 425), Vector3(26, 0.7, 14))
	_mb.box(_mat("red"), Vector3(320, y + 5.3, 417.95), Vector3(26.1, 0.36, 0.1))
	_mb.box(_mat("red"), Vector3(320, y + 5.3, 432.05), Vector3(26.1, 0.36, 0.1))
	for lx in [312.0, 320.0, 328.0]:
		for lz in [421.5, 428.5]:
			_mb.box(_mat("light"), Vector3(lx, y + 4.93, lz), Vector3(1.6, 0.04, 0.8))
	lamps.append([Vector3(320, y + 4.6, 425), 18.0])
	for px in [314.0, 326.0]:
		box("floor", Vector3(px, y + 0.09, 425), Vector3(1.3, 0.18, 8.0))
		for pz in [423.0, 427.0]:
			box("white", Vector3(px, y + 0.98, pz), Vector3(0.62, 1.6, 1.0))
			_mb.box(_mat("red"), Vector3(px, y + 1.7, pz), Vector3(0.64, 0.3, 1.02))
			for s in [-1.0, 1.0]:
				_mb.box(_mat("window"), Vector3(px + s * 0.315, y + 1.36, pz), Vector3(0.02, 0.24, 0.6))
				_mb.box(_mat("black"), Vector3(px + s * 0.36, y + 1.0, pz + 0.36), Vector3(0.10, 0.34, 0.08))
				_mb.beam(_mat("black"), Vector3(px + s * 0.36, y + 0.9, pz + 0.36), Vector3(px + s * 0.40, y + 0.35, pz + 0.1), 0.035)
	# Boutique
	box("white", Vector3(320, y + 1.9, 448), Vector3(20, 3.8, 9))
	_mb.box(_mat("red"), Vector3(320, y + 3.55, 443.4), Vector3(20.4, 0.7, 0.35))
	image("station", Vector3(320, y + 3.55, 443.18), Vector2(5.0, 0.62), PI, true)
	for k in 5:
		_mb.box(_mat("window"), Vector3(312.4 + k * 3.0, y + 1.5, 443.46), Vector3(2.7, 2.3, 0.06))
	_mb.box(_mat("steel"), Vector3(327.6, y + 1.2, 443.46), Vector3(1.9, 2.4, 0.06))
	# Totem des prix, visible depuis la nationale
	box("cladding_dark", Vector3(280, y + 3.1, 410), Vector3(2.7, 6.2, 0.45), PI / 2)
	for s in [-1.0, 1.0]:
		image("totem", Vector3(280 + s * 0.24, y + 3.55, 410), Vector2(2.5, 4.7), PI / 2 * s, true, 600.0)
	# Gonflage, poubelles, places
	box("red", Vector3(343, y + 0.7, 441), Vector3(0.5, 1.4, 0.4))
	for k in 8:
		line(340 + k * 2.7, 449, 340 + k * 2.7, 454, y)
	for p in [Vector3(276, y, 453), Vector3(364, y, 453), Vector3(364, y, 408)]:
		mast(p, 7.0)
	world.scenery.prop("trashbag", Vector3(331.4, y, 443.0), 0.4)
	world.scenery.prop("metal_jerrycan_green", Vector3(343.6, y, 441.6), 0.7)


# --- Belvédère du Corbeau ---------------------------------------------------------------------

func _belvedere() -> void:
	var c := belvedere_point - Vector3(0, 0.03, 0)
	disc("gravel", c, 26.0)
	# muret de pierre du côté du vide
	for k in 26:
		var a := deg_to_rad(50.0 + k * 9.6)
		var p := c + Vector3(cos(a), 0, sin(a)) * 25.0
		box("stone", p + Vector3(0, 0.42, 0), Vector3(4.35, 0.84, 0.5), -a + PI / 2)
	for a in [110.0, 140.0, 205.0]:
		var r := deg_to_rad(a)
		world.scenery.prop("painted_wooden_bench", c + Vector3(cos(r), 0, sin(r)) * 22.0, -r - PI / 2, Vector3.ZERO, 1.35, true)
	# table d'orientation
	_mb.cylinder(_mat("stone"), c + Vector3(-19, 0, 8), 0.55, 0.95, 14)
	_mb.cylinder(_mat("zinc"), c + Vector3(-19, 0.95, 8), 0.85, 0.05, 20)
	solid_box(c + Vector3(-19, 0.5, 8), Vector3(1.2, 1.0, 1.2))
	image("col", c + Vector3(17.5, 1.9, -13.0), Vector2(2.6, 1.3), 0.95)
	for s in [-1.0, 1.0]:
		_mb.box(_mat("wood"), c + Vector3(17.5, 1.25, -13.0) + Basis(Vector3.UP, 0.95) * Vector3(s * 1.0, 0, -0.08), Vector3(0.12, 2.5, 0.12), 0.95)


# --- Carrière Blanche ---------------------------------------------------------------------------

func _heap(at: Vector3, radius: float, height: float, mat := "gravel") -> void:
	var rings := 5
	var seg := 16
	var rows: Array = []
	for i in rings + 1:
		var f := float(i) / rings
		var row := PackedVector3Array()
		for k in seg:
			var a := TAU * k / seg
			var r := radius * (1.0 - f) * (1.0 + 0.10 * sin(a * 3.0 + radius) + _rng.randf_range(-0.05, 0.05))
			row.append(at + Vector3(cos(a) * r, height * pow(f, 0.9), sin(a) * r))
		rows.append(row)
	for i in rings:
		for k in seg:
			var m := (k + 1) % seg
			_mb.quad(_mat(mat), rows[i][m], rows[i][k], rows[i + 1][k], rows[i + 1][m])
			_soft_faces.append_array(PackedVector3Array([rows[i][m], rows[i + 1][k], rows[i][k], rows[i][m], rows[i + 1][m], rows[i + 1][k]]))


func _boulder(at: Vector3, size: float) -> void:
	var points: Array = []
	for i in 5:
		var row: Array = []
		for k in 8:
			var a := TAU * k / 8.0
			var e := lerpf(-1.1, PI / 2, i / 4.0)
			row.append(at + Vector3(cos(a) * cos(e), sin(e) * 0.75 + 0.35, sin(a) * cos(e)) * size * _rng.randf_range(0.82, 1.12))
		points.append(row)
	for i in 4:
		for k in 8:
			var m := (k + 1) % 8
			_mb.quad(_mat("rock"), points[i][m], points[i][k], points[i + 1][k], points[i + 1][m])
	solid_box(at + Vector3(0, size * 0.4, 0), Vector3(size * 1.5, size * 1.5, size * 1.5), _rng.randf() * TAU)


func _quarry() -> void:
	var c := quarry_center - Vector3(0, 0.03, 0)
	disc("gravel", c, 61.0, true, 56)
	for spot in [[Vector3(-40, 0, -22), 9.0, 5.5], [Vector3(-30, 0, -38), 7.0, 4.2], [Vector3(38, 0, -30), 10.0, 6.2], [Vector3(47, 0, 8), 6.5, 3.8]]:
		_heap(c + spot[0], spot[1], spot[2])
	for k in 22:
		var a := TAU * k / 22.0 + _rng.randf_range(-0.08, 0.08)
		if absf(wrapf(a - PI / 2, -PI, PI)) < 0.22:
			continue
		_boulder(c + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(54, 59), _rng.randf_range(0.9, 2.2))
	# Ancien concasseur : trémie et tapis roulant
	var m := c + Vector3(6, 0, -44)
	for s in [Vector3(-2, 0, -2), Vector3(2, 0, -2), Vector3(-2, 0, 2), Vector3(2, 0, 2)]:
		box("rust", m + s + Vector3(0, 3.0, 0), Vector3(0.35, 6.0, 0.35))
	_mb.box(_mat("rust"), m + Vector3(0, 6.9, 0), Vector3(5.2, 2.4, 5.2))
	_mb.box(_mat("box_orange"), m + Vector3(0, 8.4, 0), Vector3(6.4, 0.7, 6.4))
	_mb.beam(_mat("rust"), m + Vector3(3, 6.0, 0), m + Vector3(24, 0.6, 5), 1.1)
	_heap(m + Vector3(27, 0, 5.5), 5.0, 3.0)
	box("box_green", m + Vector3(-13, 1.3, 2), Vector3(6.0, 2.6, 2.5), 0.2)
	# Pneus : bordure de l'arène
	for k in 30:
		var a := TAU * k / 30.0
		if absf(wrapf(a - PI / 2, -PI, PI)) < 0.16:
			continue
		var p := c + Vector3(cos(a), 0, sin(a)) * 34.0
		for level in 2:
			world.scenery.prop("old_tyre", p + Vector3(0, 0.12 + level * 0.19, 0), _rng.randf() * TAU, Vector3(PI / 2, 0, 0), 1.25)
		solid_box(p + Vector3(0, 0.25, 0), Vector3(0.75, 0.5, 0.75))
	for p in [Vector3(-30, 0, 30), Vector3(30, 0, 30), Vector3(0, 0, -36)]:
		mast(c + p, 8.0)


# --- La casse de Gérard --------------------------------------------------------------------------

func _scrapyard() -> void:
	world.yard = Scrapyard.new()
	_root.add_child(world.yard)
	world.yard.setup(world, self)


# --- Les Granges ----------------------------------------------------------------------------------

func _hamlet() -> void:
	var y := 14.4
	slab("gravel", -660, -618, 34, 78, y, true)
	world._house(Vector3(-667, y, 48), 12.0, 8.5, 2, PI / 2, "stone", "shutter_blue")
	world._house(Vector3(-648, y, 85), 13.0, 8.0, 1, PI, "stone", "shutter_red")
	world._house(Vector3(-612, y, 80), 10.0, 8.0, 2, PI, "plaster_ochre", "shutter_green")
	# grange : murs de pierre, grand portail, foin
	box("stone", Vector3(-608, y + 3.0, 52), Vector3(11, 6.0, 18))
	_mb.gable_roof(_mat("roof"), _mat("stone"), Vector3(-608, y + 6.0, 52), 18, 11, 3.4, PI / 2)
	_mb.box(_mat("wood"), Vector3(-613.55, y + 2.1, 52), Vector3(0.12, 4.2, 4.6))
	_mb.box(_mat("black"), Vector3(-613.52, y + 2.0, 52), Vector3(0.1, 3.9, 0.08))
	for k in 5:
		_bale(Vector3(-617.5, y + 0.6, 62 + k * 1.45), PI / 2)
	for k in 3:
		_bale(Vector3(-617.5, y + 1.65, 63.4 + k * 1.45), PI / 2)
	world.scenery.prop("covered_car", Vector3(-655, y, 71), 1.9, Vector3.ZERO, 1.0, true)
	world.scenery.prop("barrel_03", Vector3(-659, y, 58), 0.0, Vector3.ZERO, 1.0, true)
	world.scenery.prop("wooden_crate_02", Vector3(-616, y, 41), 0.3, Vector3.ZERO, 1.0, true)
	mast(Vector3(-632, y, 36), 6.0)


func _bale(at: Vector3, yaw: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var seg := 14
	for k in seg:
		var a0 := TAU * k / seg
		var a1 := TAU * (k + 1) / seg
		var p := b * Vector3(0, cos(a0) * 0.62, sin(a0) * 0.62)
		var q := b * Vector3(0, cos(a1) * 0.62, sin(a1) * 0.62)
		var w := b * Vector3(0.6, 0, 0)
		_mb.quad(_mat("straw"), at + p - w, at + p + w, at + q + w, at + q - w)
		_mb.tri(_mat("straw"), at + w, at + q + w, at + p + w)
		_mb.tri(_mat("straw"), at - w, at + p - w, at + q - w)
	solid_box(at, Vector3(1.2, 1.1, 1.1), yaw)


# --- Bords de route ---------------------------------------------------------------------------------

func _hoarding(id: String, road_id: String, meters: float, forward: bool) -> void:
	var road: Dictionary = region.roads[road_id]
	var i := clampi(int(meters / 4.0), 1, road.points.size() - 2)
	var d: Vector3 = (road.points[i + 1] - road.points[i - 1]).normalized() * (1.0 if forward else -1.0)
	var right := Vector3(-d.z, 0, d.x).normalized()
	var at: Vector3 = road.points[i] + right * (road.width * 0.5 + 9.0)
	at.y = region.height(at.x, at.z)
	var yaw := atan2(-d.x, -d.z) - 0.22
	var b := Basis(Vector3.UP, yaw)
	image(id, at + Vector3(0, 2.75, 0), Vector2(4.8, 2.4), yaw, false, 420.0)
	_mb.box(_mat("wood"), at + Vector3(0, 2.75, 0) - b * Vector3(0, 0, 0.06), Vector3(5.0, 2.6, 0.08), yaw)
	for s in [-1.8, 1.8]:
		_mb.box(_mat("wood"), at + b * Vector3(s, 0, -0.14) + Vector3(0, 1.7, 0), Vector3(0.14, 4.4, 0.14), yaw)
		solid_box(at + b * Vector3(s, 0, -0.14) + Vector3(0, 1.0, 0), Vector3(0.2, 2.4, 0.2), yaw)


func _length(road_id: String) -> float:
	return (region.roads[road_id].points.size() - 1) * 4.0


func _roadside() -> void:
	var town := Vector2(1.5, 0.5)
	var way := Vector2(1.7, 0.385)
	var nat := _length("nationale")
	var col := _length("col")
	var zone := _length("zone")
	# Entrées et sorties du village
	for entry in [["col", 66.0, false], ["zone", 92.0, false], ["nationale", nat - 96.0, true], ["sud", 88.0, false]]:
		sign_post(entry[0], entry[1], entry[2], [["valbrune", town], "limite_50"], 1.35)
		sign_post(entry[0], entry[1], not entry[2], [["valbrune_fin", town]], 1.5)
	# Nationale
	sign_post("nationale", 80, true, ["limite_90"])
	sign_post("nationale", nat - 150, false, ["limite_90"])
	sign_post("nationale", 1010, true, [["dir_valbrune_d", way]], 1.7)
	sign_post("nationale", 1300, false, [["dir_valbrune_g", way]], 1.7)
	for m in [600.0, 1300.0, 2100.0]:
		sign_post("nationale", m, true, ["priorite"])
		sign_post("nationale", m + 60, false, ["priorite"])
	sign_post("nationale", 1410, true, [["dir_carriere_d", way]], 1.7)
	sign_post("nationale", 1590, false, [["dir_carriere_g", way]], 1.7)
	sign_post("nationale", nat - 720, true, [["dir_granges_d", way]], 1.7)
	sign_post("nationale", nat - 470, true, [["dir_col_g", way]], 1.7)
	# Zone
	sign_post("zone", zone - 170, true, [["dir_za_d", way], ["dir_col_g", way]], 1.4)
	sign_post("zone", 150, true, ["limite_70"])
	# Carrefours : cédez le passage et stop
	sign_post("col", col - 16, true, ["stop"])
	sign_post("sud", _length("sud") - 14, true, ["stop"])
	sign_post("carriere", 14, false, ["cedez"])
	sign_post("piste", 14, false, ["cedez"])
	sign_post("piste", _length("piste") - 14, true, ["cedez"])
	sign_post("hameau", 12, false, ["cedez"])
	sign_post("hameau", 30, true, [["granges", town]], 1.35)
	# Col : départ, dangers, virages en épingle, sommet
	sign_post("col", 130, true, [["dir_col_d", way]], 1.6)
	sign_post("col", 330, true, ["danger_lacets", "limite_50"])
	sign_post("col", 1790, false, ["danger_lacets", "danger_descente"])
	sign_post("col", 1690, true, [["dir_belvedere_g", way]], 1.7)
	sign_post("col", 1900, true, ["danger_descente"])
	_chevrons("col")
	_chevrons("zone")
	# Affiches
	_hoarding("pub_marcel", "nationale", 980, true)
	_hoarding("pub_huile", "nationale", 1700, true)
	_hoarding("pub_pneus", "nationale", 880, false)
	_hoarding("pub_marcel", "zone", 260, false)
	_hoarding("pub_pneus", "sud", 190, true)


## Balises à chevrons dans les virages serrés, face aux conducteurs des deux sens.
func _chevrons(road_id: String) -> void:
	var road: Dictionary = region.roads[road_id]
	var side := RoadMesh.rights(road.points, false)
	var i := 4
	while i < road.points.size() - 4:
		if road.curve[i] < 0.026:
			i += 1
			continue
		var a: Vector3 = road.points[i - 3]
		var b: Vector3 = road.points[i]
		var c: Vector3 = road.points[i + 3]
		var turn := 1.0 if (b.x - a.x) * (c.z - b.z) - (b.z - a.z) * (c.x - b.x) > 0.0 else -1.0
		# côté extérieur du virage, derrière la glissière
		var at: Vector3 = b - side[i] * turn * (road.width * 0.5 + 2.2)
		var inward := side[i] * turn
		var d := (c - a).normalized()
		for s in [1.0, -1.0]:
			var look: Vector3 = (inward * 0.55 - d * s).normalized()
			var way: float = turn * s
			post(at + d * s * 0.7 + Vector3(0, -0.25, 0), atan2(look.x, look.z), ["virage_droite" if way > 0 else "virage_gauche"], 0.75)
		i += 5


## Bottes de paille rondes dans les prés fauchés.
func _bales() -> void:
	var parcels := FileAccess.get_file_as_bytes(Region.DIR + "parcelles.bin")
	_place("Paille", func() -> void:
		var placed := 0
		var tries := 0
		while placed < 70 and tries < 9000:
			tries += 1
			var x := _rng.randf_range(-820, 900)
			var z := _rng.randf_range(-420, 640)
			if region.inside_village(x, z) or CityPlan.inside(x, z):
				continue
			var i := int((x - region.origin.x) / 2.0)
			var j := int((z - region.origin.y) / 2.0)
			var kind := parcels[j * region.n + i] / 255.0
			if kind < 0.26 or kind > 0.44:
				continue
			var d := region.road_distance(x, z)
			if d < 9.0 or d > 39.0:
				continue
			placed += 1
			_bale(Vector3(x, region.height(x, z) + 0.55, z), _rng.randf() * TAU))
