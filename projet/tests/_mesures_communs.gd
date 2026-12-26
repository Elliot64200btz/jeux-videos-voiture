extends Node
## Encombrement de chaque pièce commune : godot … _mesures_communs.tscn -- [bibliothèque]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var lib: MeshLibrary = load("res://assets/moteurs/%s.res" % (args[0] if args.size() > 0 else "communs"))
	for id in lib.get_item_list():
		var b := lib.get_item_mesh(id).get_aabb()
		print("%-20s x %6.3f %6.3f  y %6.3f %6.3f  z %6.3f %6.3f" % [lib.get_item_name(id), b.position.x, b.end.x, b.position.y, b.end.y, b.position.z, b.end.z])
	get_tree().quit()
