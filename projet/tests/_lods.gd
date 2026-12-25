extends Node
## Niveaux de détail gardés à l'import : triangles et erreur (mm) de chaque niveau. Arguments : <voiture> <pièces,…>
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var root: Node = (load("res://assets/cars/%s.glb" % args[0]) as PackedScene).instantiate()
	var total := 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: ArrayMesh = node.mesh
		for s in mesh.get_surface_count():
			var d: Dictionary = RenderingServer.mesh_get_surface(mesh.get_rid(), s)
			var wide := 4 if int(d["vertex_count"]) > 65535 else 2
			total += mesh.surface_get_array_index_len(s) / 3
			if args.size() > 1 and not str(node.name) in args[1].split(","):
				continue
			var row := "%s/%s : %d" % [node.name, mesh.surface_get_material(s).resource_name, mesh.surface_get_array_index_len(s) / 3]
			for lod in d.get("lods", []):
				row += " | %d à %.2f mm" % [(lod["index_data"] as PackedByteArray).size() / wide / 3, float(lod["edge_length"]) * 1000.0]
			print(row)
	print("total ", total, " triangles au plus fin")
	get_tree().quit()
