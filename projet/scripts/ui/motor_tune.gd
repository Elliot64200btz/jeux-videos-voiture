extends "res://scripts/ui/motor_page.gd"
## Page « Régler » : le calculateur, régime par régime. Mélange, avance, pression, gazole, rupteur, ralenti, carburant.

const Table := preload("res://scripts/ui/motor_curve.gd")
const Advice := preload("res://scripts/motor/motor_advice.gd")
const Sim := preload("res://scripts/motor/motor_sim.gd")
const MARCEL := 80
const TABLES := {
	"lam": {"name": "Mélange", "step": 0.01, "tick": 0.1, "low": 0.65, "high": 1.15, "more": 0.06,
		"help": "Air et essence. À 1,00, tout brûle juste. Plus bas, c'est riche : la flamme est plus fraîche et plus forte. Plus haut, c'est pauvre : ça chauffe."},
	"adv": {"name": "Avance", "step": 0.5, "tick": 10.0, "low": 0.0, "high": 45.0, "more": 4.0,
		"help": "L'étincelle part un peu avant que le piston arrive en haut. Plus tôt donne plus de force, jusqu'au cliquetis, qui casse les pistons."},
	"boost": {"name": "Turbo", "step": 0.05, "tick": 0.5, "low": 0.0, "high": 2.0, "more": 0.25,
		"help": "Pression que le turbo a le droit de donner. Chaque dixième de bar ajoute de la force, et de l'effort sur chaque pièce."},
	"dose": {"name": "Gazole", "step": 0.5, "tick": 20.0, "low": 0.0, "high": 80.0, "more": 8.0,
		"help": "Gazole injecté à chaque coup. C'est lui qui fait la force d'un diesel. Trop pour l'air disponible, et il fume noir."}}

var table := "lam"
var _curve: Table
var _advice_wait := 0.0


func open() -> void:
	var e := _sheet()
	if e.is_empty():
		return
	if not table in _tables(e):
		table = _tables(e)[0]


## Va droit à un réglage (« lam », « adv »… ou « limit »).
func show_table(to: String) -> void:
	if TABLES.has(to):
		table = to
	open()


func _sheet() -> Dictionary:
	return {} if stand.b.is_empty() else Build.expand(stand.b)


func _tables(e: Dictionary) -> Array:
	var out := ["dose", "adv"] if e["oil"] else ["lam", "adv"]
	if not (e["turbo"] as Dictionary).is_empty():
		out.append("boost")
	return out


static func write_of(name_: String, v: float) -> String:
	match name_:
		"lam":
			return ("%.2f" % v).replace(".", ",") + (", riche" if v < 0.97 else (", pauvre" if v > 1.03 else ", juste"))
		"adv":
			return ("%.1f°" % v).replace(".", ",")
		"boost":
			return ("%.2f bar" % v).replace(".", ",")
	return ("%.1f mg" % v).replace(".", ",")


func fill(left: VBoxContainer, right: VBoxContainer, foot: VBoxContainer) -> void:
	_curve = null
	var b := stand.b
	if b.is_empty() or not Build.missing(b).is_empty():
		left.add_child(UIKit.wrapped("On règle un moteur complet. Finis d'abord de le monter.", 16, UIKit.TEXT))
		left.add_child(UIKit.button("Aller au montage", bench.go.bind("Monter"), true, 16))
		return
	var e := _sheet()
	var brain := int(e["brain"])
	_fuel(left, b, e)
	if brain == 0:
		title(left, "Calculateur d'origine")
		left.add_child(UIKit.wrapped("Il est fermé : il applique les réglages de l'usine, même si tu as changé des pièces. Reprogrammé, il s'ajuste un peu. Programmable, tu règles tout.", 15, UIKit.TEXT))
		left.add_child(UIKit.button("Changer le calculateur", _to_part.bind("calculateur"), true, 16))
	else:
		title(left, "Calculateur %s" % ("programmable" if brain >= 2 else "reprogrammé, marge réduite"))
		_sliders(left, b, e, brain)
		left.add_child(HSeparator.new())
		left.add_child(UIKit.button("Cartographie de Marcel, %d €" % MARCEL, _marcel, true, 15))
		left.add_child(UIKit.wrapped("Des réglages prudents pour les pièces montées. À toi d'aller chercher le reste.", 13))
		left.add_child(UIKit.button("Revenir aux réglages d'usine", _factory, not (b.get("map", {}) as Dictionary).is_empty(), 14))
	if float(e["adjust"]) > 0.0:
		slider(left, "Calage des arbres à cames", -10.0, 10.0, 1.0, float(b.get("cam", 0.0)), func(v: float) -> String: return "%+d°" % roundi(v), func(v: float) -> void:
			b["cam"] = v
			_changed())
		left.add_child(UIKit.wrapped("Vers la gauche, plus de force en bas. Vers la droite, plus en haut.", 13))
	_chart(foot, b, e, brain)
	_notes(right, b)


