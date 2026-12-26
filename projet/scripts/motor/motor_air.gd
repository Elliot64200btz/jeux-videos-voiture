extends "res://scripts/motor/motor_model.gd"
## Tout ce que traversent l'air et les gaz : filtre, turbos, échangeur, admission, collecteurs, ligne.
## _survey() décide d'abord de la place de chaque chose, d'après le moteur et les pièces choisies ; les _put_…() dessinent ensuite.

const Specs := preload("res://scripts/motor/motor_specs.gd")
const Parts := preload("res://scripts/motor/motor_parts.gd")
const Build := preload("res://scripts/motor/motor_build.gd")

const SHAFT := Vector3(-0.047, 0.088, 0.0)       # arbre du turbo, compté depuis sa bride (compresseur de 58 mm)
const RADIATOR := Vector3(0.0, 0.16, 0.66)
const COOLER := Vector3(0.0, 0.10, 0.80)
const LANE := 0.50                               # la ligne d'échappement passe à cette distance de l'axe
const LOW := -0.15                               # et à cette hauteur
const FLOOR := -0.72

var build := {}
var spec := {}
var shape := "L"                                 # L en ligne, V, H à plat, R à rotors
var same := false                                # admission et échappement du même côté
var diesel := false
var carb := false
var zf := 0.0
var zr := 0.0
var front := 0.0                                 # plan de la courroie d'accessoires
var top := 0.0
var logs: Array[Vector3] = []                    # milieu du collecteur de chaque rangée
var sides: Array[float] = []                     # son côté : -1 à gauche, 1 à droite
var intake := {}                                 # forme de l'admission (voir _plan_intake)
var mouths: Array = []                           # entrées d'air du moteur : [point, direction, rayon]
var turbos: Array[Dictionary] = []
var blown := false                               # turbo posé
var air: Array[Dictionary] = []                  # tuyaux d'air sous pression : line, r0, r1, cold
var gas: Array[Dictionary] = []                  # lignes d'échappement : line, side, from


# --- petits outils -----------------------------------------------------------------------------------------------------------------

static func spot(p: Vector3, k := 1.0) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3.ONE * k), p)


## Repère dont l'axe y suit way ; z reste le plus possible vers front_.
static func upright(p: Vector3, way: Vector3, front_ := Vector3.BACK) -> Transform3D:
	var y := way.normalized()
	var x := y.cross(front_)
	if x.length() < 0.05:
		x = y.cross(Vector3.UP)
	x = x.normalized()
	return Transform3D(Basis(x, y, x.cross(y)), p)


## Repère dont l'axe z suit way ; y reste le plus possible vers le haut.
static func facing(p: Vector3, way: Vector3, up := Vector3.UP) -> Transform3D:
	var z := way.normalized()
	var x := up.cross(z)
	if x.length() < 0.05:
		x = Vector3.RIGHT
	x = x.normalized()
	return Transform3D(Basis(x, z.cross(x), z), p)


static func at3(a: Array, from := 0) -> Vector3:
	return Vector3(a[from], a[from + 1], a[from + 2])


## Pièce posée dans cet emplacement, ou « » s'il est vide.
func opt(slot: String) -> String:
	return Build.opt_of(build, slot) if Build.has(build, slot) else ""


func lay(slot: String, p: Pipes, name_: String, bank := 0) -> MeshInstance3D:
	return null if p.empty() else add(slot, p.mesh(), name_, Transform3D.IDENTITY, bank)


func anchors(what: String) -> Array:
	return plan["ancres"][what]


# --- plan d'ensemble ---------------------------------------------------------------------------------------------------------------

func _survey() -> void:
	spec = Specs.spec(code)
	diesel = Specs.diesel(spec)
	carb = str(spec.get("feed", "")) == "carbu"
	same = bool(plan.get("meme_cote", false))
	zf = float(plan["cotes"]["zf"])
	zr = float(plan["cotes"]["zr"])
	front = float(plan["accessoires"]["z"])
	top = float(plan["ancres"]["haut"])
	shape = "R" if plan.has("rotors") else ("L" if _up.size() == 1 else ("H" if absf(float(plan["cylindres"][0][1])) > 80.0 else "V"))
	logs.clear()
	sides.clear()
	for axis: Array in plan["tube"]["axe"]:
		logs.append(at3(axis))
		sides.append(signf(float(axis[0])))
	blown = Build.has(build, "turbo")
	_plan_intake()
	_plan_turbos()
	_plan_air()
	_plan_gas()


## Admission : celle d'origine, ou des conduits refaits jusqu'à un plénum (tube le long du moteur, papillon devant).
func _plan_intake() -> void:
	var o := opt("admission")
	mouths.clear()
	intake = {"kind": o if o != "" else "origine"}
	if intake["kind"] == "origine":
		for key: String in ["papillon", "papillon2"]:
			if plan.has(key):
				var t: Array = plan[key]
				var d := at3(t, 3)
				var k := float(t[6]) / 0.0325
				if carb:
					mouths.append([at3(t) + d * 0.0905, d, 0.040])
				else:
					mouths.append([at3(t) + d * (0.0 if diesel else 0.0575 * k), d, float(t[6]) + (0.003 if diesel else 0.009 * k)])
	else:
		var rows := anchors("admission")
		var p := at3(rows[0], 2)
		var w := signf(float(rows[0][5]))
		var kind := str(intake["kind"])
		var big := kind == "plenum"
		var c := Vector3.ZERO
		var r := 0.058 if big else (0.048 if kind == "papillons" else 0.042)
		match shape:
			"L":
				if same:
					c = Vector3(p.x + w * (0.100 if big else 0.090), p.y + (0.150 if big else 0.125), 0)
					r *= 0.92
				else:
					c = Vector3(p.x + w * (0.180 if big else (0.195 if kind == "papillons" else 0.150)), p.y + (0.085 if big else 0.040), 0)
			"R":
				c = Vector3(p.x + w * 0.120, p.y + (0.200 if big else 0.160), 0)
			_:
				c = Vector3(0, float(plan["plenum"][1]) + (0.030 if big else 0.015) + (0.06 if kind == "papillons" and shape == "V" else 0.0), 0)
				r *= 1.12
		var lo := 9.0
		var hi := -9.0
		for q: Array in rows:
			lo = minf(lo, float(q[4]))
			hi = maxf(hi, float(q[4]))
		intake.merge({"c": c, "r": r, "z0": lo - 0.035, "z1": hi + 0.040, "k": 1.22 if big else 1.0})
		if kind != "papillons" or blown:
			mouths.append([Vector3(c.x, c.y, float(intake["z1"]) + (0.0 if diesel else 0.0575 * float(intake["k"]))), Vector3.BACK, 0.0355 if diesel else 0.0415 * float(intake["k"])])
	if carb and blown:                               # le carburateur est soufflé par une cloche
		for i in mouths.size():
			mouths[i] = [mouths[i][0] + Vector3(0, 0.030, 0.062), Vector3.BACK, 0.031]


