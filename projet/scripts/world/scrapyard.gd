class_name Scrapyard
extends Node3D
## La casse de Gérard, à la sortie du village, le long de l'avenue de la Gare : des montagnes de carcasses, des épaves dispersées au milieu,
## de gros tas de pièces à fouiller. Le plan (outils/plan_casse.py) garantit qu'une voiture peut sortir de partout.
## Une carcasse ne demande que deux objets à la carte graphique (outils/carcasses.py) ; la voiture entière, cent cinquante.

const PAINTS := [Color(0.42, 0.05, 0.04), Color(0.10, 0.16, 0.30), Color(0.62, 0.61, 0.56), Color(0.10, 0.22, 0.15), Color(0.32, 0.33, 0.34),
	Color(0.045, 0.045, 0.05), Color(0.50, 0.37, 0.08), Color(0.20, 0.30, 0.38), Color(0.34, 0.27, 0.19), Color(0.70, 0.70, 0.68)]
const NEAR := 25.0                        # au-delà, la carcasse simplifiée prend le relais
const SEEN := 230.0                       # plus loin, la clôture et les arbres cachent tout

const Y := 0.30                           # niveau du sol de la casse
const ZONE := Rect2(68, 200, 180, 144)
const GATE := Vector3(68, Y, 272)
const GERARD := Vector3(80.5, Y + 0.02, 288.3)
const OFFICE := Vector3(75, Y, 290.5)     # le conteneur bleu, porte au nord
const BATTERY := Vector3(79.4, Y + 0.002, 287.0)
const CAN := Vector3(72.0, Y + 0.008, 288.0)
## Montagnes de carcasses : x, z, rayon, hauteur.
const HILLS := [[88, 315, 12, 8], [117, 320, 14, 11], [148, 322, 15, 12], [179, 316, 13, 9], [208, 322, 15, 12.5], [235, 313, 10.5, 7],
	[113, 285, 11, 8], [141, 287, 12, 9.5], [170, 282, 13, 11], [201, 285, 12, 9], [230, 280, 13, 10.5],
	[99, 236, 13, 10], [131, 240, 14, 12], [162, 238, 13, 10], [193, 244, 14, 11.5], [226, 241, 14, 12.5],
	[82, 211, 8.5, 6], [116, 210, 8, 5.5], [147, 212, 9.5, 7], [178, 211, 8.5, 6], [209, 213, 10, 7.5], [238, 211, 8, 5.5]]
## Tas de pièces : x, z, rayon ; et où tombe ce qu'on en tire.
const HEAPS := [[100, 260, 4.6], [95, 281, 4.4], [77, 254, 4.2], [127, 264, 4.6], [154, 262, 4.4], [185, 266, 4.6]]
const SLOTS := [[[104.63, 257.32], [102.67, 264.63], [104.63, 262.68], [95.37, 262.68]], [[97.58, 276.54], [99.46, 283.57], [95.0, 275.85], [89.85, 281.0]],
	[[81.29, 251.53], [81.95, 254.0], [72.05, 254.0], [72.71, 256.48]], [[124.33, 268.63], [127.0, 269.35], [130.44, 259.9], [129.68, 268.63]],
	[[149.54, 259.43], [156.57, 266.46], [151.43, 266.46], [158.46, 259.43]], [[179.65, 266.0], [190.35, 266.0], [182.32, 261.37], [180.37, 263.32]]]
## Carcasses isolées entre les montagnes : x, z, orientation.
const LOOSE := [[227.8, 218.6, 2.95], [95.1, 288.2, 0.8], [71.3, 323.3, 1.32], [108.5, 338.6, 5.48], [121.3, 335.7, 3.39], [234.7, 298.3, 6.07],
	[96.4, 212.0, 1.89], [154.7, 300.2, 0.36], [74.1, 311.7, 2.3], [79.1, 228.0, 6.0], [105.2, 307.3, 5.84], [132.7, 275.4, 4.87], [77.4, 333.5, 0.57],
	[96.9, 298.1, 6.26], [141.3, 223.2, 2.37], [243.0, 335.5, 3.94], [133.9, 311.5, 4.87], [213.1, 292.3, 5.01], [222.4, 298.0, 6.13], [196.4, 206.8, 1.0],
	[109.1, 297.7, 3.96], [228.2, 203.1, 2.55], [119.5, 259.6, 0.72], [215.7, 254.6, 0.23], [172.1, 335.2, 5.14], [71.2, 217.9, 3.55], [136.4, 262.6, 1.42],
	[137.1, 335.6, 5.74], [242.3, 270.9, 1.8], [113.7, 239.9, 0.97], [243.1, 243.5, 3.82], [123.3, 276.6, 2.11], [151.8, 252.8, 4.68], [114.9, 265.9, 5.76]]
