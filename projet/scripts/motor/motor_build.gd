extends RefCounted
## Un moteur du joueur : ses pièces, leur usure, les jeux et serrages du montage, les réglages. Et la fiche chiffrée qu'on en tire pour le calcul.
## Tout tient dans un dictionnaire simple, enregistré avec la partie :
##   code, parts {emplacement: {opt, cond, gap, nm, teeth, paint}}, map {lam, adv, boost, dose, limit, idle, launch}, cam, fuel, run (rodage), broken,
##   wet [huile, eau] : 1 quand le plein est fait.

const Specs := preload("res://scripts/motor/motor_specs.gd")
const Parts := preload("res://scripts/motor/motor_parts.gd")
const Sim := preload("res://scripts/motor/motor_sim.gd")

## Pièces du moteur qui sont aussi, dans la voiture, des pièces à part.
const LINKS := {"filtre": "air_filter", "allumage": "spark_plugs", "turbo": "turbo", "refroidissement": "radiator", "ligne": "exhaust"}
## Ce qui s'affaiblit quand une pièce s'use : [valeur, part qui reste quand elle est morte].
const WEAR := {"bloc": [["hold_block", 0.6]], "coussinets": [["hold_bearings", 0.45], ["rev_oil", 0.93]], "vilebrequin": [["hold_crank", 0.6]],
	"bielles": [["hold_rods", 0.6], ["rev_rods", 0.9]], "pistons": [["hold_pistons", 0.6]], "pompe_huile": [["rev_oil", 0.93]],
	"joint": [["hold_gasket", 0.5]], "culasse": [["choke", 0.97]], "goujons": [["hold_gasket", 0.75]], "soupapes": [["float", 0.93]], "cames": [["ve", 0.97]],
	"injecteurs": [["inj", 0.85]], "pompe": [["pump", 0.8]], "refroidissement": [["cool", 0.5]], "volant": [["grip", 0.6]], "poulies": [["cool", 0.9]]}
## Étanchéité perdue par les pièces usées.
const LEAKS := {"segments": 0.11, "soupapes": 0.06, "pistons": 0.04, "joint": 0.02, "culasse": 0.02}
## Ce que tient un serrage raté.
const BOLTED := {"vilebrequin": ["hold_crank", "hold_bearings"], "bielles": ["hold_rods", "rev_rods"], "goujons": ["hold_gasket"], "cames": ["float"], "volant": ["grip"],
	"allumage": ["spark_max"]}
## Pièces qu'on ne peut pas ouvrir sans vider l'huile, ou l'eau.
const SPILLS := {"oil": ["carter", "pompe_huile", "bloc", "vilebrequin", "coussinets", "bielles"], "water": ["refroidissement", "culasse", "joint", "bloc", "poulies"]}
## Quand une pièce lâche : celles qu'elle emporte, et ce qu'on voit.
const FAILS := {
	"bielles": {"also": {"bloc": 0.0, "pistons": 0.0, "vilebrequin": 0.3}, "say": "Une bielle a cassé : elle a percé le bloc."},
	"pistons": {"also": {"segments": 0.0}, "say": "Un piston a fondu : il n'a plus de compression."},
	"joint": {"also": {}, "say": "Le joint de culasse a claqué : l'eau passe dans les cylindres."},
	"vilebrequin": {"also": {"coussinets": 0.0, "bielles": 0.2}, "say": "Le vilebrequin a cassé."},
	"bloc": {"also": {"pistons": 0.2, "joint": 0.0}, "say": "Le bloc s'est fendu entre deux cylindres."},
	"coussinets": {"also": {"vilebrequin": 0.35, "bielles": 0.4}, "say": "Les coussinets ont fondu : il a coulé une bielle."},
	"soupapes": {"also": {"pistons": 0.25, "culasse": 0.4}, "say": "Une soupape a touché un piston."},
	"turbo": {"also": {}, "say": "La turbine du turbo a éclaté."}}

static var _known := {}                  # fiches d'origine déjà calculées


# --- Ce que c'est ------------------------------------------------------------------------------------------------

static func spec(b: Dictionary) -> Dictionary:
	return Specs.spec(b["code"])


