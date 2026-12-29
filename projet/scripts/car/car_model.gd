class_name CarModel
extends Node3D
## Apparence complète d'une voiture : panneaux, matières, optiques, ouvrants et chocs visibles.
## Sert à la fois aux voitures conduites, garées, exposées à l'atelier et aux épaves.

const MAX_IMPACTS := 12
const FAR := 30.0                         # au-delà, une silhouette de deux objets remplace la voiture détaillée
const DEEP := 80.0                        # au-delà, elle est encore trois fois plus légère
const LOST := 600.0                       # plus loin, une voiture ne se voit plus
## Pièces extérieures : elles se froissent, rouillent et se salissent.
const OUTSIDE := ["body", "hood", "trunk", "door_l", "door_r", "door_rl", "door_rr", "fender_l", "fender_r",
	"bumper_f", "bumper_r", "headlight_l", "headlight_r", "taillight_l", "taillight_r", "spoiler", "floor", "far", "fond"]
const PAINTED := ["hood", "trunk", "door_l", "door_r", "door_rl", "door_rr", "fender_l", "fender_r", "bumper_f", "bumper_r"]
const UNDER_HOOD := ["bay", "engine", "spark_plugs", "battery", "radiator", "air_filter", "alternator", "turbo"]
## Ouvrants : axe et angle (radians) une fois ouverts.
const SWING := {"hood": [Vector3.RIGHT, 1.02], "trunk": [Vector3.RIGHT, -1.15], "door_l": [Vector3.UP, -1.05],
	"door_r": [Vector3.UP, 1.05], "door_rl": [Vector3.UP, -1.0], "door_rr": [Vector3.UP, 1.0]}
## Vitres, par numéro : pare-brise, lunette, arrière droite et gauche, avant droite et gauche.
const WINDOWS := {1: "Pare-brise", 2: "Lunette arrière", 3: "Vitre arrière droite", 4: "Vitre arrière gauche",
	5: "Vitre avant droite", 6: "Vitre avant gauche"}
## Images dont chaque matière a besoin (assets/textures).
const IMAGES := {
	"car_paint": {"dent_texture": "froisse.png", "scratch_texture": "griffures.png", "corrosion": "corrosion.png", "rust_texture": "rouille.jpg", "moss_texture": "mousse.jpg"},
	"car_part": {"dent_texture": "froisse.png", "scratch_texture": "griffures.png", "corrosion": "corrosion.png", "rust_texture": "rouille.jpg", "moss_texture": "mousse.jpg"},
	"car_glass": {"dent_texture": "froisse.png", "star_texture": "fissures.png", "dice_texture": "verre_trempe.png", "moss_texture": "mousse.jpg"},
	"car_lamp": {"dent_texture": "froisse.png", "dice_texture": "verre_trempe.png"},
	"car_plate": {"dent_texture": "froisse.png"}, "car_far": {"dent_texture": "froisse.png"}, "tire": {}, "mousse": {"moss_texture": "mousse.jpg"},
	"pousse": {"plants": "../cars/pousse/pousse.png"}}
const DIRTY := ["paint", "glass", "lens", "black_plastic", "trim", "chrome", "plate", "plate_band", "liner", "plancher", "taillight", "indicator",
	"lamp_white", "frit", "accent", "bay_paint", "lamp_shell", "rubber", "cast_iron", "aluminium", "mirror", "reste"]
## Ce qui disparaît dans un incendie ; le reste est en métal.
const MELTS := ["black_plastic", "rubber", "headliner", "door_card", "interior", "dash", "dial", "needle", "screen", "seat", "seat_fabric",
	"carpet", "trim", "frit", "tag_yellow", "cable_red", "white_tank", "battery_case", "engine_cover", "lamp_shell", "tire_letters", "mirror", "reflector", "bulb"]
const RIMS := {"tole": "Tôle", "enjoliveur": "Enjoliveurs", "batons": "Bâtons", "cinq": "Cinq branches",
	"etoile": "Étoile", "nid": "Nid d'abeille", "turbine": "Turbine"}

static var _shared := {}
static var _noise: Texture2D
static var _rims := {}
static var _far := {}                     # silhouettes (outils/voitures_loin.py)

var car_id := ""
var info := {}
var slots := {}
var look := {}
var nodes := {}
## Chocs : [position, rayon, sens, profondeur] dans le repère de la voiture.
var impacts: Array = []
var _interior_owned := false
var _share := 1.0                         # voiture secondaire : le modèle simplifié prend le relais plus tôt
var _bias := 1.0
var opening := {}
var blinker := 0          # -1 gauche, 1 droite, 2 détresse
var plate_text := ""

var _mats := {}
var _rest := {}
var _open := {}
var _halo: MeshInstance3D
var _tire_proto: MeshInstance3D
var _caliper_proto: MeshInstance3D
var _blink_time := 0.0
var _lights := false
var _brake := false
var _reverse := false
var _static_wheels: Array = []
var _rolling: Array[Node3D] = []         # toutes les roues fabriquées pour cette voiture
var _charred := false                    # une pièce au moins a brûlé
var _wild := false                       # végétation chargée
var _loose := false                      # une pièce au moins ne tient plus très bien
var _swing := 0.0                        # balancement des pièces qui pendent
var _swing_speed := 0.0
var sharp := false                       # voiture que l'on conduit : autocollants en haute définition
var live_stickers := false               # à l'atelier, l'image des autocollants reste modifiable
var _livery: Livery
var _sticker_key := ""
var _at_wheel := false                   # la caméra est à la place du conducteur
var detail: CarDetail                    # moteur et habitacle vus de près (créé au premier besoin)


func setup(id: String, car_slots: Dictionary, appearance: Dictionary, dents := []) -> void:
	car_id = id
	info = Data.CARS[id]
	slots = car_slots
	look = appearance
	impacts = dents
	var scene: PackedScene = load("res://assets/cars/%s.glb" % id)
	var root := scene.instantiate()
	add_child(root)
	for child in root.find_children("*", "MeshInstance3D", true, false):
		nodes[str(child.name)] = child
	_silhouettes()
	_cast_shadow(nodes["far"])
	for n in nodes:
		_prepare(n, nodes[n])
	_add_halos()
	_tire_proto = nodes["tire"]
	_caliper_proto = nodes["caliper"]
	for proto in ["tire", "caliper"]:
		nodes[proto].get_parent().remove_child(nodes[proto])
		nodes.erase(proto)
	for n in SWING:
		if nodes.has(n):
			opening[n] = 0.0
			_open[n] = 0.0
	_build_plates(root)
	Graphics.set_moving(self)
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for proto in [_tire_proto, _caliper_proto]:
			if is_instance_valid(proto) and proto.get_parent() == null:
				proto.free()


# --- Matières ---------------------------------------------------------------------------

static func noise() -> Texture2D:
	if _noise == null:
		_noise = load("res://assets/textures/bruit.png")
	return _noise


static func _shader(name_: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % name_)
	m.set_shader_parameter("noise_texture", noise())
	for key in IMAGES[name_]:
		m.set_shader_parameter(key, load(("res://assets/textures/" + IMAGES[name_][key]).simplify_path()))
	return m


