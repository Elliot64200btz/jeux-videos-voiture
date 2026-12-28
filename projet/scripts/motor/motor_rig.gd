extends "res://scripts/motor/motor_air.gd"
## Le moteur du joueur sur son banc : chaque pièce choisie à sa place, avec ses tuyaux, ses fils, son usure et sa peinture.
## show_build() ne refait que ce qui a changé ; turn() et live() l'animent.

## Les autres pièces dont dépend la forme d'un emplacement : si elles changent, il faut le refaire.
const DEPENDS := {
	"collecteur": ["turbo", "ligne"], "ligne": ["turbo", "collecteur", "silencieux"], "silencieux": ["turbo"], "turbo": ["admission", "echangeur", "injecteurs"],
	"echangeur": ["admission", "turbo", "injecteurs"], "decharge": ["admission", "turbo", "echangeur", "injecteurs"], "filtre": ["admission", "turbo", "injecteurs"],
	"admission": ["turbo"], "injecteurs": ["admission", "turbo"], "pompe": ["admission", "injecteurs"], "calculateur": ["admission", "injecteurs", "allumage"],
	"refroidissement": ["poulies"], "poulies": ["distribution"], "pompe_huile": ["carter"],
}
const BRAKE := -0.62                             # axe z de la bride du frein
const SHELF := Vector3(0.48, -0.32, 0.05)
const TANK := Vector3(0.46, -0.72, 0.10)
const RAIL := -0.31                              # dessus des longerons du banc
const BLUE := [0.02, 0.07, 0.25]                 # courroie renforcée
## Ce qui reste visible dans les vues en coupe ; le reste cacherait l'intérieur.
const INSIDE := ["bloc", "coussinets", "vilebrequin", "bielles", "pistons", "segments", "pompe_huile", "carter", "joint", "culasse", "soupapes", "cames",
	"cache", "distribution", "volant", "allumage", "collecteur", "banc"]

var _done := {}                                  # emplacement -> ce qui y est montré
var _marks := {}                                 # emplacement -> surbrillance
var _whirl := 0.0                                # turbine
var _breeze := 0.0                               # ventilateurs
var _faces := {}                                 # maille -> ses triangles, pour savoir ce que montre la souris


## Comment regarder le moteur : « » entier, « coupe » le long des cylindres, « face » à travers le premier, « eclate » pièces écartées.
func view(mode: String) -> void:
	var side := _open_side()
	_spared = ["rotor", "aretes", "joint_eau"] if mode == "face" else []
	match mode:
		"coupe":
			slice([Vector4(side.x, side.y, side.z, 0), Vector4(side.x, side.y, side.z, -1)])
		"face":
			slice([Vector4(0, 0, 1, float(_first_z())), Vector4(0, 0, 1, -9)])
		_:
			slice([])
	explode(1.0 if mode == "eclate" else 0.0)
	var cut := mode in ["coupe", "face"]
	for slot: String in groups:
		var on := not cut or slot in INSIDE
		if mode == "face" and slot in ["distribution", "pompe_huile"]:
			on = false
		(groups[slot] as Node3D).visible = on
		for i in _up.size():                           # collecteur posé dans la moitié enlevée
			group(slot, i).visible = not (mode == "coupe" and slot == "collecteur" and _out[i].dot(side) > 0.3)


## De quel côté on ouvre le moteur : perpendiculaire aux cylindres de la rangée de droite, vers l'extérieur ; vers le haut pour un moteur à plat.
func _open_side() -> Vector3:
	if shape == "H":
		return Vector3.UP
	if shape == "V":
		var u := _up[0] if _up[0].x > 0.0 else _up[1]
		return Vector3(u.y, -u.x, 0)
	return Vector3.LEFT if shape == "R" else Vector3.RIGHT


func _first_z() -> float:
	return float(plan["rotors"][0][0]) + 0.0399 if shape == "R" else float(plan["cylindres"][0][2])


## Montre ce moteur-là. Renvoie les emplacements refaits.
func show_build(b: Dictionary) -> Array[String]:
	build = b
	if code != str(b["code"]):
		_done.clear()
		_marks.clear()
		_faces.clear()
		setup(b["code"])
	_survey()
	if not groups.has("banc"):
		_put_banc()
	var changed: Array[String] = []
	for slot: String in Build.slots(b):
		var now := _signature(slot)
		if str(_done.get(slot, "")) == now:
			continue
		_done[slot] = now
		clear(slot)
		if now != "":
			call("_put_" + slot)
		changed.append(slot)
	for slot: String in b["parts"]:
		_age(slot)
	if not changed.is_empty():
		collect()
		slice(_planes)
		turn(angle)
	return changed


func _signature(slot: String) -> String:
	var o := opt(slot)
	if o == "":
		return ""
	for other: String in DEPENDS.get(slot, []):
		o += "/" + opt(other)
	if shape == "R" and slot == "bloc":                # les lumières se taillent dans toutes les flasques, pas seulement celle de devant
		o += "/" + opt("culasse")
	return o


## Usure et couleur choisie.
func _age(slot: String) -> void:
	var part: Dictionary = build["parts"][slot]
	var worn := clampf(1.0 - float(part["cond"]), 0.0, 1.0)
	var paint: Variant = part.get("paint")
	var tint := Vector4.ZERO
	if paint is Array:
		tint = Vector4(paint[0], paint[1], paint[2], 1.0)
	for n in pieces(slot):
		n.set_instance_shader_parameter("worn", worn)
		n.set_instance_shader_parameter("tint", tint)


## Fait briller une pièce (0 : normale).
func mark(slot: String, force: float) -> void:
	_marks[slot] = force
	for n in pieces(slot):
		n.set_instance_shader_parameter("state", Vector4(0, 0, force, 0))


## Fait rougir ce que traversent les gaz (0 : froid, 1 : à blanc).
func heat_up(force: float) -> void:
	for slot: String in ["collecteur", "turbo", "ligne", "decharge"]:
		for n in pieces(slot):
			n.set_instance_shader_parameter("glow", force)


## Ce qui ne suit pas le vilebrequin : turbines, ventilateurs, papillon des gaz.
func live(delta: float, rpm: float, gas_: float, puff: float, fans := true) -> void:
	_whirl = fmod(_whirl + delta * (rpm * 0.02 + puff * 160.0 + rpm * gas_ * 0.03), TAU)
	_breeze = fmod(_breeze + delta * (34.0 if fans else 0.0), TAU)
	_blur = clampf((rpm - 600.0) / 1200.0, 0.0, 1.0)
	for m: Array in _moves:
		match int(m[1]):
			Move.WHEEL:
				(m[0] as Node3D).basis = (m[3] as Basis) * Basis(Vector3.BACK, -_whirl)
			Move.FAN:
				(m[0] as Node3D).basis = (m[3] as Basis) * Basis(Vector3.BACK, _breeze)
	for n in pieces("admission"):
		if n.has_meta("volet"):
			(n as Node3D).basis = (n.get_meta("volet") as Basis) * Basis(Vector3.RIGHT, clampf(gas_, 0.0, 1.0) * 1.35)


