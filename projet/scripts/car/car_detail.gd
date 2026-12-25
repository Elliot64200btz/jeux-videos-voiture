class_name CarDetail
extends Node
## Modèles « de près » d'une voiture, chargés en tâche de fond : compartiment moteur quand le capot s'ouvre,
## habitacle quand on est au volant ou qu'une portière s'ouvre. Les maillages prennent la place de ceux du modèle
## simple, sur les mêmes nœuds : atelier, dégâts et pièces démontées n'y voient aucune différence.
## Capot et portières fermés, caméra dehors : rien n'est chargé ni dessiné de plus.

const ENGINE := "res://assets/cars/meca/%s.glb"
const CABIN := "res://assets/cars/cabine/%s.glb"
const NEAR := 9.0                         # au-delà de cette distance, le modèle simple suffit
## Vitesse apparente des poulies : au-delà, l'image de chaque instant les ferait tourner à l'envers.
const VISIBLE_SPIN := 14.0

static var _palette := {}
static var _info := {}
static var _cabins := {}
static var _glass: ShaderMaterial

var model: CarModel
var engine_ready := false
var cabin_ready := false
var _hood := false
var _inside := false                      # habitacle regardé de près
var _wait := 0.0
var _asked := {}
var _material: ShaderMaterial
var _cabin: ShaderMaterial
var _fine := {}                           # nœud -> [maillage détaillé, ses matières]
var _simple := {}                         # nœud -> [maillage d'origine, ses matières]
var _simple_owned := false
var _cards: Array[MeshInstance3D] = []    # garnitures des portières
var _crank := 0.0
var _fan := 0.0
var _roll := 0.0
var _roll_speed := 0.0
var _last_throttle := 0.0
var _haze: MeshInstance3D


func _init(car: CarModel) -> void:
	name = "Detail"
	model = car
	set_process(false)


## Le compartiment est-il visible ? Capot fermé, tout s'arrête.
func open_hood(on: bool) -> void:
	_hood = on
	_watch()
	if not on and _haze != null:
		_haze.visible = false


## Habitacle vu de près (au volant, portière ouverte) ou de loin : on échange les maillages.
func open_cabin(on: bool) -> void:
	if on == _inside:
		return
	_inside = on
	if cabin_ready:
		_swap_cabin()
	_watch()


func _watch() -> void:
	set_process((_hood and not engine_ready and has_engine(model.car_id)) or (_inside and not cabin_ready and has_cabin(model.car_id)))


## Tant qu'un modèle détaillé manque : dès que l'œil est assez près, on le demande, puis on le pose une fois lu.
func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.15
	var eye := get_viewport().get_camera_3d()
	if eye == null or eye.global_position.distance_to(model.global_position) > NEAR:
		return
	if _hood and not engine_ready and has_engine(model.car_id):
		var engine := _fetch(ENGINE % model.car_id)
		if engine != null:
			_place(engine)
	elif _inside and not cabin_ready:
		var cabin := _fetch(CABIN % model.car_id)
		if cabin != null:
			_place_cabin(cabin)


## Lecture en tâche de fond : null tant que le fichier n'est pas prêt.
func _fetch(path: String) -> PackedScene:
	if not _asked.has(path):
		_asked[path] = true
		ResourceLoader.load_threaded_request(path)
	if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
		return ResourceLoader.load_threaded_get(path) as PackedScene
	return null


## Le même, sans attendre une image de plus (atelier, photos).
func force_engine() -> void:
	if not engine_ready and has_engine(model.car_id):
		_place(load(ENGINE % model.car_id) as PackedScene)


func force_cabin() -> void:
	if not cabin_ready and has_cabin(model.car_id):
		_place_cabin(load(CABIN % model.car_id) as PackedScene)


static func has_cabin(id: String) -> bool:
	return cabin_info().has(id)


static func cabin_info() -> Dictionary:
	if _cabins.is_empty():
		_cabins = _read("res://assets/cars/cabine/cabine.json")
	return _cabins


static func has_engine(id: String) -> bool:
	return engine_info().has(id)


static func engine_info() -> Dictionary:
	if _info.is_empty():
		_info = _read("res://assets/cars/meca/meca.json")
	return _info


static func _read(path: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}


static func palette() -> Dictionary:
	if _palette.is_empty():
		_palette = _read("res://assets/cars/meca/palette.json")
	return _palette


func _place(scene: PackedScene) -> void:
	engine_ready = true
	_watch()
	_material = make_material(engine_info().get(model.car_id, {}))
	_material.set_shader_parameter("labels", load("res://assets/cars/meca/etiquettes.png"))
	var root := scene.instantiate()
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var slot := String(part.name)
		if not model.nodes.has(slot):
			continue
		var node: MeshInstance3D = model.nodes[slot]
		node.mesh = part.mesh
		node.set_surface_override_material(0, _material)
		if slot != "bay":                     # la mécanique recule d'un bloc, seule la tôle se froisse
			node.set_instance_shader_parameter("part_dent", 0.0)
	root.free()
	model._mats["meca"] = _material          # reçoit les chocs comme les autres matières de la voiture
	refresh()
	model.refresh_impacts()