static func rotary(b: Dictionary) -> bool:
	return Specs.rotary(spec(b))


static func diesel(b: Dictionary) -> bool:
	return Specs.diesel(spec(b))


## Un moteur complet et d'origine, usé de façon égale. Les jeux et serrages sont ceux de l'usine.
static func fresh(code: String, cond := 1.0) -> Dictionary:
	var s := Specs.spec(code)
	var b := {"code": code, "parts": {}, "map": {}, "cam": 0.0, "fuel": "gazole" if Specs.diesel(s) else ("sp98" if float(s["ron"]) > 96.0 else "sp95"), "run": 1.0, "broken": ""}
	for id: String in slots(b):
		if id in ["turbo", "echangeur", "decharge"] and not s.has("air"):
			continue
		b["parts"][id] = new_part(b, id, "origine", cond)
	return b


## Un bloc nu : tout le reste est à trouver et à monter.
static func bare(code: String, cond := 1.0) -> Dictionary:
	var b := fresh(code, cond)
	b["parts"] = {"bloc": b["parts"]["bloc"]}
	b["run"] = 0.0
	b["wet"] = [0, 0]
	return b


static func spill(b: Dictionary, id: String) -> void:
	var wet: Array = b.get("wet", [1, 1]).duplicate()
	if id in SPILLS["oil"]:
		wet[0] = 0
	if id in SPILLS["water"]:
		wet[1] = 0
	b["wet"] = wet


## Manque-t-il un plein ? [huile, eau]
static func dry(b: Dictionary) -> Array:
	var wet: Array = b.get("wet", [1, 1])
	return [int(wet[0]) == 0, int(wet[1]) == 0]


static func new_part(b: Dictionary, id: String, opt: String, cond := 1.0) -> Dictionary:
	var p := {"opt": opt, "cond": cond}
	var good := gap_range(b, id, opt)
	if not good.is_empty():
		p["gap"] = snappedf((good[0] + good[1]) * 0.5, Parts.GAPS[slot(b, id)["gap"]]["range"][2])
	return p


## Jeu conseillé pour cette pièce : [mini, maxi], ou rien si elle n'en a pas.
static func gap_range(b: Dictionary, id: String, opt: String) -> Array:
	var key: String = slot(b, id).get("gap", "")
	if key == "":
		return []
	var g: Dictionary = Parts.GAPS[key]
	return g["good"] if opt in ["origine", "nitrure"] else g["strong"]


# --- Les emplacements --------------------------------------------------------------------------------------------

static func slots(b: Dictionary) -> Array:
	return Parts.slots_of(rotary(b))


static func slot(b: Dictionary, id: String) -> Dictionary:
	var out := Parts.slot(id, rotary(b), diesel(b))
	if spec(b).get("feed", "") == "carbu":
		out.merge(Parts.CARBU.get(id, {}), true)
	return out


## Pièces qui existent pour cet emplacement, sur ce moteur.
static func options(b: Dictionary, id: String) -> Array:
	if id != "turbo":
		return slot(b, id)["options"].keys()
	var out: Array = ["origine"] if spec(b).has("air") else []
	for t: String in Parts.TURBOS:
		out.append(t)
	for t: String in Parts.TURBOS:
		out.append(t + "x2")
	for t: String in Parts.TURBOS.keys().slice(2):
		out.append(t + "+")
	return out


static func option(b: Dictionary, id: String, opt: String) -> Dictionary:
	if id == "turbo":
		return Parts.option(id, opt, rotary(b), diesel(b))
	return slot(b, id)["options"].get(opt, {})


## Prix neuf : plus de cylindres et un moteur plus rare, plus cher.
static func price(b: Dictionary, id: String, opt: String) -> int:
	var s := spec(b)
	var n := float(Specs.count(s)) * (2.0 if rotary(b) else 1.0)
	var rare := clampf(pow(float(s["price"]) / 1500.0, 0.25), 0.7, 2.4)
	var many := 1.0 if id in ["turbo", "decharge", "calculateur", "echangeur", "pompe", "ligne", "silencieux", "filtre"] else pow(n / 4.0, 0.8)
	return int(roundf(float(option(b, id, opt).get("price", 0)) * (many * rare if opt == "origine" or many > 1.0 else 1.0) / 5.0) * 5.0)