## Un turbo : at sa bride, s sa taille (1 pour 58 mm), m de quel côté tombe l'arbre, up 1 s'il est au-dessus de sa bride, way le sens du compresseur,
## clock l'orientation de la sortie d'air (0 : vers le haut, dans le sens inverse des aiguilles d'une montre vu de l'avant).
func _turbo(at: Vector3, s: float, m: float, up: float, way: float, clock: float) -> Dictionary:
	var shaft := at + Vector3(SHAFT.x * m, SHAFT.y * up, 0.0) * s
	var cold := Basis(Vector3.BACK, clock) * Basis.from_scale(Vector3(m, 1.0, way) * s)
	return {"s": s, "at": at, "up": up, "way": way, "shaft": shaft, "hot": Basis.from_scale(Vector3(m, up, way) * s), "core": Basis.from_scale(Vector3(m, 1.0, way) * s), "cold": cold,
		"out": shaft + cold * Vector3(-0.0589, 0.1215, 0.104), "out_way": (cold * Vector3.UP).normalized(), "in": shaft + Vector3(0, 0, 0.1660 * s * way), "in_way": Vector3(0, 0, way),
		"gas": shaft - Vector3(0, 0, 0.0610 * s * way), "gas_way": Vector3(0, 0, -way)}


func _front_turbo(side: float, s: float) -> Dictionary:
	return _turbo(Vector3(side * (0.335 + 0.05 * s), -0.05, zf + (0.10 if shape == "H" else 0.055)), s, -side, 1.0, 1.0, 0.0)


func _plan_turbos() -> void:
	turbos.clear()
	intake["compose"] = false
	if not blown and not (spec.has("air") and not Build.has(build, "ligne")):
		return
	var o := opt("turbo") if blown else "origine"
	var sizes: Array[float] = []
	if o == "origine":
		var t: Dictionary = Build.stock(code)["turbo"]
		var n := int(t.get("count", 1))
		for i in n:
			sizes.append(clampf(sqrt(float(t["top"]) / n / 0.41), 0.58, 1.1))
	else:
		var s := float(o.substr(1, 2)) / 58.0
		sizes.append(s)
		if o.ends_with("x2"):
			sizes.append(s)
		elif o.ends_with("+"):
			sizes.push_front(float(Parts.little(o.substr(0, 3)).substr(1, 2)) / 58.0)
			intake["compose"] = true
	var compound: bool = intake["compose"]
	if shape in ["L", "R"]:
		var up := -1.0 if same else 1.0
		var foot := logs[0] + Vector3(-0.062, 0.052 * up, 0)
		if sizes.size() == 1 or compound:
			turbos.append(_turbo(foot, sizes[0], 1.0, up, 1.0, 0.0 if compound else PI * 0.5))
			if compound:
				turbos.append(_front_turbo(-1.0, sizes[1]))
		else:
			for w: float in [1.0, -1.0]:            # turbines face à face, compresseurs vers l'extérieur
				turbos.append(_turbo(foot + Vector3(0, 0, w * (0.062 * sizes[0] + 0.072)), sizes[0], 1.0, up, w, PI * 0.5))
	elif sizes.size() == 2 and not compound and shape == "V":
		for i in 2:
			turbos.append(_turbo(logs[i] + Vector3(sides[i] * 0.062, -0.052, 0), sizes[i], -sides[i], -1.0, 1.0, -sides[i] * PI * 0.5))
	else:
		turbos.append(_front_turbo(-1.0, sizes[0]))
		if sizes.size() == 2:
			turbos.append(_front_turbo(1.0, sizes[1]))


func _cooler() -> Dictionary:
	match opt("echangeur"):
		"origine":
			return {"mesh": "echangeur", "c": COOLER, "x": 0.158, "y": 0.030, "r": 0.0275, "top": 0.077}
		"frontal":
			return {"mesh": "echangeur_frontal", "c": COOLER, "x": 0.336, "y": 0.050, "r": 0.0325, "top": 0.102}
		"eau":
			return {"mesh": "echangeur_eau", "c": Vector3(0, maxf(top + 0.075, _mouth_y() + 0.05), front + 0.095), "x": 0.160, "y": 0.0, "r": 0.0335, "top": 0.068}
	return {}


func _mouth_y() -> float:
	return (mouths[0][0] as Vector3).y if not mouths.is_empty() else top