func _fuel(box: VBoxContainer, b: Dictionary, e: Dictionary) -> void:
	if e["oil"]:
		return
	title(box, "Essence")
	for f: String in ["sp95", "sp98", "e85", "course"]:
		var info: Dictionary = Sim.FUELS[f]
		row(box, info["name"], "indice %d, %s" % [roundi(info["ron"]), money(info["price"])], UIKit.TEXT, _fill_up.bind(f), true, f == b["fuel"], 14)
	if b["fuel"] == "e85":
		box.add_child(UIKit.wrapped("L'E85 résiste au cliquetis, mais il en faut un tiers de plus : surveille les injecteurs.", 13))


func _fill_up(f: String) -> void:
	if f == stand.b["fuel"] or not bench.pay(int(Sim.FUELS[f]["price"])):
		return
	stand.b["fuel"] = f
	_changed()
	bench.refresh()


func _sliders(box: VBoxContainer, b: Dictionary, e: Dictionary, brain: int) -> void:
	var red := float(Build.spec(b)["red"])
	var safe := Build.safe_revs(e)
	var rpm := func(v: float) -> String: return "%s tr/min" % Shops.spaced(roundi(v))
	slider(box, "Rupteur", red - 1500.0, red + (400.0 if brain == 1 else 3000.0), 50.0, float(e["limit"]), rpm, func(v: float) -> void: _set_one("limit", v))
	if easy():
		box.add_child(UIKit.wrapped("Ces pièces tiennent jusqu'à %s tr/min environ." % Shops.spaced(floori(safe / 100.0) * 100), 13, UIKit.MUTED if float(e["limit"]) <= safe else BAD))
	slider(box, "Ralenti", 600.0, 1600.0, 50.0, float(e["idle"]), rpm, func(v: float) -> void: _set_one("idle", v))
	if Plateforme.tight():                   # sur un téléphone, l'explication de la courbe est ici
		box.add_child(UIKit.wrapped(TABLES[table]["help"], 13))
	if brain >= 2:
		slider(box, "Rupteur de départ", 0.0, 6000.0, 250.0, float(e["launch"]), func(v: float) -> String: return "coupé" if v < 1.0 else str(rpm.call(v)), func(v: float) -> void: _set_one("launch", v))


func easy() -> bool:
	return not Yard.book()["expert"]


## Réglages du joueur ; au premier changement, on part de ce que le calculateur applique déjà.
func _map() -> Dictionary:
	var m: Dictionary = stand.b.get("map", {})
	if m.is_empty():
		var e := _sheet()
		for key: String in ["lam", "adv", "boost", "dose"]:
			if e.has(key) and e[key] is Array and (e[key] as Array).size() == 8:
				m[key] = (e[key] as Array).duplicate()
		for key: String in ["limit", "idle", "launch"]:
			m[key] = float(e.get(key, 0.0))
		stand.b["map"] = m
	return m


func _set_one(key: String, v: float) -> void:
	_map()[key] = v
	if key == "limit" and _curve != null:
		_curve.stop = v
		_curve.queue_redraw()
	_changed()