static func has(b: Dictionary, id: String) -> bool:
	return b["parts"].has(id)


static func opt_of(b: Dictionary, id: String) -> String:
	return b["parts"][id]["opt"] if has(b, id) else ""


## Ce qu'il faut monter avant cette pièce.
static func needs(b: Dictionary, id: String) -> Array:
	return (slot(b, id)["after"] as Array).filter(func(o: String) -> bool: return not has(b, o))


## Ce qu'il faut démonter avant de pouvoir la retirer, dans l'ordre.
static func above(b: Dictionary, id: String) -> Array:
	var out := []
	for o: String in slots(b):
		if has(b, o) and id in slot(b, o)["after"]:
			for deeper: String in above(b, o):
				if not deeper in out:
					out.append(deeper)
			if not o in out:
				out.append(o)
	return out


## Pièces sans lesquelles il ne peut pas tourner.
static func missing(b: Dictionary) -> Array:
	return slots(b).filter(func(id: String) -> bool: return slot(b, id).get("vital", false) and not has(b, id))


## État moyen, pour un prix ou une jauge.
static func condition(b: Dictionary) -> float:
	var sum := 0.0
	var weight := 0.0
	for id: String in b["parts"]:
		var w := float(option(b, id, b["parts"][id]["opt"]).get("price", 50)) + 40.0
		sum += float(b["parts"][id]["cond"]) * w
		weight += w
	return sum / maxf(1.0, weight)


# --- La fiche chiffrée -------------------------------------------------------------------------------------------

## Régimes des huit colonnes de réglage.
static func columns(s: Dictionary) -> Array:
	var first := 800.0 if Specs.diesel(s) else 1000.0
	var top := ceilf(float(s["red"]) * 1.28 / 500.0) * 500.0
	var out := []
	for k in 8:
		out.append(roundf(lerpf(first, top, k / 7.0) / 100.0) * 100.0)
	return out


## Fiche d'un moteur d'origine et neuf, calculateur compris.
static func stock(code: String) -> Dictionary:
	if not _known.has(code):
		_known[code] = make_stock(Specs.spec(code), code)
	return _known[code]


