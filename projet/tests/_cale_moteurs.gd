extends Node
## Outil : cale le remplissage de chaque moteur pour qu'il donne la puissance et le couple annoncés, aux régimes annoncés.
## Usage : _cale_moteurs.tscn -- <part> <parts> [codes…]. Écrit une ligne « CAL {json} » par moteur ; outils/moteurs_fiches.py les range dans motor_specs.gd.

const Specs := preload("res://scripts/motor/motor_specs.gd")
const Build := preload("res://scripts/motor/motor_build.gd")
const Sim := preload("res://scripts/motor/motor_sim.gd")


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var part := int(args[0]) if args.size() > 0 else 0
	var parts := int(args[1]) if args.size() > 1 else 1
	var only := args.slice(2)
	var k := 0
	for code: String in Specs.ENGINES:
		k += 1
		if (k % parts == part or parts == 1) and (only.is_empty() or code in only):
			_fit(code)
	get_tree().quit()


## Ce qu'on cherche : [nom, valeur attendue, liberté].
func _unknowns(s: Dictionary) -> Array:
	var top: float = s["ch"][1]
	var low: float = s["nm"][1]
	if Specs.diesel(s):
		var guess := float(s["nm"][0]) * 4.0 * PI / 42.6e6 / 0.33 / Specs.count(s) * 1.0e6 * 1.12
		return [["mg0", guess * 0.62, guess * 0.3], ["mg1", guess * 0.55, guess * 0.3], ["ve", 0.88, 0.03]]
	var good := 0.86 if int(s["valves"]) == 2 else 0.95
	if s.has("air"):
		return [["ve", good, 0.12], ["fade", 0.85, 0.15], ["rc", top * 1.12, top * 0.15], ["tn", top * 0.80, top * 0.08]]
	return [["ve", good, 0.12], ["rc", top * 1.12, top * 0.20], ["tn", low * 1.10, low * 0.22]]


func _with(s: Dictionary, names: Array, x: Array) -> Dictionary:
	var out := s.duplicate()
	if Specs.diesel(s):
		out["rc"] = float(s["ch"][1]) * 1.35
		out["tn"] = float(s["ch"][1]) * 0.70
		out["fade"] = 0.9
		out["mg"] = [x[0], x[1]]
		out["ve"] = x[2]
		return out
	out["fade"] = 1.0
	for k in names.size():
		out[names[k][0]] = x[k]
	out["ve"] = clampf(out["ve"], 0.5, 1.35)
	out["fade"] = clampf(out["fade"], 0.35, 1.05)
	return out


func _cost(s: Dictionary, names: Array, x: Array) -> float:
	for k in names.size():
		if x[k] <= 0.0:
			return 1.0e6
	var e := Build.make_stock(_with(s, names, x), "x")
	var top: float = s["ch"][1]
	var low: float = s["nm"][1]
	var rows := Sim.sweep(e, maxf(900.0, low * 0.5), s["red"], 27)
	var p := Sim.peaks(rows)
	var out := pow(float(p["nm"]) / float(s["nm"][0]) - 1.0, 2.0) * 900.0 + pow(float(p["ch"]) / float(s["ch"][0]) - 1.0, 2.0) * 900.0
	out += pow(float(Sim.point(e, low)["nm"]) / float(s["nm"][0]) - 1.0, 2.0) * 700.0 + pow(float(Sim.point(e, top)["ch"]) / float(s["ch"][0]) - 1.0, 2.0) * 700.0
	out += pow((float(p["ch_rpm"]) - top) / top, 2.0) * 90.0 + pow((float(p["nm_rpm"]) - low) / top, 2.0) * 12.0
	if e["oil"]:                             # un diesel d'origine garde de l'air en trop, sinon il fume
		out += pow(maxf(0.0, 1.20 - float(Sim.point(e, low)["lam"])), 2.0) * 60.0 + pow(maxf(0.0, 1.25 - float(Sim.point(e, top)["lam"])), 2.0) * 60.0
	for k in names.size():
		out += pow((x[k] - names[k][1]) / names[k][2], 2.0) * 0.012
	return out


func _fit(code: String) -> void:
	var s: Dictionary = Specs.ENGINES[code]
	var names := _unknowns(s)
	var n := names.size()
	# méthode du simplexe : n + 1 essais qu'on déplace vers le meilleur
	var pts := []
	for k in n + 1:
		var x := names.map(func(u: Array) -> float: return u[1])
		if k > 0:
			x[k - 1] += names[k - 1][2] * 0.6
		pts.append([_cost(s, names, x), x])
	for step in 150:
		pts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		if pts[n][0] - pts[0][0] < 1.0e-5:
			break
		var mid := []
		for j in n:
			var sum := 0.0
			for k in n:
				sum += pts[k][1][j]
			mid.append(sum / n)
		var tried := _towards(s, names, mid, pts[n][1], -1.0)
		if tried[0] < pts[0][0]:
			var far := _towards(s, names, mid, pts[n][1], -2.0)
			pts[n] = far if far[0] < tried[0] else tried
		elif tried[0] < pts[n - 1][0]:
			pts[n] = tried
		else:
			var near := _towards(s, names, mid, pts[n][1], 0.5)
			if near[0] < pts[n][0]:
				pts[n] = near
			else:
				for k in range(1, n + 1):
					var x := []
					for j in n:
						x.append(lerpf(pts[0][1][j], pts[k][1][j], 0.5))
					pts[k] = [_cost(s, names, x), x]
	pts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var full := _with(s, names, pts[0][1])
	var e := Build.make_stock(full, code)
	var p := Sim.peaks(Sim.sweep(e, maxf(900.0, float(s["nm"][1]) * 0.5), s["red"], 60))
	var out := {"code": code, "ve": snappedf(full["ve"], 0.001), "rc": roundf(full["rc"] / 10.0) * 10.0, "tn": roundf(full["tn"] / 10.0) * 10.0, "fade": snappedf(full["fade"], 0.01)}
	if full.has("mg"):
		out["mg"] = [snappedf(full["mg"][0], 0.1), snappedf(full["mg"][1], 0.1)]
	print("CAL ", JSON.stringify(out))
	if OS.has_environment("DETAIL"):
		for r: Dictionary in Sim.sweep(e, maxf(900.0, float(s["nm"][1]) * 0.5), s["red"], 10):
			print("    %5.0f tr %4.0f Nm %4.0f ch | %.2f bar λ %.2f avance %.1f (idéal %.1f limite %.1f) cliquetis %.1f %4.0f °C air %.0f °C charge %.2f ve %.2f" % [r["rpm"], r["nm"], r["ch"],
				r["boost"], r["lam"], r["adv"], r["best"], r["limit"], r["knock"], r["egt"], r["warm"], r["duty"], r["ve"]])
	print("  %-8s %4.0f ch à %4.0f (vrai %4.0f à %4.0f) | %4.0f Nm à %4.0f (vrai %4.0f à %4.0f) | coût %.3f" % [code, p["ch"], p["ch_rpm"], s["ch"][0], s["ch"][1],
		p["nm"], p["nm_rpm"], s["nm"][0], s["nm"][1], pts[0][0]])


func _towards(s: Dictionary, names: Array, mid: Array, worst: Array, t: float) -> Array:
	var x := []
	for j in mid.size():
		x.append(mid[j] + (worst[j] - mid[j]) * t)
	return [_cost(s, names, x), x]
