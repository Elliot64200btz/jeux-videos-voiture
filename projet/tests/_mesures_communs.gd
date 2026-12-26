extends Node
## Encombrement de chaque pièce commune : godot … _mesures_communs.tscn -- [bibliothèque]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var lib: MeshLibrary = load("res://assets/moteurs/%s.res" % (args[0] if args.size() > 0 else "communs"))
	var names: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/moteurs/palette.json"))["noms"]
	for id in lib.get_item_list():
		var b := lib.get_item_mesh(id).get_aabb()
		if args.size() > 1:                 # matières de chaque pièce
			var seen := {}
			for c: Color in (lib.get_item_mesh(id) as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
				seen[names[roundi(c.a * 255.0)]] = true
			print("%-20s %s" % [lib.get_item_name(id), ", ".join(seen.keys())])
			continue
		print("%-20s x %6.3f %6.3f  y %6.3f %6.3f  z %6.3f %6.3f" % [lib.get_item_name(id), b.position.x, b.end.x, b.position.y, b.end.y, b.position.z, b.end.z])
	get_tree().quit()
