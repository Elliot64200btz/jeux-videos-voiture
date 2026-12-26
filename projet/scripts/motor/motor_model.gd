extends Node3D
## Moteur de l'établi, pièce par pièce (assets/moteurs, fabriqués par outils/moteurs_pieces.py) : ce qui est monté, ce qui bouge, la coupe.
## Repère : z vers l'avant (distribution), y vers le haut, le vilebrequin tourne autour de z.

const LIBRARY := "res://assets/moteurs/%s.res"
const PEAK: Array[float] = [470.0, 250.0]     # levée maximale (degrés de vilebrequin) : admission, échappement
const SPREAD: Array[float] = [122.0, 124.0]   # demi-durée d'ouverture
const LAW := 1.32                             # forme de la came (voir outils/moteurs_haut.py)

static var _plans := {}

var code := ""
var plan := {}
var lib: MeshLibrary
var whole: ShaderMaterial                     # matière ordinaire
var open: ShaderMaterial                      # matière de la vue en coupe
var angle := 0.0                              # vilebrequin, en radians
var groups := {}                              # emplacement -> nœud qui porte ses pièces
var _names := {}
var _rods: Array[Node3D] = []
var _pistons: Array[Node3D] = []
var _shafts: Array[Node3D] = []
var _crank: Array[Node3D] = []
var _arms: Array[Node3D] = []
var _belts: Array[GeometryInstance3D] = []
var _blur := 0.0
var _swarm := {}                              # nom -> MultiMesh des pièces nombreuses (soupapes, ressorts, poussoirs)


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
	for mesh: String in plan.get("miroir", []):
		_mirror(mesh)
	whole = _material("res://shaders/moteur.gdshader")
	open = _material("res://shaders/moteur_coupe.gdshader")


## La matière seule, sans moteur : pour les planches des pièces communes.
func materials() -> void:
	whole = _material("res://shaders/moteur.gdshader")


## Repère d'une rangée dans le moteur : u vers l'admission, v depuis le plan de joint (comme pose() dans outils/moteurs_haut.py).
func bank_frame(index: int) -> Transform3D:
	var seen: Array[float] = []
	var row: Array = []
	for c: Array in plan["cylindres"]:
		if float(c[1]) not in seen:
			seen.append(float(c[1]))
			if seen.size() == index + 1:
				row = c
	var turned := lean(float(row[1]))
	var at := turned * Vector3(0, float(plan["cotes"]["H"]), 0) + Vector3(0, 0, float(row[2]) - float(plan["cylindres"][0][2]))
	return Transform3D(turned, at) * Transform3D(Basis.from_scale(Vector3(-signf(float(row[4])), 1, 1)), Vector3.ZERO)