## Matière simple reprise du modèle 3D (couleur, rugosité, métal).
static func _plain(source: Material) -> ShaderMaterial:
	var m := _shader("car_part")
	var base := source as BaseMaterial3D
	if base != null:
		m.set_shader_parameter("albedo", base.albedo_color)
		m.set_shader_parameter("roughness", base.roughness)
		m.set_shader_parameter("metallic", base.metallic)
	var n := source.resource_name if source else ""
	m.set_shader_parameter("melts", 1.0 if n in MELTS else 0.0)
	if n in ["black_plastic", "dash", "interior", "door_card"]:
		m.set_shader_parameter("grain", 0.35)
	elif n in ["seat", "seat_fabric", "carpet"]:
		m.set_shader_parameter("grain", 0.45)
	return m


## Peinture d'une pièce seule, posée sur un établi : sa teinte et sa rouille lui sont propres.
static func loose_paint() -> ShaderMaterial:
	if not _shared.has("piece_seule"):
		_shared["piece_seule"] = _shader("car_paint")
		_shared["piece_seule"].set_shader_parameter("age", 0.5)
		_shared["piece_seule"].set_shader_parameter("dirt_amount", 0.35)
	return _shared["piece_seule"]


## Matière d'une pièce seule : le même métal, le même verre, la même fonte que montée sur la voiture.
static func loose(source: Material) -> ShaderMaterial:
	var n := source.resource_name if source else ""
	if n == "paint":
		return loose_paint()
	var key := "seule_" + n
	if not _shared.has(key):
		var m: ShaderMaterial
		match n:
			"glass", "lens":
				m = _shader("car_glass")
				m.set_shader_parameter("tint", Color(0.55, 0.58, 0.60))
				m.set_shader_parameter("opacity", 0.10)
				m.set_shader_parameter("flutes", 640.0)
			"taillight", "indicator", "lamp_white":
				m = _shader("car_lamp")
				m.set_shader_parameter("albedo", (source as BaseMaterial3D).albedo_color)
			_:
				m = _plain(source)
				if n in ["bay_paint", "cast_iron"]:
					m.set_shader_parameter("rusty", 1.0)
		_shared[key] = m
	return _shared[key]


func _material(source: Material, outside: bool) -> Material:
	var n := source.resource_name if source else ""
	var own: bool = outside or n in ["seat", "seat_fabric", "carpet", "dash", "bay_paint", "engine_cover", "needle", "dial", "screen", "caliper"]
	var table: Dictionary = _mats if own else _shared
	var key := n if outside or not own else "in_" + n
	if table.has(key):
		return table[key]
	var m: ShaderMaterial
	match n:
		"paint":
			m = _shader("car_paint")
			m.set_shader_parameter("belt_height", float(info.get("belt", 0.9)))
			m.set_shader_parameter("half_width", float(info["width"]) * 0.5)
			m.set_shader_parameter("car_length", float(info["half_length"]) * 2.0)
			var seed := absf(float(hash(car_id) % 997)) / 997.0
			m.set_shader_parameter("rust_shift", Vector3(seed * 3.1, seed * 7.7, seed * 5.3))
		"glass":
			m = _shader("car_glass")
			m.set_shader_parameter("wiper", Vector4(0.10, -0.52, float(info["cowl"][0]), float(info["cowl"][1])))
		"lens":
			m = _shader("car_glass")
			m.set_shader_parameter("tint", Color(0.55, 0.58, 0.60))
			m.set_shader_parameter("opacity", 0.10)
			m.set_shader_parameter("flutes", 640.0)
		"taillight", "indicator", "lamp_white":
			m = _shader("car_lamp")
			var base := source as BaseMaterial3D
			m.set_shader_parameter("albedo", base.albedo_color)
			m.set_shader_parameter("glow", {"taillight": Color(1.0, 0.02, 0.01), "indicator": Color(1.0, 0.38, 0.02),
				"lamp_white": Color(1.0, 0.95, 0.85)}[n])
			m.set_shader_parameter("rear_only", 1.0 if n == "lamp_white" else 0.0)
		"reste":
			m = _shader("car_far")
		"plate":
			m = _shader("car_plate")
			m.set_shader_parameter("atlas", load("res://assets/textures/plaque.png"))
		_:
			m = _plain(source)
			if n in ["bay_paint", "cast_iron"]:
				m.set_shader_parameter("rusty", 1.0)
	if outside or key == "in_bay_paint":
		m.set_shader_parameter("wheel_zone", Vector4(-float(info["front_axle"]), float(info["wheelbase"]) - float(info["front_axle"]),
			float(info["tire_radius"]), float(info["tire_radius"])))
		m.set_shader_parameter("wheel_face", float(info["track"]) * 0.5 + float(info["tire_width"]) * 0.5)
	table[key] = m
	return m


func _prepare(node_name: String, node: MeshInstance3D) -> void:
	var hidden: bool = node_name.begins_with("sous_")        # structure visible seulement si la pièce manque
	var outside: bool = node_name in OUTSIDE or hidden
	for i in node.mesh.get_surface_count():
		node.set_surface_override_material(i, _material(node.mesh.surface_get_material(i), outside))
	if node_name == "floor":
		var under := node.get_surface_override_material(0).duplicate() as ShaderMaterial
		under.set_shader_parameter("tuck", 0.06)
		_mats["plancher"] = under
		node.set_surface_override_material(0, under)
	elif node_name == "interior" and _mats.has("in_carpet"):
		_mats["in_carpet"].set_shader_parameter("tuck", 0.08)
	_rest[node_name] = node.transform
	if node_name in ["interior", "steering", "needle_speed", "needle_rpm", "boot"]:
		node.set_meta("dedans", true)
	node.set_instance_shader_parameter("part_offset", node.position)
	if hidden:
		node.visible = false
		node.set_instance_shader_parameter("part_glow", 0.0)
	if node_name == "far":
		node.visibility_range_begin = FAR
		node.visibility_range_end = DEEP
	elif node_name == "fond":
		node.visibility_range_begin = DEEP
		node.visibility_range_end = LOST
	elif node_name in UNDER_HOOD or node_name in ["steering", "needle_speed", "needle_rpm"]:
		node.visibility_range_end = 18.0
	elif node_name in ["interior", "boot", "exhaust"]:
		node.visibility_range_end = 26.0
	elif node_name == "spoiler":                 # accessoire : la silhouette ne l'a pas
		node.visibility_range_end = DEEP
	else:
		node.visibility_range_end = FAR
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Silhouettes de toutes les voitures : « id », « id_fond » (très loin) et « id_ombre ».
static func silhouettes() -> Dictionary:
	if _far.is_empty():
		var root: Node = (load("res://assets/cars/loin/loin.glb") as PackedScene).instantiate()
		for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
			_far[String(m.name)] = m.mesh
		root.free()
	return _far


## Remplace le modèle lointain par deux silhouettes légères, roues comprises.
func _silhouettes() -> void:
	silhouettes()
	var far: MeshInstance3D = nodes["far"]
	far.mesh = _far[car_id]
	var deep := MeshInstance3D.new()
	deep.name = "fond"
	deep.mesh = _far[car_id + "_fond"]
	deep.transform = far.transform
	far.get_parent().add_child(deep)
	nodes["fond"] = deep


