extends Node
func _ready() -> void:
	var bad := 0
	for dir in ["res://scripts", "res://scripts/car", "res://scripts/world", "res://scripts/ui", "res://scripts/people", "res://scripts/net", "res://scripts/platform",
			"res://scripts/platform/profils", "res://scripts/platform/services", "res://scripts/platform/tactile", "res://tests"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				var s = load(dir + "/" + f)
				if s == null or not s.can_instantiate():
					bad += 1
					print("MAUVAIS ", dir, "/", f)
	print("VERIF ", bad)
	get_tree().quit(bad)
