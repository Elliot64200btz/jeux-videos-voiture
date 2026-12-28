extends RefCounted
## Le moteur construit à l'établi, une fois dans une voiture.
## Il voyage dans la pièce « engine » de la voiture : slots["engine"]["build"]. Filtre, bougies, turbo, radiateur et échappement sont alors ceux du moteur ;
## les pièces de la voiture gardent "opt", le nom de la version montée, et sync() tient les deux d'accord quand l'une s'use ou change.
## Une voiture sans "build" garde son moteur simple, comme avant.

const Build := preload("res://scripts/motor/motor_build.gd")
const Specs := preload("res://scripts/motor/motor_specs.gd")
const Sim := preload("res://scripts/motor/motor_sim.gd")
const POINTS := 22                       # régimes calculés pour la courbe

static var _last := {}                   # dernières fiches calculées : recette -> fiche


static func built(slots: Dictionary) -> Dictionary:
	var p: Variant = slots.get("engine")
	return p["build"] if p is Dictionary and p.get("build") is Dictionary else {}


# --- Entrer, sortir -----------------------------------------------------------------------------------------------

## Longueur du bloc, en millimètres.
static func length(s: Dictionary) -> float:
	var n := Specs.count(s)
	var row := n if str(s["layout"]).substr(0, 1) in ["L", "R"] else n / 2
	return row * float(s.get("pitch", 95.0))


static func room(car_id: String) -> float:
	return maxf(505.0 if car_id == "rallye" else 0.0, length(Specs.spec(Specs.OF_CAR[car_id])) * (1.90 if car_id == "fourgon" else 1.36))


## Ce qui empêche de le monter dans cette voiture, ou rien.
static func why_not(car_id: String, b: Dictionary) -> String:
	if b.is_empty():
		return "Il n'y a pas de moteur sur le banc."
	if str(b.get("broken", "")) != "":
		return "Il est cassé : répare-le d'abord."
	var gone := Build.missing(b).size()
	if gone > 0:
		return "Il lui manque %d pièce%s." % [gone, "s" if gone > 1 else ""]
	if Build.dry(b).has(true):
		return "Il manque un plein : l'huile, ou l'eau."
	var too := length(Build.spec(b)) - room(car_id)
	if too > 0.0:
		return "Trop long de %d cm pour ce capot." % maxi(1, roundi(too / 10.0))
	return ""


## Sort le moteur de la voiture, avec tout ce qui tient dessus. Celui d'origine devient un vrai moteur en pièces, usé comme il l'était.
static func take_out(car_id: String, slots: Dictionary, look: Dictionary) -> Dictionary:
	var p: Variant = slots.get("engine")
	if p == null:
		return {}
	sync(slots)
	var b := built(slots)
	if b.is_empty():
		b = Build.fresh(Specs.OF_CAR[car_id], clampf(float(p["cond"]), 0.05, 1.0))
		b["plain"] = true                    # Marcel ne rachète pas au prix fort le moteur d'origine d'une voiture
		if p["tier"] == "sport" and not _sport(b, "cames").is_empty():
			b["parts"]["cames"] = Build.new_part(b, "cames", _sport(b, "cames"), float(p["cond"]))
		for id: String in Build.LINKS:
			_from_car(b, id, slots.get(Build.LINKS[id]))
		look["tune"] = {}
	for id: String in Build.LINKS:
		var other: String = Build.LINKS[id]
		if id == "turbo" and not Build.has(b, "turbo") and slots.get("turbo") != null:
			State.add_to_inventory(slots["turbo"])       # turbo ajouté à la main : il va dans le coffre
		slots[other] = null
	slots["engine"] = null
	return b


static func put_in(slots: Dictionary, look: Dictionary, b: Dictionary) -> void:
	slots["engine"] = {"type": "engine", "tier": "std", "cond": Build.condition(b), "build": b}
	slots["engine"]["seen"] = slots["engine"]["cond"]
	for id: String in Build.LINKS:
		var other: String = Build.LINKS[id]
		if slots.get(other) != null:
			State.add_to_inventory(slots[other])
		var part: Variant = b["parts"].get(id)
		slots[other] = null if part == null else {"type": other, "tier": "std" if part["opt"] == "origine" else "sport", "cond": part["cond"], "opt": part["opt"]}
	look["tune"] = {}


static func _sport(b: Dictionary, id: String) -> String:
	for opt: String in Build.options(b, id):
		if opt != "origine":
			return opt
	return ""


## Reporte sur le moteur l'état d'une pièce de la voiture.
static func _from_car(b: Dictionary, id: String, p: Variant) -> void:
	if not Build.slots(b).has(id):
		return
	if p == null:
		if id != "allumage" or b["parts"].has(id):
			b["parts"].erase(id)
		if id == "ligne":
			b["parts"].erase("silencieux")
		return
	if id == "turbo" and not Build.spec(b).has("air") and not b["parts"].has("turbo"):
		return                                   # turbo ajouté à un moteur qui n'en a jamais eu : il se monte à l'établi, avec le reste
	var opt := str(p.get("opt", ""))
	if not Build.options(b, id).has(opt):
		opt = _sport(b, id) if p["tier"] == "sport" else "origine"
	if not Build.options(b, id).has(opt):
		return
	if not b["parts"].has(id) or b["parts"][id]["opt"] != opt:
		b["parts"][id] = Build.new_part(b, id, opt)
	b["parts"][id]["cond"] = clampf(float(p["cond"]), 0.02, 1.0)


