extends Node
## Triangles (détail maximal) des objets situés dans le champ de la caméra, par nom.
func _ready() -> void:
	State.save_path = "user://compte.json"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 4:
		await get_tree().process_frame
	main._on_new_game("citadine", Humanoid.random_look())
	for i in 40:
		await get_tree().process_frame
	var cam := Camera3D.new()
	add_child(cam)
	cam.far = 9000.0
	cam.fov = 62.0
	cam.global_position = Vector3(-26, 2.2, 10)
	cam.rotation.y = deg_to_rad(270)
	cam.current = true
	await get_tree().process_frame
	var planes := cam.get_frustum()
	var sums := {}
	for mi: GeometryInstance3D in main.find_children("*", "GeometryInstance3D", true, false):
		if not mi.is_visible_in_tree():
			continue
		var mesh: Mesh = null
		var times := 1
		if mi is MeshInstance3D:
			mesh = mi.mesh
		elif mi is MultiMeshInstance3D and mi.multimesh:
			mesh = mi.multimesh.mesh
			times = mi.multimesh.instance_count if mi.multimesh.visible_instance_count < 0 else mi.multimesh.visible_instance_count
		if mesh == null:
			continue
		var box := mi.global_transform * mi.get_aabb()
		var seen := true
		for p in planes:
			var corner := Vector3(box.position.x if p.normal.x > 0 else box.end.x, box.position.y if p.normal.y > 0 else box.end.y, box.position.z if p.normal.z > 0 else box.end.z)
			if p.is_point_over(corner):
				seen = false
				break
		var d := cam.global_position.distance_to(box.get_center())
		if not seen or (mi.visibility_range_end > 0.0 and d > mi.visibility_range_end) or d < mi.visibility_range_begin:
			continue
		var n := 0
		for i in mesh.get_surface_count():
			var a: Array = mesh.surface_get_arrays(i)
			n += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null and a[Mesh.ARRAY_INDEX].size() > 0 else a[Mesh.ARRAY_VERTEX].size()) / 3
		var key := str(mi.get_parent().name).left(18) + " / " + str(mi.name).rstrip("0123456789").left(26)
		var row: Array = sums.get(key, [0, 0, 0, 0])
		row[0] += n * times
		row[1] += 1
		row[2] += mesh.get_surface_count()
		row[3] += n * times if mi.cast_shadow != 0 else 0
		sums[key] = row
	var rows := []
	for k in sums:
		rows.append([sums[k][0], sums[k][1], sums[k][2], sums[k][3], k])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	for r in rows.slice(0, 45):
		print("%8d tri %4d objets %4d surfaces  %8d avec ombre  %s" % r)
	OS.kill(OS.get_process_id())