## Le chemin de l'air comprimé : du compresseur à l'échangeur, puis au papillon.
func _plan_air() -> void:
	air.clear()
	if not blown:
		return
	var ic := _cooler()
	var twin: bool = turbos.size() == 2 and not intake["compose"]
	var over := maxf(0.46, _mouth_y() + 0.02)
	var last: Array[Dictionary] = [turbos[0]]
	if twin:
		last.append(turbos[1])
	var middle_out: bool = twin and shape in ["V", "H"]     # un tuyau par côté, sortie au milieu
	var starts: Array = []
	for t in last:
		var o: Vector3 = t["out"]
		var side := signf(o.x)
		var r: float = 0.0252 * float(t["s"])
		var lane := side * maxf(0.42, absf(o.x) + 0.055)
		var first := Vector3(lane, o.y, o.z)
		if absf((t["out_way"] as Vector3).y) > 0.7:
			lane = side * maxf(0.42, absf(o.x)) if not (intake["compose"] and shape != "L") else side * (absf((t["in"] as Vector3).x) + 0.10)
			first = Vector3(o.x, o.y + 0.075 + (0.05 if intake["compose"] else 0.0), o.z)
		starts.append([o, first, lane, r, side])
	if twin and shape in ["L", "R"]:                   # le tuyau arrière passe devant le turbo avant et le ramasse
		var a: Array = starts[0]
		var b: Array = starts[1]
		air.append({"line": Pipes.bends([a[0], Vector3(a[2], a[0].y, a[0].z), Vector3(a[2], a[0].y, float(a[0].z) + 0.10)], 0.045), "r0": a[3], "r1": a[3], "cold": false, "stub": true})
		starts = [b]
	if not ic.is_empty():
		var c: Vector3 = ic["c"]
		for s: Array in starts:
			var o: Vector3 = s[0]
			var first: Vector3 = s[1]
			var lane: float = s[2]
			var side: float = s[4]
			var e := c + Vector3(side * float(ic["x"]), ic["y"], 0)
			var points: Array = [o, first]
			if absf(first.x - lane) > 0.03:
				points.append(Vector3(lane, first.y, first.z + 0.12))
			if e.z - 0.14 > first.z + 0.14:
				points.append(Vector3(lane, first.y, e.z - 0.14))
			points += [Vector3(lane if absf(lane) > absf(e.x) + 0.07 else side * (absf(e.x) + 0.085), e.y, e.z), e]
			air.append({"line": Pipes.bends(points, 0.055), "r0": s[3], "r1": ic["r"], "cold": false})
		var x := 0.0
		for i in mouths.size():
			var m: Vector3 = mouths[i][0]
			var into: Vector3 = mouths[i][1]
			var line: Array = []
			if middle_out:
				var n := c + Vector3((0.045 if m.x > 0.01 else (-0.045 if m.x < -0.01 else 0.0)), ic["top"], 0)
				var high := maxf(over, n.y + 0.055)
				line = [n, Vector3(n.x, high, n.z), Vector3(m.x, high, m.z + 0.15), m + into * 0.085, m]
			elif i == 0:
				var e := c + Vector3(ic["x"], ic["y"], 0)
				if str(ic["mesh"]) == "echangeur_eau":
					line = [e, e + Vector3(0.080, 0, 0), m + into * 0.090 + Vector3(0, 0, 0.0), m]
					if m.x < 0.10:
						line.insert(2, Vector3(e.x + 0.080, m.y, m.z + 0.10))
				else:
					x = e.x + 0.09
					line = [e, Vector3(x, e.y, e.z), Vector3(x, over, e.z - 0.05), Vector3(m.x, over, m.z + 0.16), m + into * 0.085, m]
			else:
				var m0: Vector3 = mouths[0][0]
				line = [Vector3(m0.x + 0.02, over if str(ic["mesh"]) != "echangeur_eau" else m0.y, m0.z + 0.15), Vector3(m.x, over if str(ic["mesh"]) != "echangeur_eau" else m.y, m.z + 0.15), m + into * 0.085, m]
			air.append({"line": Pipes.bends(line, 0.055), "r0": ic["r"], "r1": float(mouths[i][2]) - 0.002, "cold": true})
	else:
		var high := maxf(top + 0.065, _mouth_y() + 0.035)
		for i in maxi(starts.size(), mouths.size()):
			var s: Array = starts[mini(i, starts.size() - 1)]
			if mouths.is_empty():
				break
			var mouth: Array = mouths[mini(i, mouths.size() - 1)]
			if starts.size() == 2 and mouths.size() == 2:
				mouth = mouths[0] if signf(float(mouths[0][0].x)) == float(s[4]) else mouths[1]
			var m: Vector3 = mouth[0]
			var o: Vector3 = s[0]
			var first: Vector3 = s[1]
			var lane: float = s[2]
			var across := maxf(front + 0.07, m.z + 0.14)
			var line: Array = [o, first, Vector3(lane, high, maxf(first.z + 0.06, across - 0.10)), Vector3(m.x, high, across), m + (mouth[1] as Vector3) * 0.085, m]
			air.append({"line": Pipes.bends(line, 0.055), "r0": s[3], "r1": float(mouth[2]) - 0.002, "cold": true})


## Les lignes d'échappement : du dernier turbo, ou de la sortie de chaque collecteur, jusqu'au silencieux.
func _plan_gas() -> void:
	gas.clear()
	var ends: Array = []                               # [point, direction, côté]
	if blown:
		if turbos.size() == 2 and not intake["compose"] and shape in ["L", "R"]:
			var mid: Vector3 = (turbos[0]["shaft"] + turbos[1]["shaft"]) * 0.5
			ends.append([mid, Vector3.DOWN, -1.0])
		else:
			for t: Dictionary in ([turbos[-1]] if intake["compose"] else turbos):
				ends.append([t["gas"], t["gas_way"], signf((t["shaft"] as Vector3).x)])
	else:
		for i in logs.size():
			ends.append(_header_end(i) + [sides[i]])
	for e: Array in ends:
		var p: Vector3 = e[0]
		var d: Vector3 = e[1]
		var side: float = e[2]
		var line: Array = [p, p + d * (0.085 if d.z < -0.5 else 0.075)]
		if d.y < -0.5 and blown:                       # descente commune à deux turbines
			line = [p, Vector3(p.x, minf(p.y - 0.15, 0.10), p.z)]
		var from: Vector3 = line[-1]
		line.append(Vector3(side * LANE, LOW, minf(from.z - 0.16, zr + 0.10)))
		line.append(Vector3(side * LANE, LOW, zr - 0.30))
		gas.append({"line": Pipes.bends(line, 0.075), "side": side, "from": p})


## Sortie du collecteur sans turbo : [point, direction].
func _header_end(i: int) -> Array:
	var o := opt("collecteur")
	if o in ["", "origine"]:
		return [_elbow(i) + Vector3(sides[i] * 0.040, -0.0745, 0), Vector3.DOWN]
	var c := _merge(i)
	return [c[0] + c[1] * 0.075, c[1]]


func _elbow(i: int) -> Vector3:
	return logs[i] + Vector3(0, 0, -0.050 if shape == "L" else 0.0)


## Où se rejoignent les tubes d'un collecteur soudé sans turbo : [point, direction].
func _merge(i: int) -> Array:
	var side := sides[i]
	var p := logs[i]
	match shape:
		"L", "R":
			return [Vector3(p.x - 0.085, minf(p.y - 0.225, 0.03), p.z - 0.075), Vector3(-0.35, -1.0, -0.75).normalized()]
		"H":
			return [Vector3(p.x + side * 0.015, p.y - 0.085, p.z - 0.080), Vector3(side * 0.45, -0.12, -1.0).normalized()]
	return [Vector3(p.x + side * 0.055, p.y - 0.165, p.z - 0.120), Vector3(side * 0.35, -0.45, -1.0).normalized()]


# --- admission ---------------------------------------------------------------------------------------------------------------------