const SECTORS := 6                        # le pied d'une montagne est découpé en parts : de près, seule la part voisine est détaillée

static var _meshes := {}
static var _paint: ShaderMaterial
static var _rest: ShaderMaterial
static var _piled := {}

var spots: Array = []                     # où se posent les pièces à vendre
var heap_of: Array = []                   # le tas dont chacune sort

var _world: World
var _places: Places
var _hand := RandomNumberGenerator.new()
var _bag: Array = []
var _shade := {}                          # ombres, réunies par quartier de la casse
var _bits := [[], [], []]                 # morceaux épars : moteurs, portières, capots
var _pallets: Array[Transform3D] = []


static func library() -> Dictionary:
	if _meshes.is_empty():
		var root: Node = load("res://assets/world/carcasses.glb").instantiate()
		for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			_meshes[String(m.name)] = m.mesh
		root.free()
	return _meshes


static func paint() -> ShaderMaterial:
	if _paint == null:
		_paint = CarModel._shader("car_paint")
		_paint.set_shader_parameter("age", 0.95)
		_paint.set_shader_parameter("dirt_amount", 0.75)
		_paint.set_shader_parameter("gloss", 0.7)
		_paint.set_shader_parameter("metallic_flake", 0.05)
	return _paint


static func rest() -> ShaderMaterial:
	if _rest == null:
		_rest = ShaderMaterial.new()
		_rest.shader = load("res://shaders/carcasse.gdshader")
		_rest.set_shader_parameter("noise_texture", CarModel.noise())
		for key in ["corrosion", "rust_texture", "moss_texture"]:
			_rest.set_shader_parameter(key, load("res://assets/textures/" + CarModel.IMAGES["car_paint"][key]))
	return _rest


## Une carcasse ou un tas de pièces, avec sa teinte, sa rouille et sa mousse à elle.
static func shell(kind: String, color: Color, rust: float, growth: float, shift: float) -> MeshInstance3D:
	var near := _look(kind, color, rust, growth, shift)
	near.visibility_range_end = NEAR
	var small := _look("loin_" + kind, color, rust, growth, shift)
	small.visibility_range_begin = NEAR - 0.4
	small.visibility_range_end = SEEN
	near.add_child(small)
	return near