func _changed() -> void:
	bench.rebuilt()
	_advice_wait = 0.25


func _marcel() -> void:
	if not bench.pay(MARCEL):
		return
	stand.b["map"] = {}
	var m := Build.base_map(stand.b)
	if int(_sheet()["brain"]) == 1:          # calculateur reprogrammé : il reste dans sa marge
		for key: String in m:
			if TABLES.has(key):
				var rim := _rims(key, m[key], 1)
				for k in 8:
					m[key][k] = clampf(m[key][k], rim[0][k], rim[1][k])
	stand.b["map"] = m
	bench.say("Marcel : « Voilà une base saine. Fais un passage, et on affine. »")
	_changed()
	bench.refresh()


func _factory() -> void:
	stand.b["map"] = {}
	_changed()
	bench.refresh()


## Valeurs permises, par colonne : [[bas…], [haut…]].
func _rims(key: String, now: Array, brain: int) -> Array:
	var t: Dictionary = TABLES[key]
	var e := _sheet()
	var most: float = minf(float(t["high"]), float(e["gate"])) if key == "boost" else float(t["high"])
	if key == "dose":
		most = maxf(80.0, float(now.max()) * 1.5)
	if brain >= 2:
		return [now.map(func(_v: float) -> float: return t["low"]), now.map(func(_v: float) -> float: return most)]
	var base: Array = Build.stock(stand.b["code"])[key]
	return [base.map(func(v: float) -> float: return maxf(t["low"], v - float(t["more"]))), base.map(func(v: float) -> float: return minf(most, v + float(t["more"])))]


func _chart(foot: VBoxContainer, b: Dictionary, e: Dictionary, brain: int) -> void:
	if not table in _tables(e):
		table = _tables(e)[0]
	var t: Dictionary = TABLES[table]
	if brain > 0:
		choices(foot, _tables(e).map(func(k: String) -> Array: return [k, TABLES[k]["name"]]), table, func(k: String) -> void:
			table = k
			bench.refresh())
	else:
		title(foot, t["name"], 14)
	_curve = Table.new()
	_curve.cols = e["cols"]
	_curve.values = (e[table] as Array).duplicate()
	var rim := _rims(table, _curve.values, brain)
	_curve.floors = rim[0]
	_curve.tops = rim[1]
	_curve.low = t["low"]
	_curve.high = maxf(1.0, ceilf(float(e["gate"]) * 2.0) / 2.0) if table == "boost" else (ceilf(maxf(40.0, float(_curve.values.max()) * 1.4) / 20.0) * 20.0 if table == "dose" else float(t["high"]))
	_curve.tick = 1.0 if table == "boost" and _curve.high > 3.0 else t["tick"]
	_curve.step = t["step"]
	_curve.stop = e["limit"]
	_curve.write = func(v: float) -> String: return write_of(table, v)
	_curve.custom_minimum_size.y = 150.0 if Plateforme.tight() else 200.0
	_curve.marks = (b.get("last", {}).get("rows", []) as Array).filter(func(r: Array) -> bool: return float(r[5]) > 1.5).map(func(r: Array) -> float: return float(r[0]))
	if brain == 0:
		_curve.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_curve.focus_mode = Control.FOCUS_NONE
		_curve.modulate = Color(1, 1, 1, 0.6)
	else:
		_curve.moved.connect(func() -> void:
			_map()[table] = _curve.values.duplicate()
			_changed())
	foot.add_child(_curve)
	_advise()
	if not Plateforme.tight():
		foot.add_child(UIKit.wrapped(t["help"], 13))
	if brain > 0:
		var key := "Régime en milliers de tours."
		if easy():
			key += "  Vert : zone conseillée."
		if not _curve.marks.is_empty():
			key += "  Triangles rouges : cliquetis au dernier passage."
		foot.add_child(UIKit.label(key, 12, UIKit.MUTED))