func _put_admission() -> void:
	var kind := str(intake["kind"])
	if kind == "origine":
		put("admission", "admission")
		if not diesel and not carb:
			for key: String in ["papillon", "papillon2"]:
				if plan.has(key):
					_throttle(at3(plan[key]), at3(plan[key], 3), float(plan[key][6]) / 0.0325)
		return
	for i in _up.size():
		put("admission", "bride_admission_%d" % i, Transform3D.IDENTITY, i)
	var p := Pipes.new()
	var c: Vector3 = intake["c"]
	var r: float = intake["r"]
	for q: Array in anchors("admission"):
		var a := at3(q, 2)
		var d := Vector3(q[5], q[6], 0.0).normalized()
		var bore: float = maxf(float(q[8]), float(q[7])) * 1.01
		if kind == "papillons":
			var way := _stack_way(d, a)
			var k := clampf(bore / 0.0232, 0.85, 1.20)
			var foot := a + d * 0.012
			if way.dot(d) < 0.98:                      # un coude, puis le papillon dans la bonne direction
				var line := Pipes.bends([a + d * 0.010, a + d * 0.030, a + d * 0.030 + way * 0.030], 0.030)
				p.tube(line, bore, "alu_fin", 20)
				foot = line[-1]
			fit("admission", "papillon_simple", Transform3D(facing(foot, way).basis.scaled_local(Vector3.ONE * k), foot))
			var end := foot + way * 0.0495 * k
			if blown:
				p.tube(Pipes.bends([end - way * 0.002, end + way * 0.030, Vector3(c.x, c.y, a.z)], 0.035), bore * 1.02, "alu_fin", 20)
				p.clamp_(end + way * 0.006, way, bore * 1.02)
			else:
				fit("admission", "cornet", Transform3D(facing(end, way).basis.scaled_local(Vector3.ONE * k), end))
			continue
		var into := Vector3(c.x + (signf(a.x) * r * 0.30 if shape in ["V", "H"] else 0.0), c.y, a.z)
		var points: Array = [a + d * 0.010, a + d * 0.048, into]
		if shape == "H":
			points = [a + d * 0.010, Vector3(a.x, c.y, a.z), into]
		p.tube(Pipes.bends(points, 0.060), [bore, bore * 0.98, bore * 0.96, bore * 1.08], "alu_fin", 22)
		p.bead(a + d * 0.0125, d, bore * 1.0, 0.0, "usine")
	if kind != "papillons" or blown:                   # plénum : tube aux bouts bombés, papillon devant
		var z0: float = intake["z0"]
		var z1: float = intake["z1"]
		var line := PackedVector3Array()
		var radii: Array = []
		for t: Array in [[0.0, 0.55], [0.010, 0.86], [0.026, 1.0], [0.5, 1.0], [0.974, 1.0], [0.990, 0.93], [1.0, 0.80]]:
			line.append(Vector3(c.x, c.y, lerpf(z0, z1, t[0])))
			radii.append(r * float(t[1]))
		_lathe_line(p, line, radii, "alu_fin")
		p.bead(Vector3(c.x, c.y, lerpf(z0, z1, 0.035)), Vector3.BACK, r, 0.0, "usine")
		p.bead(Vector3(c.x, c.y, lerpf(z0, z1, 0.965)), Vector3.BACK, r, 0.0, "usine")
		var k: float = intake["k"]
		var face := Vector3(c.x, c.y, z1)
		p.flange(face - Vector3(0, 0, 0.003), Vector3.BACK, Vector3.RIGHT, Vector2(0.045, 0.045) * k, 0.008, 0.0, "alu_fin", 0.0, [])
		if diesel:
			p.tube(PackedVector3Array([face, face + Vector3(0, 0, 0.03)]), 0.0355, "alu_fin", 22)
			mouths[0][0] = face + Vector3(0, 0, 0.012)
		else:
			_throttle(face + Vector3(0, 0, 0.005), Vector3.BACK, k)
	elif shape == "L":                                 # tringlerie commune aux papillons
		var rows := anchors("admission")
		var way := _stack_way(Vector3(rows[0][5], rows[0][6], 0).normalized(), at3(rows[0], 2))
		var off := way * 0.040 + Vector3(way.y, -way.x, 0) * -0.030
		p.tube(PackedVector3Array([at3(rows[0], 2) + off + Vector3(0, 0, 0.03), at3(rows[-1], 2) + off - Vector3(0, 0, 0.03)]), 0.0032, "zinc", 8)
	lay("admission", p, "conduits")


## Sens des conduits quand chaque cylindre a son papillon : vers le haut, sans se croiser entre rangées.
func _stack_way(d: Vector3, _a: Vector3) -> Vector3:
	match shape:
		"L":
			return Vector3(signf(d.x) * 0.55, 0.835, 0) if same else Vector3(signf(d.x) * 0.94, 0.34, 0)
		"V":
			return Vector3(d.x * 0.42, 1.0, 0).normalized()
		"R":
			return Vector3(signf(d.x) * 0.75, 0.66, 0)
	return d


## Tube à rayon variable dont les bouts sont fermés, au profil exact (sans étaler les rayons sur la longueur).
static func _lathe_line(p: Pipes, line: PackedVector3Array, radii: Array, mat: String, heat := 0.0) -> void:
	var way := (line[-1] - line[0]).normalized()
	var profile: Array = [[0.0, 0.0]]
	for i in line.size():
		profile.append([radii[i], (line[i] - line[0]).dot(way)])
	profile.append([0.0, profile[-1][1]])
	p.turned(line[0], way, profile, mat, 36, heat)


func _throttle(p: Vector3, d: Vector3, k: float) -> void:
	var t := facing(p, d)
	fit("admission", "papillon", Transform3D(t.basis.scaled_local(Vector3.ONE * k), p))
	var disc := fit("admission", "papillon_volet", Transform3D(t.basis.scaled_local(Vector3.ONE * k), p + d * 0.028 * k))
	disc.set_meta("volet", disc.basis)


func _put_filtre() -> void:
	var o := opt("filtre")
	var p := Pipes.new()
	if blown:
		for t: Dictionary in ([turbos[-1]] if intake["compose"] else turbos):
			_filter(p, t["in"], t["in_way"], 0.0425 * float(t["s"]), o, signf((t["shaft"] as Vector3).x), true)
	elif carb:
		_pancake(p, o)
	elif str(intake["kind"]) == "papillons":
		_stack_filters(p, o)
	else:
		for m: Array in mouths:
			var x: float = (m[0] as Vector3).x
			_filter(p, m[0], m[1], m[2], o, signf(x) if absf(x) > 0.02 or mouths.size() > 1 else 1.0, false)
	lay("filtre", p, "conduit d'air")


## Un filtre au bout d'une entrée d'air de rayon r : boîte d'origine, cône en coton, ou cornet nu.
func _filter(p: Pipes, m: Vector3, way: Vector3, r: float, o: String, side: float, turbo: bool) -> void:
	match o:
		"sport":
			var k := r / 0.0375
			fit("filtre", "cone", Transform3D(facing(m, way).basis.scaled_local(Vector3.ONE * k), m - way * 0.014))
		"cornets":
			var k := r / 0.0275
			fit("filtre", "cornet", Transform3D(facing(m, way).basis.scaled_local(Vector3.ONE * k), m - way * 0.004))
		_:
			var box := Vector3(side * 0.46, clampf(m.y, 0.26, 0.42), maxf(0.42, m.z + 0.08))
			if turbo:
				box = m + way * 0.11 + Vector3(side * (0.075 if shape == "L" else 0.13), -0.01, 0)
			var line := Pipes.bends([m - way * 0.010, m + way * 0.055, box - way * 0.055, box + way * 0.012], 0.050)
			p.duct(line, minf(r * 1.02, 0.040), "plastique", "durite", 20)
			fit("filtre", "boite_air", facing(box, way))
			if not turbo:                              # posée sur deux pieds
				for z: float in [0.09, 0.21]:
					var at := box + Vector3(0, -0.128, z)
					p.tube(PackedVector3Array([at, Vector3(at.x, FLOOR + 0.42, at.z)]), 0.0065, "acier_noir", 10)