## La pièce sous le regard : emplacement, ou « ».
func pick(from: Vector3, way: Vector3) -> String:
	var best := 1e9
	var out := ""
	for slot: String in groups:
		if slot == "banc" or not (groups[slot] as Node3D).visible:
			continue
		for n in pieces(slot):
			if not n is MeshInstance3D:
				continue
			var back := n.global_transform.affine_inverse()
			var a := back * from
			var d := back.basis * way
			var mesh := (n as MeshInstance3D).mesh
			if not mesh.get_aabb().grow(0.002).intersects_ray(a, d):
				continue
			if not _faces.has(mesh):
				_faces[mesh] = mesh.generate_triangle_mesh()
			var hit := (_faces[mesh] as TriangleMesh).intersect_ray(a, d.normalized())
			if hit.is_empty():
				continue
			var far := (n.global_transform * (hit["position"] as Vector3)).distance_to(from)
			if far < best:
				best = far
				out = slot
	return out


# --- petits outils -----------------------------------------------------------------------------------------------------------------

func _rows(slot: String, mesh: String, swap := {}) -> void:
	var names := banks(mesh)
	for i in names.size():
		dress(put(slot, names[i], Transform3D.IDENTITY, i), swap)


func _tilt(bank: int) -> Basis:
	var u := _up[bank]
	return Basis(Vector3(u.y, -u.x, 0), u, Vector3.BACK)


func _dress_all(slot: String, swap: Dictionary, only := "") -> void:
	for n in pieces(slot):
		if only == "" or str(n.get_meta("maille")).begins_with(only):
			dress(n, swap)


# --- bas moteur --------------------------------------------------------------------------------------------------------------------

## Une couche d'un moteur à rotors, avec son rang dans la vue éclatée (voir rank) ; back : retournée, face vers l'arrière.
func _layer(slot: String, mesh: String, z: float, order: float, back := false) -> MeshInstance3D:
	var n := put(slot, mesh, Transform3D(Basis(Vector3.UP, PI) if back else Basis.IDENTITY, Vector3(0, 0, z)))
	n.set_meta("ecart", order * LAYER)
	dress(n)
	return n


## Dans la coupe d'un moteur à rotors, chaque pièce a sa teinte : sinon tout se confond.
func dress(n: GeometryInstance3D, swap := {}) -> void:
	if shape == "R":
		var name_ := str(n.get_meta("maille"))
		if name_ == "rotor":
			swap = swap.merged({"coupe": [0.42, 0.21, 0.03]})
		elif name_.begins_with("flasque"):
			swap = swap.merged({"coupe": [0.24, 0.028, 0.014]})
		elif name_ in ["pignon_fixe", "coussinet_rotor", "aretes"]:
			swap = swap.merged({"coupe": [0.30, 0.31, 0.33]})
	super.dress(n, swap)


## Carters des rotors, flasque arrière et flasques du milieu : tout sauf la flasque avant, par où l'on voit et l'on monte le reste.
func _chambers() -> void:
	var rows: Array = plan["rotors"]
	var style := opt("culasse") if opt("culasse") != "" else "origine"
	var fine := {} if opt("bloc") == "origine" else {"alu": "alu_fin", "fonte": "acier_noir"}
	for k in rows.size():
		dress(_layer("bloc", "carter_rotor", float(rows[k][0]), rank(k)), fine)
		if k > 0:
			dress(_layer("bloc", "flasque_mi_" + style, float(rows[k - 1][0]) - float(rows[0][0]), rank(k) + 2.0), fine)
		if int(rows[k][2]) == 1:
			_layer("bloc", "pignon_fixe", rows[k][0], 0.0 if k == rows.size() - 1 else rank(k) - 1.0, true)
	dress(_layer("bloc", "flasque_ar_" + style, 0.0, 0.0), fine)


func _put_bloc() -> void:
	if shape == "R":
		_chambers()
		return
	put("bloc", "bloc")
	if opt("bloc") == "chemise":
		var p := Pipes.new()
		var r := float(plan["cotes"]["B"]) * 0.5
		for i in _bank.size():
			var up := _up[_bank[i]]
			var deck := up * (float(plan["cotes"]["H"]) - 0.004) + Vector3(0, 0, float(plan["cylindres"][i][2]))
			p.turned(deck, up, [[r + 0.0034, 0.0], [r + 0.0034, 0.0046], [r + 0.0001, 0.0046], [r + 0.0001, 0.0]], "poli", 48)
		lay("bloc", p, "chemises")


func _put_coussinets() -> void:
	var swap: Dictionary = {"trimetal": {"bronze": "poli"}, "course": {"bronze": "graphite"}}.get(opt("coussinets"), {})
	if shape == "R":
		for k in (plan["rotors"] as Array).size():
			var back := int(plan["rotors"][k][2]) == 1
			dress(_layer("coussinets", "coussinet_rotor", plan["rotors"][k][0], rank(k) - 1.0 if back else rank(k) + 2.0, back), swap)
		return
	dress(put("coussinets", "coussinets"), swap)


func _put_vilebrequin() -> void:
	var n := put("vilebrequin", "vilebrequin")
	drive(n, Move.CRANK)
	dress(n, {"equilibre": {"forge": "acier"}, "long": {"forge": "acier_noir"}, "masse": {"forge": "usine"}}.get(opt("vilebrequin"), {}))
	if has("paliers"):
		put("vilebrequin", "paliers")


func _put_bielles() -> void:
	var o := opt("bielles")
	for i in _bank.size():
		var n := put("bielles", "bielle" if o == "origine" else "bielle_forgee")
		drive(n, Move.ROD, i)
		if o == "titane":
			dress(n, {"usine": "titane"})


func _put_pistons() -> void:
	if shape == "R":
		for k in _bank.size():
			var n := _layer("pistons", "rotor", 0.0, rank(k) + 1.0, int(plan["rotors"][k][2]) == 1)
			drive(n, Move.ROTOR, k)
			dress(n, {"forges": {"usine": "acier"}, "forges_haut": {"usine": "graphite"}}.get(opt("pistons"), {}))
		return
	var swap := {} if opt("pistons") == "origine" else {"alu": "graphite", "alu_fin": "usine"}
	for i in _bank.size():
		var n := put("pistons", "piston")
		drive(n, Move.PISTON, i)
		dress(n, swap)


func _put_segments() -> void:
	if shape == "R":
		for k in _bank.size():
			var n := _layer("segments", "aretes", 0.0, rank(k) + 1.0, int(plan["rotors"][k][2]) == 1)
			drive(n, Move.ROTOR, k)
			dress(n, {"course": {"poli": "laiton"}, "nitrure": {"poli": "ceramique"}}.get(opt("segments"), {}))
		return
	var swap := {} if opt("segments") == "origine" else {"usine": "acier_noir", "graphite": "laiton"}
	for i in _bank.size():
		var n := put("segments", "segments")
		drive(n, Move.PISTON, i)
		dress(n, swap)


func _put_pompe_huile() -> void:
	dress(fit("pompe_huile", "pompe_huile", spot(Vector3(0, 0, zf))), {} if opt("pompe_huile") == "origine" else {"alu": "alu_fin", "zinc_jaune": "anodise"})
	if opt("carter") != "sec":                         # la crépine trempe dans le puits du carter, vers l'arrière
		var c: Array = plan["carter"]
		fit("pompe_huile", "crepine", Transform3D(Basis.from_scale(Vector3(1, (float(c[1]) - 0.024) / 0.0948, 1)), Vector3(0.052, c[0], float(c[3]) + 0.22 * (float(c[4]) - float(c[3])) + 0.124)))


