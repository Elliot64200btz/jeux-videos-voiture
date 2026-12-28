extends Node
## Un moteur d'occasion laissé d'origine doit survivre au banc : effort maximal vu, sur plusieurs tirages.
const Yard := preload("res://scripts/motor/motor_yard.gd")
const Build := preload("res://scripts/motor/motor_build.gd")
const Sim := preload("res://scripts/motor/motor_sim.gd")
func _ready() -> void:
	for code: String in Build.Specs.ENGINES:
		var line := "%-9s" % code
		for kind: String in ["complet", "fatigue"]:
			var most := {}
			for i in 12:
				var luck := RandomNumberGenerator.new()
				luck.seed = i * 77 + 5
				var b := Yard.make_deal(code, kind, luck)
				var e := Build.expand(b)
				for p: Dictionary in Sim.sweep(e, 1500.0, e["limit"], 18):
					var f := Sim.strain(e, p, 100.0)
					for id: String in f:
						most[id] = maxf(most.get(id, 0.0), f[id])
			var ids := most.keys()
			ids.sort_custom(func(x: String, y: String) -> bool: return most[x] > most[y])
			line += "  | %s: %s" % [kind, "  ".join(ids.slice(0, 4).map(func(id: String) -> String: return "%s %.2f" % [id, most[id]]))]
		print(line)
	get_tree().quit()
