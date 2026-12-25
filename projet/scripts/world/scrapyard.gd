class_name Scrapyard
extends Node3D
## La casse de Gérard : rangées d'épaves, voitures passées à la presse, tas de pièces, palettes où il pose ce qu'il vend.
## Une carcasse ne demande que deux objets à la carte graphique (outils/carcasses.py) ; la voiture entière, cent cinquante.

const PAINTS := [Color(0.42, 0.05, 0.04), Color(0.10, 0.16, 0.30), Color(0.62, 0.61, 0.56), Color(0.10, 0.22, 0.15), Color(0.32, 0.33, 0.34),
	Color(0.045, 0.045, 0.05), Color(0.50, 0.37, 0.08), Color(0.20, 0.30, 0.38), Color(0.34, 0.27, 0.19), Color(0.70, 0.70, 0.68)]
const NEAR := 25.0                        # au-delà, la carcasse simplifiée prend le relais
const SEEN := 230.0                       # plus loin, la clôture et les arbres cachent tout

static var _meshes := {}
static var _paint: ShaderMaterial
static var _rest: ShaderMaterial

var spots: Array = []                     # où se trouvent les pièces à vendre

var _world: World
var _hand := RandomNumberGenerator.new()
var _bag: Array = []
var _shade := {}                          # ombres, réunies par quartier de la casse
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


func setup(world: World) -> void:
	_world = world
	_hand.seed = 77
	# Rangée du fond et flancs : épaves serrées, empilées
	var tall := [2, 3, 2, 1, 3, 2, 2, 3, 1, 2, 3, 2, 3, 2, 1, 2, 3, 2, 2, 1]
	var i := 0
	var x := 35.6
	while x < 87.0:
		if absf(x - 52.0) > 1.6:
			_stack(Vector3(x, 0, -47.0), PI if _hand.randf() < 0.6 else 0.0, tall[i % tall.size()])
		i += 1
		x += 2.62
	var z := -18.0
	while z > -50.0:
		_stack(Vector3(100.6, 0, z), PI / 2 if _hand.randf() < 0.6 else -PI / 2, [2, 1, 2, 2, 3, 1, 2][i % 7])
		i += 1
		z -= 2.66
	z = -14.6
	while z > -50.0:
		if absf(z + 43.5) > 1.7:
			_stack(Vector3(17.9, 0, z), -PI / 2 if _hand.randf() < 0.6 else PI / 2, [1, 2, 1, 1, 2, 2][i % 6])
		i += 1
		z -= 2.66
	_world.scenery.wild([Vector3(14.3, 0, -51.7), Vector3(90, 0, -51.7), Vector3(90, 0, -44.4), Vector3(14.3, 0, -44.4)])
	_world.scenery.wild([Vector3(14.3, 0, -46), Vector3(20.6, 0, -46), Vector3(20.6, 0, -11.6), Vector3(14.3, 0, -11.6)])
	_world.scenery.wild([Vector3(97.9, 0, -51.7), Vector3(104.7, 0, -51.7), Vector3(104.7, 0, -15), Vector3(97.9, 0, -15)])
	# Au milieu : celles qu'on dépouille en ce moment, une par place
	for at in [25.4, 28.6, 31.7, 52.0, 55.2, 58.3, 61.6, 64.7, 67.9, 73.6, 76.8, 80.0]:
		_stack(Vector3(at, 0, -21.6 + _hand.randf_range(-0.25, 0.25)), (PI if _hand.randf() < 0.7 else 0.0) + _hand.randf_range(-0.05, 0.05), 1)
	_world.scenery.wild([Vector3(23.6, 0, -24.2), Vector3(33.4, 0, -24.2), Vector3(33.4, 0, -19.0), Vector3(23.6, 0, -19.0)])
	_world.scenery.wild([Vector3(50.4, 0, -24.2), Vector3(81.6, 0, -24.2), Vector3(81.6, 0, -19.0), Vector3(50.4, 0, -19.0)])
	# Le long de la rue : les voitures passées à la presse
	for row in [[54.0, 6], [58.6, 5], [63.1, 7], [78.4, 4]]:
		_pressed(Vector3(row[0], 0, -4.1), int(row[1]))
	_world.scenery.wild([Vector3(50.8, 0, -5.4), Vector3(81.4, 0, -5.4), Vector3(81.4, 0, -2.3), Vector3(50.8, 0, -2.3)])
	# Tas de pièces, autour du bureau et des allées
	for heap in [["tas_moteurs", Vector3(29.4, 0, -10.2), 0.4], ["tas_portes", Vector3(33.0, 0, -9.6), 0.2], ["tas_capots", Vector3(92.6, 0, -11.6), -0.3],
			["tas_moteurs", Vector3(86.6, 0, -27.6), 2.2], ["tas_portes", Vector3(48.6, 0, -30.2), 1.7], ["tas_capots", Vector3(88.0, 0, -31.0), 1.1],
			["tas_portes", Vector3(70.7, 0, -4.4), -1.5], ["tas_capots", Vector3(73.6, 0, -4.2), 0.6]]:
		var pile := _put(heap[0], heap[1], heap[2], 0.75)
		var size := (pile.mesh as Mesh).get_aabb().size * Vector3(0.86, 0.9, 0.86)
		_world._solid_box(heap[1] + Vector3(0, size.y * 0.5, 0), size, heap[2])
	_sales()
	for key in _shade:
		var cover := MeshInstance3D.new()
		cover.mesh = (_shade[key] as SurfaceTool).commit()
		cover.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		cover.visibility_range_end = 120.0
		cover.material_override = _shadow_material()
		add_child(cover)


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
	var y := -0.15
	for level in height:
		var kind := _next("")
		var turn := yaw + _hand.randf_range(-0.06, 0.06) + (PI if level > 0 and _hand.randf() < 0.3 else 0.0)
		_put(kind, at + Vector3(_hand.randf_range(-0.08, 0.08), y, _hand.randf_range(-0.12, 0.12)), turn, _hand.randf_range(0.55, 1.0) if level == 0 else _hand.randf_range(0.1, 0.45),
			_hand.randf_range(-0.035, 0.035))
		y += (library()[kind] as Mesh).get_aabb().end.y - 0.15 - _hand.randf_range(0.13, 0.19)      # les bas de caisse s'enfoncent dans le toit du dessous
	_world._solid_box(at + Vector3(0, (y + 0.2) * 0.5, 0), Vector3(1.75, y + 0.2, 4.1), yaw)