static func _look(kind: String, color: Color, rust: float, growth: float, shift: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = library()[kind]
	for i in node.mesh.get_surface_count():
		node.set_surface_override_material(i, paint() if node.mesh.surface_get_material(i).resource_name == "paint" else rest())
	node.set_instance_shader_parameter("part_offset", Vector3(0, 0, shift))
	node.set_instance_shader_parameter("panel_color", color)
	node.set_instance_shader_parameter("panel_rust", rust)
	node.set_instance_shader_parameter("panel_growth", growth)
	node.set_instance_shader_parameter("part_worn", rust)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.lod_bias = 0.6
	return node


func setup(world: World, places: Places) -> void:
	_world = world
	_places = places
	_hand.seed = 77
	places.slab("gravel", ZONE.position.x, ZONE.end.x, ZONE.position.y, ZONE.end.y, Y, true)
	_drive()
	_walls()
	_office()
	for hill: Array in HILLS:
		_hill(Vector3(hill[0], Y, hill[1]), hill[2], hill[3])
	for k in 3:
		var bits := _crowd("loin_" + ["tas_moteurs", "tas_portes", "tas_capots"][k], _bits[k], Vector3.ZERO, AABB(Vector3(ZONE.position.x, -1, ZONE.position.y), Vector3(ZONE.size.x, 4, ZONE.size.y)), 0.35)
		bits.visibility_range_end = 0.0
	for i in HEAPS.size():
		_heap(i)
	for spot: Array in LOOSE:
		_stack(Vector3(spot[0], Y, spot[1]), spot[2], 2 if _hand.randf() < 0.22 else 1)
	for row: Array in [[92.5, 203.0, 5], [130.0, 202.6, 6], [162.6, 202.4, 4], [193.5, 202.4, 6], [223.6, 202.2, 3]]:
		_pressed(Vector3(row[0], Y, row[1]), row[2])
	_clutter()
	for key in _shade:
		var cover := MeshInstance3D.new()
		cover.mesh = (_shade[key] as SurfaceTool).commit()
		cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		cover.visibility_range_end = 120.0
		cover.material_override = _shadow_material()
		add_child(cover)


## Y a-t-il la place de se tenir ici, à « room » mètres de tout obstacle ?
static func open_at(x: float, z: float, room: float) -> bool:
	if not ZONE.grow(-room).has_point(Vector2(x, z)):
		return absf(z - GATE.z) < 4.6 - room and x > GATE.x - 14.0 and x <= GATE.x + room
	for list: Array in [HILLS, HEAPS]:
		for o: Array in list:
			if Vector2(x - o[0], z - o[1]).length() < float(o[2]) + room:
				return false
	for o: Array in LOOSE:
		var local := Vector2(x - o[0], z - o[1]).rotated(o[2])
		if absf(local.x) < 0.95 + room and absf(local.y) < 2.15 + room:
			return false
	return not Rect2(71.9, 289.1, 6.2, 2.8).grow(room).has_point(Vector2(x, z)) and not Rect2(81.0, 290.3, 11.1, 1.5).grow(room).has_point(Vector2(x, z))


# --- Clôture, portail, bureau ---------------------------------------------------------------------

## De la chaussée au portail.
func _drive() -> void:
	var rows: Array = [Vector3(53.9, 0.235, 9.5), Vector3(57.5, 0.25, 6.6), Vector3(62.0, 0.28, 5.4), Vector3(68.2, Y + 0.006, 5.0)]
	for i in rows.size() - 1:
		var p: Vector3 = rows[i]
		var q: Vector3 = rows[i + 1]
		var a := Vector3(p.x, p.y, GATE.z - p.z)
		var b := Vector3(p.x, p.y, GATE.z + p.z)
		var c := Vector3(q.x, q.y, GATE.z + q.z)
		var d := Vector3(q.x, q.y, GATE.z - q.z)
		_places._mb.quad(_world._mats["gravel"], a, b, c, d)
		_places._soft_faces.append_array(PackedVector3Array([a, c, b, a, d, c]))


func _walls() -> void:
	var x0 := ZONE.position.x
	var x1 := ZONE.end.x
	var z0 := ZONE.position.y
	var z1 := ZONE.end.y
	for run: Array in [[Vector2(x0, z0), Vector2(x1, z0)], [Vector2(x1, z0), Vector2(x1, z1)], [Vector2(x1, z1), Vector2(x0, z1)],
			[Vector2(x0, z1), Vector2(x0, GATE.z + 5.0)], [Vector2(x0, GATE.z - 5.0), Vector2(x0, z0)]]:
		var a := Vector3(run[0].x, Y - 0.15, run[0].y)
		var b := Vector3(run[1].x, Y - 0.15, run[1].y)
		var length := a.distance_to(b)
		var yaw := atan2(-(b.z - a.z), b.x - a.x)
		var count := int(length / 2.5) + 1
		for i in count:
			var height := _hand.randf_range(2.0, 2.5)
			_places._mb.box(_world._mats["rust" if _hand.randf() < 0.30 else "metal"], a.lerp(b, (i + 0.5) / count) + Vector3(0, height * 0.5, 0),
				Vector3(length / count - 0.04, height, 0.08), yaw)
		_places.solid_box((a + b) * 0.5 + Vector3(0, 1.2, 0), Vector3(length, 2.6, 0.2), yaw)
	for side: float in [-5.0, 5.0]:
		_places.box("steel", GATE + Vector3(0, 2.4, side), Vector3(0.28, 4.8, 0.28))
	_places.box("rust", GATE + Vector3(0, 4.75, 0), Vector3(0.14, 1.1, 10.6), 0.0, false)
	_world._sign_text("CASSE GÉRARD", GATE + Vector3(-0.10, 4.75, 0), -PI / 2, 0.0092)
	_world._sign_text("Pièces · Épaves · Métaux", GATE + Vector3(-0.17, 2.0, 7.3), -PI / 2, 0.0024, Color(0.95, 0.93, 0.86))
	_places.mast(GATE + Vector3(3.0, 0, -7.5), 8.0)
	_places.mast(Vector3(93.5, Y, 292.6), 8.0)


## Le bureau : un conteneur bleu, sa porte et sa fenêtre côté cour.
func _office() -> void:
	var mats: Dictionary = _world._mats
	var mb: MeshBuilder = _places._mb
	var o := OFFICE
	_places.box("blue", o + Vector3(0, 1.3, 0), Vector3(6.0, 2.6, 2.6))
	mb.box(mats["window"], o + Vector3(-1.2, 1.5, -1.38), Vector3(1.4, 0.9, 0.05))
	mb.box(mats["frame"], o + Vector3(1.4, 1.07, -1.36), Vector3(1.05, 2.14, 0.05))
	mb.box(mats["steel"], o + Vector3(1.4, 1.04, -1.385), Vector3(0.93, 2.04, 0.05))
	mb.box(mats["black"], o + Vector3(1.03, 1.02, -1.43), Vector3(0.13, 0.03, 0.05))
	for k in 24:                             # tôle ondulée, sauf devant la porte et la fenêtre
		var x := -2.86 + k * 0.249
		mb.box(mats["blue"], o + Vector3(x, 1.3, 1.33), Vector3(0.12, 2.3, 0.06))
		if absf(x - 1.4) > 0.55 and absf(x + 1.2) > 0.80:
			mb.box(mats["blue"], o + Vector3(x, 1.3, -1.33), Vector3(0.12, 2.3, 0.06))
		if k < 10:
			for side: float in [-3.03, 3.03]:
				mb.box(mats["blue"], o + Vector3(side, 1.3, -1.12 + k * 0.249), Vector3(0.06, 2.3, 0.12))
	for z: float in [-1.32, 1.32]:           # longerons rouillés
		for y: float in [0.08, 2.54]:
			mb.box(mats["rust"], o + Vector3(0, y, z), Vector3(6.12, 0.14, 0.10))
	_world._sign_text("BUREAU", o + Vector3(1.4, 2.30, -1.40), PI, 0.0028)


## Ce qui traîne : bidons, caisses, pneus, jantes, palettes, broussailles au pied de la clôture.
func _clutter() -> void:
	var s: Scenery = _world.scenery
	for entry: Array in [["old_military_crate", 81.6, 290.9, 0.2], ["barrel_03", 70.0, 286.2, 0.0], ["Barrel_01", 70.6, 285.3, 1.0], ["Barrel_01", 90.6, 266.6, 0.4],
			["barrel_03", 143.6, 266.8, 2.0], ["wooden_crate_02", 107.6, 271.4, 0.5], ["Barrel_01", 176.2, 266.4, 0.0], ["barrel_03", 211.0, 268.2, 0.0],
			["wooden_crate_02", 161.0, 299.6, 0.9]]:
		s.prop(entry[0], Vector3(entry[1], Y, entry[2]), entry[3], Vector3.ZERO, 1.0, true)
	for at: Vector3 in [CAN, CAN + Vector3(-0.55, 0, 0.35)]:
		s.prop("metal_jerrycan_green", at, _hand.randf() * TAU)
	for spot: Array in [[86.0, 258.5], [109.6, 267.6], [139.6, 270.2], [160.4, 254.0], [198.0, 266.6], [221.0, 262.4], [190.6, 299.0], [126.6, 300.6]]:
		s.prop("rusted_wheel_rim_01", Vector3(spot[0], Y + 0.09, spot[1]), _hand.randf() * TAU, Vector3(PI / 2, 0, 0))
		s.prop("old_tyre", Vector3(spot[0] + 1.3, Y + 0.1, spot[1] + 0.5), _hand.randf() * TAU, Vector3(PI / 2 + _hand.randf_range(-0.1, 0.1), 0, 0), 1.1)
	for spot: Array in [[86.6, 292.9], [71.0, 262.0], [71.8, 261.2], [144.0, 256.6], [215.4, 300.6]]:
		var count := _hand.randi_range(3, 6)
		for k in count:
			s.prop("old_tyre", Vector3(spot[0] + _hand.randf_range(-0.06, 0.06), Y + 0.1 + k * 0.175, spot[1] + _hand.randf_range(-0.06, 0.06)), _hand.randf() * TAU, Vector3(PI / 2, 0, 0), 1.1)
		_places.solid_box(Vector3(spot[0], Y + 0.6, spot[1]), Vector3(0.7, 1.2, 0.7))
	for pile: Array in [[73.2, 283.4, 5, 0.2], [74.6, 282.9, 2, -0.3], [118.6, 301.2, 6, 0.9], [175.6, 299.0, 4, 0.1], [240.4, 256.4, 5, 1.4]]:
		_palette(Vector3(pile[0], Y, pile[1]), pile[2], pile[3])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Pallet.mesh()
	mm.instance_count = _pallets.size()
	for i in _pallets.size():
		mm.set_instance_transform(i, _pallets[i])
	var stock := MultiMeshInstance3D.new()
	stock.multimesh = mm
	stock.material_override = Pallet.wood()
	stock.visibility_range_end = 150.0
	add_child(stock)
	for hill: Array in HILLS:                # l'herbe et les ronces repoussent au pied des tas
		for k in 4:
			var a := _hand.randf() * TAU
			var at := Vector3(hill[0] + cos(a) * (hill[2] + 0.6), Y - 0.1, hill[1] + sin(a) * (hill[2] + 0.6))
			if ZONE.grow(-1.0).has_point(Vector2(at.x, at.z)):
				_world.region.add_plant("bush", at, _hand.randf_range(0.35, 0.7), _hand.randf() * TAU, _hand.randf_range(0.7, 1.0))


# --- Montagnes ------------------------------------------------------------------------------------

## Matière commune à toutes les carcasses d'une montagne.
static func piled(painted: bool) -> ShaderMaterial:
	if not _piled.has(painted):
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/epave_tas.gdshader")
		m.set_shader_parameter("paint", painted)
		m.set_shader_parameter("tints", PackedColorArray(PAINTS))
		m.set_shader_parameter("noise_texture", CarModel.noise())
		for key in ["corrosion", "rust_texture", "moss_texture"]:
			m.set_shader_parameter(key, load("res://assets/textures/" + CarModel.IMAGES["car_paint"][key]))
		_piled[painted] = m
	return _piled[painted]


## Rayon du tas à une hauteur donnée : raide au pied, arrondi en haut.
static func _girth(r: float, h: float, y: float) -> float:
	return r * pow(maxf(0.0, 1.0 - y / h), 0.72)


func _hill(at: Vector3, r: float, h: float) -> void:
	var kinds: Array = [_next(""), _next(""), "aplatie_%d" % (_hand.randi() % 5)]
	var foot: Array = []                     # une liste de places par part et par modèle
	for i in SECTORS:
		foot.append([[], [], []])
	var top := [[], [], []]
	var y := 0.0
	var level := 0
	while y < h - 0.7:
		var ring := maxf(0.0, _girth(r, h, y) - 1.5)
		var under := roundi(TAU * maxf(0.0, ring - 1.1) / 3.4)      # entre elles, des carcasses aplaties bouchent les trous
		for k in under:
			var a := TAU * (k + 0.5 + _hand.randf_range(-0.2, 0.2)) / under + level * 0.61
			var out := Vector3(cos(a), 0, sin(a))
			var turn := Basis(Vector3(-out.z, 0, out.x), -_hand.randf_range(0.5, 1.0)) * Basis(Vector3.UP, -a + _hand.randf_range(-0.6, 0.6) + (PI / 2 if _hand.randf() < 0.5 else 0.0))
			var spot := [Transform3D(turn, out * (ring - 0.35) + Vector3(0, y + 0.35, 0)), Color(_hand.randi() % PAINTS.size(), _hand.randf_range(0.5, 1.0), _hand.randf_range(0.0, 0.4), _hand.randf_range(-30.0, 30.0))]
			if level < 2:
				foot[int(fposmod(a, TAU) / TAU * SECTORS) % SECTORS][2].append(spot)
			else:
				top[2].append(spot)
		var count := maxi(1, roundi(TAU * ring / 3.4))
		for k in count:
			var a := TAU * (k + _hand.randf_range(-0.22, 0.22)) / count + level * 0.61
			var out := Vector3(cos(a), 0, sin(a))
			var tilt := _hand.randf_range(-0.05, 0.12) if level == 0 else _hand.randf_range(0.15, 0.75)
			var up := (Vector3.UP * cos(tilt) + out * sin(tilt)).normalized()
			var face := (out if _hand.randf() < 0.55 else Vector3(-out.z, 0, out.x)).rotated(Vector3.UP, _hand.randf_range(-0.5, 0.5)) * (1.0 if _hand.randf() < 0.5 else -1.0)
			var z := (face - up * face.dot(up)).normalized()
			var turn := Basis(up.cross(z), up, z)
			var lift := -0.15
			var dice := _hand.randf()
			if dice < 0.14:                  # sur le toit
				turn = turn * Basis(Vector3.BACK, PI)
				lift = 1.05
			elif dice < 0.26 and level > 0:  # sur le flanc
				turn = turn * Basis(Vector3.BACK, PI / 2 * (1.0 if _hand.randf() < 0.5 else -1.0))
				lift = 0.75
			var place := Transform3D(turn, out * (ring + (_hand.randf_range(-0.9, 0.5) if level == 0 else 0.0)) + Vector3(0, y + _hand.randf_range(-0.18, 0.12), 0) + up * lift)
			var own := Color(_hand.randi() % PAINTS.size(), _hand.randf_range(0.35, 1.0), _hand.randf_range(0.5, 1.0) if level == 0 else _hand.randf_range(0.05, 0.5), _hand.randf_range(-30.0, 30.0))
			var kind := _hand.randi() % 2
			if level < 2:
				foot[int(fposmod(a, TAU) / TAU * SECTORS) % SECTORS][kind].append([place, own])
			else:
				top[kind].append([place, own])
		y += 1.30
		level += 1
	_layers(at, r, h, kinds, foot, top, 13.0)
	_core(at, r - 2.3, h - 1.3)
	for k in 4:                              # et des morceaux qui ont roulé au pied
		var a := _hand.randf() * TAU
		var spot := at + Vector3(cos(a), 0, sin(a)) * (r + _hand.randf_range(-0.6, 0.5))
		_bits[k % 3].append([Transform3D(Basis(Vector3.UP, _hand.randf() * TAU).scaled(Vector3.ONE * _hand.randf_range(0.5, 0.8)), Vector3(spot.x, Y - 0.12, spot.z)), Color(0, _hand.randf_range(0.5, 1.0), _hand.randf_range(0.0, 0.5), _hand.randf_range(-30.0, 30.0))])
	_bulk(at, r - 0.2, h)


## Trois niveaux de détail : tout le tas de loin, le haut et chaque part du pied de plus près, la part voisine en entier.
func _layers(at: Vector3, r: float, h: float, kinds: Array, foot: Array, top: Array, near: float) -> void:
	var box := AABB(Vector3(-r - 2.0, -0.5, -r - 2.0), Vector3(r * 2.0 + 4.0, h + 3.0, r * 2.0 + 4.0))
	var far_from := r + 34.0
	var whole: MultiMeshInstance3D = null
	for k in kinds.size():
		var all: Array = top[k].duplicate()
		for part: Array in foot:
			all.append_array(part[k])
		var far := _crowd("loin_" + kinds[k], all, at, box, 0.22)
		if far == null:
			continue
		far.visibility_range_begin = far_from
		far.visibility_range_end = 460.0
		if whole == null:
			whole = far
	for k in kinds.size():
		var high := _crowd("loin_" + kinds[k], top[k], at, box, 0.5)
		if high != null:
			high.visibility_range_end = far_from
	for i in foot.size():
		var a := TAU * (i + 0.5) / foot.size()
		var c := Vector3(cos(a), 0, sin(a)) * (r - 1.5)
		var slice := AABB(c - Vector3(9, 1, 9), Vector3(18, 6, 18))
		for k in kinds.size():
			var mid := _crowd("loin_" + kinds[k], foot[i][k], at, slice, 1.0)
			if mid == null:
				continue
			mid.visibility_range_begin = near
			mid.visibility_parent = mid.get_path_to(whole)
			_crowd(kinds[k], foot[i][k], at, slice, 0.7).visibility_range_end = near


func _crowd(kind: String, list: Array, at: Vector3, box: AABB, detail: float) -> MultiMeshInstance3D:
	if list.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _dressed(kind)
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, list[i][0])
		mm.set_instance_custom_data(i, list[i][1])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.position = at
	node.custom_aabb = box
	node.lod_bias = detail
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## Le même maillage avec les matières des montagnes : un MultiMesh n'a pas de matière par surface.
static func _dressed(kind: String) -> Mesh:
	var key := "tas:" + kind
	if not _meshes.has(key):
		var copy: Mesh = library()[kind].duplicate()
		for i in copy.get_surface_count():
			copy.surface_set_material(i, piled(copy.surface_get_material(i).resource_name == "paint"))
		_piled[key] = copy
		_meshes[key] = copy
	return _meshes[key]