func _put_carter() -> void:
	var o := opt("carter")
	put("carter", {"origine": "carter", "cloisonne": "carter_cloisonne", "sec": "carter_sec"}[o])
	var f := anchors("filtre_huile")
	dress(fit("carter", "filtre_huile", facing(at3(f), Vector3(f[3], f[4], 0))), {} if o == "origine" else {"peinture_vive": "acier_noir"})
	if o != "sec":
		return
	# carter sec : trois étages aspirent le fond, une bâche debout, retour vers la pompe
	var p := Pipes.new()
	var pump := Vector3(0.160, -0.125, front) if shape == "H" else Vector3(-0.168, -0.080, front)
	var w := signf(pump.x)
	fit("carter", "pompe_seche", spot(pump))
	p.box(Vector3(pump.x * 0.80, pump.y, front - 0.11), Basis.IDENTITY, Vector3(absf(pump.x) * 0.45, 0.030, 0.012), "alu_fin")
	_strap(p, Vector3(0, 0, front - 0.007), 0.036, pump + Vector3(0, 0, -0.007), 0.0335, 0.019)
	var tank := Vector3(0.46, FLOOR, 0.45)
	fit("carter", "bache_huile", spot(tank))
	var z0 := float(plan["carter"][3])
	var long := float(plan["carter"][4]) - z0
	var inner := float(plan["carter"][2])
	for i in 3:                                      # du fond du carter à chaque étage
		var a := Vector3(inner + 0.012, float(plan["carter"][0]) - 0.030, z0 + long * [0.22, 0.50, 0.78][i])
		var b := pump + Vector3(-w * 0.045, 0, -0.072 - 0.042 * i)
		p.hose(Pipes.curve(a, Vector3(1, -0.4, 0.2), b, Vector3(-w, -0.5, 0), 0.55, 18), 0.0085, "tresse", false, 12)
	var up := tank + Vector3(-0.076, 0.340, 0)
	p.hose(Pipes.smooth([pump + Vector3(w * 0.045, 0, -0.072), pump + Vector3(w * 0.09, -0.06, -0.05), Vector3(pump.x * 0.5, -0.26, front + 0.06), Vector3(0.24, -0.33, 0.44), up], 7), 0.0095, "tresse", false, 12)
	p.hose(Pipes.smooth([tank + Vector3(-0.076, 0.040, 0), tank + Vector3(-0.16, 0.05, -0.02), Vector3(0.16, -0.30, zf + 0.05), Vector3(0.06, float(plan["carter"][0]) - 0.03, zf + 0.015)], 8), 0.0110, "tresse", false, 12)
	lay("carter", p, "tuyaux d'huile")


## Courroie plate tendue entre deux poulies.
func _strap(p: Pipes, a: Vector3, ra: float, b: Vector3, rb: float, wide: float) -> void:
	var d := (b - a).normalized()
	var u := Vector3(-d.y, d.x, 0)
	var tip := acos(clampf((ra - rb) / a.distance_to(b), -1.0, 1.0))
	var line := PackedVector3Array()
	for i in 15:                                     # autour de a, du côté opposé à b
		var q := lerpf(tip, TAU - tip, i / 14.0)
		line.append(a + (d * cos(q) + u * sin(q)) * ra)
	for i in 15:
		var q := lerpf(-tip, tip, i / 14.0)
		line.append(b + (d * cos(q) + u * sin(q)) * rb)
	line.append(line[0])
	p.ribbon(line, wide, 0.0032, "courroie_lisse")


# --- haut moteur -------------------------------------------------------------------------------------------------------------------

func _put_joint() -> void:
	if shape == "R":
		for k in _bank.size():
			dress(_layer("joint", "joint_eau", plan["rotors"][k][0], rank(k)), {} if opt("joint") == "origine" else {"peinture_vive": "plastique_vert"})
		return
	match opt("joint"):
		"origine":
			_rows("joint", "joint")
		"acier":
			_rows("joint", "joint_acier")
		"fin":
			_rows("joint", "joint_acier", {"anodise": "poli"})
		"epais":
			_rows("joint", "joint_acier", {"anodise": "cuivre", "poli": "cuivre"})


func _put_culasse() -> void:
	if shape == "R":                                   # la flasque avant, avec le pignon fixe du premier rotor
		var n := _layer("culasse", "flasque_av_" + opt("culasse"), 0.0, rank(0) + 2.0)
		dress(n, {} if opt("bloc") == "origine" else {"alu": "alu_fin", "fonte": "acier_noir"})
		_layer("culasse", "pignon_fixe", plan["rotors"][0][0], rank(0) + 2.0)
		return
	_rows("culasse", "culasse", {"polie": {"alu": "alu_fin", "suie": "alu_fin"}, "course": {"alu": "usine", "suie": "poli"}}.get(opt("culasse"), {}))


func _put_goujons() -> void:
	for bank in _up.size():
		var mine: Array = (plan["goujons"] as Array).filter(func(g: Array) -> bool: return int(g[3]) == bank)
		if mine.is_empty():
			continue
		var many := put_many("goujons", "goujon", mine.size(), bank, false)
		for i in mine.size():
			many.set_instance_transform(i, Transform3D(_tilt(bank) if shape != "R" else Basis(Vector3.RIGHT, PI * 0.5), at3(mine[i])))
	if opt("goujons") != "origine":
		_dress_all("goujons", {"acier_noir": "zinc_jaune", "usine": "acier_noir"})


func _put_soupapes() -> void:
	for bank in _up.size():
		var mine := _valve_rows.filter(func(v: Array) -> bool: return int(v[0]) == bank)
		var a := mine.filter(func(v: Array) -> bool: return int(v[1]) == 0).size()
		put_many("soupapes", "soupape_a", a, bank)
		put_many("soupapes", "soupape_e", mine.size() - a, bank)
		put_many("soupapes", "ressort", mine.size(), bank)
		if has("poussoir"):
			put_many("soupapes", "poussoir", mine.size(), bank)
	match opt("soupapes"):
		"ressorts":
			_dress_all("soupapes", {"ressort": "peinture_vive"}, "ressort")
		"titane":
			_dress_all("soupapes", {"ressort": "anodise"}, "ressort")
			_dress_all("soupapes", {"usine": "titane", "acier_noir": "titane"}, "soupape")


## Moteurs en V : le second arbre est mené par engrenages, donc il tourne à l'envers.
func _spin_of(row: Array) -> Basis:
	if str(row[1]) != "e" or not has("engrenage"):
		return Basis.IDENTITY
	for v: Array in _valve_rows:
		if int(v[0]) == int(row[0]) and int(v[1]) == 1:
			var d: Vector3 = v[3]
			var n := Vector3(d.y, -d.x, 0)
			return Basis(Vector3.RIGHT - n * 2.0 * n.x, Vector3.UP - n * 2.0 * n.y, Vector3.BACK)
	return Basis.IDENTITY


