extends Node
## Range les moteurs de l'établi : tableaux bruts de outils/moteurs_pieces.py -> res://assets/moteurs/<code>.res
## godot … _range_moteurs.tscn -- <dossier brut> [codes…]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var from := args[0]
	var out := "res://assets/moteurs/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	DirAccess.copy_absolute(from + "/palette.json", ProjectSettings.globalize_path(out + "palette.json"))
	var names := Array(args.slice(1))
	if names.is_empty():
		for f in DirAccess.get_files_at(from):
			if f.ends_with(".bin"):
				names.append(f.get_basename())
	var plans := {}
	if FileAccess.file_exists(out + "plans.json"):
		plans = JSON.parse_string(FileAccess.get_file_as_string(out + "plans.json"))
	for code: String in names:
		var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("%s/%s.json" % [from, code]))
		var raw := FileAccess.get_file_as_bytes("%s/%s.bin" % [from, code])
		var lib := MeshLibrary.new()
		var i := 0
		for key: String in info["mailles"]:
			var m: Dictionary = info["mailles"][key]
			var at := func(what: String) -> PackedByteArray: return raw.slice(int(m["ou"][what][0]), int(m["ou"][what][0]) + int(m["ou"][what][1]))
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = (at.call("pos") as PackedByteArray).to_vector3_array()
			a[Mesh.ARRAY_NORMAL] = (at.call("nor") as PackedByteArray).to_vector3_array()
			a[Mesh.ARRAY_COLOR] = (at.call("col") as PackedByteArray).to_color_array()
			if m["tuyaux"]:
				a[Mesh.ARRAY_TEX_UV] = (at.call("uv") as PackedByteArray).to_vector2_array()
			a[Mesh.ARRAY_INDEX] = (at.call("tri") as PackedByteArray).to_int32_array()
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES)
			lib.create_item(i)
			lib.set_item_name(i, key)
			lib.set_item_mesh(i, mesh)
			i += 1
		info.erase("mailles")
		plans[code] = info
		var path := out + code + ".res"
		ResourceSaver.save(lib, path, ResourceSaver.FLAG_COMPRESS)
		print("%-8s %2d pièces, %d ko" % [code, i, FileAccess.get_file_as_bytes(path).size() / 1024])
	var f := FileAccess.open(out + "plans.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(plans, "", true))
	f.close()
	get_tree().quit()
