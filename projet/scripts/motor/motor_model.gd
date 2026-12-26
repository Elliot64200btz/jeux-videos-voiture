extends Node3D
## Moteur de l'établi, pièce par pièce (assets/moteurs, fabriqués par outils/moteurs_pieces.py) : mailles, matières, mouvement, coupe, éclaté.
## Repère : z vers l'avant (distribution), y vers le haut, le vilebrequin tourne autour de z.

const Pipes := preload("res://scripts/motor/motor_pipes.gd")

const LIBRARY := "res://assets/moteurs/%s.res"
const PEAK: Array[float] = [470.0, 250.0]     # levée maximale (degrés de vilebrequin) : admission, échappement
const SPREAD: Array[float] = [122.0, 124.0]   # demi-durée d'ouverture
const LAW := 1.32                             # forme de la came (voir outils/moteurs_haut.py)
const CAST := ["bloc", "coussinets", "culasse", "joint", "joint_acier", "chapeaux_cames", "cache", "carter_distribution", "carter", "carter_cloisonne", "carter_sec",
	"carter_rotor", "pignon_fixe", "coussinet_rotor", "rotor", "aretes", "joint_eau"]       # et les flasques d'un moteur à rotors
## Où va chaque pièce quand on l'enlève ou qu'on éclate le moteur : le long des cylindres, côté échappement, vers le haut, vers l'avant (mètres).
const EXIT := {
	"coussinets": [0.0, 0.0, -0.10, 0.0], "vilebrequin": [0.0, 0.0, -0.22, 0.0], "bielles": [0.24, 0.0, 0.0, 0.0], "pistons": [0.24, 0.0, 0.0, 0.0],
	"segments": [0.31, 0.0, 0.0, 0.0], "pompe_huile": [0.0, 0.0, 0.0, 0.16], "carter": [0.0, 0.0, -0.34, 0.0], "joint": [0.42, 0.0, 0.0, 0.0],
	"culasse": [0.50, 0.0, 0.0, 0.0], "soupapes": [0.62, 0.0, 0.0, 0.0], "goujons": [0.84, 0.0, 0.0, 0.0], "cames": [0.74, 0.0, 0.0, 0.0],
	"cache": [0.88, 0.0, 0.0, 0.0], "allumage": [1.02, 0.0, 0.0, 0.0], "distribution": [0.0, 0.0, 0.0, 0.30], "poulies": [0.0, 0.0, 0.0, 0.48],
	"admission": [0.50, -0.26, 0.0, 0.0], "injecteurs": [0.66, -0.26, 0.0, 0.0], "filtre": [0.50, -0.26, 0.0, 0.40], "pompe": [0.0, -0.40, 0.0, 0.0],
	"calculateur": [0.0, -0.50, 0.0, 0.0], "collecteur": [0.50, 0.24, 0.0, 0.0], "turbo": [0.50, 0.42, 0.0, 0.0], "decharge": [0.62, 0.42, 0.0, 0.0],
	"ligne": [0.0, 0.40, 0.0, -0.20], "silencieux": [0.0, 0.40, 0.0, -0.45], "refroidissement": [0.0, 0.0, 0.0, 0.70], "echangeur": [0.0, 0.0, 0.0, 0.95],
	"volant": [0.0, 0.0, 0.0, -0.30],
}
## Moteur à rotors : les couches s'écartent une à une vers l'avant (rank) ; le reste s'éloigne autour. Le dernier nombre : part de la longueur éclatée à ajouter.
const EXIT_ROTOR := {
	"bloc": [0.0, 0.0, 0.0, 0.0, 0.0], "coussinets": [0.0, 0.0, 0.0, 0.0, 0.0], "vilebrequin": [0.0, 0.0, 0.0, 0.0, 0.0], "pistons": [0.0, 0.0, 0.0, 0.0, 0.0],
	"segments": [0.0, 0.0, 0.0, 0.0, 0.0], "joint": [0.0, 0.0, 0.0, 0.0, 0.0], "culasse": [0.0, 0.0, 0.0, 0.0, 0.0], "goujons": [0.0, 0.0, 0.34, 0.0, 0.5],
	"pompe_huile": [0.0, 0.0, 0.0, 0.09, 1.0], "poulies": [0.0, 0.0, 0.0, 0.22, 1.0], "refroidissement": [0.0, 0.0, 0.0, 0.40, 1.0], "echangeur": [0.0, 0.0, 0.0, 0.58, 1.0],
	"allumage": [0.0, -0.34, 0.0, 0.0, 0.5], "admission": [0.50, 0.06, 0.0, 0.0, 0.5], "injecteurs": [0.50, 0.30, 0.0, 0.0, 0.5], "filtre": [0.50, 0.06, 0.0, 0.40, 0.5],
	"collecteur": [0.0, 0.26, 0.0, 0.0, 0.5], "turbo": [0.0, 0.46, 0.0, 0.0, 0.5], "decharge": [0.14, 0.46, 0.0, 0.0, 0.5], "carter": [0.0, 0.0, -0.34, 0.0, 0.5],
}
const LAYER := 0.115                          # vue éclatée d'un moteur à rotors : écart entre deux couches