func _put_cames() -> void:
	var swap: Dictionary = {"c264": {"forge": "acier"}, "c280": {"forge": "graphite"}, "c300": {"forge": "bronze"}}.get(opt("cames"), {})
	for s: Array in plan["arbres"]:
		var n := put("cames", "arbre_%d%s" % [int(s[0]), s[1]], spot(Vector3(s[2], s[3], 0)), int(s[0]))
		drive(n, Move.CAM, _spin_of(s))
		dress(n, swap)
	_rows("cames", "chapeaux_cames")
	if plan.has("culbuteurs"):
		put("cames", "rampe_culbuteurs")
		var i := 0
		for v: Array in plan["culbuteurs"]:
			drive(put("cames", "culbuteur_a" if int(v[1]) == 0 else "culbuteur_e", spot(Vector3(v[2], v[3], v[4]))), Move.ARM, i)
			i += 1
	for name_: String in ["pontet", "tige"]:
		if has(name_):
			put_many("cames", name_, (plan["pontets" if name_ == "pontet" else "tiges"] as Array).size())


func _put_distribution() -> void:
	var race := opt("distribution") == "reglable"
	var wheels: Array = plan["roues"]
	var belt := put("distribution", "distribution")
	drive(belt, Move.BELT, float(wheels[1]))
	if race:
		dress(belt, {"courroie": BLUE})
	drive(put("distribution", "pignon_vilo", spot(Vector3(0, 0, wheels[2]))), Move.CRANK)
	for s: Array in plan["arbres"]:
		var at := Vector3(s[2], s[3], wheels[2])
		if int(wheels[3]) == 1 or str(s[1]) in ["a", "d"]:
			drive(put("distribution", "pignon_reglable" if race and has("pignon_reglable") else "pignon", spot(at), int(s[0]) if _up.size() > 1 else 0), Move.CAM, Basis.IDENTITY)
		if has("engrenage"):
			drive(put("distribution", "engrenage", spot(at - Vector3(0, 0, 0.021)), int(s[0])), Move.CAM, _spin_of(s))


func _put_cache() -> void:
	_rows("cache", "cache", {"poli": {"cache": "poli", "cache_bis": "alu_fin"}, "carbone": {"cache": "carbone", "cache_bis": "carbone"}}.get(opt("cache"), {}))


# --- essence et étincelle ----------------------------------------------------------------------------------------------------------

## Où se plantent les injecteurs : [pointe, direction, rangée]. Sur des conduits refaits, juste au-dessus de la bride.
func _nozzles() -> Array:
	var out: Array = []
	if diesel or str(intake["kind"]) == "origine":
		var plugs := anchors("bougies")
		var rows := anchors("injecteurs")
		for i in rows.size():
			var d := Vector3(rows[i][3], rows[i][4], 0).normalized()
			var deep := maxf(float(plugs[i][5]) - 0.012, 0.0) if diesel and i < plugs.size() else 0.0
			out.append([at3(rows[i]) + d * deep, d, int(rows[i][5])])
		return out
	for q: Array in anchors("admission"):
		var d := Vector3(q[5], q[6], 0).normalized()
		var side := Vector3(-d.y, d.x, 0)
		if side.y < -0.02 or (absf(side.y) <= 0.02 and signf(side.x) != signf(float(q[2]))):
			side = -side
		var bore := maxf(float(q[8]), float(q[7]))
		out.append([at3(q, 2) + d * 0.026 + side * bore * 0.94, (side * 0.86 + d * 0.50).normalized(), int(q[1])])
	return out


func _put_injecteurs() -> void:
	if carb:
		_carburettor()
		return
	var o := opt("injecteurs")
	var p := Pipes.new()
	var rows := _nozzles()
	var fine: Dictionary = {"x2": {"peinture_vive": "plastique_vert"}, "x4": {"peinture_vive": "plastique_bleu"}, "x7": {"peinture_vive": "laiton"}}.get(o, {})
	if diesel:
		_diesel_nozzles(p, rows)
		lay("injecteurs", p, "rampe commune")
		return
	var ends: Array = []
	for bank in _up.size():
		var line := PackedVector3Array()
		var d := Vector3.UP
		for q: Array in rows:
			if int(q[2]) != bank:
				continue
			d = q[1]
			dress(fit("injecteurs", "injecteur", upright(q[0], d), bank), fine)
			line.append((q[0] as Vector3) + d * 0.055)
		if line.is_empty():
			continue
		var r := 0.0085 if o == "origine" else 0.0125
		var a := line[0] + Vector3(0, 0, 0.030)
		var b := line[-1] - Vector3(0, 0, 0.030)
		if a.z < b.z:
			var c := a
			a = b
			b = c
		p.tube(PackedVector3Array([a, b]), r, "zinc_jaune" if o == "origine" else "anodise", 18)
		for q in line:
			p.turned(q - d * 0.010, d, [[0.0092, 0.0], [0.0092, 0.010], [0.0, 0.011]], "zinc_jaune" if o == "origine" else "anodise", 14)
		ends.append([a, b])
	var first: Array = ends[0]
	dress(fit("injecteurs", "regulateur", spot(first[0])), {} if o != "origine" else {"anodise": "zinc"})
	if ends.size() == 2:                               # les deux rampes communiquent par l'arrière
		var a: Vector3 = ends[0][1]
		var b: Vector3 = ends[1][1]
		p.hose(Pipes.curve(a, Vector3(0, 0.3, -1), b, Vector3(0, 0.3, -1), 0.30, 16), 0.0058, "tresse", false, 10)
	lay("injecteurs", p, "rampe")


func _carburettor() -> void:
	var o := opt("injecteurs")
	var t: Array = plan["papillon"]
	var at := at3(t)
	var swap: Dictionary = {"x2": {"alu": "alu_fin"}, "x4": {"alu": "laiton"}}.get(o, {})
	dress(fit("injecteurs", "carburateur", spot(at)), swap)
	if blown:                                          # cloche soufflée : le turbo pousse dans le carburateur
		var p := Pipes.new()
		var m := at + Vector3(0, 0.0905, 0)
		p.box(m + Vector3(0, 0.004, 0), Basis.IDENTITY, Vector3(0.088, 0.008, 0.118), "alu_fin")
		p.tube(Pipes.bends([m + Vector3(0, 0.006, 0), m + Vector3(0, 0.030, 0), m + Vector3(0, 0.030, 0.062)], 0.022), [0.040, 0.036, 0.033, 0.031], "alu_fin", 26)
		lay("injecteurs", p, "cloche")


func _diesel_nozzles(p: Pipes, rows: Array) -> void:
	var rail := str(spec["feed"]) == "rampe"
	for q: Array in rows:
		var d: Vector3 = q[1]
		var seat := upright(q[0], d)
		if rail:
			seat.basis = seat.basis * Basis(Vector3.UP, PI if _rail_side(int(q[2])) > 0.0 else 0.0)
		fit("injecteurs", "injecteur_rampe" if rail else "injecteur_diesel", seat, int(q[2]))
	if not rail:
		return
	for bank in _up.size():
		var line := _rail_line(bank, rows)
		p.tube(line, 0.0125, "acier", 20)
		for z: float in [0.0, 1.0]:
			var end := line[0] if z == 0.0 else line[1]
			p.turned(end, (line[0] - line[1]) * (1.0 - z * 2.0), [[0.0100, -0.001], [0.0100, 0.012], [0.0, 0.013]], "zinc_jaune", 6)
		for q: Array in rows:
			if int(q[2]) == bank:
				var d: Vector3 = q[1]
				var from: Vector3 = (q[0] as Vector3) + d * 0.056 + Vector3(_rail_side(bank) * 0.028, 0, 0)
				var to := Vector3(line[0].x, line[0].y, (q[0] as Vector3).z + 0.016) + Vector3(0, 0.0125, 0)
				p.tube(Pipes.curve(from, Vector3(_rail_side(bank), 0.4, 0), to, Vector3.UP, 0.6, 12), 0.0032, "acier", 8)