## Le cœur du tas : terre, rouille et ferraille tassées, qu'on devine entre les voitures. C'est lui qui porte l'ombre.
func _core(at: Vector3, r: float, h: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := maxi(16, int(r * 5.0))
	var rows: Array = []
	for i in 8:
		var f := i / 7.0
		var row := PackedVector3Array()
		for k in seg:
			var a := TAU * k / seg
			var ring := _girth(r, h, h * f) * (1.0 + _hand.randf_range(-0.09, 0.09)) if i < 7 else 0.0
			row.append(Vector3(cos(a) * ring, h * f - (0.2 if i == 0 else 0.0) + (_hand.randf_range(-0.25, 0.25) if i > 0 and i < 7 else 0.0), sin(a) * ring))
		rows.append(row)
	for i in 7:
		for k in seg:
			var m := (k + 1) % seg
			for p: Vector3 in [rows[i][m], rows[i + 1][k], rows[i][k], rows[i][m], rows[i + 1][m], rows[i + 1][k]]:
				st.add_vertex(p)
	st.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = _scrap()
	node.position = at
	node.visibility_range_end = 460.0
	add_child(node)


static func _scrap() -> StandardMaterial3D:
	if not _piled.has("coeur"):
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://assets/textures/" + CarModel.IMAGES["car_paint"]["rust_texture"])
		m.albedo_color = Color(0.52, 0.46, 0.42)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.6
		m.roughness = 1.0
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_piled["coeur"] = m
	return _piled["coeur"]


## Obstacle : un cône à pied droit, qu'on ne peut ni traverser ni grimper.
func _bulk(at: Vector3, r: float, h: float) -> void:
	var points := PackedVector3Array()
	for y: float in [-0.5, minf(2.4, h * 0.6), h]:
		var ring := r if y < h else r * 0.12
		for k in 12:
			points.append(Vector3(cos(TAU * k / 12.0) * ring, y, sin(TAU * k / 12.0) * ring))
	var shape := ConvexPolygonShape3D.new()
	shape.points = points
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = at
	_places._solid.add_child(cs)


## Un gros tas de pièces en vrac : moteurs, portières et capots jusqu'à hauteur d'homme.
func _heap(i: int) -> void:
	var r: float = HEAPS[i][2]
	var h := r * 0.62
	var at := Vector3(HEAPS[i][0], Y, HEAPS[i][1])
	var foot := [[[], [], []]]
	var y := 0.0
	var level := 0
	while y < h - 0.3:
		var ring := maxf(0.0, _girth(r, h, y) - 0.9)
		var count := maxi(1, roundi(TAU * ring / 1.35))
		for k in count:
			var a := TAU * (k + _hand.randf_range(-0.2, 0.2)) / count + level * 0.7
			var out := Vector3(cos(a), 0, sin(a))
			var tilt := _hand.randf_range(0.0, 0.3) if level == 0 else _hand.randf_range(0.2, 0.7)
			var place := Transform3D(Basis(out.cross(Vector3.UP).normalized() * -1.0, tilt) * Basis(Vector3.UP, _hand.randf() * TAU), out * ring + Vector3(0, y - 0.15, 0))
			foot[0][(k + level) % 3].append([place, Color(0, _hand.randf_range(0.5, 1.0), _hand.randf_range(0.0, 0.5), _hand.randf_range(-30.0, 30.0))])
		y += 0.5
		level += 1
	var box := AABB(Vector3(-r - 1.0, -0.5, -r - 1.0), Vector3(r * 2.0 + 2.0, h + 2.0, r * 2.0 + 2.0))
	var kinds := ["tas_moteurs", "tas_portes", "tas_capots"]
	for k in 3:
		_crowd(kinds[k], foot[0][k], at, box, 0.5).visibility_range_end = 15.0
		var small := _crowd("loin_" + kinds[k], foot[0][k], at, box, 0.6)
		small.visibility_range_begin = 15.0
		small.visibility_range_end = SEEN
	_core(at, r - 1.1, h - 0.6)
	_bulk(at, r - 0.2, h)
	for slot: Array in SLOTS[i]:
		spots.append(Vector3(slot[0], Y + 0.01, slot[1]))
		heap_of.append(i)


# --- Épaves une par une ----------------------------------------------------------------------------

static func _shadow_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Prochaine sorte de carcasse : toutes passent avant qu'une revienne.
func _next(prefix: String) -> String:
	for k in _bag.size():
		if String(_bag[k]).begins_with("aplatie") == (prefix == "aplatie"):
			return _bag.pop_at(k)
	var all: Array = library().keys().filter(func(n: String) -> bool: return not n.begins_with("ombre") and not n.begins_with("tas") and not n.begins_with("loin"))
	for k in range(all.size() - 1, 0, -1):
		var j := _hand.randi_range(0, k)
		var swap: String = all[k]
		all[k] = all[j]
		all[j] = swap
	_bag.append_array(all)
	return _next(prefix)


func _put(kind: String, at: Vector3, yaw: float, growth: float, roll := 0.0) -> MeshInstance3D:
	var node := shell(kind, PAINTS[_hand.randi() % PAINTS.size()], _hand.randf_range(0.62, 1.0), growth, _hand.randf_range(-30.0, 30.0))
	node.position = at
	node.rotation = Vector3(0, yaw, roll)
	add_child(node)
	var key := Vector2i(floori(at.x / 32.0), floori(at.z / 28.0))
	if not _shade.has(key):
		_shade[key] = SurfaceTool.new()
		_shade[key].begin(Mesh.PRIMITIVE_TRIANGLES)
	(_shade[key] as SurfaceTool).append_from(library()["ombre_" + kind], 0, node.transform)
	return node


## Une à trois épaves l'une sur l'autre, posées à même la terre, sans roues.
func _stack(at: Vector3, yaw: float, height: int) -> void:
	var y := at.y - 0.15
	for level in height:
		var kind := _next("")
		var turn := yaw + _hand.randf_range(-0.06, 0.06) + (PI if level > 0 and _hand.randf() < 0.3 else 0.0)
		_put(kind, Vector3(at.x + _hand.randf_range(-0.08, 0.08), y, at.z + _hand.randf_range(-0.12, 0.12)), turn, _hand.randf_range(0.55, 1.0) if level == 0 else _hand.randf_range(0.1, 0.45),
			_hand.randf_range(-0.035, 0.035))
		y += (library()[kind] as Mesh).get_aabb().end.y - 0.15 - _hand.randf_range(0.13, 0.19)      # les bas de caisse s'enfoncent dans le toit du dessous
	y += 0.2 - at.y
	_places.solid_box(at + Vector3(0, y * 0.5, 0), Vector3(1.75, y, 4.1), yaw)


## Voitures aplaties, empilées le long de la clôture.
func _pressed(at: Vector3, count: int) -> void:
	var y := at.y - 0.08
	for level in count:
		var kind := _next("aplatie")
		_put(kind, Vector3(at.x + _hand.randf_range(-0.15, 0.15), y, at.z + _hand.randf_range(-0.08, 0.08)), PI / 2 * (1 if _hand.randf() < 0.5 else -1) + _hand.randf_range(-0.05, 0.05),
			0.8 if level == 0 else 0.25, _hand.randf_range(-0.03, 0.03))
		y += (library()[kind] as Mesh).get_aabb().end.y - 0.17
	y -= at.y
	_places.solid_box(at + Vector3(0, y * 0.5, 0), Vector3(4.2, y, 1.8))


## Empile des palettes, chacune un peu de travers. Rend la hauteur de la pile.
func _palette(at: Vector3, count: int, yaw: float) -> float:
	for k in count:
		var slip := Vector3(_hand.randf_range(-0.035, 0.035), k * Pallet.HEIGHT, _hand.randf_range(-0.035, 0.035))
		_pallets.append(Transform3D(Basis(Vector3.UP, yaw + _hand.randf_range(-0.05, 0.05)), at + slip))
	var size := Vector3(1.2, count * Pallet.HEIGHT, 0.8)
	_places.solid_box(at + Vector3(0, size.y * 0.5, 0), size, yaw)
	return size.y
