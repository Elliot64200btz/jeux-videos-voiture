extends Node
## Vérifie le calcul des vrais moteurs : d'origine ils donnent leurs chiffres, bien préparés ils tiennent, mal réglés ils cassent.

const Specs := preload("res://scripts/motor/motor_specs.gd")
const Parts := preload("res://scripts/motor/motor_parts.gd")
const Build := preload("res://scripts/motor/motor_build.gd")
const Sim := preload("res://scripts/motor/motor_sim.gd")
const Run := preload("res://scripts/motor/motor_run.gd")
const Dyno := preload("res://scripts/motor/motor_dyno.gd")
const STEP := 1.0 / 60.0

var bad := 0


func _ready() -> void:
	for code: String in Specs.ENGINES:
		_stock(code)
	_assembly()
	_mistakes()
	_legends()
	_saved()
	print("%d échec(s)" % bad)
	get_tree().quit(1 if bad > 0 else 0)


func _check(ok: bool, text: String) -> void:
	if not ok:
		bad += 1
	if not ok or OS.has_environment("DETAIL"):
		print("ok     " if ok else "ÉCHEC  ", text)


## Au banc, un moteur d'origine et neuf : puissance et couple à 5 % près, sans cliquetis ni souffrance.
func _stock(code: String) -> void:
	var s: Dictionary = Specs.ENGINES[code]
	var b := Build.fresh(code)
	var run := Run.new(b)
	_check(run.start(), code + " démarre")
	var t := 0.0
	while t < 12.0:                      # ralenti, puis chauffe
		run.gas = 0.0 if t < 6.0 else 0.12
		run.tick(STEP)
		t += STEP
		if t > 5.0 and t < 5.0 + STEP:
			_check(absf(run.rpm - float(s["idle"])) < float(s["idle"]) * 0.25, "%s tient son ralenti : %.0f tr/min pour %.0f" % [code, run.rpm, s["idle"]])
	var dyno := Dyno.new(run)
	dyno.begin()
	t = 0.0
	while dyno.stage in ["depart", "tirage"] and t < 30.0:
		dyno.tick(STEP)
		run.tick(STEP)
		t += STEP
	var ch: float = dyno.peak["ch"] / s["ch"][0]
	var nm: float = dyno.peak["nm"] / s["nm"][0]
	_check(dyno.stage == "fini" and t > 5.0 and t < 16.0, "%s va au bout du passage en %.1f s (%s)" % [code, t, dyno.stage])
	_check(absf(ch - 1.0) < 0.06 and absf(nm - 1.0) < 0.06, "%s donne %.0f ch et %.0f Nm au lieu de %.0f et %.0f" % [code, dyno.peak["ch"], dyno.peak["nm"], s["ch"][0], s["nm"][0]])
	_check(dyno.knock < 1.0, "%s ne cliquette pas d'origine (%.1f)" % [code, dyno.knock])
	for id: String in dyno.worst:
		_check(dyno.worst[id] < 1.0, "%s : %s à %.2f de sa limite" % [code, id, dyno.worst[id]])
	t = 0.0
	run.gas = 1.0
	while t < 8.0 and run.on:            # rupteur à vide : bruyant, mais d'origine il tient
		run.tick(STEP)
		t += STEP
	_check(run.on, "%s tient 8 secondes au rupteur (%s)" % [code, b["broken"]])