func _rail_side(bank: int) -> float:
	return -_out[bank].x if not same else 1.0


## Rampe commune d'un diesel moderne, à côté des injecteurs.
func _rail_line(bank: int, rows: Array) -> PackedVector3Array:
	var a := Vector3(0, 0, -9)
	var b := Vector3(0, 0, 9)
	for q: Array in rows:
		if int(q[2]) == bank:
			a = q[0] if (q[0] as Vector3).z > a.z else a
			b = q[0] if (q[0] as Vector3).z < b.z else b
	var off := Vector3(_rail_side(bank) * 0.075, 0.010, 0) if shape != "H" else Vector3(-signf(a.x) * 0.01, 0.085, 0)
	return PackedVector3Array([a + off + Vector3(0, 0, 0.035), b + off - Vector3(0, 0, 0.035)])


## Où se fixe la pompe d'injection d'un diesel : [repère, longueur de ligne].
func _pump_seat() -> Transform3D:
	if shape == "H":
		return Transform3D(Basis(Vector3.UP, PI), Vector3(0.235, 0.0, float(plan["ancres"]["distribution"]) + 0.024))
	return spot(Vector3(float(plan["cotes"]["W"]) + 0.074, 0.172, zf + 0.004))


func _put_pompe() -> void:
	var o := opt("pompe")
	var p := Pipes.new()
	var tank := TANK + Vector3(-0.050, 0.240, -0.090)
	var back := TANK + Vector3(-0.010, 0.240, -0.090)
	var bowl := SHELF + Vector3(0.070, 0.0, 0.16)
	dress(fit("pompe", "filtre_essence", spot(bowl)), {} if o != "origine" else {"anodise": "zinc"})
	var fine := "tresse" if o != "origine" else "durite"
	if diesel:
		_injection_pump(p, o)
		var seat := _pump_seat()
		var into := seat * (Vector3(0.022, 0.095, -0.110) if str(spec["feed"]) != "rampe" and code not in ["om606", "1hd"] else Vector3(0.0, 0.088, -0.066))
		if code in ["om606", "1hd"]:
			into = seat * Vector3(0.068, 0.018, -0.300)
		p.hose(Pipes.curve(tank, Vector3.UP, bowl + Vector3(0, 0.034, -0.080), Vector3(0, 0, -1), 0.45, 16), 0.0060, fine, false, 10)
		p.hose(Pipes.smooth([bowl + Vector3(0, 0.034, 0.080), bowl + Vector3(0.0, 0.050, 0.13), Vector3(0.40, -0.16, 0.26), Vector3(maxf(into.x + 0.07, 0.30), into.y - 0.04, into.z + 0.02), into], 7), 0.0060, fine, false, 10)
	else:
		var count := 2 if o == "double" else 1
		for i in count:
			var at := SHELF + Vector3(-0.055 + 0.065 * i, 0.0, 0.14)
			dress(fit("pompe", "pompe_essence", spot(at)), {} if o == "origine" else {"zinc": "anodise"})
			p.hose(Pipes.curve(tank + Vector3(0.012 * i, 0, 0), Vector3.UP, at + Vector3(0, 0.030, -0.112), Vector3(0, 0, -1), 0.45, 16), 0.0070, fine, false, 10)
			p.hose(Pipes.curve(at + Vector3(0, 0.030, 0.114), Vector3.BACK, bowl + Vector3(0, 0.034, 0.080), Vector3.BACK, 0.75, 14), 0.0062, fine, false, 10)
		var goal := Vector3.ZERO
		var way := Vector3(0, 0, -1)
		var ret := Vector3.ZERO
		if carb:
			goal = at3(plan["papillon"]) + Vector3(-0.078, 0.074, 0.018)
			way = Vector3(-1, 0, 0)
		else:
			for q: Array in _nozzles():                # l'arrière de la rampe la plus proche du réservoir
				var top_: Vector3 = (q[0] as Vector3) + (q[1] as Vector3) * 0.055
				if goal == Vector3.ZERO or top_.z < goal.z - 0.02 or (absf(top_.z - goal.z) < 0.03 and top_.x > goal.x):
					goal = top_
			goal.z -= 0.030
			for q: Array in _nozzles():
				var top_: Vector3 = (q[0] as Vector3) + (q[1] as Vector3) * 0.055
				if int(q[2]) == 0 and (ret == Vector3.ZERO or top_.z > ret.z):
					ret = top_
			ret.z += 0.030 + 0.060
		var line: Array = [bowl + Vector3(0, 0.034, -0.080), bowl + Vector3(0.0, 0.045, -0.15), Vector3(0.44, -0.10, zr + 0.02), Vector3(0.34, 0.10, zr - 0.01), Vector3(goal.x + 0.06, goal.y + 0.01, zr - 0.02), goal + way * 0.03, goal]
		if carb:
			line = [bowl + Vector3(0, 0.034, -0.080), bowl + Vector3(0.0, 0.045, -0.15), Vector3(0.42, -0.10, zr + 0.06), Vector3(0.24, 0.20, zr - 0.02), Vector3(-0.05, goal.y + 0.03, zr - 0.03), goal + Vector3(-0.06, 0.0, -0.07), goal]
		p.hose(Pipes.smooth(line, 7), 0.0062, fine, false, 10)
		if ret != Vector3.ZERO:
			p.hose(Pipes.smooth([ret, ret + Vector3(0.02, -0.01, 0.04), Vector3(0.30, 0.12, front + 0.03), Vector3(0.42, -0.10, 0.34), Vector3(0.35, -0.38, 0.20), back + Vector3(-0.02, 0.05, 0), back], 7), 0.0050, fine, false, 10)
	lay("pompe", p, "tuyaux d'essence")