static func make_stock(s: Dictionary, code := "") -> Dictionary:
	var rot := Specs.rotary(s)
	var oil := Specs.diesel(s)
	var red: float = s["red"]
	var hold: float = s["hold"]
	var two: bool = s["valves"] == 2
	var blown := s.has("air")
	var liters := Specs.size(s) / 1000.0 * (2.0 if rot else 1.0)
	var cols := columns(s)
	var pre: bool = s.get("feed", "") == "prechambre"
	var e := {"code": code, "n": Specs.count(s), "rot": rot, "oil": oil, "vd": liters * 1.0e-3, "bore": float(s["bore"]) if not rot else 86.0, "stroke": float(s["stroke"]) / 1000.0,
		"cr": float(s["cr"]), "ve": float(s["ve"]), "seal": 1.0, "tune": float(s["tn"]), "choke": float(s["rc"]), "low": 0.16 if oil else (0.38 if two else 0.44), "high": 0.20 if oil else 0.45,
		"lobes": float(s.get("lobes", 0.0)), "cam": 0.0, "eff": 0.70 if rot else ((0.76 if pre else 0.93) if oil else 0.84), "mbt": 10.0 if rot else (22.0 if two else 17.0),
		"calm": 3.0 if rot else (-1.5 if two else 0.0), "fric": 1.0, "fuel": "gazole" if oil else ("sp98" if float(s["ron"]) > 96.0 else "sp95"), "cols": cols,
		"filter": 0.022, "line": 0.13 if blown else 0.09, "ic": 0.62 if blown else 0.0, "ic_dp": 0.05 if blown else 0.0, "header": 0.0,
		"blind": 0.0, "air_leak": 0.0, "weak": 0.0, "ear": not oil and int(s["year"]) >= 1987, "spark_max": 1.55 + float(s.get("boost", 0.0)) * 1.2,
		"hold_rods": hold, "hold_pistons": hold * 1.05, "hold_gasket": hold * 1.05, "hold_crank": hold * 1.7, "hold_block": hold * 1.7, "hold_bearings": hold * 1.35,
		"rev_rods": red * 1.14, "rev_crank": red * 1.20, "rev_oil": red * 1.12, "float": red * 1.08, "egt_max": 1030.0 if rot else (800.0 if oil else 945.0),
		"dust": 0.0, "quick": 0.0, "gate": 0.0, "flutter": 0.0, "adjust": 0.0, "brain": 0.0, "muffle": 1.0, "spool": 1.0, "pinch": 1.0,
		"inertia": float(s.get("spin", 0.05 + 0.045 * liters)), "limit": red, "idle": float(s["idle"]), "launch": 0.0, "turbo": {}, "boost": []}
	e["spray"] = 0.0
	if s.get("recent", false):           # arbres à cames déphasables, essence injectée dans le cylindre
		e["low"] *= 0.35
		e["spray"] = 26.0
		if blown:                        # culasse et échappement refroidis par l'eau, mélange très brassé : il supporte sa pression
			e["calm"] += 11.0
	for key: String in s.get("weak", {}):
		e[key] *= float(s["weak"][key])
	var top: float = s["ch"][1]
	var low: float = s["nm"][1]
	var fade := float(s.get("fade", 1.0))
	for rpm: float in cols:
		e["boost"].append(snappedf(float(s.get("boost", 0.0)) * clampf(lerpf(1.0, fade, (rpm - low * 1.1) / maxf(500.0, top - low * 1.1)), 0.3, 1.0), 0.01))
	var air := Sim.natural_flow(e, top)
	e["nat"] = air
	if blown:
		var bar: float = s["boost"]
		air *= (Sim.AIR + bar * fade) / Sim.AIR * 0.90
		var early := Sim.natural_flow(e, low * 0.90) * (Sim.AIR + bar) / Sim.AIR
		e["turbo"] = {"low": early / (0.4 * 1.03 * sqrt(bar / Sim.AIR)), "top": air / 0.80, "max": (Sim.AIR + bar) / Sim.AIR * 1.27, "eta": 0.74, "ease": (Sim.AIR + bar) / Sim.AIR * 1.1,
			"pinch": 1.0, "lag": 0.22 if s["air"] == "sequentiel" else 0.32, "count": 1 if s["air"] == "turbo" else 2, "way": str(s["air"]), "size": ""}
		e["gate"] = bar + 0.35
	e["flow"] = air
	var fuel: Dictionary = Sim.FUELS[e["fuel"]]
	if oil:
		var mg: Array = s["mg"]
		e["dose"] = cols.map(func(rpm: float) -> float: return dose_at(mg, low, top, red, rpm))
		e["inj"] = mg[1] * 1.0e-6 * float(e["n"]) * top / 120.0 * 1.25
		e["pump"] = e["inj"] * 1.05
	else:
		e["inj"] = air / (0.84 * float(fuel["dose"])) * 1.22
		e["pump"] = e["inj"] * 1.10
	e["was"] = {"ve": e["ve"], "tune": e["tune"], "choke": e["choke"], "low": e["low"], "high": e["high"], "lobes": e["lobes"]}
	e["was"]["puff"] = cols.map(func(rpm: float) -> float: return Sim.steady_puff(e, rpm))
	var m := Sim.auto_map(e, 1.0)
	e["lam"] = m["lam"]
	e["adv"] = m["adv"]
	var full := Sim.point(e, top)
	e["cool"] = float(full["heat"]) / 72.0 * 1.30
	e["grip"] = float(s["nm"][0]) * 1.45
	return e


## Gazole injecté par coup, en milligrammes : peu en bas (il fumerait), le maximum au couple maxi, puis un peu moins jusqu'à la coupure.
static func dose_at(mg: Array, low: float, top: float, red: float, rpm: float) -> float:
	if rpm <= low:
		return snappedf(float(mg[0]) * lerpf(0.72, 1.0, clampf((rpm - 700.0) / maxf(1.0, low - 700.0), 0.0, 1.0)), 0.1)
	if rpm <= top:
		return snappedf(lerpf(mg[0], mg[1], (rpm - low) / (top - low)), 0.1)
	return snappedf(float(mg[1]) * lerpf(1.0, 0.80, clampf((rpm - top) / maxf(300.0, red - top), 0.0, 1.0)), 0.1)


