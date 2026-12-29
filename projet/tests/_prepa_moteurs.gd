extends Node
## Outil : puissance, réglages et efforts de quelques préparations connues.

const Build := preload("res://scripts/motor/motor_build.gd")
const Sim := preload("res://scripts/motor/motor_sim.gd")


func _ready() -> void:
	_show("2jz d'origine", _made("2jz", {}))
	_show("2jz, turbo 62, bas moteur d'origine, 1,2 bar", _made("2jz", {"turbo": "t62", "injecteurs": "x4", "pompe": "debit", "calculateur": "libre", "echangeur": "frontal", "decharge": "externe",
		"ligne": "inox76", "collecteur": "direct", "allumage": "bobines", "joint": "acier"}, 1.2))
	_show("2jz forgé, turbo 84, 2,2 bar, E85", _made("2jz", {"turbo": "t84", "injecteurs": "x7", "pompe": "double", "calculateur": "libre", "echangeur": "frontal", "decharge": "externe",
		"ligne": "inox76", "collecteur": "direct", "allumage": "bobines", "joint": "acier", "goujons": "goujons", "pistons": "forges_bas", "bielles": "forgees", "cames": "c280", "soupapes": "ressorts",
		"culasse": "course", "coussinets": "trimetal", "pompe_huile": "renforcee", "admission": "plenum", "volant": "course"}, 2.2, "e85"))
	_show("sr20det, turbo 54, 1,3 bar, forgé", _made("sr20det", {"turbo": "t54", "injecteurs": "x4", "pompe": "debit", "calculateur": "libre", "echangeur": "frontal", "decharge": "externe",
		"ligne": "inox76", "collecteur": "direct", "allumage": "bobines", "joint": "acier", "pistons": "forges", "bielles": "forgees", "cames": "c264", "soupapes": "ressorts", "goujons": "goujons"}, 1.3))
	_show("k20a atmo préparé", _made("k20a", {"cames": "c280", "culasse": "course", "admission": "papillons", "collecteur": "direct", "ligne": "inox63", "filtre": "cornets", "pistons": "forges_haut",
		"soupapes": "titane", "bielles": "forgees", "injecteurs": "x2", "calculateur": "libre", "pompe_huile": "renforcee"}, 0.0, "sp98", 9400.0))
	_show("xu9ja + turbo 40, 0,45 bar, calculateur d'origine", _made("xu9ja", {"turbo": "t40", "echangeur": "origine", "decharge": "origine"}, 0.45, "", 0.0, false))
	_show("xu9ja + turbo 40, 0,5 bar, réglé", _made("xu9ja", {"turbo": "t40", "echangeur": "frontal", "decharge": "externe", "calculateur": "libre", "injecteurs": "x2", "pompe": "debit", "joint": "epais", "pistons": "forges_bas"}, 0.5))
	_show("om606 pompe agrandie, turbo 62", _made("om606", {"turbo": "t62", "injecteurs": "x4", "pompe": "double", "calculateur": "libre", "echangeur": "frontal", "decharge": "externe", "ligne": "inox76",
		"collecteur": "direct"}, 2.2))
	_show("13b, turbo 62 seul, 1,0 bar, lumières élargies", _made("13b", {"turbo": "t62", "injecteurs": "x4", "pompe": "debit", "calculateur": "libre", "echangeur": "frontal", "decharge": "externe",
		"ligne": "inox76", "collecteur": "direct", "allumage": "bobines", "culasse": "elargies", "segments": "course"}, 1.0))
	_show("c1j, turbo 40, 1,4 bar, forgé", _made("c1j", {"turbo": "t40", "injecteurs": "x4", "pompe": "debit", "calculateur": "libre", "echangeur": "frontal", "decharge": "externe", "ligne": "inox63",
		"allumage": "bobines", "pistons": "forges", "bielles": "forgees", "joint": "acier", "goujons": "goujons", "cames": "c264"}, 1.4))
	_show("1gz, double turbo 54, 0,9 bar", _made("1gz", {"turbo": "t54x2", "injecteurs": "x4", "pompe": "double", "calculateur": "libre", "echangeur": "frontal", "decharge": "externe", "ligne": "inox76",
		"collecteur": "direct", "allumage": "bobines", "joint": "acier"}, 0.9))
	_show("4g63t forgé, turbo 62, 2,0 bar, E85", _made("4g63t", {"turbo": "t62", "injecteurs": "x7", "pompe": "double", "calculateur": "libre", "echangeur": "frontal", "decharge": "externe", "ligne": "inox76",
		"collecteur": "direct", "allumage": "bobines", "joint": "acier", "goujons": "goujons", "pistons": "forges", "bielles": "forgees", "cames": "c280", "soupapes": "ressorts", "vilebrequin": "masse"}, 2.0, "e85", 8800.0))
	_show("e7f, tout atmo", _made("e7f", {"cames": "c280", "culasse": "polie", "filtre": "sport", "ligne": "inox63", "collecteur": "direct", "pistons": "forges_haut", "injecteurs": "x2", "calculateur": "libre",
		"soupapes": "ressorts"}, 0.0, "sp98", 7200.0))
	_show("2jz d'origine, usé à 40 %", _made("2jz", {}, 0.0, "", 0.0, false, 0.4))
	get_tree().quit()