## Vue du conducteur : montants garnis de plastique, et le toit coupe la lumière des lampadaires.
func set_cockpit(on: bool) -> void:
	_at_wheel = on
	_look_inside()
	if _mats.has("paint"):
		_mats["paint"].set_shader_parameter("cabin", float(info["cowl"][1]) + 0.05 if on else 99.0)
	for n in nodes:
		if n in ["hood", "fender_l", "fender_r", "bumper_f", "bumper_r", "far", "fond", "headlight_l", "headlight_r"] or nodes[n].has_meta("dedans"):
			continue
		nodes[n].layers = Graphics.INSIDE if on else 2


## Habitacle détaillé au volant ou portière ouverte, modèle simple le reste du temps.
func _look_inside() -> void:
	var seen := _at_wheel or open_amount("door_l") > 0.02 or open_amount("door_r") > 0.02
	if seen or detail != null:
		closer().open_cabin(seen)


## Végétation : chargée seulement pour les voitures à l'abandon.
func _plant() -> void:
	_wild = true
	var path := "res://assets/cars/pousse/%s.glb" % car_id
	if not ResourceLoader.exists(path):
		return
	var garden: Node = (load(path) as PackedScene).instantiate()
	var root: Node = nodes["far"].get_parent()
	for plant: MeshInstance3D in garden.find_children("*", "MeshInstance3D", true, false):
		var n := str(plant.name)
		var slot := n.trim_prefix("pousse_")
		var host: Node = nodes[slot] if n.begins_with("pousse_") and nodes.has(slot) else root
		plant.get_parent().remove_child(plant)
		plant.owner = null
		host.add_child(plant)
		plant.transform = Transform3D.IDENTITY
		for i in plant.mesh.get_surface_count():
			var kind := plant.mesh.surface_get_material(i).resource_name
			if not _mats.has(kind):
				_mats[kind] = _shader(kind)
			plant.set_surface_override_material(i, _mats[kind])
		plant.visibility_range_end = FAR
		plant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plant.layers = nodes["body"].layers
		nodes[n] = plant
	garden.free()


## Végétation d'une pièce : celle de la caisse, ou celle que la pièce portait en étant démontée.
func growth(slot: String) -> float:
	if slot == "body":
		return float(look.get("growth", 0.0)) * (1.0 - burnt("body"))
	var part = slots.get(slot)
	return 0.0 if part == null else float(part.get("growth", 0.0)) * (1.0 - burnt(slot))


## Part brûlée d'une pièce, ou de la caisse avec son habitacle (« body ») : 0 intacte, 1 calcinée.
func burnt(slot: String) -> float:
	var part = slots.get(slot)
	return float(look.get("burnt", 0.0)) if part == null else float(part.get("burnt", 0.0))


## Le feu a gagné toute la voiture jusque-là. Une pièce remplacée plus tard repart propre.
func set_burnt(much: float) -> void:
	look["burnt"] = maxf(much, float(look.get("burnt", 0.0)))
	for slot in slots:
		if slots[slot] != null:
			slots[slot]["burnt"] = maxf(much, burnt(slot))
	refresh_parts()


func _show_burnt() -> void:
	var was := _charred
	_charred = float(look.get("burnt", 0.0)) > 0.0 or slots.keys().any(func(slot: String) -> bool: return burnt(slot) > 0.0)
	if not _charred and not was:
		return
	for n: String in nodes:
		nodes[n].set_instance_shader_parameter("panel_burnt", burnt(n))
	for wheel in _rolling:
		if is_instance_valid(wheel):
			_char_wheel(wheel)


func _char_wheel(wheel: Node3D) -> void:
	(wheel.get_node("rim") as MeshInstance3D).set_instance_shader_parameter("panel_burnt", burnt("body"))
	(wheel.get_node("tire") as MeshInstance3D).set_instance_shader_parameter("panel_burnt", burnt("tires"))


## Vent de la route sur les herbes, dans le repère de la voiture ; à bonne allure les feuilles mortes s'envolent.
func blow(wind: Vector3, delta: float) -> void:
	if not _wild or not _mats.has("pousse"):
		return
	_mats["pousse"].set_shader_parameter("airflow", wind)
	var left: float = look.get("leaves", 1.0)
	if wind.length() > 11.0 and left > 0.0:
		look["leaves"] = maxf(0.0, left - delta * (wind.length() - 11.0) * 0.006)
		_mats["pousse"].set_shader_parameter("leaves", look["leaves"])


## Voiture secondaire : le modèle simplifié prend le relais plus tôt.
## wheels : roues qui ne sont pas accrochées au modèle ; sealed : rien ne s'y démonte, la structure cachée ne sert pas.
func lighten(share: float, bias: float, wheels := [], sealed := true) -> void:
	for slot in slots if sealed else {}:
		if nodes.has("sous_" + slot) and has_part(slot):
			nodes["sous_" + slot].free()
			nodes.erase("sous_" + slot)
	_share *= share
	_bias = bias
	var all := find_children("*", "GeometryInstance3D", true, false)
	for wheel: Node in wheels:
		all.append_array(wheel.find_children("*", "GeometryInstance3D", true, false))
	for node: GeometryInstance3D in all:
		if node.visibility_range_end < LOST:
			node.visibility_range_end *= share
		node.visibility_range_begin *= share
		node.lod_bias = bias


func _add_halos() -> void:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var index := PackedInt32Array()
	var i := 0
	for slot in ["headlight_l", "headlight_r", "taillight_l", "taillight_r"]:
		var node: MeshInstance3D = nodes[slot]
		var center: Vector3 = node.transform * node.get_aabb().get_center()
		# le halo, puis son reflet sur le sol mouillé
		for what in [0, 2]:
			for k in [0, 1, 2, 0, 2, 3]:
				index.append(points.size() + k)
			for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
				points.append(center)
				normals.append(Vector3.FORWARD if i < 2 else Vector3.BACK)
				uv.append(corner)
				uv2.append(Vector2(i, what))
		i += 1
	# faisceaux des phares dans l'air : ils se dessinent avec les halos, sans objet de plus
	const SEG := 20
	const FAR := 15.0
	for lamp in 2:
		var from := points[lamp * 8]
		var axis := Vector3(0.05 if lamp else -0.05, -0.045, -1.0).normalized()
		var side := axis.cross(Vector3.UP).normalized()
		var up := side.cross(axis)
		var first := points.size()
		for k in SEG + 1:
			var turn := TAU * k / SEG
			# faisceau aplati : plus large que haut, et le dégradé des bords suit cette forme
			var out := side * cos(turn) * 1.25 + up * sin(turn) * 0.55
			var face := (side * cos(turn) / 1.25 + up * sin(turn) / 0.55).normalized()
			for end in 2:
				points.append(from + axis * (FAR * end) + out * (2.5 if end else 0.07))
				normals.append((face - axis * 0.12).normalized())
				uv.append(Vector2(0, end))
				uv2.append(Vector2(lamp, 1))
		for k in SEG:
			for q in [0, 1, 3, 0, 3, 2]:
				index.append(first + k * 2 + q)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _halo_material())
	_halo = MeshInstance3D.new()
	_halo.mesh = mesh
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.extra_cull_margin = 8.0
	_halo.visible = false
	nodes["far"].get_parent().add_child(_halo)