## Fiche du moteur tel qu'il est monté : pièces, usure, jeux, serrages et réglages.
static func expand(b: Dictionary) -> Dictionary:
	var s := spec(b)
	var from := stock(b["code"])
	var e := from.duplicate()
	e["blind"] = 1.0
	e["fuel"] = b["fuel"]
	e["gate"] = float(s["boost"]) + 0.35 if s.has("boost") else 0.45
	var parts: Dictionary = b["parts"]
	var bore := float(s["bore"])
	var stroke := 1.0
	for id: String in parts:
		if id == "turbo":
			continue
		var fx: Dictionary = option(b, id, parts[id]["opt"]).get("fx", {})
		for key: String in fx:
			if key == "bore+":
				bore += float(fx[key])
			elif key == "stroke":
				stroke *= float(fx[key])
			elif key.ends_with("+"):
				e[key.trim_suffix("+")] += float(fx[key])
			else:
				e[key] *= float(fx[key])
	# cylindrée : plus large ou plus longue, la même chambre comprime davantage
	var grown := pow(bore / float(s["bore"]), 2.0) * stroke if not e["rot"] else 1.0
	e["vd"] *= grown
	e["cr"] = 1.0 + (float(e["cr"]) - 1.0) * grown
	e["stroke"] *= stroke
	if not e["rot"]:
		e["bore"] = bore
	e["low"] += 0.14 * float(e["cam"])
	e["idle"] += 70.0 * float(e["cam"])
	e["choke"] /= pow(grown, 0.35)
	var harder := pow(float(s["cr"]) / float(e["cr"]), 0.55)     # plus il comprime, plus chaque explosion tape fort
	for key: String in ["hold_rods", "hold_pistons", "hold_gasket", "hold_bearings"]:
		e[key] *= minf(1.15, harder)
	_fit_turbo(b, e, from)
	_apply_wear(b, e)
	_apply_assembly(b, e)
	_apply_absent(b, e)
	_apply_map(b, e, from)
	return e


static func _fit_turbo(b: Dictionary, e: Dictionary, from: Dictionary) -> void:
	e["turbo"] = {}
	if not has(b, "turbo"):
		return
	var opt := opt_of(b, "turbo")
	if opt == "origine":
		e["turbo"] = (from["turbo"] as Dictionary).duplicate()
	else:
		var size := opt.substr(0, 3)
		var t: Dictionary = Parts.TURBOS[size]
		var flow: float = t["flow"]
		e["turbo"] = {"low": flow, "top": flow, "max": float(t["max"]), "eta": float(t["eta"]), "ease": float(t["max"]) - 0.7, "pinch": 0.85, "lag": float(t["lag"]),
			"count": 1, "way": "turbo", "size": size}
		if not (from["turbo"] as Dictionary).is_empty():     # le petit turbo d'origine était le vrai bouchon
			e["choke"] *= 1.10
			e["ve"] *= 1.015
		if opt.ends_with("x2"):
			e["turbo"].merge({"low": flow * 1.86, "top": flow * 2.0, "count": 2, "way": "biturbo"}, true)
		elif opt.ends_with("+"):
			var small: Dictionary = Parts.TURBOS[Parts.little(size)]
			e["turbo"].merge({"low": float(small["flow"]) * 1.12, "max": minf(6.0, float(t["max"]) * 1.45), "ease": float(t["max"]) * 1.45 - 0.9, "pinch": 1.05,
				"lag": float(small["lag"]) * 1.25, "count": 2, "way": "compose"}, true)
	var worn := 1.0 - float(b["parts"]["turbo"]["cond"])
	e["turbo"]["low"] *= float(e["spool"]) * (1.0 + 0.15 * worn)
	e["turbo"]["eta"] -= 0.05 * worn
	e["turbo"]["max"] *= 1.0 - 0.15 * worn
	e["turbo"]["pinch"] *= float(e["pinch"])
	if not has(b, "echangeur"):
		e["ic"] = 0.0
		e["ic_dp"] = 0.0
	else:
		e["ic"] = clampf((0.62 + float(e["ic"]) - float(from["ic"])) * (0.8 + 0.2 * float(b["parts"]["echangeur"]["cond"])), 0.0, 0.92)
		if float(e["ic_dp"]) <= 0.0:       # moteur qui n'avait pas de turbo
			e["ic_dp"] = 0.05 * float(option(b, "echangeur", opt_of(b, "echangeur")).get("fx", {}).get("ic_dp", 1.0))