func _place_cabin(scene: PackedScene) -> void:
	cabin_ready = true
	_watch()
	Cockpit.of(model)                         # repères des mains et des pieds : pris sur le modèle simple
	var own: Dictionary = cabin_info()[model.car_id]
	_cabin = make_material(own)
	_cabin.set_shader_parameter("cabin", true)
	_cabin.set_shader_parameter("lengthwise", true)
	_cabin.set_shader_parameter("dials", load("res://assets/cars/cabine/cadrans.png"))
	_cabin.set_shader_parameter("motif", int(own["motif"]))
	var names := {"weave_a": "a", "weave_b": "b", "night_color": "lueur"}
	for key: String in names:
		var c: Array = own[names[key]]
		_cabin.set_shader_parameter(key, Vector3(c[0], c[1], c[2]))
	model._mats["cabine"] = _cabin
	var root := scene.instantiate()
	for part: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var looks: Array[Material] = []
		for i in part.mesh.get_surface_count():
			looks.append(_cabin_look(part.mesh.surface_get_material(i)))
		var slot := String(part.name)
		if slot.begins_with("card_"):
			_add_card("door_" + slot.right(1), part.mesh, looks)
		elif model.nodes.has(slot):
			_fine[slot] = [part.mesh, looks]
	root.free()
	if _inside:
		_swap_cabin()
	refresh()
	light_dash(model._lights)
	model.refresh_impacts()


func _cabin_look(source: Material) -> Material:
	match source.resource_name:
		"meca":
			return _cabin
		"verre":
			if _glass == null:
				_glass = ShaderMaterial.new()
				_glass.shader = load("res://shaders/dial_glass.gdshader")
				_glass.set_shader_parameter("noise_texture", CarModel.noise())
			return _glass
	return model._material(source, false)


## Garniture d'une portière : elle suit la portière, et disparaît avec elle.
func _add_card(door: String, mesh: Mesh, looks: Array[Material]) -> void:
	if not model.nodes.has(door):
		return
	var card := MeshInstance3D.new()
	card.mesh = mesh
	card.transform = model.rest_of(door).affine_inverse()
	card.layers = (model.nodes["interior"] as MeshInstance3D).layers
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	card.visible = _inside
	for i in looks.size():
		card.set_surface_override_material(i, looks[i])
	(model.nodes[door] as Node3D).add_child(card)
	_cards.append(card)


func _swap_cabin() -> void:
	for slot: String in _fine:
		var node: MeshInstance3D = model.nodes[slot]
		if _inside:
			var looks: Array[Material] = []
			for i in node.mesh.get_surface_count():
				looks.append(node.get_surface_override_material(i))
			_simple[slot] = [node.mesh, looks]
		var next: Array = _fine[slot] if _inside else _simple[slot]
		node.mesh = next[0]
		for i in node.mesh.get_surface_count():
			node.set_surface_override_material(i, next[1][i])
	for card in _cards:
		card.visible = _inside
	if _inside:
		_simple_owned = model._interior_owned
	elif model._interior_owned and not _simple_owned:
		model._interior_owned = false         # toit enfoncé entre-temps : le modèle simple doit suivre aussi
		model._own_interior()


## Éclairage de nuit des compteurs et des commandes.
func light_dash(on: bool) -> void:
	if _cabin != null:
		_cabin.set_shader_parameter("dash_light", 1.0 if on else 0.0)


## Jauges du combiné : essence et température, de 0 à 1.
func gauges(fuel: float, heat: float) -> void:
	if _inside and cabin_ready:
		model.nodes["interior"].set_instance_shader_parameter("engine_motion", Vector4(0.87 - 1.74 * clampf(fuel, 0.0, 1.0), 0.87 - 1.74 * clampf(heat * 0.55, 0.0, 1.0), 0.0, 0.0))