static func _halo_material() -> ShaderMaterial:
	if not _shared.has("halo"):
		_shared["halo"] = ShaderMaterial.new()
		_shared["halo"].shader = load("res://shaders/halo.gdshader")
	return _shared["halo"]


## L'ombre portée vient d'une seule coque simplifiée, un peu rentrée : cinquante fois moins de calcul.
func _cast_shadow(source: MeshInstance3D) -> void:
	var shade := MeshInstance3D.new()
	shade.mesh = _far[car_id + "_ombre"]
	shade.transform = source.transform
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	shade.visibility_range_end = LOST
	if not _shared.has("ombre"):
		_shared["ombre"] = StandardMaterial3D.new()
		_shared["ombre"].cull_mode = BaseMaterial3D.CULL_DISABLED
	shade.set_surface_override_material(0, _shared["ombre"])
	source.get_parent().add_child(shade)


func mat(material_name: String) -> ShaderMaterial:
	return _mats.get(material_name)


func _set_all(parameter: String, value: Variant, names := []) -> void:
	for n in _mats:
		if names.is_empty() or n in names:
			_mats[n].set_shader_parameter(parameter, value)


# --- État des pièces ---------------------------------------------------------------------

func cond(slot: String) -> float:
	var p = slots.get(slot)
	return 0.0 if p == null else float(p["cond"])


func has_part(slot: String) -> bool:
	return slots.get(slot) != null


func refresh() -> void:
	refresh_look()
	refresh_parts()
	refresh_impacts()


func refresh_look() -> void:
	var paint := mat("paint")
	var dirt: float = look.get("dirt", 0.0)
	paint.set_shader_parameter("paint_color", look.get("paint", Color.RED))
	paint.set_shader_parameter("second_color", look.get("second", Color(0.85, 0.85, 0.83)))
	paint.set_shader_parameter("stripes", int(look.get("stripes", 0)))
	var finish: Dictionary = Data.FINISHES.get(look.get("finish", "metal"), Data.FINISHES["metal"])
	paint.set_shader_parameter("gloss", finish["gloss"])
	paint.set_shader_parameter("metallic_flake", finish["flake"])
	paint.set_shader_parameter("age", float(look.get("age", 0.0)))
	var age: float = look.get("age", 0.0)
	var rust: float = look.get("rust", 0.0)
	_set_all("dirt_amount", dirt, DIRTY)
	_set_all("faded", age * 0.8, ["black_plastic", "trim", "accent"])
	if _mats.has("lens"):
		_mats["lens"].set_shader_parameter("dirt_amount", dirt * 0.5 + age * 0.6)
	if _mats.has("reste"):
		_mats["reste"].set_shader_parameter("faded", age * 0.8)
		_mats["reste"].set_shader_parameter("rim_color", look.get("rim", Color(0.6, 0.6, 0.63)))
	for key in ["black_plastic", "chrome", "cast_iron", "aluminium"]:
		if _mats.has(key):
			_mats[key].set_shader_parameter("worn", rust * (0.85 if key != "black_plastic" else 0.0))
	var tint: float = look.get("tint", 0.28)
	mat("glass").set_shader_parameter("opacity", remap(tint, 0.28, 0.92, 0.20, 0.93))
	var seat: Color = look.get("seat", Color(0.1, 0.09, 0.09))
	for key in ["in_seat", "in_seat_fabric"]:
		if _mats.has(key):
			_mats[key].set_shader_parameter("albedo", seat if key == "in_seat" else seat.lightened(0.10))
	for key in ["in_seat", "in_seat_fabric", "in_carpet", "in_dash"]:
		if _mats.has(key):
			_mats[key].set_shader_parameter("torn", float(look.get("torn", 0.0)) * (0.0 if key in ["in_carpet", "in_dash"] else 1.0))
			_mats[key].set_shader_parameter("dirt_amount", float(look.get("torn", 0.0)) * (1.0 if key == "in_carpet" else 0.8))
	for key in ["in_bay_paint", "bay_paint"]:
		if _mats.has(key):
			_mats[key].set_shader_parameter("albedo", Color(look.get("paint", Color.RED)).darkened(0.25))
			_mats[key].set_shader_parameter("worn", rust * 0.92)
	if detail != null:
		detail.refresh()
	refresh_glass()
	for wheel in _static_wheels:
		_paint_wheel(wheel)
	refresh_stickers()


## Vitres : étoiles du pare-brise feuilleté, vitres trempées tombées en miettes.
func refresh_glass() -> void:
	var states := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0])
	var broken: Array = look.get("windows", [])
	for i in mini(broken.size(), 7):
		states[i] = float(broken[i])
	var spots := PackedVector4Array()
	var list: Array = look.get("stars", [])
	for i in 4:
		spots.append(Vector4(list[i][0], list[i][1], list[i][2], list[i][3]) if i < list.size() else Vector4(0, 0, 0, 1))
	var m := mat("glass")
	m.set_shader_parameter("glass_state", states)
	m.set_shader_parameter("stars", spots)
	m.set_shader_parameter("star_count", mini(list.size(), 4))


func window_broken(id: int) -> bool:
	var broken: Array = look.get("windows", [])
	return id < broken.size() and float(broken[id]) > 0.5


func has_window(id: int) -> bool:
	return (info.get("windows", [1, 2, 3, 4, 5, 6]) as Array).any(func(i: Variant) -> bool: return int(i) == id)


func break_window(id: int) -> void:
	set_window(id, 1.0)


func set_window(id: int, broken_: float) -> void:
	var broken: Array = (look.get("windows", []) as Array).duplicate()
	while broken.size() < 7:
		broken.append(0.0)
	broken[id] = broken_
	look["windows"] = broken
	refresh_glass()


## Vitre portée par une pièce démontable : 0 s'il n'y en a pas.
func window_of(slot: String) -> int:
	if slot == "trunk":
		return 2 if info.get("hatch", false) else 0
	var four: bool = int(info.get("doors", 2)) == 4
	return {"door_r": 5, "door_l": 6, "door_rr": 3 if four else 0, "door_rl": 4 if four else 0}.get(slot, 0)


## Impact sur le pare-brise ; un choc voisin agrandit l'étoile existante.
func star_windshield(at: Vector3, radius: float) -> void:
	var list: Array = (look.get("stars", []) as Array).duplicate(true)
	for st in list:
		if Vector3(st[0], st[1], st[2]).distance_to(at) < 0.16:
			st[3] = minf(0.75, float(st[3]) + radius * 0.5)
			look["stars"] = list
			refresh_glass()
			return
	if list.size() >= 4:
		list.pop_front()
	list.append([at.x, at.y, at.z, radius])
	look["stars"] = list
	refresh_glass()


