extends Node
## Pour la voiture du joueur : triangles, ombre portée et niveaux de détail de chaque pièce.
func _ready() -> void:
	State.save_path = "user://lods.json"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 5: await get_tree().physics_frame
	main._on_new_game("citadine", Humanoid.random_look())
	main._set_driving(true)
	for k in 30: await get_tree().physics_frame
	var total := {}
	for mi: MeshInstance3D in main.car.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree(): continue
		var mesh := mi.mesh as ArrayMesh
		if mesh == null: continue
		var t := 0
		var lods := []
		for s in mesh.get_surface_count():
			t += mesh.surface_get_array_index_len(s) / 3
			var d := RenderingServer.mesh_get_surface(mesh.get_rid(), s)
			for l: Dictionary in d.get("lods", []):
				var bytes: int = (l.index_data as PackedByteArray).size()
				lods.append("%.4f:%d" % [l.edge_length, bytes / (2 if d.vertex_count <= 65536 else 4) / 3])
		var sh := mi.cast_shadow
		total[sh] = total.get(sh, 0) + t
		print("%-52s %6d tri ombre %d  %s" % [main.car.get_path_to(mi), t, sh, " ".join(lods.slice(0, 5))])
	print("par type d'ombre ", total)
	get_tree().quit()
