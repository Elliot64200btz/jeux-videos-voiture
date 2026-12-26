extends Node3D
## Moteur de l'établi, pièce par pièce (assets/moteurs, fabriqués par outils/moteurs_pieces.py) : ce qui est monté, ce qui bouge, la coupe.
## Repère : z vers l'avant (distribution), y vers le haut, le vilebrequin tourne autour de z.

const LIBRARY := "res://assets/moteurs/%s.res"
const TEXTURES := {"noise_texture": "bruit.png", "corrosion": "", "rust_texture": ""}

static var _plans := {}

var code := ""
var plan := {}
var lib: MeshLibrary
var nodes := {}                           # nom de maille -> ses nœuds
var whole: ShaderMaterial                 # matière ordinaire
var open: ShaderMaterial                  # matière de la vue en coupe
var angle := 0.0                          # vilebrequin, en radians
var _names := {}
var _rods: Array[Node3D] = []
var _pistons: Array[Node3D] = []


static func plans() -> Dictionary:
	if _plans.is_empty():
		_plans = JSON.parse_string(FileAccess.get_file_as_string("res://assets/moteurs/plans.json"))
	return _plans


func setup(engine: String) -> void:
	code = engine
	plan = plans()[engine]
	lib = load(LIBRARY % engine)
	for id in lib.get_item_list():
		_names[lib.get_item_name(id)] = id
	whole = _material("res://shaders/moteur.gdshader")
	open = _material("res://shaders/moteur_coupe.gdshader")


func _material(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	m.set_shader_parameter("noise_texture", CarModel.noise())
	for key: String in ["corrosion", "rust_texture"]:
		m.set_shader_parameter(key, load("res://assets/textures/" + str(CarModel.IMAGES["car_part"][key])))
	var table: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/moteurs/palette.json"))
	var own: Dictionary = plan.get("couleurs", {})
	var color := PackedVector4Array()
	var shape := PackedVector4Array()
	var wear := PackedVector4Array()
	for i in (table["noms"] as Array).size():
		var c: Array = table["couleur"][i]
		var over: Array = own.get(table["noms"][i], c)
		color.append(Vector4(over[0], over[1], over[2], c[3]))
		shape.append(_four(table["forme"][i]))
		wear.append(_four(table["usure"][i]))
	m.set_shader_parameter("pal_color", color)
	m.set_shader_parameter("pal_shape", shape)
	m.set_shader_parameter("pal_wear", wear)
	return m


static func _four(a: Array) -> Vector4:
	return Vector4(a[0], a[1], a[2], a[3])


func has(mesh: String) -> bool:
	return _names.has(mesh)


## Pose une maille ; elle prend la matière ordinaire.
func put(mesh: String, at := Transform3D.IDENTITY) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = lib.get_item_mesh(_names[mesh])
	n.material_override = whole
	n.transform = at
	add_child(n)
	if not nodes.has(mesh):
		nodes[mesh] = []
	nodes[mesh].append(n)
	return n


## Repère d'une rangée : v le long des cylindres. angle en degrés, du haut vers la droite.
static func lean(degrees: float) -> Basis:
	return Basis(Vector3.BACK, -deg_to_rad(degrees))


## Tourne le vilebrequin (radians, dans le sens de marche) : tout suit.
func turn(to: float) -> void:
	angle = to
	for n: MeshInstance3D in nodes.get("vilebrequin", []):
		n.basis = Basis(Vector3.BACK, -to)
	var r := float(plan["cotes"]["r"])
	var long := float(plan["cotes"]["R"])
	for i in _pistons.size():
		var c: Array = plan["cylindres"][i]
		var bank := deg_to_rad(float(c[1]))
		var pin := bank - deg_to_rad(float(c[3])) + to
		var off := pin - bank
		var far := r * cos(off) + sqrt(long * long - r * r * sin(off) * sin(off))
		var up := Vector3(sin(bank), cos(bank), 0.0)
		var big := Vector3(sin(pin) * r, cos(pin) * r, float(c[2]))
		var small := up * far + Vector3(0, 0, float(c[2]))
		_pistons[i].transform = Transform3D(lean(float(c[1])), small)
		var way := (small - big).normalized()
		_rods[i].transform = Transform3D(Basis(Vector3(way.y, -way.x, 0.0), way, Vector3.BACK), big)


## Vue en coupe : plans donnés par paires (voir moteur_coupe.gdshader) ; tableau vide : moteur entier.
func slice(planes: Array, which: Array) -> void:
	for key: String in nodes:
		for n: MeshInstance3D in nodes[key]:
			var on: bool = not planes.is_empty() and key in which
			n.material_override = open if on else whole
			n.set_instance_shader_parameter("sliced", 1.0 if on else 0.0)
	var off := [Vector4(0, 0, 0, 1), Vector4(0, 0, 0, -1), Vector4(0, 0, 0, 1), Vector4(0, 0, 0, -1)]
	for i in 4:
		open.set_shader_parameter("cut_" + "abcd"[i], planes[i] if i < planes.size() else off[i])


## Essai : tout monter d'un coup.
func demo() -> void:
	for key: String in ["bloc", "coussinets", "vilebrequin", "paliers"]:
		put(key)
	for c: Array in plan["cylindres"]:
		_rods.append(put("bielle"))
		var piston := put("piston")
		var rings := MeshInstance3D.new()
		rings.mesh = lib.get_item_mesh(_names["segments"])
		rings.material_override = whole
		piston.add_child(rings)
		_pistons.append(piston)
	turn(0.0)


func look(mode: String, degrees: float) -> void:
	turn(deg_to_rad(degrees))
	var cast := ["bloc", "coussinets"]
	match mode:
		"cote":
			slice([Vector4(1, 0, 0, 0), Vector4(1, 0, 0, -1)], cast)
		"face":
			slice([Vector4(0, 0, 1, float(plan["cylindres"][0][2])), Vector4(0, 0, 1, -9)], cast)
		_:
			slice([], [])
	for key: String in nodes:
		for n: Node3D in nodes[key]:
			n.visible = mode != "vilo" or key in ["vilebrequin", "bielle", "piston"]


func middle() -> Vector3:
	return Vector3(0, float(plan["cotes"]["H"]) * 0.45, 0)