## La pièce de la seconde rangée : celle de la première, vue dans un miroir.
func _mirror(mesh: String) -> void:
	var a := (lib.get_item_mesh(_names[mesh + "_0"]) as ArrayMesh).surface_get_arrays(0)
	var move := bank_frame(1) * bank_frame(0).affine_inverse()
	a[Mesh.ARRAY_VERTEX] = move * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	a[Mesh.ARRAY_NORMAL] = Transform3D(move.basis, Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	a[Mesh.ARRAY_TANGENT] = null
	var order: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	order.reverse()
	a[Mesh.ARRAY_INDEX] = order
	var twin := ArrayMesh.new()
	twin.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	var id := lib.get_last_unused_item_id()
	lib.create_item(id)
	lib.set_item_mesh(id, twin)
	_names[mesh + "_1"] = id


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


func group(slot: String) -> Node3D:
	if not groups.has(slot):
		var n := Node3D.new()
		n.name = slot
		add_child(n)
		groups[slot] = n
	return groups[slot]


## Pose une maille dans un emplacement ; elle prend la matière ordinaire.
func put(slot: String, mesh: String, at := Transform3D.IDENTITY) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = lib.get_item_mesh(_names[mesh])
	n.material_override = whole
	n.transform = at
	n.set_meta("maille", mesh)
	group(slot).add_child(n)
	return n


## La même maille en de nombreux exemplaires, dessinés d'un seul coup.
func put_many(slot: String, mesh: String, count: int) -> MultiMesh:
	var n := MultiMeshInstance3D.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = lib.get_item_mesh(_names[mesh])
	many.instance_count = count
	n.multimesh = many
	n.material_override = whole
	n.set_meta("maille", mesh)
	n.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	group(slot).add_child(n)
	_swarm[mesh] = many
	return many


## Repère d'une rangée : v le long des cylindres. angle en degrés, du haut vers la droite.
static func lean(degrees: float) -> Basis:
	return Basis(Vector3.BACK, -deg_to_rad(degrees))


## Levée d'une soupape pour un angle de vilebrequin en degrés.
func lift(kind: int, phase: float, alpha: float) -> float:
	var x := (wrapf(alpha - phase - PEAK[kind], -360.0, 360.0)) * 0.5
	var half := SPREAD[kind] * 0.5
	if absf(x) >= half:
		return 0.0
	return float(plan["levee"]) * pow(1.0 - (x / half) * (x / half), LAW)


## Tourne le vilebrequin (radians, dans le sens de marche) : tout suit.
func turn(to: float) -> void:
	angle = to
	var spin := Basis(Vector3.BACK, -to)
	for n in _crank:
		n.basis = spin
	var r := float(plan["cotes"]["r"])
	var long := float(plan["cotes"]["R"])
	var rows: Array = plan["cylindres"]
	for i in rows.size():
		var c: Array = rows[i]
		var bank := deg_to_rad(float(c[1]))
		var pin := bank - deg_to_rad(float(c[3])) + to
		var off := pin - bank
		var far := r * cos(off) + sqrt(long * long - r * r * sin(off) * sin(off))
		var up := Vector3(sin(bank), cos(bank), 0.0)
		var big := Vector3(sin(pin) * r, cos(pin) * r, float(c[2]))
		var small := up * far + Vector3(0, 0, float(c[2]))
		if i < _pistons.size():
			_pistons[i].transform = Transform3D(lean(float(c[1])), small)
		if i < _rods.size():
			var way := (small - big).normalized()
			_rods[i].transform = Transform3D(Basis(Vector3(way.y, -way.x, 0.0), way, Vector3.BACK), big)
	var half := Basis(Vector3.BACK, -to * 0.5)
	for n in _shafts:
		n.basis = half
	var wheels: Array = plan.get("roues", [0.05, 0.025, 0.0, 1])
	for n in _belts:
		n.set_instance_shader_parameter("state", Vector4(to * float(wheels[1]), _blur, 0, 0))
	_valves(rad_to_deg(to))
	_rockers(rad_to_deg(to))


func _valves(alpha: float) -> void:
	if not plan.has("soupapes") or not _swarm.has("soupape_a"):
		return
	var tail := float(plan["queue"])
	var low := float(plan["ressort"][0])
	var tall := float(plan["ressort"][1])
	var bucket: MultiMesh = _swarm.get("poussoir")
	var spring: MultiMesh = _swarm.get("ressort")
	var count := [0, 0]
	var i := 0
	for v: Array in plan["soupapes"]:
		var kind := int(v[1])
		var d := Vector3(v[5], v[6], 0.0)
		var seat := Vector3(v[2], v[3], v[4])
		var down := lift(kind, _phase(int(v[0])), alpha)
		var b := Basis(Vector3(d.y, -d.x, 0.0), d, Vector3.BACK)
		(_swarm["soupape_a" if kind == 0 else "soupape_e"] as MultiMesh).set_instance_transform(count[kind], Transform3D(b, seat - d * down))
		count[kind] += 1
		if spring:
			spring.set_instance_transform(i, Transform3D(Basis(b.x, d * ((tall - down) / tall), b.z), seat + d * low))
		if bucket:
			bucket.set_instance_transform(i, Transform3D(b, seat + d * (tail - down)))
		i += 1


## Moteurs à un seul arbre : culbuteurs, pontets, poussoirs et tiges.
func _rockers(alpha: float) -> void:
	if _arms.is_empty():
		return
	var rows: Array = plan["culbuteurs"]
	for i in rows.size():
		var v: Array = rows[i]
		var out := float(v[5])
		var down := lift(int(v[1]), _phase(int(v[0])), alpha)
		_arms[i].transform = Transform3D(Basis(Vector3.BACK, -down / out), Vector3(v[2], v[3], v[4]))
	for name_: String in ["pontet", "tige"]:
		var many: MultiMesh = _swarm.get(name_)
		if many:
			rows = plan["pontets" if name_ == "pontet" else "tiges"]
			for i in rows.size():
				var v: Array = rows[i]
				var move := lift(int(v[1]), _phase(int(v[0])), alpha) * (-1.0 if name_ == "pontet" else 0.95)
				var way := lean(float(plan.get("inclinaison", 0.0)) if name_ == "tige" else 0.0)
				many.set_instance_transform(i, Transform3D(way, Vector3(v[2], v[3], v[4]) + way.y * move))


func _phase(cylinder: int) -> float:
	return float(plan["cylindres"][cylinder - 1][3])


## Vue en coupe : plans donnés par paires (voir moteur_coupe.gdshader) ; tableau vide : moteur entier.
func slice(planes: Array, which: Array) -> void:
	for slot: String in groups:
		for n: GeometryInstance3D in (groups[slot] as Node3D).get_children():
			var on: bool = not planes.is_empty() and str(n.get_meta("maille")).trim_suffix("_0").trim_suffix("_1") in which
			n.material_override = open if on else whole
			if n is MeshInstance3D:
				n.set_instance_shader_parameter("sliced", 1.0 if on else 0.0)
	var off := [Vector4(0, 0, 0, 1), Vector4(0, 0, 0, -1), Vector4(0, 0, 0, 1), Vector4(0, 0, 0, -1)]
	for i in 4:
		open.set_shader_parameter("cut_" + "abcd"[i], planes[i] if i < planes.size() else off[i])


## Toutes les mailles d'une même pièce : « culasse » ou « culasse_0 », « culasse_1 » quand il y a deux rangées.
func banks(mesh: String) -> Array[String]:
	var out: Array[String] = []
	for name_: String in [mesh, mesh + "_0", mesh + "_1"]:
		if has(name_):
			out.append(name_)
	return out


## Essai : tout monter d'un coup.
func demo() -> void:
	for c: Array in plan["cylindres"]:
		_rods.append(put("bielles", "bielle"))
		var piston := put("pistons", "piston")
		var rings := MeshInstance3D.new()
		rings.mesh = lib.get_item_mesh(_names["segments"])
		rings.material_override = whole
		piston.add_child(rings)
		_pistons.append(piston)
	put("bloc", "bloc")
	put("coussinets", "coussinets")
	_crank.append(put("vilebrequin", "vilebrequin"))
	if has("paliers"):
		put("vilebrequin", "paliers")
	for pair: Array in [["joint", "joint"], ["culasse", "culasse"], ["cames", "chapeaux_cames"], ["cache", "cache"], ["carter", "carter"], ["collecteur", "collecteur"],
			["admission", "admission"], ["poulies", "courroie_accessoires"]]:
		for mesh in banks(pair[1]):
			put(pair[0], mesh)
	if plan.has("goujons"):
		var studs := put_many("goujons", "goujon", (plan["goujons"] as Array).size())
		var i := 0
		for g: Array in plan["goujons"]:
			studs.set_instance_transform(i, Transform3D(lean(_bank_angle(int(g[3]))), Vector3(g[0], g[1], g[2])))
			i += 1
	if plan.has("soupapes"):
		var all: Array = plan["soupapes"]
		var a := 0
		for v: Array in all:
			a += 1 if int(v[1]) == 0 else 0
		put_many("soupapes", "soupape_a", a)
		put_many("soupapes", "soupape_e", all.size() - a)
		put_many("soupapes", "ressort", all.size())
		if has("poussoir"):
			put_many("soupapes", "poussoir", all.size())
	for s: Array in plan.get("arbres", []):
		_shafts.append(put("cames", "arbre_%d%s" % [int(s[0]), s[1]], Transform3D(Basis.IDENTITY, Vector3(s[2], s[3], 0))))
	if plan.has("culbuteurs"):
		put("cames", "rampe_culbuteurs")
		for v: Array in plan["culbuteurs"]:
			_arms.append(put("cames", "culbuteur_a" if int(v[1]) == 0 else "culbuteur_e"))
	for name_: String in ["pontet", "tige"]:
		if has(name_):
			put_many("cames", name_, (plan["pontets" if name_ == "pontet" else "tiges"] as Array).size())
	if has("distribution"):
		var wheels: Array = plan["roues"]
		_belts.append(put("distribution", "distribution"))
		_crank.append(put("distribution", "pignon_vilo", Transform3D(Basis.IDENTITY, Vector3(0, 0, wheels[2]))))
		for s: Array in plan["arbres"]:
			var at := Transform3D(Basis.IDENTITY, Vector3(s[2], s[3], wheels[2]))
			if int(wheels[3]) == 1 or str(s[1]) in ["a", "d"]:
				_shafts.append(put("distribution", "pignon", at))
			if has("engrenage"):
				_shafts.append(put("distribution", "engrenage", at.translated(Vector3(0, 0, -0.021))))
		put("carter", "carter_distribution")
	turn(0.0)


func _bank_angle(index: int) -> float:
	var angles: Array[float] = []
	for c: Array in plan["cylindres"]:
		if float(c[1]) not in angles:
			angles.append(float(c[1]))
	return angles[mini(index, angles.size() - 1)]


func look(mode: String, degrees: float) -> void:
	turn(deg_to_rad(degrees))
	var cast := ["bloc", "coussinets", "culasse", "joint", "joint_acier", "chapeaux_cames", "cache", "carter_distribution", "carter"]
	match mode:
		"cote":
			slice([Vector4(1, 0, 0, 0), Vector4(1, 0, 0, -1)], cast)
		"face":
			slice([Vector4(0, 0, 1, float(plan["cylindres"][0][2])), Vector4(0, 0, 1, -9)], cast)
		_:
			slice([], [])
	for slot: String in groups:
		var show_ := true
		if mode == "vilo":
			show_ = slot in ["vilebrequin", "bielles", "pistons"]
		elif mode == "train":
			show_ = slot in ["vilebrequin", "bielles", "pistons", "soupapes", "cames"]
		elif mode.begins_with("sans-"):
			show_ = slot not in mode.trim_prefix("sans-").split("+")
		elif mode.begins_with("que-"):
			show_ = slot in mode.trim_prefix("que-").split("+")
		(groups[slot] as Node3D).visible = show_


func middle() -> Vector3:
	return Vector3(0, float(plan["cotes"]["H"]) * 0.62, 0)