## Voitures aplaties, couchées le long de la clôture.
func _pressed(at: Vector3, count: int) -> void:
	var y := -0.08
	for level in count:
		var kind := _next("aplatie")
		_put(kind, at + Vector3(_hand.randf_range(-0.15, 0.15), y, _hand.randf_range(-0.08, 0.08)), PI / 2 * (1 if _hand.randf() < 0.5 else -1) + _hand.randf_range(-0.05, 0.05),
			0.8 if level == 0 else 0.25, _hand.randf_range(-0.03, 0.03))
		y += (library()[kind] as Mesh).get_aabb().end.y - 0.17
	_world._solid_box(at + Vector3(0, y * 0.5, 0), Vector3(4.2, y, 1.8))


## Ce que Gérard vend, posé sur des palettes de part et d'autre de la rangée du milieu.
func _sales() -> void:
	for gx in [34.0, 42.0, 50.0, 58.0, 66.0, 74.0]:
		for gz in [-15.6, -27.4]:
			var at := Vector3(gx + _hand.randf_range(-1.0, 1.0), 0, gz + _hand.randf_range(-1.0, 1.0))
			spots.append(at + Vector3(0, _palette(at, _hand.randi_range(2, 3), _hand.randf_range(-0.3, 0.3)), 0))
	for pile in [[Vector3(26.2, 0, -13.4), 7, 0.1], [Vector3(27.6, 0, -13.6), 4, -0.06], [Vector3(83.5, 0, -10.5), 6, 1.5],
			[Vector3(84.6, 0, -11.2), 2, 1.2], [Vector3(48.5, 0, -40.5), 5, 0.3], [Vector3(93.5, 0, -27.0), 3, 0.7]]:
		_palette(pile[0], pile[1], pile[2])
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


## Empile des palettes, chacune un peu de travers. Rend la hauteur de la pile.
func _palette(at: Vector3, count: int, yaw: float) -> float:
	for k in count:
		var slip := Vector3(_hand.randf_range(-0.035, 0.035), k * Pallet.HEIGHT, _hand.randf_range(-0.035, 0.035))
		_pallets.append(Transform3D(Basis(Vector3.UP, yaw + _hand.randf_range(-0.05, 0.05)), at + slip))
	var size := Vector3(1.2, count * Pallet.HEIGHT, 0.8)
	_world._solid_box(at + Vector3(0, size.y * 0.5, 0), size, yaw)
	return size.y