static func _made(code: String, parts: Dictionary, boost := 0.0, fuel := "", limit := 0.0, mapped := true, cond := 1.0) -> Dictionary:
	var b := Build.fresh(code, cond)
	for id: String in parts:
		b["parts"][id] = Build.new_part(b, id, parts[id])
	if fuel != "":
		b["fuel"] = fuel
	if mapped and parts.has("calculateur"):
		var m := Build.base_map(b, 1.5)
		if boost > 0.0:
			m["boost"] = m["boost"].map(func(_v: float) -> float: return boost)
			b["map"] = m
			var e := Build.expand(b)
			var again := Sim.auto_map(e, 1.5)
			m["adv"] = again["adv"]
			m["lam"] = again["lam"]
			if e["oil"]:
				m["dose"] = Sim.smoke_dose(e, 1.22)
		if limit > 0.0:
			m["limit"] = limit
		b["map"] = m
	return b


func _show(title: String, b: Dictionary) -> void:
	var e := Build.expand(b)
	var rows := Sim.sweep(e, 1500.0, e["limit"], 40)
	var p := Sim.peaks(rows)
	var worst := {}
	var knock := 0.0
	for r: Dictionary in rows:
		knock = maxf(knock, r["knock"])
		var st := Sim.strain(e, r)
		for id: String in st:
			worst[id] = maxf(worst.get(id, 0.0), st[id])
	var tops := []
	for id: String in worst:
		if worst[id] > 0.8:
			tops.append("%s %.2f" % [id, worst[id]])
	print("%-50s %4.0f ch à %5.0f | %4.0f Nm à %5.0f | cliquetis %.1f | efforts : %s" % [title, p["ch"], p["ch_rpm"], p["nm"], p["nm_rpm"], knock, ", ".join(tops)])
	if OS.has_environment("DETAIL"):
		for r: Dictionary in Sim.sweep(e, maxf(1000.0, float(e["limit"]) * 0.25), e["limit"], 9):
			print("    %5.0f tr %4.0f Nm %4.0f ch | %.2f bar λ %.2f avance %.1f (idéal %.1f limite %.1f) cliq %.1f %4.0f °C air %.0f °C débit %.2f ve %.2f turbo %.2f raté %.2f" % [r["rpm"], r["nm"], r["ch"],
				r["boost"], r["lam"], r["adv"], r["best"], r["limit"], r["knock"], r["egt"], r["warm"], r["duty"], r["ve"], r["fill"], r["skip"]])