## Autocollants : dessinés une fois sur une image, qui sert ensuite de décor à la peinture.
func refresh_stickers() -> void:
	var list: Array = look.get("stickers", [])
	var paint := mat("paint")
	if list.is_empty():
		paint.set_shader_parameter("livery_on", 0.0)
		paint.set_shader_parameter("livery", null)
		if is_instance_valid(_livery):
			_livery.queue_free()
		_livery = null
		_sticker_key = ""
		return
	var key := "%s %s" % [live_stickers, JSON.stringify(list)]
	if key == _sticker_key:
		return
	_sticker_key = key
	if not is_instance_valid(_livery) or _livery.is_queued_for_deletion():
		_livery = Livery.new()
		_livery.setup(info, 2048 if sharp else 1024)
		add_child(_livery)
	_livery.show_stickers(list.duplicate(true))
	if live_stickers:
		paint.set_shader_parameter("livery", _livery.get_texture())
		paint.set_shader_parameter("livery_on", 1.0)
	else:
		_livery.baked.connect(_wear, CONNECT_ONE_SHOT)
		_livery.bake()
		_livery = null


func _wear(texture: Texture2D) -> void:
	mat("paint").set_shader_parameter("livery", texture)
	mat("paint").set_shader_parameter("livery_on", 1.0)


func refresh_parts() -> void:
	if not _wild:
		for slot in ["body"] + PAINTED:
			if growth(slot) > 0.02:
				_plant()
				break
	var hood_shut: bool = has_part("hood") and float(_open.get("hood", 0.0)) < 0.02
	for slot in UNDER_HOOD:
		if nodes.has(slot):
			nodes[slot].visible = (slot == "bay" or has_part(slot)) and not hood_shut
	if not hood_shut or detail != null:
		closer().open_hood(not hood_shut)
	_look_inside()
	nodes["exhaust"].visible = has_part("exhaust")
	nodes["spoiler"].visible = has_part("spoiler")
	nodes["boot"].visible = bool(info.get("hatch", false)) or not has_part("trunk") or float(_open.get("trunk", 0.0)) > 0.02
	for slot in slots:
		if not nodes.has(slot) or slot in UNDER_HOOD or slot in ["exhaust", "spoiler"]:
			continue
		var node: MeshInstance3D = nodes[slot]
		node.visible = has_part(slot)
		if nodes.has("sous_" + slot):
			nodes["sous_" + slot].visible = not has_part(slot)
		if nodes.has("trou_" + slot):
			nodes["trou_" + slot].visible = not has_part(slot) and growth("body") > 0.05
			nodes["trou_" + slot].set_instance_shader_parameter("panel_growth", growth("body"))
		if not has_part(slot):
			continue
		var part: Dictionary = slots[slot]
		_overgrow(slot)
		if slot.contains("light"):                # optique cassée : morceaux de glace et de plastique manquants
			node.set_instance_shader_parameter("part_worn", clampf((0.42 - cond(slot)) / 0.42, 0.0, 1.0))
		if part.has("fold"):
			var box := node.mesh.get_aabb()
			node.set_instance_shader_parameter("part_fold", Vector4(float(part["fold"]), node.position.z + box.position.z,
				node.position.z + box.end.z, 0.0))
		else:
			node.set_instance_shader_parameter("part_fold", Vector4.ZERO)
		node.set_instance_shader_parameter("part_dent", clampf((0.92 - cond(slot)) / 0.45, 0.0, 1.0))
		if slot in PAINTED:
			var own := Color(0, 0, 0, 0)
			if part.has("paint"):
				own = Color.html(part["paint"])
				own.a = 1.0
			node.set_instance_shader_parameter("panel_color", own)
			node.set_instance_shader_parameter("panel_rust", float(part.get("rust", look.get("rust", 0.0))))
	for slot in UNDER_HOOD + ["exhaust"]:
		if nodes.has(slot):
			var wear := float(look.get("rust", 0.0)) * 0.8 if slot == "bay" else 1.0 - cond(slot)
			var wild := growth("body")
			if wild > 0.02 and slot != "bay":
				# dix ans dehors : la mécanique d'origine a rouillé et verdi, une pièce neuve reste propre
				wear = maxf(wear, 0.55 * wild) if cond(slot) < 0.85 else wear
			nodes[slot].set_instance_shader_parameter("part_worn", clampf(wear, 0.0, 0.9))
			nodes[slot].set_instance_shader_parameter("panel_growth", clampf(wild * wear * (1.0 if not has_part("hood") else 0.7), 0.0, 1.0))
	if _mats.has("in_caliper"):                  # étriers rouges sur les freins de sport, ternis par l'âge sinon
		var racy: bool = has_part("brakes") and slots["brakes"]["tier"] == "sport"
		_mats["in_caliper"].set_shader_parameter("albedo", Color(0.50, 0.025, 0.015) if racy else Color(0.21, 0.20, 0.19))
		_mats["in_caliper"].set_shader_parameter("worn", 0.0 if racy else 0.25 + 0.65 * (1.0 - cond("brakes")))
	for n in ["body", "far", "fond"]:
		nodes[n].set_instance_shader_parameter("panel_rust", float(look.get("rust", 0.0)))
	_overgrow("body")
	for n in ["far", "fond"]:
		nodes[n].set_instance_shader_parameter("panel_growth", growth("body") * 0.9)
	if _mats.has("pousse"):
		_mats["pousse"].set_shader_parameter("leaves", float(look.get("leaves", 1.0)))
	_show_burnt()
	_place_panels()
	_update_glow()


func _overgrow(slot: String) -> void:
	var g := growth(slot)
	nodes[slot].set_instance_shader_parameter("panel_growth", g)
	if nodes.has("pousse_" + slot):
		nodes["pousse_" + slot].visible = g > 0.02
		nodes["pousse_" + slot].set_instance_shader_parameter("panel_growth", g)


## Un panneau abîmé ne tombe plus juste : pare-chocs qui pend, capot bâillant, porte affaissée.
func _place_panels() -> void:
	var half: float = info["half_length"]
	_loose = false
	for slot in PAINTED:
		if not nodes.has(slot):
			continue
		var node: MeshInstance3D = nodes[slot]
		var worn := clampf((0.42 - cond(slot)) / 0.42, 0.0, 1.0) if has_part(slot) else 0.0
		_loose = _loose or worn > 0.25
		var rest: Transform3D = _rest[slot]
		var t := rest
		if slot.begins_with("bumper"):
			# il pend du côté où ses attaches ont cédé, et se balance en roulant
			var end := -1.0 if slot == "bumper_f" else 1.0
			var side: float = 1.0
			if has_part(slot):
				side = float(slots[slot].get("side", 1.0 if slot == "bumper_f" else -1.0))
			var pivot := Vector3(side * float(info["width"]) * 0.44, 0.50, end * (half - 0.18))
			var fall := worn * 0.055 + worn * worn * 0.075
			var rot := Basis(Vector3.BACK, (fall + _swing * worn * 0.5) * side) * Basis(Vector3.UP, worn * worn * 0.05 * side * end)
			t = Transform3D(rot, pivot - rot * pivot) * rest
		elif slot.begins_with("fender"):
			# l'aile décollée s'écarte de la caisse, vers l'avant
			var way := 1.0 if slot == "fender_r" else -1.0
			var hinge := Vector3(way * float(info["width"]) * 0.5, 0.6, float(info["cowl"][1]))
			var rot := Basis(Vector3.UP, -way * worn * 0.035) * Basis(Vector3.BACK, way * worn * 0.02)
			t = Transform3D(rot, hinge - rot * hinge) * rest
		elif SWING.has(slot):
			var axis: Vector3 = SWING[slot][0]
			var angle: float = float(_open.get(slot, 0.0)) * float(SWING[slot][1])
			if worn > 0.0:
				if slot == "hood" or slot == "trunk":
					angle += (worn * 0.040 + absf(_swing) * worn * 0.25) * signf(float(SWING[slot][1]))
				else:
					t.origin.y -= worn * 0.008
					angle += worn * 0.018 * signf(float(SWING[slot][1]))
			t.basis = Basis(axis, angle) * rest.basis
		node.transform = t