enum Move { CRANK, CAM, ROD, PISTON, ARM, BELT, GEAR, WHEEL, FAN, ROTOR }

static var _plans := {}
static var _libs := {}                        # moteur -> {nom: maille}

var code := ""
var plan := {}
var whole: ShaderMaterial                     # matière ordinaire
var angle := 0.0                              # vilebrequin, en radians
var groups := {}                              # emplacement -> nœud ; ses enfants portent les pièces de chaque rangée
var _meshes := {}
var _skins := {}                              # matières dérivées (titane, carbone…), entières et en coupe
var _moves: Array = []                        # [nœud, mouvement, valeur, orientation de départ]
var _swarm := {}                              # nom -> un MultiMesh par rangée (soupapes, ressorts, poussoirs…)
var _valve_rows: Array = []
var _up: Array[Vector3] = []                  # axe des cylindres de chaque rangée
var _out: Array[Vector3] = []                 # côté échappement de chaque rangée
var _bank: Array[int] = []                    # cylindre -> rangée
var _blur := 0.0
var _planes: Array = []                       # coupe en cours
var _spared: Array = []                       # pièces coulées que cette vue laisse entières
var _apart := 0.0                             # vue éclatée : 0 monté, 1 écarté


static func plans() -> Dictionary:
	if _plans.is_empty():
		_plans = JSON.parse_string(FileAccess.get_file_as_string("res://assets/moteurs/plans.json"))
	return _plans


func setup(engine: String) -> void:
	for slot: String in groups:                    # un autre moteur occupait la place
		remove_child(groups[slot])
		(groups[slot] as Node3D).free()
	for list: Variant in [groups, _moves, _swarm, _valve_rows, _up, _out, _bank, _skins]:
		list.clear()
	_planes = []
	_spared = []
	_apart = 0.0
	code = engine
	plan = plans()[engine]
	var angles: Array[float] = []
	for c: Array in plan["cylindres"]:
		if float(c[1]) not in angles:
			angles.append(float(c[1]))
			_up.append(lean(float(c[1])).y)
			_out.append(lean(float(c[1])).x * signf(float(c[4])))
		_bank.append(angles.find(float(c[1])))
	if not _libs.has(engine):
		for old: String in _libs.keys():           # on n'en garde que quelques-uns en mémoire
			if _libs.size() > 5 and old != "communs":
				_libs.erase(old)
		_libs[engine] = _library(LIBRARY % engine)
		_meshes = _libs[engine]
		for mesh: String in plan.get("miroir", []):
			_meshes[mesh + "_1"] = _mirror(_meshes[mesh + "_0"])
	_meshes = _libs[engine]
	whole = skin({}, false)
	for v: Array in plan.get("soupapes", []):
		var d := Vector3(v[5], v[6], 0.0)
		_valve_rows.append([_bank[int(v[0]) - 1], int(v[1]), _phase(int(v[0])), d, Vector3(v[2], v[3], v[4]), Basis(Vector3(d.y, -d.x, 0.0), d, Vector3.BACK)])