func _injection_pump(p: Pipes, o: String) -> void:
	var seat := _pump_seat()
	var kind := "pompe_haute" if str(spec["feed"]) == "rampe" else ("pompe_ligne" if code in ["om606", "1hd"] else "pompe_injection")
	dress(fit("pompe", kind, seat), {"origine": {}, "debit": {"alu": "alu_fin"}, "double": {"alu": "alu_fin", "zinc_jaune": "anodise"}}[o])
	# palier et petit carter devant, qui la relient à la distribution
	var d := (seat.basis * Vector3.BACK).normalized()
	var y := -0.030 if kind == "pompe_ligne" else 0.0
	var c := seat * Vector3(0, y, 0)
	if shape == "H":
		p.turned(c - d * 0.022, d, [[0.066, 0.0], [0.066, 0.030], [0.058, 0.036], [0.0, 0.036]], "alu", 36)
	else:
		p.flange(Vector3(c.x * 0.60, c.y - 0.006, c.z - 0.020), Vector3.BACK, Vector3.RIGHT, Vector2(c.x * 0.62, 0.058), 0.012, 0.0, "alu", 0.0, [Vector2(-0.02, 0.040), Vector2(0.03, -0.042), Vector2(c.x * 0.5, 0.030)], "zinc")
		p.turned(c - Vector3(0, 0, 0.004), Vector3.BACK, [[0.060, 0.0], [0.060, 0.036], [0.054, 0.042], [0.020, 0.044], [0.0, 0.044]], "plastique" if str(spec["drive"]) == "courroie" else "alu", 36)
	var rows := _nozzles()
	if kind == "pompe_haute":                          # une seule conduite, jusqu'à la rampe
		for bank in _up.size():
			var line := _rail_line(bank, rows)
			var from := seat * Vector3(0, 0.090, -0.066)
			p.tube(Pipes.curve(from, (seat.basis * Vector3.UP), line[0] + Vector3(0, 0, 0.012), Vector3.BACK, 0.45, 18), 0.0040, "acier", 10)
		return
	var n := rows.size()
	for i in n:
		var q: Array = rows[i]
		var to: Vector3 = (q[0] as Vector3) + (q[1] as Vector3) * 0.070
		if kind == "pompe_ligne":
			var from := seat * Vector3(0, 0.078, -0.075 - 0.032 * i)
			var rise := to.y + 0.030 + 0.004 * i
			p.tube(Pipes.bends([from, Vector3(from.x, rise - 0.03, from.z), Vector3(to.x + 0.045, rise, lerpf(from.z, to.z, 0.55)), Vector3(to.x, rise, to.z), to], 0.026), 0.0030, "acier", 9)
		else:
			var a := 0.2 + TAU * i / 6.0
			var from := seat * Vector3(0.022 * cos(a), 0.022 * sin(a), -0.206)
			var lane := Vector3(from.x + 0.010 + 0.009 * i, lerpf(from.y, to.y, 0.6) + 0.009 * i, lerpf(from.z, to.z, 0.5))
			p.tube(Pipes.bends([from, from - Vector3(0, 0, 0.026 + 0.010 * i), lane, to + (q[1] as Vector3) * 0.030, to], 0.024), 0.0030, "acier", 9)


func _put_allumage() -> void:
	var o := opt("allumage")
	var p := Pipes.new()
	if diesel:
		_glow_plugs(p, o)
		lay("allumage", p, "fil des bougies")
		return
	var kind := str(plan["allumage"])
	if o == "bobines":
		kind = "bobines"
	var heads: Array = []                              # [sommet, direction, rangée, au centre ?]
	for q: Array in anchors("bougies"):
		var d := Vector3(q[3], q[4], 0).normalized()
		var seat := at3(q)
		var bank := int(q[6])
		var well := float(q[5]) > 0.02
		dress(fit("allumage", "bougie", upright(seat, d), bank), {} if o == "origine" else {"zinc": "poli", "laiton": "cuivre"})
		heads.append([seat + d * (float(q[5]) if well else (0.076 if kind == "bobines" else 0.060)), d, bank, well])
	if kind == "bobines":
		for h: Array in heads:
			var n := fit("allumage", "bobine", upright(h[0], h[1]), h[2])
			if o == "bobines":
				dress(n, {"plastique": "plastique_rouge", "plastique_gris": "plastique"})
		lay("allumage", p, "fils")
		return
	_leads(p, heads, kind)
	lay("allumage", p, "fils de bougies")


## Fils de bougies, un par cylindre, du capuchon à l'allumeur ou au bloc de bobines, rangés côte à côte sans se croiser.
func _leads(p: Pipes, heads: Array, kind: String) -> void:
	for bank in _up.size():
		var mine := heads.filter(func(h: Array) -> bool: return int(h[2]) == bank)
		mine.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector3).z + (a[0] as Vector3).y * 0.1 > (b[0] as Vector3).z + (b[0] as Vector3).y * 0.1)
		var n := mine.size()
		if n == 0:
			continue
		var posts: Array = []                          # [point, direction de sortie]
		if kind == "bloc":
			for s: Array in (plan["ancres"] as Dictionary).get("bobines", [[-0.030, 0.232, zr - 0.050]]):
				var base := spot(at3(s))
				fit("allumage", "bloc_bobines", base, bank)
				p.box(base.origin - Vector3(0, 0.006, 0), Basis.IDENTITY, Vector3(0.070, 0.012, 0.110), "acier_noir")
				for z: float in [0.032, -0.032]:
					for x: float in [-0.018, 0.018]:
						posts.append([base * Vector3(x, 0.054, z), Vector3.UP])
		else:
			var seat := _distributor(bank)
			fit("allumage", "allumeur_6" if n == 6 else "allumeur_4", seat, bank)
			for i in n:
				var a := 0.4 + TAU * i / n
				posts.append([seat * Vector3(0.0245 * cos(a), 0.0245 * sin(a), -0.080), (seat.basis * Vector3(0, 0, -1)).normalized()])
			if seat.basis.z.y < -0.5:                  # allumeur debout : un pied dans le bloc
				p.turned(seat.origin, Vector3.DOWN, [[0.024, -0.001], [0.022, 0.030], [0.030, 0.034], [0.030, 0.044], [0.0, 0.045]], "alu", 24)
		for i in n:
			var h: Array = mine[i]
			var top_: Vector3 = h[0]
			var d: Vector3 = h[1]
			var side := Vector3(d.y, -d.x, 0)          # perpendiculaire au capuchon, dans le plan du cylindre
			var center: bool = h[3]
			if center and _out[bank].dot(side) < 0.0 or not center and side.y < 0.0:
				side = -side
			fit("allumage", "embout", Transform3D(Basis(side, d, side.cross(d)), top_), bank)
			var from := top_ + side * 0.026 + d * 0.014
			var rank := n - 1 - i
			var lane := top_ + side * (0.040 + 0.0085 * rank) + d * 0.017 if center else top_ + side * 0.034 + d * (0.010 + 0.0095 * rank)
			var post: Array = _nearest(posts, lane, i, n)
			var q: Vector3 = post[0]
			var w: Vector3 = post[1]
			var points: Array = [from, lane - Vector3(0, 0, 0.022)]
			var far := maxf(q.z + 0.03, minf(lane.z - 0.05, zr + 0.055)) if kind != "bloc" else zr + 0.03
			if seat_up(w):
				points = [from, lane + Vector3(0, 0, signf(q.z - lane.z) * 0.020), Vector3(q.x, q.y + 0.045, lerpf(lane.z, q.z, 0.72)), q]
			else:
				if lane.z - far > 0.03:
					points.append(Vector3(lane.x, lane.y, far))
				points.append(q + w * 0.050 + (Vector3(lane.x, lane.y, q.z) - q) * 0.35)
				points.append(q)
			p.tube(Pipes.smooth(points, 7), 0.0038, "fil_noir" if opt("allumage") == "origine" else "fil_rouge", 9)
			p.turned(q - w * 0.004, w, [[0.0082, 0.0], [0.0082, 0.018], [0.0050, 0.024], [0.0036, 0.025]], "durite", 14)


static func seat_up(way: Vector3) -> bool:
	return way.y > 0.7


static func _nearest(posts: Array, _lane: Vector3, i: int, n: int) -> Array:
	return posts[(i * (posts.size() / n)) % posts.size()]


