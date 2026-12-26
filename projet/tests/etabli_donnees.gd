extends Node
## Ce que possède le joueur à l'établi : montage, démontage, étagère, pleins, devis de Marcel, records, sauvegarde.
const Yard := preload("res://scripts/motor/motor_yard.gd")
const Build := preload("res://scripts/motor/motor_build.gd")
const Specs := preload("res://scripts/motor/motor_specs.gd")
const Run := preload("res://scripts/motor/motor_run.gd")
const Dyno := preload("res://scripts/motor/motor_dyno.gd")

var _bad := 0


func check(what: String, ok: bool, seen: Variant = "") -> void:
	if not ok:
		_bad += 1
	print(("ok      " if ok else "ÉCHEC   ") + what + ("" if ok or str(seen) == "" else "   (%s)" % str(seen)))


func _ready() -> void:
	State.motor = {}
	var b := Yard.current()
	check("Marcel offre un moteur en morceaux", b.get("code", "") == "e7f" and b["parts"].size() == 1, b.get("code", ""))
	check("ses pièces sont sur l'étagère", Yard.shelf().size() == Build.slots(b).size() - 1 - 3, Yard.shelf().size())
	check("il ne démarre pas", Run.new(b).why_not() != "")
	check("on ne peut d'abord poser que les coussinets", Yard.ready_slots(b) == ["coussinets"], Yard.ready_slots(b))
	# montage à la main, dans l'ordre proposé
	var steps := 0
	while not Yard.ready_slots(b).is_empty() and steps < 60:
		steps += 1
		var open := Yard.ready_slots(b).filter(func(id: String) -> bool: return not Yard.spares(b, id).is_empty())
		if open.is_empty():
			break
		Yard.mount(b, open[0], Yard.take(Yard.spares(b, open[0])[0]))
	check("tout se remonte dans l'ordre", Build.missing(b).is_empty(), Build.missing(b))
	check("l'étagère est vide", Yard.shelf().is_empty(), Yard.shelf().size())
	check("il manque l'huile et l'eau", Build.dry(b) == [true, true], Build.dry(b))
	var seized := _live(b.duplicate(true), 1.0, 9.0)
	check("sans huile, il casse vite", seized["broken"] != "", seized)
	b["wet"] = [1, 1]
	var alive := _live(b, 0.25, 20.0)
	check("avec le plein, il tourne", alive["on"] and b["broken"] == "", alive)
	var run := Run.new(b)
	var d := _pull(run)
	check("il fait ses chevaux au banc", d.peak["ch"] > 44.0 and d.peak["ch"] < 62.0, d.peak["ch"])
	var won := Yard.note(b, d.peak)
	check("premier passage : trois records", won.size() == 3, won)
	check("le même passage ne bat plus rien", Yard.note(b, d.peak).is_empty())
	check("le moteur retient sa courbe", Yard.note_engine(b, d.peak, d.rows) and b["top"]["rows"].size() > 40, b.get("top", {}).size())
	# démontage
	var chain := Build.above(b, "joint")
	check("sous la culasse, il faut tout retirer avant", "culasse" in chain and chain.back() == "culasse", chain)
	for id: String in chain + ["joint"]:
		Yard.unmount(b, id)
	check("le démontage vide l'eau, pas l'huile", Build.dry(b) == [false, true], Build.dry(b))
	check("chaque pièce attend sur l'étagère", Yard.shelf().size() == chain.size() + 1, Yard.shelf().size())
	var rows := Yard.plan_rest(b)
	check("Marcel remonte tout, sans rien acheter", rows.size() == chain.size() + 1 and rows.all(func(r: Array) -> bool: return r[1] >= 0), rows)
	check("sur le moteur offert, c'est gratuit", Yard.rest_price(b, rows) == 0, Yard.rest_price(b, rows))
	Yard.do_rest(b, rows)
	check("il est de nouveau complet", Build.missing(b).is_empty() and Yard.shelf().is_empty(), Yard.shelf().size())
	# un bloc nu acheté, complété par Marcel avec du neuf
	var bare := Yard.make_deal("2jz", "nu")
	Yard.add_engine(bare)
	rows = Yard.plan_rest(bare)
	var bill := Yard.rest_price(bare, rows)
	Yard.do_rest(bare, rows)
	check("un bloc nu se complète avec du neuf", Build.missing(bare).is_empty() and bill > 2000, bill)
	check("sans turbo d'origine sur l'étagère, il n'en ajoute pas", not Build.has(bare, "turbo"))
	# prix
	for code: String in Specs.ENGINES:
		var whole := Build.fresh(code)
		var new_ := 0
		for id: String in whole["parts"]:
			new_ += Build.price(whole, id, whole["parts"][id]["opt"])
		var used := Yard.make_deal(code, "complet", _luck())
		if Yard.worth(used) >= Yard.deal_price(code, "complet") or Yard.worth(Yard.make_deal(code, "fatigue", _luck())) >= Yard.deal_price(code, "fatigue") \
				or Yard.worth(Yard.make_deal(code, "nu", _luck())) >= Yard.deal_price(code, "nu"):
			check("revendre aussitôt %s ne rapporte rien" % code, false, [Yard.deal_price(code, "complet"), Yard.worth(used), Yard.deal_price(code, "fatigue"),
				Yard.worth(Yard.make_deal(code, "fatigue", _luck())), Yard.deal_price(code, "nu"), Yard.worth(Yard.make_deal(code, "nu", _luck()))])
		var strip := 0
		for id: String in used["parts"]:
			var p: Dictionary = used["parts"][id].duplicate()
			p["id"] = id
			p["code"] = code
			strip += Yard.shelf_value(p)
		if strip >= Yard.deal_price(code, "complet"):
			check("vendre %s en pièces ne rapporte rien" % code, false, [strip, Yard.deal_price(code, "complet")])
	check("prix vérifiés sur %d moteurs" % Specs.ENGINES.size(), true)
	# sauvegarde
	var before := JSON.stringify(State.motor)
	State.motor = JSON.parse_string(before)
	var again := Yard.current()
	check("la partie enregistrée se relit", Build.missing(again).is_empty() and again["code"] == "2jz" and Yard.own().size() == 2, again["code"])
	check("les réglages relus donnent le même moteur", absf(float(Build.result(again)["ch"]) - float(Build.result(bare)["ch"])) < 0.5)
	Yard.remove_engine(1)
	check("vendu, l'autre revient sur le banc", Yard.current()["code"] == "e7f")
	print("%d échec(s)" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)


func _luck() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 4
	return r


func _live(b: Dictionary, gas: float, time: float) -> Dictionary:
	var run := Run.new(b)
	run.start()
	var t := 0.0
	while t < time:
		run.gas = gas if t > 2.0 else 0.0
		run.tick(1.0 / 120.0)
		t += 1.0 / 120.0
	return {"on": run.on, "broken": b["broken"], "rpm": run.rpm}


func _pull(run: Run) -> Dyno:
	run.water = 85.0
	run.oil = 90.0
	run.start()
	for i in 360:
		run.tick(1.0 / 120.0)
	var d := Dyno.new(run)
	d.begin()
	for i in 4000:
		d.tick(1.0 / 120.0)
		run.tick(1.0 / 120.0)
		if d.stage in ["fini", "casse"]:
			break
	return d