## Remet d'accord la voiture et son moteur : pièces changées, usure de la route, choc, réparation.
static func sync(slots: Dictionary) -> void:
	var b := built(slots)
	if b.is_empty():
		return
	for id: String in Build.LINKS:
		_from_car(b, id, slots.get(Build.LINKS[id]))
	var p: Dictionary = slots["engine"]
	var change := float(p["cond"]) - float(p.get("seen", p["cond"]))
	if absf(change) > 0.0005:
		for id: String in b["parts"]:
			if not Build.LINKS.has(id):
				var c := float(b["parts"][id]["cond"])
				b["parts"][id]["cond"] = maxf(c, float(p["cond"])) if change > 0.0 else maxf(minf(c, 0.05), c + change)
	p["cond"] = Build.condition(b)
	p["seen"] = p["cond"]


# --- Sur la route -------------------------------------------------------------------------------------------------

## Tout ce que la voiture doit savoir de son moteur ; vide si elle garde le sien, simple.
## curve : couple relatif selon le régime ; thin : part de ce couple sans la pression du turbo ; strain, knock : pied au plancher.
static func sheet(slots: Dictionary) -> Dictionary:
	var b := built(slots)
	if b.is_empty():
		return {}
	sync(slots)
	var key := hash(b)
	if _last.has(key):
		return _last[key]
	var e := Build.expand(b)
	var s := Build.spec(b)
	var out := {"b": b, "e": e, "limit": float(e["limit"]), "idle": float(e["idle"]), "litres": float(e["vd"]) * 1000.0, "mass": float(s["mass"]), "rpm": [], "thin": [], "strain": [], "worst": [],
		"knock": [], "nm": 1.0, "ch": 0.0, "turbo": not (e["turbo"] as Dictionary).is_empty(), "spin": float(e["inertia"]) / float(Build.stock(b["code"])["inertia"]), "heat": 1.0}
	var pulls := []
	var going := Build.missing(b).is_empty() and str(b.get("broken", "")) == ""
	for k in POINTS:
		var rpm := lerpf(600.0, out["limit"], k / float(POINTS - 1))
		var p := Sim.point(e, rpm)
		var hard := Sim.strain(e, p)
		var worst := ""
		for id: String in hard:
			if worst == "" or float(hard[id]) > float(hard[worst]):
				worst = id
		var nm := minf(maxf(0.0, p["nm"]), float(e["grip"])) if going else 0.0      # au-delà, l'embrayage patine
		var weak := maxf(0.0, Sim.point(e, rpm, 1.0, 0.0)["nm"]) if out["turbo"] else nm
		out["rpm"].append(rpm)
		pulls.append(nm)
		out["thin"].append(clampf(weak / maxf(nm, 1.0), 0.15, 1.0))
		out["strain"].append(float(hard[worst]))
		out["worst"].append(worst)
		out["knock"].append(float(p["knock"]))
		out["nm"] = maxf(out["nm"], nm)
		out["ch"] = maxf(out["ch"], nm * rpm * TAU / 60.0 / 735.5)
		out["heat"] = maxf(out["heat"], float(p["heat"]))
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.5 * pulls[0] / out["nm"]), 0, 0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	for k in POINTS:
		c.add_point(Vector2(out["rpm"][k] / out["limit"], pulls[k] / out["nm"]), 0, 0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
	out["curve"] = c
	out["cool"] = clampf(float(e["cool"]) * 72.0 / 1.30 / out["heat"], 0.0, 1.3)       # 1 : le radiateur d'origine sur un moteur d'origine
	if _last.size() > 8:
		_last.clear()
	_last[key] = out
	return out


static func at(m: Dictionary, what: String, rpm: float) -> float:
	return Sim.at(m[what], m["rpm"], rpm)


static func worst(m: Dictionary, rpm: float) -> String:
	var k := clampi(roundi((rpm - 600.0) / maxf(1.0, m["limit"] - 600.0) * (POINTS - 1)), 0, POINTS - 1)
	return m["worst"][k]


## Une pièce lâche en roulant.
static func break_part(slots: Dictionary, id: String) -> String:
	var b := built(slots)
	b["broken"] = id
	var fail: Dictionary = Build.FAILS.get(id, {})
	var also: Dictionary = fail.get("also", {})
	for other: String in also:
		if b["parts"].has(other):
			b["parts"][other]["cond"] = minf(b["parts"][other]["cond"], also[other])
	if b["parts"].has(id):
		b["parts"][id]["cond"] = 0.0
	slots["engine"]["cond"] = Build.condition(b)
	slots["engine"]["seen"] = slots["engine"]["cond"]
	if Build.LINKS.has(id) and slots.get(Build.LINKS[id]) != null:
		slots[Build.LINKS[id]]["cond"] = 0.02
	return str(fail.get("say", "Le moteur a cassé."))