## Place de l'allumeur : au bout d'un arbre à cames, ou debout contre le bloc quand l'arbre est dedans.
func _distributor(bank: int) -> Transform3D:
	if plan.has("tiges"):
		var x := float(plan["cotes"]["W"]) + 0.034
		return Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, 0.115, -0.045))
	for s: Array in plan["arbres"]:
		if int(s[0]) == bank and str(s[1]) in ["a", "d"]:
			return spot(Vector3(s[2], s[3], zr + 0.004 + (float(plan["cylindres"][_bank.find(bank)][2]) - float(plan["cylindres"][0][2]))))
	return Transform3D.IDENTITY


func _glow_plugs(p: Pipes, o: String) -> void:
	for bank in _up.size():
		var line := PackedVector3Array()
		var rows := anchors("injecteurs") if same else anchors("admission")
		for q: Array in rows:
			if int(q[5] if same else q[1]) != bank:
				continue
			var at := at3(q) + Vector3(0.006, -0.044, 0.020) if same else at3(q, 2) - _up[bank] * 0.036 + Vector3(0, 0, 0.024)
			var d := Vector3(0.86, 0.50, 0) if same else (-_out[bank] * 0.80 + _up[bank] * 0.60 if shape == "L" else -_out[bank] * 0.9 - _up[bank] * -0.43)
			dress(fit("allumage", "bougie_chaude", upright(at, d), bank), {} if o == "origine" else {"zinc": "poli"})
			line.append(at + d.normalized() * 0.036)
		if line.size() > 1:
			var points: Array = []
			for i in line.size():
				points.append(line[i])
				if i < line.size() - 1:
					points.append((line[i] + line[i + 1]) * 0.5 - _up[bank] * 0.006)
			p.tube(Pipes.smooth(points, 5), 0.0030, "fil_noir" if o == "origine" else "fil_rouge", 8)


func _put_calculateur() -> void:
	var o := opt("calculateur")
	var at := SHELF + Vector3(0.0, 0.0, -0.18)
	fit("calculateur", {"origine": "calculateur", "puce": "calculateur_puce", "libre": "calculateur_libre"}[o], spot(at))
	var p := Pipes.new()
	var plug := at + Vector3(0, 0.018, 0.094)
	if carb:                                           # un simple fil vers l'allumeur
		var seat := _distributor(0)
		p.loom(Pipes.smooth([plug, plug + Vector3(-0.03, 0.04, 0.05), Vector3(0.30, -0.12, 0.02), seat * Vector3(0, 0.05, -0.02) + Vector3(0.04, -0.03, 0), seat * Vector3(0, 0.040, -0.020)], 7), 0.0048)
		lay("calculateur", p, "faisceau")
		return
	var rows := _nozzles()
	var root := Vector3(0.40, 0.06, zr + 0.03)
	for bank in _up.size():
		var mine := rows.filter(func(q: Array) -> bool: return int(q[2]) == bank)
		if mine.is_empty():
			continue
		mine.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as Vector3).z < (b[0] as Vector3).z)
		var d: Vector3 = mine[0][1]
		var side := Vector3(d.y, -d.x, 0)
		if side.x * (1.0 if shape == "L" else signf((mine[0][0] as Vector3).x)) < 0.0:
			side = -side
		var off := side * 0.036 + d * (0.030 if not diesel else 0.082)
		var a: Vector3 = (mine[0][0] as Vector3) + off
		var b: Vector3 = (mine[-1][0] as Vector3) + off
		var trunk: Array = [plug, plug + Vector3(-0.02, 0.05, 0.04), Vector3(0.44, -0.12, zr + 0.10), root, Vector3(lerpf(root.x, a.x, 0.75), maxf(a.y, root.y) + 0.01, zr - 0.01), a - Vector3(0, 0, 0.045)]
		p.loom(Pipes.smooth(trunk, 6), 0.0085)
		p.loom(PackedVector3Array([a - Vector3(0, 0, 0.045), a, b, b + Vector3(0, 0, 0.012)]), 0.0065)
		for q: Array in mine:
			var tip: Vector3 = (q[0] as Vector3) + (q[1] as Vector3) * (0.018 if not diesel else 0.072) + side * 0.020
			p.loom(Pipes.curve(tip + side * 0.004, side, Vector3((q[0] as Vector3).x + off.x, (q[0] as Vector3).y + off.y, (q[0] as Vector3).z - 0.018), Vector3(0, 0, 1), 0.5, 7), 0.0030)
		if opt("allumage") != "" and not diesel and (str(plan["allumage"]) == "bobines" or opt("allumage") == "bobines"):
			_coil_loom(p, bank, a)
	lay("calculateur", p, "faisceau")


## Le faisceau des bobines, le long du couvre-culasse.
func _coil_loom(p: Pipes, bank: int, from: Vector3) -> void:
	var tips: Array[Vector3] = []
	var way := Vector3.ZERO
	var out := Vector3.ZERO
	for q: Array in anchors("bougies"):
		if int(q[6]) != bank:
			continue
		way = Vector3(q[3], q[4], 0).normalized()
		var seat := upright(at3(q) + way * (float(q[5]) if float(q[5]) > 0.02 else 0.076), way)
		out = -(seat.basis.x)
		tips.append(seat * Vector3(-0.038, 0.013, 0))
	tips.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z < b.z)
	var off := out * 0.018 + way * 0.004
	var back := tips[0] + off - Vector3(0, 0, 0.05)
	p.loom(Pipes.smooth([Vector3(from.x, from.y, from.z - 0.045), Vector3(lerpf(from.x, back.x, 0.4), maxf(from.y, back.y) + 0.03, minf(from.z, back.z) - 0.02), back], 7), 0.0055)
	p.loom(PackedVector3Array([back, tips[0] + off, tips[-1] + off, tips[-1] + off + Vector3(0, 0, 0.01)]), 0.0050)
	for t in tips:
		p.loom(Pipes.curve(t, out, t + off - Vector3(0, 0, 0.016), Vector3(0, 0, 1), 0.5, 6), 0.0028)


# --- autour ------------------------------------------------------------------------------------------------------------------------

func _put_poulies() -> void:
	var light := opt("poulies") == "allegees"
	if has("carter_distribution") and opt("distribution") != "reglable":
		put("poulies", "carter_distribution")
	var acc: Dictionary = plan["accessoires"]
	drive(fit("poulies", "damper_leger" if light else "damper", spot(Vector3(0, 0, front))), Move.CRANK)
	drive(put("poulies", "courroie_accessoires"), Move.BELT, float(acc["vilo"][2]))
	var alt := Vector3(acc["alternateur"][0], acc["alternateur"][1], front)
	fit("poulies", "alternateur", spot(alt))
	var water := Vector3(acc["eau"][0], acc["eau"][1], front)
	var wheel := fit("poulies", "poulie", spot(water))
	drive(wheel, Move.GEAR, float(acc["vilo"][2]) / float(acc["eau"][2]))
	if light:
		dress(wheel, {"poulie": "anodise"})
	fit("poulies", "pompe_eau", Transform3D(Basis.from_scale(Vector3(1, 1, 0.42)), water))
	# pattes de l'alternateur
	var p := Pipes.new()
	var home := Vector3(signf(alt.x) * float(plan["cotes"]["W"]) * 0.92, alt.y, front - 0.10)
	for w: float in [-1.0, 1.0]:
		var ear := alt + Vector3(-signf(alt.x) * 0.020, w * 0.062, -0.060)
		p.tube(PackedVector3Array([ear, Vector3(home.x, clampf(alt.y + w * 0.050, -0.04, 0.17), home.z)]), 0.0085, "fonte_peinte", 12)
		p.bolt(ear + Vector3(0, 0, 0.004), Vector3.BACK, 0.0065)
	lay("poulies", p, "pattes")