## Démonter entièrement puis remonter dans l'ordre.
func _assembly() -> void:
	for code: String in ["2jz", "13b", "tdi", "c1j"]:
		var b := Build.fresh(code)
		var before := Build.result(b)
		var order := Build.above(b, "bloc")
		var kept := {}
		for id: String in order:
			_check(Build.above(b, id).is_empty(), "%s : rien ne bloque %s quand vient son tour" % [code, id])
			kept[id] = b["parts"][id]
			b["parts"].erase(id)
		_check(b["parts"].keys() == ["bloc"], "%s : il ne reste que le bloc (%s)" % [code, b["parts"].keys()])
		_check(not Run.new(b).start(), code + " démonté ne démarre pas")
		order.reverse()
		for id: String in order:
			_check(Build.needs(b, id).is_empty(), "%s : %s se remonte dans l'ordre inverse" % [code, id])
			b["parts"][id] = kept[id]
		_check(is_equal_approx(Build.result(b)["ch"], before["ch"]), code + " remonté donne la même puissance")
	for code: String in Specs.ENGINES:
		var b := Build.fresh(code)
		for id: String in Build.slots(b):
			for opt: String in Build.options(b, id):
				_check(Build.price(b, id, opt) >= 0 and Build.option(b, id, opt).has("name"), "%s %s %s a un nom et un prix" % [code, id, opt])


func _pull(b: Dictionary, hot := true) -> Dyno:
	var run := Run.new(b)
	run.start()
	var t := 0.0
	while t < 3.0:
		run.gas = 0.1
		run.tick(STEP)
		t += STEP
	if hot:
		run.water = 88.0
	var dyno := Dyno.new(run)
	for turn in 3:                       # trois passages de suite
		if not run.on:
			break
		dyno.begin()
		t = 0.0
		while dyno.stage in ["depart", "tirage"] and t < 30.0:
			dyno.tick(STEP)
			run.tick(STEP)
			t += STEP
	return dyno


func _with(code: String, parts: Dictionary) -> Dictionary:
	var b := Build.fresh(code)
	for id: String in parts:
		b["parts"][id] = Build.new_part(b, id, parts[id])
	return b


func _tuned(b: Dictionary, boost: float, limit := 0.0, spare := 1.5) -> Dictionary:
	b["map"] = Build.base_map(b, spare)
	if boost > 0.0:
		b["map"]["boost"] = b["map"]["boost"].map(func(_v: float) -> float: return boost)
	if limit > 0.0:
		b["map"]["limit"] = limit
	var e := Build.expand(b)
	var m := Sim.auto_map(e, spare)
	b["map"]["adv"] = m["adv"]
	b["map"]["lam"] = m["lam"]
	if e["oil"]:
		b["map"]["dose"] = Sim.smoke_dose(e, 1.25)
	return b


## Les erreurs classiques se paient.
func _mistakes() -> void:
	var b := _with("xu9ja", {"turbo": "t40", "echangeur": "origine", "decharge": "origine"})
	_pull(b)
	_check(b["broken"] == "pistons", "un turbo sans toucher au calculateur fait fondre un piston (« %s »)" % b["broken"])
	b = _tuned(_with("sr20det", {"turbo": "t54", "calculateur": "libre", "injecteurs": "x4", "pompe": "double", "decharge": "externe", "echangeur": "frontal", "allumage": "bobines", "ligne": "inox76"}), 2.2)
	b["fuel"] = "course"
	b = _tuned(b, 2.2)
	_pull(b)
	_check(b["broken"] != "", "2,2 bars sur un bas moteur d'origine : quelque chose casse (« %s »)" % b["broken"])
	b = Build.fresh("ea827")
	b["parts"]["distribution"]["teeth"] = 3
	var run := Run.new(b)
	run.start()
	for k in 240:
		run.gas = 1.0
		run.tick(STEP)
	_check(not run.on and b["broken"] == "soupapes", "distribution décalée de trois dents : les soupapes se tordent (« %s »)" % b["broken"])
	b = Build.fresh("ea827")
	b["parts"].erase("refroidissement")
	run = Run.new(b)
	run.start()
	for k in 60 * 240:
		run.gas = 0.9
		run.load_nm = 110.0 if run.rpm > 4000.0 else 0.0
		run.tick(STEP)
		if k > 120 and not run.on:
			break
	_check(b["broken"] == "joint" or b["broken"] == "pistons", "sans radiateur, il chauffe et casse (« %s », %.0f °C)" % [b["broken"], run.water])
	b = Build.fresh("m20b25")
	var good: float = Build.result(b)["ch"]
	b["parts"]["segments"]["gap"] = 0.9
	b["parts"]["pistons"]["gap"] = 0.14
	b["parts"]["soupapes"]["gap"] = 0.5
	_check(Build.result(b)["ch"] < good * 0.90, "des jeux trop grands coûtent de la puissance : %.0f ch au lieu de %.0f" % [Build.result(b)["ch"], good])
	b = Build.fresh("2jz")
	b["parts"]["goujons"]["nm"] = 0.45
	_check(Build.expand(b)["hold_gasket"] < Build.expand(Build.fresh("2jz"))["hold_gasket"] * 0.7, "une culasse mal serrée tient moins bien")


