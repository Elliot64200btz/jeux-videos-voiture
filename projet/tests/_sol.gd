extends Node3D
## Plan vu de dessus, d'après les collisions : où poser une caméra ou une voiture. Arguments : x0,z0,x1,z1,pas,fichier.png …


func _ready() -> void:
	var world := World.new()
	add_child(world)
	world.build()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state
	for arg in OS.get_cmdline_user_args():
		var v := arg.split(",")
		var step := float(v[4])
		var w := int((float(v[2]) - float(v[0])) / step)
		var h := int((float(v[3]) - float(v[1])) / step)
		var image := Image.create(w, h, false, Image.FORMAT_RGB8)
		for i in w:
			for j in h:
				var x := float(v[0]) + (i + 0.5) * step
				var z := float(v[1]) + (j + 0.5) * step
				var q := PhysicsRayQueryParameters3D.create(Vector3(x, 160, z), Vector3(x, -20, z), 1)
				var hit := space.intersect_ray(q)
				if hit.is_empty():
					image.set_pixel(i, j, Color(0.1, 0, 0.2))
					continue
				var kind := ""
				if not (hit["collider"] as Node).get_groups().is_empty():
					kind = String((hit["collider"] as Node).get_groups()[0])
				var over: float = (hit["position"] as Vector3).y - world.ground_at(x, z)
				var c: Color = {"Road": Color(0.32, 0.33, 0.36), "Dirt": Color(0.42, 0.33, 0.22), "Grass": Color(0.18, 0.34, 0.14)}.get(kind, Color(0.5, 0.2, 0.5))
				if over > 0.3:
					c = Color(0.95, 0.85, 0.3).lerp(Color(0.9, 0.2, 0.15), clampf(over / 6.0, 0.0, 1.0))
				image.set_pixel(i, j, c)
		image.save_png(v[5])
		print(v[5], " ", w, "x", h)
	OS.kill(OS.get_process_id())