func _put_refroidissement() -> void:
	var o := opt("refroidissement")
	fit("refroidissement", {"origine": "radiateur", "alu": "radiateur_alu", "course": "radiateur_course"}[o], spot(RADIATOR))
	for f: Array in {"origine": [[0.0, -0.022, 0.146]], "alu": [[-0.128, -0.032, 0.116], [0.128, -0.032, 0.116]], "course": [[-0.135, -0.045, 0.122], [0.135, -0.045, 0.122]]}[o]:
		var k := float(f[2]) / 0.1
		drive(fit("refroidissement", "helice", Transform3D(Basis.from_scale(Vector3(k, k, 1.0)), RADIATOR + Vector3(f[0], 0, f[1]))), Move.FAN, 1.0)
	var p := Pipes.new()
	var hot := anchors("eau_haut")
	var way := at3(hot, 3).normalized()
	var seat := facing(at3(hot), way)
	fit("refroidissement", "thermostat", seat)
	var mat := "durite" if o == "origine" else "silicone_bleue"
	var x: float = {"origine": 0.302, "alu": 0.302, "course": 0.312}[o]
	var from := seat * Vector3(0, 0.012, 0.052)
	var to := RADIATOR + Vector3(x, 0.150, -0.052)
	var line := Pipes.curve(from, way, to, Vector3(0, 0, -1), 0.52, 20)
	if shape != "L":                                   # par-dessus la courroie, puis sur le côté
		line = Pipes.smooth([from, from + way * 0.05, Vector3(0.10, maxf(to.y, from.y + 0.05) + 0.02, lerpf(from.z, to.z, 0.45)), Vector3(0.24, to.y + 0.01, to.z - 0.13), to - Vector3(0, 0, 0.03), to], 6)
	p.hose(line, 0.0205, mat)
	var cold := RADIATOR + Vector3(-x, -0.150, -0.052)
	if opt("poulies") != "":
		var acc: Dictionary = plan["accessoires"]
		var pump := Vector3(float(acc["eau"][0]) - 0.050, float(acc["eau"][1]) - 0.051, front - 0.017)
		p.hose(Pipes.smooth([pump, pump + Vector3(-0.035, -0.022, 0.012), Vector3(-0.17, cold.y + 0.02, front + 0.09), cold - Vector3(0, 0, 0.05), cold], 7), 0.0195, mat)
	lay("refroidissement", p, "durites")


func _put_volant() -> void:
	var o := opt("volant")
	var z := float(plan["ancres"]["volant"])
	drive(fit("volant", {"origine": "volant", "allege": "volant_allege", "course": "volant_course"}[o], spot(Vector3(0, 0, z))), Move.CRANK)
	z -= float({"origine": 0.033, "allege": 0.025, "course": 0.020}[o])
	var cover := fit("volant", "embrayage", spot(Vector3(0, 0, z)))
	drive(cover, Move.CRANK)
	dress(cover, {"origine": {}, "allege": {"fonte_peinte": "peinture_vive"}, "course": {"fonte_peinte": "anodise"}}[o])
	z -= 0.045
	drive(fit("volant", "bride_arbre", spot(Vector3(0, 0, z))), Move.CRANK)
	var from := z - 0.050
	var to := BRAKE + 0.050
	if from > to:
		drive(fit("volant", "arbre_frein", Transform3D(Basis.from_scale(Vector3(1, 1, (from - to) / 0.1)), Vector3(0, 0, from))), Move.CRANK)
	# démarreur : à gauche en ligne, à droite en V, derrière la cloche sur un moteur à plat
	match shape:
		"L":
			fit("volant", "demarreur", spot(Vector3(-0.150, 0.030, zr)))
		"R":
			fit("volant", "demarreur", spot(Vector3(0.146, -0.068, zr)))
		"V":
			fit("volant", "demarreur", spot(Vector3(0.150, -0.020, zr)))
		_:
			fit("volant", "demarreur", Transform3D(Basis(Vector3.UP, PI), Vector3(0.108, 0.108, zr - 0.004)))


# --- banc --------------------------------------------------------------------------------------------------------------------------

func _put_banc() -> void:
	var p := Pipes.new()
	fit("banc", "banc")
	fit("banc", "plaque", spot(Vector3(0, 0, float(plan["ancres"]["cloche"]))))
	fit("banc", "frein", spot(Vector3(0, 0, BRAKE)))
	drive(fit("banc", "bride_arbre", Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, BRAKE))), Move.CRANK)
	for x: float in [-0.300, 0.300]:
		for z: float in [BRAKE - 0.10, BRAKE - 0.30]:
			p.box(Vector3(x, -0.5275, z), Basis.IDENTITY, Vector3(0.050, 0.115, 0.050), "acier_noir")
	fit("banc", "pupitre", spot(SHELF))
	for z: float in [-0.20, 0.20]:
		p.box(Vector3(0.44, SHELF.y - 0.022, SHELF.z + z), Basis.IDENTITY, Vector3(0.32, 0.032, 0.032), "acier_noir")
	fit("banc", "bidon", spot(TANK))
	for side: float in [-1.0, 1.0]:
		var pad := Vector3.ZERO
		var count := 0
		for s: Array in anchors("supports"):
			if float(s[3]) == side:
				pad += at3(s)
				count += 1
		pad /= maxi(count, 1)
		if shape in ["L", "R"] and not same:
			var foot := Vector3(side * 0.300, pad.y - 0.012, pad.z)
			var turned := Basis.IDENTITY if side < 0.0 else Basis(Vector3.UP, PI)
			fit("banc", "patte", Transform3D(turned * Basis.from_scale(Vector3((0.300 - absf(pad.x)) / 0.1, 1, 1)), foot))
			fit("banc", "silentbloc", spot(foot))
			fit("banc", "montant", Transform3D(Basis.from_scale(Vector3(1, (foot.y - 0.031 - RAIL) / 0.1, 1)), Vector3(foot.x, RAIL, foot.z)))
		else:                                          # jambes de force : elles laissent passer les turbos et les échappements
			var foot := Vector3(side * 0.300, RAIL + 0.031, pad.z)
			fit("banc", "silentbloc", spot(foot))
			p.flange(pad - Vector3(side * 0.001, 0, 0), Vector3(side, 0, 0), Vector3.BACK, Vector2(0.048, 0.044), 0.011, 0.0, "fonte_peinte", 0.0,
				[Vector2(0.034, 0.030), Vector2(-0.034, 0.030), Vector2(0.034, -0.030), Vector2(-0.034, -0.030)], "zinc_jaune")
			for z: float in [-0.024, 0.024]:
				p.tube(PackedVector3Array([pad + Vector3(side * 0.006, -0.006, z), foot + Vector3(0, 0.016, z * 0.6)]), 0.0125, "fonte_peinte", 14)
			p.box(foot + Vector3(0, 0.020, 0), Basis.IDENTITY, Vector3(0.056, 0.010, 0.066), "fonte_peinte")
	lay("banc", p, "charpente")
	collect()