## Quelques préparations connues : la puissance attendue, et elles tiennent trois passages.
func _legends() -> void:
	var race := {"calculateur": "libre", "injecteurs": "x7", "pompe": "double", "decharge": "externe", "echangeur": "frontal", "allumage": "bobines", "ligne": "inox76", "collecteur": "direct",
		"joint": "acier", "goujons": "goujons", "pistons": "forges_bas", "bielles": "forgees", "coussinets": "course", "vilebrequin": "masse", "soupapes": "titane", "cames": "c280", "culasse": "course",
		"admission": "plenum", "pompe_huile": "renforcee", "refroidissement": "course", "volant": "course"}
	for row: Array in [["2jz", "t84", 2.3, 8000.0, 800.0, 1250.0], ["rb26", "t62x2", 2.0, 8800.0, 750.0, 1250.0], ["sr20det", "t62", 1.8, 8200.0, 480.0, 800.0], ["4g63t", "t62", 2.0, 8600.0, 520.0, 850.0]]:
		var parts := race.duplicate()
		parts["turbo"] = row[1]
		var b := _with(row[0], parts)
		b["fuel"] = "e85"
		b = _tuned(b, row[2], row[3])
		var dyno := _pull(b)
		_check(b["broken"] == "" and dyno.peak["ch"] > row[4] and dyno.peak["ch"] < row[5], "%s préparé : %.0f ch attendus entre %.0f et %.0f, et il tient (« %s »)" % [row[0], dyno.peak["ch"], row[4], row[5], b["broken"]])
	var b := _with("k20a", {"cames": "c280", "culasse": "course", "admission": "papillons", "collecteur": "direct", "ligne": "inox63", "filtre": "cornets", "pistons": "forges_haut", "soupapes": "titane",
		"bielles": "forgees", "injecteurs": "x2", "calculateur": "libre", "pompe_huile": "renforcee"})
	b = _tuned(b, 0.0, 9300.0)
	var dyno := _pull(b)
	_check(b["broken"] == "" and dyno.peak["ch"] > 255.0 and dyno.peak["ch"] < 320.0, "k20a atmosphérique préparé : %.0f ch, et il tient (« %s »)" % [dyno.peak["ch"], b["broken"]])
	b = _with("om606", {"turbo": "t62", "injecteurs": "x4", "pompe": "double", "calculateur": "libre", "echangeur": "frontal", "decharge": "externe", "ligne": "inox76", "collecteur": "direct"})
	b = _tuned(b, 2.2)
	dyno = _pull(b)
	_check(b["broken"] == "" and dyno.peak["ch"] > 300.0 and dyno.peak["ch"] < 520.0, "om606 pompe agrandie : %.0f ch, et il tient (« %s »)" % [dyno.peak["ch"], b["broken"]])


## Enregistré puis relu, le moteur est le même.
func _saved() -> void:
	var b := _tuned(_with("rb26", {"calculateur": "libre", "turbo": "t54x2", "injecteurs": "x2", "decharge": "externe", "cames": "c264", "distribution": "reglable"}), 1.2)
	b["cam"] = 3.0
	var again: Dictionary = JSON.parse_string(JSON.stringify(b))
	var one := Build.result(b)
	var two := Build.result(again)
	_check(absf(one["ch"] - two["ch"]) < 0.5, "relu depuis la sauvegarde : %.1f ch puis %.1f ch" % [one["ch"], two["ch"]])