## Filtre rond posé sur le carburateur.
func _pancake(p: Pipes, o: String) -> void:
	var m: Vector3 = mouths[0][0]
	match o:
		"cornets":
			for z: float in [-0.022, 0.022]:
				fit("filtre", "cornet", Transform3D(upright(m, Vector3.UP).basis * Basis(Vector3.RIGHT, -PI * 0.5) * Basis.from_scale(Vector3(0.74, 0.74, 0.70)), m + Vector3(0, -0.002, z)))
		"sport":
			p.turned(m, Vector3.UP, [[0.050, -0.002], [0.098, 0.000], [0.099, 0.006], [0.094, 0.008]], "poli", 40)
			p.turned(m, Vector3.UP, [[0.093, 0.007], [0.091, 0.020], [0.093, 0.042]], "coton", 40)
			p.turned(m, Vector3.UP, [[0.094, 0.041], [0.099, 0.043], [0.098, 0.050], [0.060, 0.054], [0.0, 0.054]], "poli", 40)
			p.bolt(m + Vector3(0, 0.054, 0), Vector3.UP, 0.007, "zinc_jaune")
		_:
			p.turned(m, Vector3.UP, [[0.050, -0.002], [0.104, 0.001], [0.110, 0.006], [0.110, 0.044], [0.113, 0.046], [0.113, 0.050], [0.105, 0.056], [0.060, 0.062], [0.0, 0.062]], "tole_noire" if false else "acier_noir", 44)
			var line := Pipes.bends([m + Vector3(0, 0.024, 0.085), m + Vector3(0, 0.024, 0.165), m + Vector3(0.06, 0.018, 0.215)], 0.05)
			p.tube(line, 0.026, "acier_noir", 18)
			p.bolt(m + Vector3(0, 0.062, 0), Vector3.UP, 0.007, "zinc")


## Un papillon par cylindre, sans turbo : cornets nus, petits filtres, ou longue boîte.
func _stack_filters(p: Pipes, o: String) -> void:
	if o == "cornets":
		return                                         # les cornets sont déjà là : rien devant
	var line := PackedVector3Array()
	var mean := Vector3.ZERO
	for q: Array in anchors("admission"):
		var a := at3(q, 2)
		var d := Vector3(q[5], q[6], 0.0).normalized()
		var way := _stack_way(d, a)
		var k := clampf(maxf(float(q[8]), float(q[7])) / 0.0232, 0.85, 1.20)
		var end := a + d * (0.012 if way.dot(d) > 0.98 else 0.030) + way * ((0.0 if way.dot(d) > 0.98 else 0.030) + (0.0495 + 0.072) * k)
		if o == "sport":
			p.turned(end - way * 0.010, way, [[0.030 * k, 0.0], [0.044 * k, 0.002], [0.044 * k, 0.012]], "durite", 28)
			p.turned(end, way, [[0.043 * k, 0.001], [0.041 * k, 0.030], [0.036 * k, 0.050]], "coton", 28)
			p.turned(end, way, [[0.037 * k, 0.049], [0.037 * k, 0.054], [0.0, 0.056]], "poli", 28)
		line.append(end)
		mean += end
	if o == "sport":
		return
	mean /= line.size()
	var lo := 9.0
	var hi := -9.0
	for q in line:
		lo = minf(lo, q.z)
		hi = maxf(hi, q.z)
	var high := mean + Vector3(0, 0.028, 0)
	var wide := 0.0
	for q in line:
		wide = maxf(wide, absf(q.x - mean.x))
	p.box(Vector3(high.x, high.y, (lo + hi) * 0.5), Basis.IDENTITY, Vector3(wide * 2.0 + 0.120, 0.090, hi - lo + 0.110), "plastique")
	_filter(p, Vector3(high.x, high.y, hi + 0.050), Vector3.BACK, 0.036, "origine", 1.0, false)


# --- turbos et air comprimé --------------------------------------------------------------------------------------------------------

func _put_turbo() -> void:
	var p := Pipes.new()
	var stock := opt("turbo") == "origine"
	for t in turbos:
		var s: float = t["s"]
		var shaft: Vector3 = t["shaft"]
		fit("turbo", "turbo_chaud", Transform3D(t["hot"], t["at"]))
		fit("turbo", "turbo_corps", Transform3D(t["core"], shaft - (t["core"] as Basis) * SHAFT))
		var cold := fit("turbo", "turbo_froid", Transform3D(t["cold"], shaft))
		if not stock:
			dress(cold, {"alu": "alu_fin", "alu_fin": "poli"})
		var wheel := fit("turbo", "turbo_roue", Transform3D(t["core"], shaft))
		drive(wheel, Move.WHEEL, 1.0)
		# huile : arrivée tressée par le dessus, retour par gravité vers le carter
		var way: float = t["way"]
		var mid := shaft + Vector3(0, 0, 0.052 * s * way)
		var side := signf(shaft.x)
		var near := side * (0.075 if shape in ["L", "R"] else 0.095)
		var home := Vector3(near, clampf(shaft.y - 0.14, 0.02, 0.17), clampf(mid.z - 0.05 * way, zr + 0.03, zf - 0.03))
		p.hose(Pipes.curve(mid + Vector3(0, 0.048 * s, 0), Vector3.UP, home, Vector3(side, 0.35, 0), 0.55, 18), 0.0045, "tresse", false, 10)
		p.bolt(mid + Vector3(0, 0.046 * s, 0), Vector3.UP, 0.006, "zinc_jaune")
		p.turned(home - Vector3(side * 0.004, 0, 0), Vector3(side, 0.35, 0), [[0.0085, 0.0], [0.0085, 0.010], [0.0055, 0.011]], "anodise", 6)
		var drop := Vector3(side * 0.112, float(plan["cotes"]["sk"]) - 0.035, clampf(mid.z, zr + 0.06, zf - 0.06))
		if mid.y - 0.05 * s > drop.y + 0.03:
			p.hose(Pipes.curve(mid - Vector3(0, 0.050 * s, 0), Vector3.DOWN, drop, Vector3(side, 0.2, 0), 0.45, 16), 0.0095, "durite", true, 12)
		var ring := shaft + Vector3(0, 0, 0.0795 * s * way)
		p.turned(ring, Vector3(0, 0, way), [[0.0665 * s, -0.004], [0.0690 * s, -0.003], [0.0690 * s, 0.003], [0.0665 * s, 0.004]], "zinc", 36)
	if intake["compose"]:
		_compound(p)
	elif turbos.size() == 2 and shape in ["L", "R"]:   # les deux turbines soufflent dans la même descente
		var a: Vector3 = turbos[0]["gas"]
		var b: Vector3 = turbos[1]["gas"]
		p.tube(PackedVector3Array([a, b]), 0.0300 * float(turbos[0]["s"]), "inox", 24, [0.8, 0.8])
	if opt("echangeur") == "":
		_draw_air(p)
	lay("turbo", p, "tuyaux du turbo")