## Toit ou flanc enfoncé : le ciel de toit, les pare-soleil, la planche de bord et les sièges suivent la tôle.
## Leurs matières sont communes à toutes les voitures ; celle-ci reçoit donc les siennes.
func _own_interior() -> void:
	if _interior_owned:
		return
	_interior_owned = true
	var common := _shared.values()
	for n in ["interior", "steering"]:
		if not nodes.has(n):
			continue
		var node: MeshInstance3D = nodes[n]
		for i in node.mesh.get_surface_count():
			var m := node.get_surface_override_material(i)
			if m in common:
				var key := "toit_%d" % common.find(m)
				if not _mats.has(key):
					_mats[key] = m.duplicate()
				node.set_surface_override_material(i, _mats[key])


func refresh_impacts() -> void:
	if impacts.any(func(h: Variant) -> bool: return float(h[5]) < -0.5 or (absf(float(h[4])) > 0.6 and float(h[7]) > 0.09)):
		_own_interior()
	var a := PackedVector4Array()
	var b := PackedVector4Array()
	var c := PackedFloat32Array()
	var d := PackedVector2Array()
	var rolled := false
	for i in MAX_IMPACTS:
		c.append(0.0)
		d.append(Vector2.ZERO)
		if i < impacts.size():
			var h: Array = _full(impacts[i])
			c[i] = float(h[8])
			d[i] = Vector2(h[9], h[10])
			rolled = rolled or (float(h[5]) < -0.6 and (float(h[7]) > 0.03 or float(h[9]) > 0.1))
			a.append(Vector4(h[0], h[1], h[2], h[3]))
			b.append(Vector4(h[4], h[5], h[6], h[7]))
		else:
			a.append(Vector4(0, 0, 0, 1))
			b.append(Vector4.ZERO)
	# une tôle froissée a besoin de tous ses points : les pièces touchées gardent leur modèle le plus fin
	for n in nodes:
		nodes[n].lod_bias = _bias * ((3.0 if sharp else 1.4) if _crumpled(nodes[n]) else 1.0)
	for m in _mats.values():
		m.set_shader_parameter("impact_pos", a)
		m.set_shader_parameter("impact_dir", b)
		m.set_shader_parameter("impact_wide", c)
		m.set_shader_parameter("impact_rub", d)
		m.set_shader_parameter("impact_count", mini(impacts.size(), MAX_IMPACTS))
	if _mats.has("black_plastic"):
		_mats["black_plastic"].set_shader_parameter("mast_top", float(info["height"]) + 0.012 if rolled else 99.0)
	# la mécanique ne se plie pas : elle recule d'un bloc
	for slot in UNDER_HOOD:
		if nodes.has(slot) and slot != "bay":
			var rest: Transform3D = _rest[slot]
			var center: Vector3 = rest * (nodes[slot] as MeshInstance3D).mesh.get_aabb().get_center()
			nodes[slot].position = rest.origin + crush_at(center) * (0.45 if slot == "engine" else 0.95)


## Un choc peut-il déformer cette pièce ? L'habitacle ne bouge que si ses matières lui sont propres.
func _crumpled(node: MeshInstance3D) -> bool:
	if impacts.is_empty() or (node.has_meta("dedans") and not _interior_owned):
		return false
	var place := node.transform
	if node.get_parent() is MeshInstance3D:        # végétation accrochée à un panneau
		place = (node.get_parent() as MeshInstance3D).transform * place
	var box := place * node.get_aabb()
	for h in impacts:
		if float(h[7]) < 0.004:                  # peinture râpée, tôle intacte
			continue
		var at := Vector3(h[0], h[1], h[2])
		var reach := float(h[3]) + float(_full(h)[8]) + 0.24 + float(h[7]) * 2.6
		if at.distance_to(at.clamp(box.position, box.end)) < reach:
			return true
	return false


## Enfoncement ressenti en un point de la voiture : même calcul que dans car_deform.gdshaderinc.
func crush_at(p: Vector3) -> Vector3:
	var out := Vector3.ZERO
	for h in impacts:
		var toward := Vector3(h[4], h[5], h[6])
		var r := p - Vector3(h[0], h[1], h[2])
		var along := r.dot(toward)
		r -= toward * along
		var side := Vector3(toward.z, 0.0, -toward.x)
		var wide := float(_full(h)[8])
		r -= side * clampf(r.dot(side), -wide, wide)
		var across := r.length() / float(h[3])
		if across < 1.0:
			var f := 1.0 - across * across
			var reach := 0.24 + float(h[7]) * 2.6
			out += toward * float(h[7]) * f * f * (1.0 - smoothstep(0.0, reach, along)) * (1.0 - smoothstep(0.25, 0.6, -along))
	return out


## Ajoute un choc visible (repère de la voiture). Deux chocs voisins s'additionnent.
## wide : demi-largeur de ce qu'on a touché (0 : un poteau, 0,7 : un mur).
func add_impact(at: Vector3, toward: Vector3, depth: float, radius: float, wide := 0.0) -> void:
	for h in impacts:
		var was := float(_full(h)[8])
		if at.distance_to(Vector3(h[0], h[1], h[2])) < radius * 0.55 + minf(was, wide) * 0.5 and Vector3(h[4], h[5], h[6]).dot(toward) > 0.6:
			h[7] = minf(0.42 if absf(toward.z) > absf(toward.x) else 0.28, float(h[7]) + depth * 0.7)
			h[3] = minf(1.05, maxf(float(h[3]), radius) + 0.05)
			if wide > was:
				h[8] = wide
			refresh_impacts()
			return
	if impacts.size() >= MAX_IMPACTS:
		var weakest := 0
		for i in impacts.size():
			if float(impacts[i][7]) < float(impacts[weakest][7]):
				weakest = i
		impacts.remove_at(weakest)
	impacts.append([at.x, at.y, at.z, radius, toward.x, toward.y, toward.z, depth, wide, 0.0, 0.0])
	refresh_impacts()


## Pièces mal fixées qui battent en roulant. push : secousse latérale et longitudinale (m/s²).
func rattle(push: float, delta: float) -> void:
	if not _loose:
		return
	_swing_speed += (-_swing * 190.0 - _swing_speed * 5.5 + push * 1.1) * delta
	_swing = clampf(_swing + _swing_speed * delta, -0.16, 0.16)
	if absf(_swing) > 0.002 or absf(_swing_speed) > 0.02:
		_place_panels()