static func _apply_wear(b: Dictionary, e: Dictionary) -> void:
	var parts: Dictionary = b["parts"]
	for id: String in WEAR:
		if parts.has(id):
			for row: Array in WEAR[id]:
				e[row[0]] *= lerpf(float(row[1]), 1.0, float(parts[id]["cond"]))
	for id: String in LEAKS:
		if parts.has(id):
			e["seal"] -= float(LEAKS[id]) * (1.0 - float(parts[id]["cond"]))
	var worn := func(id: String) -> float: return 1.0 - float(parts[id]["cond"]) if parts.has(id) else 0.0
	e["filter"] *= 1.0 + 1.6 * float(worn.call("filtre"))
	e["line"] *= 1.0 + 0.5 * float(worn.call("ligne"))
	e["air_leak"] += 0.06 * pow(worn.call("admission"), 2.0)
	e["weak"] = clampf(maxf(worn.call("allumage"), worn.call("injecteurs")) * 0.9 - 0.62, 0.0, 0.3)
	# rodage : des segments neufs ne sont pas encore bien appuyés
	var run := 1.0 - float(b.get("run", 1.0))
	e["fric"] *= 1.0 + 0.035 * run
	e["seal"] -= 0.012 * run


## Jeux et serrages : bien réglés, ils ne changent rien. Mal réglés, la pièce tient moins bien ou le moteur perd sa force.
static func _apply_assembly(b: Dictionary, e: Dictionary) -> void:
	var parts: Dictionary = b["parts"]
	var tight := {}
	var loose := {}
	for id: String in parts:
		var good := gap_range(b, id, parts[id]["opt"])
		if good.is_empty():
			continue
		var g: Array = Parts.GAPS[slot(b, id)["gap"]]["range"]
		var v := float(parts[id].get("gap", good[0]))
		tight[id] = clampf((good[0] - v) / maxf(0.001, good[0] - g[0]), 0.0, 1.0)
		loose[id] = clampf((v - good[1]) / maxf(0.001, g[1] - good[1]), 0.0, 1.0)
	e["hold_bearings"] *= (1.0 - 0.65 * tight.get("coussinets", 0.0)) * (1.0 - 0.45 * loose.get("coussinets", 0.0))
	e["rev_oil"] *= 1.0 - 0.15 * loose.get("coussinets", 0.0)
	e["fric"] *= 1.0 + 0.05 * (tight.get("coussinets", 0.0) + tight.get("pistons", 0.0))
	e["hold_pistons"] *= (1.0 - 0.6 * tight.get("pistons", 0.0)) * (1.0 - 0.15 * loose.get("pistons", 0.0)) * (1.0 - 0.6 * tight.get("segments", 0.0))
	e["seal"] -= 0.05 * loose.get("pistons", 0.0) + 0.07 * loose.get("segments", 0.0) + 0.06 * tight.get("soupapes", 0.0)
	e["egt_max"] -= 70.0 * tight.get("soupapes", 0.0)
	e["ve"] *= 1.0 - 0.025 * loose.get("soupapes", 0.0)
	e["float"] *= 1.0 - 0.05 * loose.get("soupapes", 0.0)
	for id: String in BOLTED:
		if not parts.has(id):
			continue
		var turn := float(parts[id].get("nm", 1.0))
		var bad := clampf((0.90 - turn) / 0.6, 0.0, 1.0) * 0.75 + clampf((turn - 1.10) / 0.4, 0.0, 1.0) * 0.45
		for key: String in BOLTED[id]:
			e[key] *= 1.0 - bad * (0.35 if key.begins_with("rev") or key == "float" else 1.0)
	# distribution décalée d'une ou plusieurs dents
	var teeth := absi(int(parts.get("distribution", {}).get("teeth", 0)))
	if teeth > 0:
		e["ve"] *= [1.0, 0.88, 0.66, 0.35][mini(teeth, 3)]
		e["idle"] += 60.0 * teeth
		if teeth >= 2:
			e["float"] = minf(e["float"], float(e["limit"]) * (0.62 if teeth == 2 else 0.2))
	if float(e["adjust"]) > 0.0:             # poulies réglables : arbres à cames décalés de quelques degrés
		var turned := float(b.get("cam", 0.0))
		e["tune"] *= 1.0 + 0.011 * turned
		e["choke"] *= 1.0 + 0.007 * turned
		e["ve"] *= 1.0 - 0.00035 * turned * turned