## Montage composé : les gaz du petit entraînent le gros, l'air du gros gave le petit.
func _compound(p: Pipes) -> void:
	var a := turbos[0]
	var b := turbos[1]
	var g: Vector3 = a["gas"]
	var foot: Vector3 = b["at"]
	var r := 0.029 * float(a["s"])
	var points: Array = [g, g + Vector3(0, 0, -0.085)]
	if signf(foot.x) == signf(g.x):
		points += [Vector3(foot.x, 0.02, g.z - 0.095), Vector3(foot.x, foot.y - 0.115, foot.z - 0.14), Vector3(foot.x, foot.y - 0.115, foot.z), foot]
	else:
		points += [Vector3(g.x, foot.y - 0.175, g.z - 0.085), Vector3(g.x, foot.y - 0.175, foot.z + 0.070), Vector3(foot.x, foot.y - 0.175, foot.z + 0.070), Vector3(foot.x, foot.y - 0.10, foot.z), foot]
	p.tube(Pipes.bends(points, 0.055), [r, r * 1.05, r * 1.15], "inox", 22, [0.9, 0.7])
	_foot(p, b, 0.7)
	var o: Vector3 = b["out"]
	var i: Vector3 = a["in"]
	var over := i.y if signf(o.x) == signf(i.x) else 0.52
	var line: Array = [o, Vector3(o.x, maxf(over, o.y + 0.06), o.z), Vector3(i.x, over, o.z + (0.0 if over == i.y else 0.10))]
	if over != i.y:
		line.append(i + Vector3(0, 0, 0.13))
	line.append(i)
	p.duct(Pipes.bends(line, 0.055), maxf(0.0252 * float(b["s"]), 0.03), "alu_fin", "silicone_bleue")


## Bride sous un turbo.
func _foot(p: Pipes, t: Dictionary, heat: float) -> void:
	var s: float = t["s"]
	var up: float = t["up"]
	var bolts: Array = []
	for x: float in [-0.041, 0.041]:
		for z: float in [-0.032, 0.032]:
			bolts.append(Vector2(x, z) * s)
	p.flange((t["at"] as Vector3) - Vector3(0, 0.0005 * up, 0), Vector3(0, -up, 0), Vector3.RIGHT, Vector2(0.050, 0.042) * s, 0.011, 0.0, "inox", heat, bolts)


func _put_echangeur() -> void:
	var ic := _cooler()
	var c: Vector3 = ic["c"]
	var p := Pipes.new()
	fit("echangeur", ic["mesh"], spot(c))
	_draw_air(p)
	if turbos.size() == 2 and not intake["compose"] and shape in ["V", "H"]:
		for a in air:                                  # sorties soudées sur le dessus
			if a["cold"]:
				p.bead((a["line"] as PackedVector3Array)[0] + Vector3(0, 0.002, 0), Vector3.UP, float(ic["r"]) * 1.02, 0.0, "usine")
	if str(ic["mesh"]) == "echangeur_eau":             # l'eau vient d'un bac à glace, poussée par une petite pompe
		var tank := Vector3(-0.46, FLOOR + 0.02, 0.42)
		p.box(tank + Vector3(0, 0.11, 0), Basis.IDENTITY, Vector3(0.22, 0.20, 0.30), "alu_fin")
		p.box(tank + Vector3(0, 0.216, 0), Basis.IDENTITY, Vector3(0.232, 0.014, 0.312), "acier_noir")
		p.turned(tank + Vector3(0, 0.223, 0.07), Vector3.UP, [[0.034, 0.0], [0.034, 0.014], [0.030, 0.018], [0.0, 0.018]], "anodise", 28)
		for w: float in [-1.0, 1.0]:
			var a := c + Vector3(w * 0.055, 0.086, 0)
			p.hose(Pipes.smooth([a, a + Vector3(-0.02, 0.05, 0.02), Vector3(-0.36 - 0.03 * w, c.y - 0.02, c.z + 0.05), Vector3(-0.47 - 0.03 * w, 0.0, 0.50), tank + Vector3(-0.03 * w, 0.225, -0.05 * w)], 8), 0.0125, "silicone_bleue", true, 14)
			p.tube(PackedVector3Array([c + Vector3(w * 0.12, -0.066, 0.02), Vector3(w * 0.12, RADIATOR.y + 0.19, RADIATOR.z - 0.05)]), 0.0065, "acier_noir", 10)
	else:
		for w: float in [-1.0, 1.0]:
			var x := minf(float(ic["x"]) - 0.05, 0.29) * w
			p.tube(Pipes.bends([c + Vector3(x, -0.07, 0), c + Vector3(x, -0.13, 0), Vector3(w * 0.30, -0.035, RADIATOR.z + 0.012)], 0.02), 0.0070, "acier_noir", 10)
	lay("echangeur", p, "tuyaux d'air")


func _draw_air(p: Pipes) -> void:
	var fine := opt("turbo") != "origine" or opt("echangeur") in ["frontal", "eau"]
	for a in air:
		_pipe(p, a["line"], a["r0"], a["r1"], "alu_fin" if fine else "acier_noir", "silicone_bleue" if fine else "durite", [true, not a.has("stub")])


## Tuyau d'air : tube cintré, un manchon souple et deux colliers à chaque bout.
func _pipe(p: Pipes, line: PackedVector3Array, r0: float, r1: float, mat: String, sleeve: String, ends := [true, true]) -> void:
	var l := Pipes.length(line)
	var s := clampf(l * 0.14, 0.034, 0.058)
	p.tube(line, [r0 * 0.99, lerpf(r0, r1, 0.3), lerpf(r0, r1, 0.7), r1 * 0.99], mat, 22)
	for i in 2:
		if not ends[i]:
			continue
		var r := (r0 if i == 0 else r1) * 1.0
		var piece := Pipes.cut(line, 0.0, s) if i == 0 else Pipes.cut(line, l - s, l)
		p.tube(piece, r + 0.0042, sleeve, 22)
		for far: float in [0.010, s - 0.010]:
			var q := Pipes.along(piece, far)
			p.clamp_(q[0], q[1], r + 0.0042)