static func _library(path: String) -> Dictionary:
	var lib: MeshLibrary = load(path)
	var out := {}
	for id in lib.get_item_list():
		out[lib.get_item_name(id)] = lib.get_item_mesh(id)
	return out


## Pièce commune à tous les moteurs : turbo, radiateur, banc…
static func shared(mesh: String) -> Mesh:
	if not _libs.has("communs"):
		_libs["communs"] = _library(LIBRARY % "communs")
	return _libs["communs"][mesh]


## Repère d'une rangée dans le moteur : u vers l'admission, v depuis le plan de joint (comme pose() dans outils/moteurs_haut.py).
func bank_frame(index: int) -> Transform3D:
	var row: Array = plan["cylindres"][_bank.find(index)]
	var turned := lean(float(row[1]))
	var at := turned * Vector3(0, float(plan["cotes"]["H"]), 0) + Vector3(0, 0, float(row[2]) - float(plan["cylindres"][0][2]))
	return Transform3D(turned, at) * Transform3D(Basis.from_scale(Vector3(-signf(float(row[4])), 1, 1)), Vector3.ZERO)


## La pièce de la seconde rangée : celle de la première, vue dans un miroir.
func _mirror(from: ArrayMesh) -> ArrayMesh:
	var a := from.surface_get_arrays(0)
	var move := bank_frame(1) * bank_frame(0).affine_inverse()
	a[Mesh.ARRAY_VERTEX] = move * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	a[Mesh.ARRAY_NORMAL] = Transform3D(move.basis, Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)
	a[Mesh.ARRAY_TANGENT] = null
	var order: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	order.reverse()
	a[Mesh.ARRAY_INDEX] = order
	var twin := ArrayMesh.new()
	twin.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
	return twin


# --- matières ----------------------------------------------------------------------------------------------------------------------