## Tôle râpée : le bitume (en tonneau) ou un mur emporte la peinture dans le sens de la glissade.
## much : force du passage, de 0 à 1 ; way : vitesse dans le repère de la voiture.
func scratch(at: Vector3, radius: float, toward := Vector3.ZERO, much := 0.12, way := Vector3.BACK) -> void:
	if toward == Vector3.ZERO:
		toward = Vector3(-signf(at.x), 0, 0)
	for h in impacts:
		if at.distance_to(Vector3(h[0], h[1], h[2])) < float(h[3]) * 0.7 and Vector3(h[4], h[5], h[6]).dot(toward) > 0.3:
			_full(h)
			if float(h[9]) < 0.05:
				h[10] = atan2(way.x, way.z)
			h[7] = maxf(float(h[7]), minf(0.030, float(h[7]) + 0.004))
			h[9] = minf(1.0 if toward.y < -0.5 else 0.8, float(h[9]) + much)
			refresh_impacts()
			return
	if impacts.size() < MAX_IMPACTS:
		impacts.append([at.x, at.y, at.z, radius, toward.x, toward.y, toward.z, 0.012, 0.0, much, atan2(way.x, way.z)])
		refresh_impacts()


## Colonnes d'un choc : position, rayon, sens, profondeur, demi-largeur, tôle râpée, sens de la glissade.
## Les parties enregistrées avec une ancienne version en ont moins : on complète.
static func _full(h: Array) -> Array:
	while h.size() < 11:
		h.append(0.0)
	return h


# --- Éclairage ------------------------------------------------------------------------------

func set_signals(lights: bool, brake: bool, reverse: bool) -> void:
	if lights == _lights and brake == _brake and reverse == _reverse:
		return
	_lights = lights
	_brake = brake
	_reverse = reverse
	_update_glow()


func lamp_works(slot: String) -> bool:
	return has_part(slot) and cond(slot) >= 0.15


func _update_glow() -> void:
	if not _mats.has("taillight"):
		return
	_mats["taillight"].set_shader_parameter("glow_strength", 5.5 if _brake else (1.3 if _lights else 0.0))
	_mats["reste"].set_shader_parameter("glow_strength", (3.6 if _brake else (0.9 if _lights else 0.0)) if lamp_works("taillight_l") or lamp_works("taillight_r") else 0.0)
	_mats["reste"].set_shader_parameter("head", 1.8 if _lights and (lamp_works("headlight_l") or lamp_works("headlight_r")) else 0.0)
	_mats["lamp_white"].set_shader_parameter("glow_strength", 3.0 if _reverse else 0.0)
	for n in ["bulb", "reflector"]:
		if _mats.has(n):
			_mats[n].set_shader_parameter("glow", Color(1.0, 0.93, 0.80))
			_mats[n].set_shader_parameter("glow_strength", (16.0 if n == "bulb" else 1.6) if _lights else 0.0)
	for slot in ["headlight_l", "headlight_r", "taillight_l", "taillight_r"]:
		nodes[slot].set_instance_shader_parameter("part_glow", 1.0 if lamp_works(slot) else 0.0)
	_halo.visible = _lights or _brake
	var rear := 1.6 if _brake else (0.7 if _lights else 0.0)
	_halo.set_instance_shader_parameter("lamps", Vector4(
		1.0 if _lights and lamp_works("headlight_l") else 0.0, 1.0 if _lights and lamp_works("headlight_r") else 0.0,
		rear if lamp_works("taillight_l") else 0.0, rear if lamp_works("taillight_r") else 0.0))
	for n in ["in_dial", "in_needle", "in_screen"]:
		if _mats.has(n):
			_mats[n].set_shader_parameter("glow", {"in_dial": Color(0.10, 0.16, 0.12), "in_needle": Color(1.0, 0.25, 0.05),
				"in_screen": Color(0.15, 0.9, 0.5)}[n])
			_mats[n].set_shader_parameter("glow_strength", 0.8 if _lights else 0.05)
	if detail != null:
		detail.light_dash(_lights)


# --- Animation -------------------------------------------------------------------------------

func _process(delta: float) -> void:
	var moved := false
	for n in opening:
		var goal: float = opening[n]
		var now: float = _open[n]
		if not is_equal_approx(goal, now):
			_open[n] = move_toward(now, goal, delta * 1.7)
			moved = true
	if moved:
		refresh_parts()
	if blinker != 0:
		_blink_time += delta
		_show_blink(blink_lit())
	elif _blink_time > 0.0:
		_blink_time = 0.0
		_show_blink(false)


func _show_blink(on: bool) -> void:
	for n in ["indicator", "reste"]:
		_mats[n].set_shader_parameter("glow_left", 4.5 if on and blinker in [-1, 2] else 0.0)
		_mats[n].set_shader_parameter("glow_right", 4.5 if on and blinker in [1, 2] else 0.0)


## Le clignotant est-il allumé à cet instant ?
func blink_lit() -> bool:
	return blinker != 0 and fmod(_blink_time, 0.72) < 0.38


func open_amount(n: String) -> float:
	return _open.get(n, 0.0)


## Modèles détaillés de cette voiture (moteur, habitacle).
func closer() -> CarDetail:
	if detail == null:
		detail = CarDetail.new(self)
		add_child(detail)
	return detail


## Place d'une pièce montée et fermée, dans le repère de la voiture.
func rest_of(part: String) -> Transform3D:
	return _rest[part]


## Volant et aiguilles des compteurs.
func animate_cockpit(steer: float, kmh: float, rpm: float, delta: float) -> void:
	var wheel: Node3D = nodes["steering"]
	var toward_driver := Vector3(0, 0, 1)
	wheel.basis = _rest["steering"].basis * Basis(toward_driver, steer * 7.5)
	var values := {"needle_speed": kmh / float(info.get("dial_speed", 220.0)), "needle_rpm": rpm / 8000.0}
	for key in values:
		var needle: Node3D = nodes[key]
		var goal: Basis = _rest[key].basis * Basis(toward_driver, deg_to_rad(135.0 - 270.0 * clampf(values[key], 0.0, 1.0)))
		needle.basis = needle.basis.orthonormalized().slerp(goal.orthonormalized(), minf(1.0, delta * 10.0))


# --- Roues --------------------------------------------------------------------------------------

static func rim_mesh(style: String) -> Mesh:
	if _rims.is_empty():
		var root: Node = load("res://assets/cars/jantes.glb").instantiate()
		for m in root.find_children("*", "MeshInstance3D", true, false):
			_rims[str(m.name).trim_prefix("rim_")] = m.mesh
		root.free()
	return _rims.get(style, _rims["tole"])


## Pneu et jante d'un côté (-1 gauche, 1 droite).
func make_wheel(side: float, index := 0) -> Node3D:
	var holder := Node3D.new()
	holder.set_meta("roue", index)
	var tire: MeshInstance3D = _tire_proto.duplicate()
	tire.transform = Transform3D.IDENTITY
	tire.name = "tire"
	holder.add_child(tire)
	var rim := MeshInstance3D.new()
	rim.name = "rim"
	var r: float = info["rim_radius"]
	rim.scale = Vector3(float(info["tire_width"]) * 0.001, r, r)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(rim)
	for part: GeometryInstance3D in [tire, rim]:            # au-delà, les roues font partie de la silhouette
		part.visibility_range_end = FAR * _share
		part.lod_bias = _bias
	if side < 0:
		holder.rotation.y = PI
	_paint_wheel(holder)
	Graphics.set_moving(holder)
	_rolling.append(holder)
	if _charred:
		_char_wheel(holder)
	return holder