## Matière unique d'un compartiment ou d'un habitacle : la palette commune, avec les couleurs de la voiture.
static func make_material(own: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/car_meca.gdshader")
	for key: String in {"noise_texture": 0, "corrosion": 0, "rust_texture": 0, "moss_texture": 0}:
		var file: String = "bruit.png" if key == "noise_texture" else CarModel.IMAGES["car_part"][key]
		m.set_shader_parameter(key, load("res://assets/textures/" + file))
	var table := palette()
	var changes: Dictionary = own.get("couleurs", {})
	var color := PackedVector4Array()
	var shape := PackedVector4Array()
	var wear := PackedVector4Array()
	for i in (table["noms"] as Array).size():
		var c: Array = table["couleur"][i]
		var over: Array = changes.get(table["noms"][i], c)
		color.append(Vector4(over[0], over[1], over[2], c[3]))
		shape.append(_four(table["forme"][i]))
		wear.append(_four(table["usure"][i]))
	m.set_shader_parameter("pal_color", color)
	m.set_shader_parameter("pal_shape", shape)
	m.set_shader_parameter("pal_wear", wear)
	m.set_shader_parameter("lengthwise", own.get("axe", "x") == "z")
	var at: Array = own.get("roulis", [0.0, 0.4, 0.0])
	m.set_shader_parameter("roll_center", Vector3(at[0], at[1], at[2]))
	m.set_shader_parameter("crank_radius", float(own.get("vilebrequin", 0.066)))
	return m


static func _four(a: Array) -> Vector4:
	return Vector4(a[0], a[1], a[2], a[3])


## Teinte de la tôle et des sièges, âge, déchirures : repris de l'état de la voiture.
func refresh() -> void:
	var dirt := float(model.look.get("dirt", 0.0))
	if _material != null:
		var paint: Color = model.look.get("paint", Color(0.3, 0.05, 0.04))
		_material.set_shader_parameter("paint_color", paint.darkened(0.2))
		_material.set_shader_parameter("base_age", clampf(0.14 + 0.35 * dirt + 0.25 * float(model.look.get("rust", 0.0)), 0.0, 0.6))
	if _cabin != null:
		var torn := float(model.look.get("torn", 0.0))
		_cabin.set_shader_parameter("seat_color", model.look.get("seat", Color(0.32, 0.32, 0.34)))
		_cabin.set_shader_parameter("torn", torn)
		_cabin.set_shader_parameter("base_age", clampf(0.06 + 0.55 * torn + 0.25 * dirt, 0.0, 0.75))
		for card in _cards:
			var door := "door_l" if card.get_parent() == model.nodes["door_l"] else "door_r"
			card.set_instance_shader_parameter("panel_burnt", model.burnt(door))
			card.set_instance_shader_parameter("panel_growth", model.growth(door))


## Chaque image, capot ouvert : poulies, courroies, ventilateur, balancement du bloc sur ses silentblocs.
## rough : tremblement dû à l'usure (0 à 1) ; heat : température du moteur (0 à 1).
func animate(running: bool, rpm: float, idle: float, throttle: float, heat: float, rough: float, delta: float) -> void:
	if not engine_ready or not _hood:
		return
	var turn := rpm / 60.0 * TAU if running else 0.0
	_crank = fposmod(_crank + minf(turn, VISIBLE_SPIN + turn * 0.02) * delta, TAU * 100.0)
	var windy := running and (heat > 0.62 or _fan_drives())
	_fan = fposmod(_fan + (VISIBLE_SPIN * 0.8 if windy else 0.0) * delta, TAU * 100.0)
	# le couple fait basculer le bloc, puis ses silentblocs le ramènent
	var push := (throttle - _last_throttle) * 0.9 if running else 0.0
	_last_throttle = lerpf(_last_throttle, throttle, minf(1.0, delta * 6.0))
	_roll_speed += (push * 6.0 - _roll * 420.0 - _roll_speed * 9.0) * delta
	_roll += _roll_speed * delta
	var shake := 0.0
	var hop := 0.0
	if running:
		var slow := clampf(1.6 - rpm / maxf(idle, 500.0) * 0.6, 0.15, 1.0)
		var t := Time.get_ticks_msec() * 0.001
		shake = (0.0016 + 0.0075 * rough) * slow * (sin(t * 83.0) + 0.7 * sin(t * 51.0 + 1.0) + rough * 1.4 * sin(t * 23.0) * sin(t * 7.0))
		hop = (0.00025 + 0.0011 * rough) * slow * sin(t * 97.0 + 0.6)
	var motion := Vector4(_crank, _fan, clampf(_roll, -0.05, 0.05) + shake, hop)
	var state := Vector2(clampf(rpm / 2500.0, 0.0, 1.0) if running else 0.0, clampf(heat, 0.0, 1.0))
	for slot in CarModel.UNDER_HOOD:
		if model.nodes.has(slot):
			model.nodes[slot].set_instance_shader_parameter("engine_motion", motion)
			model.nodes[slot].set_instance_shader_parameter("engine_state", state)
	_show_haze(running and heat > 0.35, heat)


func _fan_drives() -> bool:
	return engine_info()[model.car_id].get("axe", "x") == "z"


## Air chaud qui ondule au-dessus du moteur (jamais dessiné capot fermé).
func _show_haze(on: bool, heat: float) -> void:
	if _haze == null:
		if not on:
			return
		_haze = MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(1.0, 0.75)
		_haze.mesh = quad
		var m := ShaderMaterial.new()
		m.shader = load("res://shaders/heat_haze.gdshader")
		m.set_shader_parameter("noise_texture", CarModel.noise())
		_haze.material_override = m
		_haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_haze.layers = 2
		var at: Array = engine_info()[model.car_id]["chaud"]
		_haze.position = Vector3(at[0], at[1] + 0.34, at[2])
		_haze.visibility_range_end = 7.0
		model.add_child(_haze)
	_haze.visible = on
	if on:
		(_haze.material_override as ShaderMaterial).set_shader_parameter("strength", clampf((heat - 0.35) * 1.6, 0.0, 1.0))