## Matière du moteur où certaines en remplacent d'autres : {"forge": "titane", "courroie": [r, v, b]}. cut : celle de la vue en coupe
## (« coupe » dans swap : couleur de la tranche).
func skin(swap: Dictionary, cut: bool) -> ShaderMaterial:
	var key := "%s%s" % [cut, swap]
	if _skins.has(key):
		return _skins[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/moteur_coupe.gdshader" if cut else "res://shaders/moteur.gdshader")
	m.set_shader_parameter("noise_texture", CarModel.noise())
	for image: String in ["corrosion", "rust_texture"]:
		m.set_shader_parameter(image, load("res://assets/textures/" + str(CarModel.IMAGES["car_part"][image])))
	var table: Dictionary = Pipes.table()
	var own: Dictionary = plan.get("couleurs", {})
	var color := PackedVector4Array()
	var shape := PackedVector4Array()
	var wear := PackedVector4Array()
	for i in (table["noms"] as Array).size():
		var name_ := str(table["noms"][i])
		var k := i
		var tone: Variant = swap.get(name_)
		if tone is String:                         # une autre matière
			name_ = tone
			k = Pipes.number(name_)
		var c: Array = table["couleur"][k]
		var over: Array = tone if tone is Array else own.get(name_, c)      # ou seulement une autre teinte
		color.append(Vector4(over[0], over[1], over[2], c[3]))
		shape.append(_four(table["forme"][k]))
		wear.append(_four(table["usure"][k]))
	m.set_shader_parameter("pal_color", color)
	m.set_shader_parameter("pal_shape", shape)
	m.set_shader_parameter("pal_wear", wear)
	_skins[key] = m
	if cut:
		_aim(m)
		if swap.has("coupe"):
			m.set_shader_parameter("cut_color", Vector3(swap["coupe"][0], swap["coupe"][1], swap["coupe"][2]))
	return m


static func _four(a: Array) -> Vector4:
	return Vector4(a[0], a[1], a[2], a[3])


## Habille une pièce : swap change certaines de ses matières.
func dress(n: GeometryInstance3D, swap := {}) -> void:
	n.set_meta("habit", swap)
	n.material_override = skin(swap, false)


# --- pièces ------------------------------------------------------------------------------------------------------------------------

func has(mesh: String) -> bool:
	return _meshes.has(mesh)


func group(slot: String, bank := 0) -> Node3D:
	if not groups.has(slot):
		var n := Node3D.new()
		n.name = slot
		add_child(n)
		for i in _up.size():
			var row := Node3D.new()
			row.name = str(i)
			n.add_child(row)
		groups[slot] = n
	return (groups[slot] as Node3D).get_child(bank) as Node3D


## Pose une maille du moteur dans un emplacement.
func put(slot: String, mesh: String, at := Transform3D.IDENTITY, bank := 0) -> MeshInstance3D:
	return add(slot, _meshes[mesh], mesh, at, bank)


## Pose une pièce commune.
func fit(slot: String, mesh: String, at := Transform3D.IDENTITY, bank := 0) -> MeshInstance3D:
	return add(slot, shared(mesh), mesh, at, bank)


func add(slot: String, mesh: Mesh, name_: String, at := Transform3D.IDENTITY, bank := 0) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.transform = at
	n.set_meta("maille", name_)
	dress(n)
	group(slot, bank).add_child(n)
	return n


## Dit à une pièce comment elle bouge quand le vilebrequin tourne.
func drive(n: Node3D, move: Move, value: Variant = 0) -> Node3D:
	n.set_meta("vit", [move, value, n.basis])
	return n


## La même maille en de nombreux exemplaires, dessinés d'un seul coup.
func put_many(slot: String, mesh: String, count: int, bank := 0, moving := true) -> MultiMesh:
	var n := MultiMeshInstance3D.new()
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = _meshes[mesh]
	many.instance_count = count
	n.multimesh = many
	n.set_meta("maille", mesh)
	dress(n)
	n.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
	if moving:
		n.set_meta("essaim", mesh)
	group(slot, bank).add_child(n)
	return many


## Toutes les pièces d'un emplacement.
func pieces(slot: String) -> Array[GeometryInstance3D]:
	var out: Array[GeometryInstance3D] = []
	if groups.has(slot):
		for row: Node in (groups[slot] as Node3D).get_children():
			for n: Node in row.get_children():
				if n is GeometryInstance3D:
					out.append(n)
	return out


func clear(slot: String) -> void:
	for n in pieces(slot):
		n.get_parent().remove_child(n)
		n.free()


## Refait la liste de ce qui bouge, après un montage ou un démontage.
func collect() -> void:
	_moves.clear()
	_swarm.clear()
	for slot: String in groups:
		for n in pieces(slot):
			if n.has_meta("vit"):
				_moves.append([n] + (n.get_meta("vit") as Array))
			elif n.has_meta("essaim"):
				var name_ := str(n.get_meta("essaim"))
				if not _swarm.has(name_):
					_swarm[name_] = [null, null]
				_swarm[name_][int(str(n.get_parent().name))] = (n as MultiMeshInstance3D).multimesh


# --- mouvement ---------------------------------------------------------------------------------------------------------------------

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
	var half := Basis(Vector3.BACK, -to * 0.5)
	var rods: Array[Transform3D] = []
	var tops: Array[Transform3D] = []
	if not plan.has("rotors"):
		var r := float(plan["cotes"]["r"])
		var long := float(plan["cotes"]["R"])
		for c: Array in plan["cylindres"]:
			var bank := deg_to_rad(float(c[1]))
			var pin := bank - deg_to_rad(float(c[3])) + to
			var off := pin - bank
			var far := r * cos(off) + sqrt(long * long - r * r * sin(off) * sin(off))
			var big := Vector3(sin(pin) * r, cos(pin) * r, float(c[2]))
			var small := Vector3(sin(bank) * far, cos(bank) * far, float(c[2]))
			var way := (small - big).normalized()
			tops.append(Transform3D(Basis(Vector3.BACK, -bank), small))
			rods.append(Transform3D(Basis(Vector3(way.y, -way.x, 0.0), way, Vector3.BACK), big))
	var alpha := rad_to_deg(to)
	for m: Array in _moves:
		var n: Node3D = m[0]
		match int(m[1]):
			Move.CRANK:
				n.basis = spin * (m[3] as Basis)
			Move.CAM:                                  # la valeur est un miroir pour l'arbre mené par engrenages : il tourne à l'envers
				n.basis = (m[2] as Basis) * half * (m[3] as Basis)
			Move.PISTON:
				n.transform = tops[int(m[2])]
			Move.ROD:
				n.transform = rods[int(m[2])]
			Move.GEAR:
				n.basis = Basis(Vector3.BACK, -to * float(m[2])) * (m[3] as Basis)
			Move.ARM:
				var v: Array = plan["culbuteurs"][int(m[2])]
				var down := lift(int(v[1]), _phase(int(v[0])), alpha)
				n.basis = Basis(Vector3.BACK, -down / float(v[5]))
			Move.BELT:
				(n as GeometryInstance3D).set_instance_shader_parameter("state", Vector4(fmod(to * float(m[2]), 64.0), _blur, 0, 0))
			Move.ROTOR:
				_rotor(n, m[2], to, m[3])
	_valves(alpha)
	_pushers(alpha)


## Rotor : son centre fait le tour de l'excentrique, et il tourne trois fois moins vite que l'arbre.
func _rotor(n: Node3D, index: int, to: float, rest: Basis) -> void:
	var c: Array = plan["rotors"][index]
	var pin := to + deg_to_rad(float(c[1]))
	var e := float(plan["cotes"]["r"])
	var at := Vector3(sin(pin) * e, cos(pin) * e, float(c[0]) + float(n.get_meta("ecart", 0.0)) * _apart)
	n.transform = Transform3D(Basis(Vector3.BACK, -pin / 3.0) * rest, at)
	if not _planes.is_empty():
		(n as GeometryInstance3D).set_instance_shader_parameter("seat", Vector4(wrapf(-pin / 3.0, -PI, PI) + (100.0 if int(c[2]) == 1 else 0.0), at.x, at.y, at.z))


func _valves(alpha: float) -> void:
	if not _swarm.has("soupape_a"):
		return
	var tail := float(plan["queue"])
	var low := float(plan["ressort"][0])
	var tall := float(plan["ressort"][1])
	var count := [[0, 0], [0, 0]]
	var both := [0, 0]
	for v: Array in _valve_rows:
		var bank: int = v[0]
		var kind: int = v[1]
		var many: MultiMesh = _swarm["soupape_a" if kind == 0 else "soupape_e"][bank]
		if many == null:
			continue
		var d: Vector3 = v[3]
		var seat: Vector3 = v[4]
		var b: Basis = v[5]
		var down := lift(kind, v[2], alpha)
		many.set_instance_transform(count[bank][kind], Transform3D(b, seat - d * down))
		count[bank][kind] += 1
		(_swarm["ressort"][bank] as MultiMesh).set_instance_transform(both[bank], Transform3D(Basis(b.x, d * ((tall - down) / tall), b.z), seat + d * low))
		if _swarm.has("poussoir"):
			(_swarm["poussoir"][bank] as MultiMesh).set_instance_transform(both[bank], Transform3D(b, seat + d * (tail - down)))
		both[bank] += 1


## Moteurs à un seul arbre : pontets et tiges de culbuteurs.
func _pushers(alpha: float) -> void:
	for name_: String in ["pontet", "tige"]:
		if not _swarm.has(name_):
			continue
		var many: MultiMesh = _swarm[name_][0]
		var rows: Array = plan["pontets" if name_ == "pontet" else "tiges"]
		var way := lean(float(plan.get("inclinaison", 0.0)) if name_ == "tige" else 0.0)
		for i in rows.size():
			var v: Array = rows[i]
			var move := lift(int(v[1]), _phase(int(v[0])), alpha) * (-1.0 if name_ == "pontet" else 0.95)
			many.set_instance_transform(i, Transform3D(way, Vector3(v[2], v[3], v[4]) + way.y * move))


func _phase(cylinder: int) -> float:
	return float(plan["cylindres"][cylinder - 1][3])


# --- vues --------------------------------------------------------------------------------------------------------------------------

## Vue en coupe : plans donnés par paires (voir moteur.gdshaderinc) ; tableau vide : moteur entier.
func slice(planes: Array) -> void:
	_planes = planes
	for key: String in _skins:
		if key.begins_with("true"):
			_aim(_skins[key])
	for slot: String in groups:
		for n in pieces(slot):
			var name_ := str(n.get_meta("maille")).trim_suffix("_0").trim_suffix("_1")
			var on := not planes.is_empty() and (name_ in CAST or name_.begins_with("flasque")) and name_ not in _spared
			n.material_override = skin(n.get_meta("habit"), on)
			if n is MeshInstance3D:
				n.set_instance_shader_parameter("sliced", 1.0 if on else 0.0)
				if on and n.position != Vector3.ZERO:  # posée ailleurs qu'à l'origine : la coupe doit le savoir (rotors : voir _rotor)
					var turned := n.basis.x.x < -0.5
					n.set_instance_shader_parameter("seat", Vector4(100.0 if turned else 0.0, n.position.x, n.position.y, n.position.z))
	if plan.has("rotors") and not planes.is_empty():
		turn(angle)


func _aim(m: ShaderMaterial) -> void:
	var off := [Vector4(0, 0, 0, 1), Vector4(0, 0, 0, -1), Vector4(0, 0, 0, 1), Vector4(0, 0, 0, -1)]
	for i in 4:
		m.set_shader_parameter("cut_" + "abcd"[i], _planes[i] if i < _planes.size() else off[i])


## Trajet d'une pièce qu'on enlève, en mètres.
func exit(slot: String, bank := 0) -> Vector3:
	var e: Array = EXIT.get(slot, [0.0, 0.0, 0.0, 0.0])
	if plan.has("rotors") and EXIT_ROTOR.has(slot):
		e = EXIT_ROTOR[slot]
		return _up[bank] * float(e[0]) + _out[bank] * float(e[1]) + Vector3(0, e[2], float(e[3]) + float(e[4]) * (rank(0) + 2.0) * LAYER)
	return _up[bank] * float(e[0]) + _out[bank] * float(e[1]) + Vector3(0, e[2], e[3])


## Rang des couches d'un moteur à rotors, compté depuis la flasque arrière : le carter du rotor k ; le rotor et ses segments sont un cran devant.
func rank(k: int) -> float:
	return 1.0 + 3.0 * ((plan["rotors"] as Array).size() - 1 - k)


## Écarte une pièce de sa place : 0 posée, 1 à sa place dans la vue éclatée.
func shift(slot: String, k: float) -> void:
	if groups.has(slot):
		for i in _up.size():
			group(slot, i).position = exit(slot, i) * k


func explode(k: float) -> void:
	for slot: String in groups:
		shift(slot, k)
	if plan.has("rotors"):                         # les couches s'écartent une à une le long de l'arbre
		for slot: String in groups:
			for n in pieces(slot):
				if n.has_meta("ecart"):
					n.position.z += float(n.get_meta("ecart")) * (k - _apart)
	_apart = k


## Toutes les mailles d'une même pièce : « culasse » ou « culasse_0 », « culasse_1 » quand il y a deux rangées.
func banks(mesh: String) -> Array[String]:
	var out: Array[String] = []
	for name_: String in [mesh, mesh + "_0", mesh + "_1"]:
		if has(name_):
			out.append(name_)
	return out


## Vues d'essai : « vilo », « train », « sans-a+b », « que-a+b ».
func only(mode: String) -> void:
	for slot: String in groups:
		var show_ := true
		if mode == "vilo":
			show_ = slot in ["vilebrequin", "bielles", "pistons", "segments"]
		elif mode == "train":
			show_ = slot in ["vilebrequin", "bielles", "pistons", "segments", "soupapes", "cames"]
		elif mode.begins_with("sans-"):
			show_ = slot not in mode.trim_prefix("sans-").split("+")
		elif mode.begins_with("que-"):
			show_ = slot in mode.trim_prefix("que-").split("+")
		(groups[slot] as Node3D).visible = show_


func middle() -> Vector3:
	return Vector3(0, float(plan["cotes"]["H"]) * 0.62, 0)