## Zone conseillée pour ce qui est monté.
func _advise() -> void:
	if _curve == null or not easy():
		return
	var e := _sheet()
	if int(e["brain"]) == 0:
		return
	var probe := e.duplicate()
	match table:
		"lam":
			var best: Array = Sim.auto_map(probe, 2.0)["lam"]
			_curve.band = [best.map(func(v: float) -> float: return v - 0.03), best.map(func(v: float) -> float: return v + 0.02)]
		"adv":
			if e["oil"]:
				var best: Array = Sim.auto_map(probe, 0.0)["adv"]
				_curve.band = [best.map(func(v: float) -> float: return maxf(0.0, v - 3.0)), best.map(func(v: float) -> float: return v + 2.0)]
			else:
				_curve.band = [Sim.auto_map(probe, 5.0)["adv"], Sim.auto_map(probe, 0.8)["adv"]]
		"dose":
			_curve.band = [Sim.smoke_dose(probe, 1.55), Sim.smoke_dose(probe, 1.25)]
		"boost":
			_curve.band = _safe_boost(probe)
	_curve.queue_redraw()


## Plus forte pression que ces pièces supportent, colonne par colonne, avec une avance adaptée.
func _safe_boost(e: Dictionary) -> Array:
	var tops := []
	for k in 8:
		var rpm: float = clampf(e["cols"][k], 700.0, minf(float(e["limit"]), Build.safe_revs(e)))      # au-delà, c'est le régime qui casse, pas la pression
		var good := 0.0
		var v := 0.1
		while v <= float(e["gate"]) + 0.01:
			var p := Sim.point(e, rpm, 1.0, v)
			var most := 0.0
			var force := Sim.strain(e, p)
			for id: String in force:
				if id != "soupapes" and id != "coussinets":
					most = maxf(most, force[id])
			if most > 0.95:
				break
			good = v
			v += 0.1
		tops.append(good)
	return [tops.map(func(_v: float) -> float: return 0.0), tops]


func _notes(box: VBoxContainer, b: Dictionary) -> void:
	var last: Dictionary = b.get("last", {})
	title(box, "Dernier passage au banc", 17)
	if last.is_empty():
		box.add_child(UIKit.wrapped("Aucun pour l'instant. Règle, essaie, corrige : c'est comme ça qu'on trouve les chevaux.", 15, UIKit.TEXT))
	else:
		box.add_child(UIKit.label("%d ch à %s tr/min" % [roundi(last["ch"]), Shops.spaced(roundi(last["ch_rpm"]))], 18))
		box.add_child(UIKit.label("%d Nm à %s tr/min" % [roundi(last["nm"]), Shops.spaced(roundi(last["nm_rpm"]))], 15))
		advice(box, bench, b, last)
	box.add_child(UIKit.button("Aller au banc", bench.go.bind("Essayer"), true, 16))


## Lignes de conseils, chacune avec un bouton qui mène au bon endroit.
static func advice(box: VBoxContainer, bench_: Control, b: Dictionary, last: Dictionary) -> void:
	for a: Array in Advice.read(b, last):
		box.add_child(UIKit.label(Advice.TAGS[a[0]], 12, [GOOD, FAIR, BAD][a[0]]))
		box.add_child(UIKit.wrapped(a[1], 14, UIKit.TEXT))
		if a[2] != "":
			var name_: String = "Régler" if str(a[2]).begins_with("map:") else "Voir : %s" % str(Build.slot(b, a[2]).get("name", a[2])).to_lower()
			box.add_child(UIKit.button(name_, bench_.lead_to.bind(a[2]), true, 13))


func _to_part(id: String) -> void:
	bench.lead_to(id)


func tick(delta: float) -> void:
	if _advice_wait > 0.0:
		_advice_wait -= delta
		if _advice_wait <= 0.0:
			_advise()
	if _curve != null and stand.run != null:
		var now := stand.run.rpm if stand.turning() else -1.0
		if absf(now - _curve.cursor) > 15.0:
			_curve.cursor = now
			_curve.queue_redraw()