## Soupapes : l'une limite la pression (échappement), l'autre relâche l'air quand on lève le pied.
func _put_decharge() -> void:
	var o := opt("decharge")
	var p := Pipes.new()
	for t in turbos:
		var s: float = t["s"]
		if o != "externe":                             # capsule et tringle, sur le carter de compresseur
			var side := signf((t["shaft"] as Vector3).x)
			var at: Vector3 = t["shaft"] + Vector3(-side * 0.050, -0.062, 0.088 * float(t["way"])) * s
			fit("decharge", "poumon", Transform3D(Basis.from_scale(Vector3(1.0, -1.0, float(t["way"])) * clampf(s, 0.75, 1.1)), at))
	if o == "externe":
		for i in (2 if turbos.size() == 2 and not intake["compose"] else 1):
			_wastegate(p, turbos[i])
	if not diesel and not air.is_empty():
		var best := air[-1]
		var line: PackedVector3Array = best["line"]
		var l := Pipes.length(line)
		var q := Pipes.along(line, l - minf(0.20, l * 0.35))
		var way: Vector3 = q[1]
		var up := (Vector3.UP - way * way.y)
		up = up.normalized() if up.length() > 0.3 else Vector3(signf((q[0] as Vector3).x + 0.01), 0, 0)
		var r := lerpf(best["r0"], best["r1"], 0.7)
		var at: Vector3 = q[0] + up * (r + 0.016)
		if o != "sans":
			p.tube(PackedVector3Array([q[0], at]), 0.0190 if o == "origine" else 0.0215, "alu_fin", 20)
			fit("decharge", "decharge_origine" if o == "origine" else "decharge", upright(at, up, way))
	lay("decharge", p, "raccords")


## Grosse soupape de décharge, sur un piquage du collecteur, qui crache à l'air libre.
func _wastegate(p: Pipes, t: Dictionary) -> void:
	var s: float = t["s"]
	var up: float = t["up"]
	var side := signf((t["shaft"] as Vector3).x)
	var from: Vector3 = (t["at"] as Vector3) + Vector3(0, -0.020 * up, 0)
	var w: float = t["way"]
	var way := Vector3(side * 0.55, 0.15 if up > 0.0 else -0.5, w * 0.85).normalized()
	var foot := from + way * (0.050 + 0.050 * s)
	p.tube(PackedVector3Array([from, foot]), 0.0195, "inox", 18, [0.9, 0.7])
	p.bead(foot - way * 0.004, way, 0.0195, 0.7)
	var seat := upright(foot, way, Vector3(side, 0, 0))
	seat.basis = seat.basis * Basis(Vector3.UP, -PI * 0.5)
	fit("decharge", "soupape", seat)
	var mouth := seat * Vector3(0.0425, 0.019, 0)
	var out := (seat.basis * Vector3.RIGHT).normalized()
	p.tube(Pipes.bends([mouth, mouth + out * 0.045, mouth + out * 0.045 + Vector3(side * 0.03, 0.03, -0.10)], 0.035), 0.0175, "inox", 18, [0.7, 0.5], true)


# --- échappement -------------------------------------------------------------------------------------------------------------------

func _put_collecteur() -> void:
	var o := opt("collecteur")
	var p := Pipes.new()
	var crossed: bool = not turbos.is_empty() and shape in ["V", "H"] and not (turbos.size() == 2 and shape == "V" and not intake["compose"])
	for i in logs.size():
		put("collecteur", ("collecteur_%d" if o == "origine" else "bride_echappement_%d") % i, Transform3D.IDENTITY, i)
	if o == "origine":
		if turbos.is_empty():
			for i in logs.size():
				fit("collecteur", "coude", Transform3D(Basis.from_scale(Vector3(-sides[i], 1, 1)), _elbow(i)), i)
		elif not crossed:
			for i in turbos.size():
				if intake["compose"] and i == 1:
					break
				var t := turbos[i]
				var bank := i if shape == "V" else 0
				var side := sides[bank]
				var at: Vector3 = t["at"] - Vector3(side * 0.062, 0.052 * float(t["up"]), 0)
				fit("collecteur", "coude_turbo", Transform3D(Basis.from_scale(Vector3(-side, t["up"], 1)), at), bank)
				var reach := float(plan["tube"]["long"]) * 0.5 - 0.02
				if absf(at.z - logs[bank].z) > reach:  # plus loin que le tube d'origine : on le rallonge
					p.tube(PackedVector3Array([logs[bank] + Vector3(0, 0, signf(at.z - logs[bank].z) * reach), at]), float(plan["tube"]["r"]), "fonte_chaude", 20, [0.9, 0.9])
	else:
		_welded(p, o, crossed)
	if crossed:
		_crossover(p, o)
	lay("collecteur", p, "tubes")


## Collecteur soudé : un tube par cylindre jusqu'à la bride du turbo, ou jusqu'à une réunion.
func _welded(p: Pipes, o: String, crossed: bool) -> void:
	var r := 0.0185 if o == "souple" else 0.0215
	for i in logs.size():
		var rows: Array = anchors("echappement").filter(func(q: Array) -> bool: return int(q[1]) == i)
		var targets: Array = []                        # [réunion, sens d'arrivée, rayon de sortie]
		if crossed:
			var end := logs[i] + Vector3(0, -0.020, float(plan["tube"]["long"]) * 0.5 - 0.010)
			targets.append([end - Vector3(0, 0, 0.050), Vector3.BACK, 0.0235])
		elif turbos.is_empty():
			var c := _merge(i)
			targets.append([c[0], c[1], 0.0275])
		else:
			for j in turbos.size():
				if (shape == "V" and j != i) or (intake["compose"] and j == 1):
					continue
				var t := turbos[j]
				var way := Vector3(0, t["up"], 0)
				targets.append([(t["at"] as Vector3) - way * (0.072 if o == "souple" else 0.060), way, 0.0300 * float(t["s"])])
				_foot(p, t, 0.85)
		for j in targets.size():
			var mine := rows
			if targets.size() == 2:
				mine = rows.filter(func(q: Array) -> bool: return (float(q[4]) > logs[i].z) == (float(targets[j][0].z) > logs[i].z))
			_runners(p, mine, targets[j][0], targets[j][1], targets[j][2], r)


func _runners(p: Pipes, rows: Array, c: Vector3, way: Vector3, end: float, r: float) -> void:
	var n := rows.size()
	var ring := r * 1.04 / sin(PI / maxi(n, 2)) if n > 1 else 0.0
	var side := way.cross(Vector3.BACK)
	if side.length() < 0.2:
		side = way.cross(Vector3.UP)
	side = side.normalized()
	var other := way.cross(side).normalized()
	var order := rows.duplicate()
	order.sort_custom(func(a: Array, b: Array) -> bool: return float(a[4]) < float(b[4]))
	for i in n:
		var q: Array = order[i]
		var a := at3(q, 2)
		var d := Vector3(q[5], q[6], 0.0).normalized()
		var rank := absf(i - (n - 1) * 0.5)
		# place dans le bouquet : celles de devant devant, les plus lointaines à l'extérieur
		var turn_ := TAU * (i + 0.5) / n
		var place := other * -cos(turn_ * 0.5 if n == 2 else turn_) * ring + side * sin(turn_) * ring if n > 2 else other * (i * 2.0 - 1.0) * ring * (1.0 if n == 2 else 0.0)
		if place.z * (a.z - c.z) < 0.0:
			place -= other * 2.0 * place.dot(other)
		var bore: float = maxf(float(q[8]), float(q[7]))
		var goal := c + place
		var line := Pipes.bends([a + d * 0.009, a + d * (0.046 + 0.014 * rank), goal - way * (0.055 + 0.012 * rank), goal], 0.046)
		p.tube(line, [maxf(bore, r), r, r, r, r, r], "inox", 18, [1.0, 0.88])
		p.bead(a + d * 0.0105, d, maxf(bore, r), 1.0)
	var wide := ring + r * 1.02
	p.turned(c - way * 0.004, way, [[wide * 0.92, 0.0], [wide, 0.004], [wide, 0.012], [end, 0.062], [end, 0.080]], "inox", 28, 0.85)