## Pièces qu'on peut laisser de côté, avec ce que ça coûte.
static func _apply_absent(b: Dictionary, e: Dictionary) -> void:
	if not has(b, "filtre"):
		e["filter"] = 0.0
		e["dust"] += 2.0
	if not has(b, "ligne"):
		e["line"] = 0.02
	elif not has(b, "silencieux"):
		e["line"] *= 0.82
	if not has(b, "ligne") or not has(b, "silencieux"):
		e["muffle"] = 0.0
	if not has(b, "refroidissement"):
		e["cool"] *= 0.04
	elif not has(b, "poulies"):              # plus de pompe à eau
		e["cool"] *= 0.12
	var empty := dry(b)
	if empty[0]:                             # sans huile, il tourne métal contre métal
		e["rev_oil"] *= 0.22
		e["hold_bearings"] *= 0.10
		e["fric"] *= 1.5
	if empty[1]:
		e["cool"] *= 0.04


static func _apply_map(b: Dictionary, e: Dictionary, from: Dictionary) -> void:
	var m: Dictionary = b.get("map", {})
	var brain := int(e["brain"])
	if brain == 0 or m.is_empty():           # calculateur d'origine : il applique ce qu'il a toujours su
		e["boost"] = from["boost"].duplicate()
		if e["oil"]:
			e["smoke"] = 1.15
		if (from["turbo"] as Dictionary).is_empty():
			e["boost"] = e["cols"].map(func(_r: float) -> float: return e["gate"])
		return
	for key: String in ["lam", "adv", "boost", "dose"]:
		if m.has(key) and (m[key] as Array).size() == 8:
			e[key] = m[key]
	e["limit"] = float(m.get("limit", e["limit"]))
	e["idle"] = maxf(float(m.get("idle", 0.0)), e["idle"])
	e["launch"] = float(m.get("launch", 0.0)) if brain >= 2 else 0.0


## Réglages complets et prudents pour ce qui est monté : ce que ferait Marcel.
static func base_map(b: Dictionary, spare := 2.5) -> Dictionary:
	var s := spec(b)
	var e := expand(b)
	var gate: float = e["gate"]
	var want := 0.0
	if not (e["turbo"] as Dictionary).is_empty():
		want = minf(gate, float(s.get("boost", 0.4)))
	e["boost"] = e["cols"].map(func(_r: float) -> float: return want)
	if opt_of(b, "turbo") == "origine":
		e["boost"] = stock(b["code"])["boost"].duplicate()
	e["blind"] = 0.0
	var m := Sim.auto_map(e, spare)
	m["boost"] = e["boost"]
	m["limit"] = float(s["red"])
	m["idle"] = e["idle"]
	m["launch"] = 0.0
	if e["oil"]:
		m["dose"] = Sim.smoke_dose(e, 1.28)
	return m


## Régime que ce moteur ne devrait pas dépasser, vu ses pièces.
static func safe_revs(e: Dictionary) -> float:
	var top := minf(minf(e["rev_rods"], e["rev_crank"]), e["rev_oil"]) * 0.97
	return top if e["rot"] else minf(top, float(e["float"]) * 0.99)


## Puissance et couple au banc, sans rien abîmer.
static func result(b: Dictionary) -> Dictionary:
	var e := expand(b)
	return Sim.peaks(Sim.sweep(e, 1000.0, e["limit"], 40))