func make_caliper(side: float) -> MeshInstance3D:
	var cal: MeshInstance3D = _caliper_proto.duplicate()
	cal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cal.transform = Transform3D.IDENTITY
	if side < 0:
		cal.rotation.y = PI
	for i in cal.mesh.get_surface_count():
		cal.set_surface_override_material(i, _material(cal.mesh.surface_get_material(i), false))
	cal.layers = 2
	return cal


func _paint_wheel(holder: Node3D) -> void:
	var rim: MeshInstance3D = holder.get_node("rim")
	var index := int(holder.get_meta("roue", 0))
	# enjoliveur perdu, ou roue de secours en tôle : la jante nue, rouillée
	var naked: bool = (look.get("lost_caps", []) as Array).any(func(i: Variant) -> bool: return int(i) == index)
	rim.mesh = rim_mesh("tole" if naked else look.get("rim_style", info.get("rim", "tole")))
	if naked and not _mats.has("rim_naked"):
		_mats["rim_naked"] = _shader("car_part")
		_mats["rim_naked"].set_shader_parameter("albedo", Color(0.075, 0.072, 0.070))
		_mats["rim_naked"].set_shader_parameter("metallic", 0.35)
		_mats["rim_naked"].set_shader_parameter("roughness", 0.62)
		_mats["rim_naked"].set_shader_parameter("rusty", 1.0)
	if naked:
		_mats["rim_naked"].set_shader_parameter("worn", 0.35 + float(look.get("rust", 0.0)) * 0.65)
		_mats["rim_naked"].set_shader_parameter("dirt_amount", float(look.get("dirt", 0.0)))
	if not _mats.has("rim"):
		_mats["rim"] = _shader("car_part")
		_mats["rim"].set_shader_parameter("metallic", 0.85)
		_mats["rim"].set_shader_parameter("roughness", 0.26)
	_mats["rim"].set_shader_parameter("albedo", look.get("rim", Color(0.6, 0.6, 0.63)))
	_mats["rim"].set_shader_parameter("worn", float(look.get("rust", 0.0)) * 0.75)
	_mats["rim"].set_shader_parameter("dirt_amount", float(look.get("dirt", 0.0)) * 0.6)
	for i in rim.mesh.get_surface_count():
		var source := rim.mesh.surface_get_material(i)
		rim.set_surface_override_material(i, _mats["rim_naked" if naked else "rim"] if source.resource_name == "rim" else _material(source, false))
	var tire: MeshInstance3D = holder.get_node("tire")
	if not _mats.has("tire"):
		_mats["tire"] = _shader("tire")
		_mats["tire"].set_shader_parameter("radius", float(info["tire_radius"]))
		_mats["tire"].set_shader_parameter("width", float(info["tire_width"]) * 0.001)
	_mats["tire"].set_shader_parameter("tread", smoothstep(0.05, 0.6, cond("tires")))
	_mats["tire"].set_shader_parameter("sport", 1.0 if has_part("tires") and slots["tires"]["tier"] == "sport" else 0.0)
	_mats["tire"].set_shader_parameter("dirt_amount", float(look.get("dirt", 0.0)))
	_mats["tire"].set_shader_parameter("drop", tire_sag())
	_mats["tire"].set_shader_parameter("mossy", clampf(growth("body") + (0.35 - cond("tires")) * 2.0, 0.0, 1.0) if cond("tires") < 0.35 else 0.0)
	for i in tire.mesh.get_surface_count():
		var source := tire.mesh.surface_get_material(i)
		tire.set_surface_override_material(i, _mats["tire"] if source.resource_name == "tire" else _material(source, false))


## Position des quatre roues, dans l'ordre avant gauche, avant droite, arrière gauche, arrière droite.
func wheel_positions() -> Array:
	var x: float = float(info["track"]) * 0.5
	var f: float = -float(info["front_axle"])
	var r: float = float(info["wheelbase"]) + f
	return [Vector3(-x, 0, f), Vector3(x, 0, f), Vector3(-x, 0, r), Vector3(x, 0, r)]


## Affaissement des vieux pneus sous-gonflés, en mètres.
func tire_sag() -> float:
	return 0.013 * smoothstep(0.34, 0.12, cond("tires"))


## Roues posées au sol, pour une voiture immobile.
func add_static_wheels(steer := 0.0) -> void:
	for p in wheel_positions():
		var side := signf(p.x)
		var wheel := make_wheel(side, _static_wheels.size())
		wheel.position = p + Vector3(0, float(info["tire_radius"]) - tire_sag(), 0)
		if p.z < 0.0:
			wheel.rotation.y += steer
		add_child(wheel)
		_static_wheels.append(wheel)


func static_wheels() -> Array:
	return _static_wheels


## Fait tourner et braquer ces roues-là, pour une voiture qu'un script déplace.
func turn_static_wheels(angle: float, steer: float) -> void:
	for wheel: Node3D in _static_wheels:
		var left := wheel.position.x < 0.0
		var turn := Basis(Vector3.UP, (steer if wheel.position.z < 0.0 else 0.0) + (PI if left else 0.0))
		wheel.basis = turn * Basis(Vector3.RIGHT, angle if left else -angle)


func refresh_wheels(wheels: Array) -> void:
	for w in wheels:
		_paint_wheel(w)


# --- Plaques -------------------------------------------------------------------------------------

## Numéro inventé, au format actuel.
static func random_plate() -> String:
	var letters := "ABCDEFGHJKLMNPQRSTVWXYZ"
	var pick := func() -> String:
		return letters[randi() % letters.length()]
	return "%s%s-%03d-%s%s" % [pick.call(), pick.call(), 1 + randi() % 999, pick.call(), pick.call()]


func _build_plates(root: Node) -> void:
	set_plate(look.get("plate", ""))
	var m := mat("plate")
	for n in ["plate_f", "plate_r"]:
		var marker: Node3D = root.find_child(n, true, false)
		if marker == null or m == null:
			continue
		var t: Transform3D = (marker.get_parent() as Node3D).transform * marker.transform
		var end: String = n.right(2)
		m.set_shader_parameter("center" + end, t.origin)
		m.set_shader_parameter("right" + end, t.basis.x.normalized())
		m.set_shader_parameter("up" + end, t.basis.y.normalized())


func set_plate(text: String) -> void:
	plate_text = text if text != "" else random_plate()
	var m := mat("plate")
	if m == null:
		return
	var out := PackedInt32Array()
	for i in 9:
		var c := plate_text.unicode_at(i) if i < plate_text.length() else 45
		out.append(c - 65 if c >= 65 and c <= 90 else (c - 48 + 26 if c >= 48 and c <= 57 else 36))
	m.set_shader_parameter("glyphs", out)