## Moteurs en V ou à plat avec un turbo devant : les deux rangées se rejoignent sous la poulie de vilebrequin.
func _crossover(p: Pipes, o: String) -> void:
	var t := turbos[0]
	var foot: Vector3 = t["at"]
	var r := 0.0235
	var mat := "fonte_chaude" if o == "origine" else "inox"
	var low := foot.y - 0.105
	for i in logs.size():
		var s := logs[i] + Vector3(0, 0.0 if o == "origine" else -0.020, float(plan["tube"]["long"]) * 0.5 - 0.012)
		var z := foot.z
		var points: Array = [s, Vector3(s.x, s.y, z)]
		if shape == "H":
			points = [s, Vector3(s.x, low, z)]
		if sides[i] == signf(foot.x):
			points += [Vector3(s.x + (foot.x - s.x) * 0.35, low, z)]
			p.tube(Pipes.bends(points, 0.045), r, mat, 20, [1.0, 0.85])
		else:
			if shape != "H":
				points.append(Vector3(s.x, low, z))
			points += [Vector3(foot.x, low, z), foot]
			p.tube(Pipes.bends(points, 0.050), [r, r, r, r, 0.030 * float(t["s"])], mat, 20, [1.0, 0.85])
	_foot(p, t, 0.85)


func _put_ligne() -> void:
	var o := opt("ligne")
	var r: float = {"origine": 0.0250, "inox63": 0.0315, "inox76": 0.0380}[o]
	var mat := "echappement" if o == "origine" else "inox"
	for g in gas:
		var p := Pipes.new()
		var line: PackedVector3Array = g["line"]
		var l := Pipes.length(line)
		var from: Vector3 = g["from"]
		var way := (line[1] - line[0]).normalized()
		var start := r
		if blown:
			start = 0.0300 * float(turbos[-1]["s"])
			p.turned(from, way, [[start - 0.001, -0.004], [start + 0.007, -0.003], [start + 0.007, 0.007], [start, 0.008]], "zinc", 32)
		else:
			p.flange(from, way, Vector3.BACK, Vector2(0.046, 0.030) if opt("collecteur") == "origine" else Vector2(0.040, 0.040), 0.009, 0.0, mat, 0.7,
				[Vector2(0.035, 0), Vector2(-0.035, 0)] if opt("collecteur") == "origine" else [])
		p.tube(line, [start, lerpf(start, r, 0.7), r, r, r, r, r, r], mat, 24, [0.80, 0.30])
		# raccord souple, brides à mi-chemin, patte de maintien
		var flex := Pipes.cut(line, l * 0.44, l * 0.44 + 0.10)
		p.tube(flex, [r + 0.001, r + 0.007, r + 0.007, r + 0.007, r + 0.001], "tresse", 22)
		for far: float in [l * 0.44 - 0.006, l * 0.44 + 0.106]:
			var q := Pipes.along(line, far)
			p.turned(q[0], q[1], [[r, -0.008], [r + 0.004, -0.007], [r + 0.004, 0.007], [r, 0.008]], mat, 24, 0.5)
		var post := Pipes.along(line, l - 0.10)
		p.turned(post[0], post[1], [[r + 0.001, -0.011], [r + 0.005, -0.010], [r + 0.005, 0.010], [r + 0.001, 0.011]], "zinc", 24)
		p.tube(PackedVector3Array([post[0] - Vector3(0, r + 0.003, 0), Vector3((post[0] as Vector3).x, FLOOR + 0.006, (post[0] as Vector3).z)]), 0.0090, "acier_noir", 12)
		p.turned(Vector3((post[0] as Vector3).x, FLOOR + 0.001, (post[0] as Vector3).z), Vector3.UP, [[0.060, 0.0], [0.060, 0.006], [0.0, 0.007]], "acier_noir", 28)
		var bank := 0 if logs.size() == 1 else (0 if sides[0] == float(g["side"]) else 1)
		lay("ligne", p, "ligne", bank)
		if not Build.has(build, "silencieux"):
			fit("ligne", "embout_libre", Transform3D(Basis.from_scale(Vector3(r / 0.0380, r / 0.0380, 1)), _muffler(g["side"])), bank)


func _muffler(side: float) -> Vector3:
	return Vector3(side * LANE, LOW, zr - 0.30 - 0.225)


## Par où sortent les gaz : [position, direction] de chaque bout, pour les flammes et la fumée.
func exhausts() -> Array:
	var out := []
	if not Build.has(build, "collecteur"):
		return out
	for g: Dictionary in gas:
		var line: PackedVector3Array = g["line"]
		if Build.has(build, "ligne"):
			var end := shared("embout_libre" if not Build.has(build, "silencieux") else ("silencieux" if opt("silencieux") == "origine" else "silencieux_sport")).get_aabb()
			out.append([_muffler(g["side"]) + Vector3(0, 0, end.position.z), Vector3.FORWARD])
		else:
			out.append([g["from"], (line[1] - line[0]).normalized()])
	return out


func _put_silencieux() -> void:
	for g in gas:
		var bank := 0 if logs.size() == 1 else (0 if sides[0] == float(g["side"]) else 1)
		var c := _muffler(g["side"])
		var at := Transform3D(Basis.from_scale(Vector3(-float(g["side"]), 1, 1)), c)
		fit("silencieux", "silencieux" if opt("silencieux") == "origine" else "silencieux_sport", at, bank)
		var p := Pipes.new()
		var low := 0.070 if opt("silencieux") == "origine" else 0.075
		p.tube(PackedVector3Array([c + Vector3(0, -low, -0.08), Vector3(c.x, FLOOR + 0.006, c.z - 0.08)]), 0.0090, "acier_noir", 12)
		p.turned(Vector3(c.x, FLOOR + 0.001, c.z - 0.08), Vector3.UP, [[0.060, 0.0], [0.060, 0.006], [0.0, 0.007]], "acier_noir", 28)
		p.box(c + Vector3(0, -low - 0.001, -0.08), Basis.IDENTITY, Vector3(0.11, 0.005, 0.03), "acier_noir")
		lay("silencieux", p, "pied", bank)
