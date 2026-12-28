extends Node
## Outil : cherche la plus grosse puissance que chaque moteur peut donner sans rien casser. -- <part> <parts> [atmo] [codes…]

const Specs := preload("res://scripts/motor/motor_specs.gd")
const Build := preload("res://scripts/motor/motor_build.gd")
const Sim := preload("res://scripts/motor/motor_sim.gd")

var natural := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var part := int(args[0])
	var parts := int(args[1])
	natural = "atmo" in args
	var only := Array(args.slice(2)).filter(func(a: String) -> bool: return a != "atmo")
	var k := 0
	for code: String in Specs.ENGINES:
		k += 1
		if k % parts == part and (only.is_empty() or code in only):
			_climb(code)
	get_tree().quit()


func _climb(code: String) -> void:
	var s: Dictionary = Specs.ENGINES[code]
	var b := Build.fresh(code)
	for id: String in ["turbo", "echangeur", "decharge"]:
		if natural:
			b["parts"].erase(id)
		elif not b["parts"].has(id):
			b["parts"][id] = Build.new_part(b, id, "t46" if id == "turbo" else "origine")
	b["parts"]["calculateur"] = Build.new_part(b, "calculateur", "libre")
	# on part de pièces de course partout : grimper une par une ne trouverait pas les accords de plusieurs pièces
	for row: Array in [["bloc", "chemise"], ["coussinets", "course"], ["vilebrequin", "masse"], ["bielles", "forgees"], ["pistons", "forges"], ["segments", "nitrure"], ["pompe_huile", "renforcee"],
			["carter", "sec"], ["joint", "acier"], ["goujons", "goujons"], ["culasse", "elargies" if Specs.rotary(s) else "course"], ["soupapes", "titane"], ["cames", "c264" if Specs.diesel(s) else "c280"],
			["injecteurs", "x4"], ["pompe", "double"], ["allumage", "froides" if Specs.diesel(s) else "bobines"], ["collecteur", "direct"], ["ligne", "inox76"], ["refroidissement", "course"],
			["admission", "plenum"], ["echangeur", "eau"], ["decharge", "externe"], ["distribution", "reglable"]]:
		if b["parts"].has(row[0]) and row[1] in Build.options(b, row[0]):
			b["parts"][row[0]] = Build.new_part(b, row[0], row[1])
	var plan := {"boost": 0.0 if natural else 0.6, "limit": float(s["red"]) * 1.12, "cam": 0.0, "dose": 1.25}
	var best := _score(b, plan)
	for turn in 4:
		var before := best
		for id: String in Build.slots(b):
			if id in ["calculateur", "cache"] or not b["parts"].has(id):
				continue
			var keep: Dictionary = b["parts"][id]
			for opt: String in Build.options(b, id):
				b["parts"][id] = Build.new_part(b, id, opt)
				var now := _score(b, plan)
				if now > best + 0.01:
					best = now
					keep = b["parts"][id]
			b["parts"][id] = keep
		for f: String in (["gazole"] if Specs.diesel(s) else ["sp98", "e85", "course"]):
			var was: String = b["fuel"]
			b["fuel"] = f
			var now := _score(b, plan)
			if now > best + 0.01:
				best = now
			else:
				b["fuel"] = was
		for row: Array in [["boost", 0.1, 3.8], ["limit", 100.0, float(s["red"]) * 1.35], ["cam", 1.0, 10.0], ["dose", -0.03, 1.6]]:
			if natural and row[0] == "boost":
				continue
			for way: float in [1.0, -1.0]:
				while true:
					var was: float = plan[row[0]]
					plan[row[0]] = was + float(row[1]) * way
					if plan[row[0]] > row[2] or (row[0] == "boost" and plan["boost"] < 0.0) or (row[0] == "dose" and plan["dose"] < 1.0) or (row[0] == "cam" and plan["cam"] < -10.0):
						plan[row[0]] = was
						break
					var now := _score(b, plan)
					if now > best + 0.01:
						best = now
					else:
						plan[row[0]] = was
						break
		if best - before < 0.5:
			break
	var e := _ready_engine(b, plan)
	var p := Sim.peaks(Sim.sweep(e, 1500.0, e["limit"], 40))
	var cost := 0
	var list := []
	for id: String in b["parts"]:
		if b["parts"][id]["opt"] != "origine":
			cost += Build.price(b, id, b["parts"][id]["opt"])
			list.append(id.substr(0, 6) + "=" + b["parts"][id]["opt"])
	print("%-8s %4.0f ch à %5.0f (origine %4.0f, × %.1f) | %4.0f Nm | %.1f bar %s λg %.2f cam %.0f | %6d € | %s" % [code, p["ch"], p["ch_rpm"], s["ch"][0], p["ch"] / s["ch"][0], p["nm"], plan["boost"], b["fuel"],
		plan["dose"], plan["cam"], cost, " ".join(list)])


func _ready_engine(b: Dictionary, plan: Dictionary) -> Dictionary:
	b["map"] = {}
	b["cam"] = plan["cam"]
	var e := Build.expand(b)
	e["blind"] = 0.0
	var bar := minf(plan["boost"], e["gate"])
	e["boost"] = e["cols"].map(func(_r: float) -> float: return bar)
	e["limit"] = plan["limit"]
	var m := Sim.auto_map(e, 0.5)
	e["lam"] = m["lam"]
	e["adv"] = m["adv"]
	if e["oil"]:
		e["dose"] = Sim.smoke_dose(e, plan["dose"])
	return e


func _score(b: Dictionary, plan: Dictionary) -> float:
	var e := _ready_engine(b, plan)
	var top := 0.0
	for r: Dictionary in Sim.sweep(e, float(e["limit"]) * 0.45, e["limit"], 12):
		top = maxf(top, r["ch"])
		var st := Sim.strain(e, r)
		for id: String in st:
			top -= maxf(0.0, float(st[id]) - 0.98) * 4000.0
		top -= maxf(0.0, float(r["knock"]) - 0.3) * 60.0
	return top
