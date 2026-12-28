extends "res://tests/boulots.gd"
## Cherche où une voiture tient sans rien toucher. Arguments : x0,x1,z0,z1,pas,cap …


func _ready() -> void:
	await begin("user://test_libre.json")
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	for a in OS.get_cmdline_user_args():
		var v := a.split_floats(",")
		main.avatar.global_position = Vector3((v[0] + v[1]) / 2.0, main.world.ground_at((v[0] + v[1]) / 2.0, (v[2] + v[3]) / 2.0) + 1.0, (v[2] + v[3]) / 2.0)
		await wait(1.0)
		print("zone ", a)
		var z := v[2]
		while z <= v[3]:
			var line := ""
			var x := v[0]
			while x <= v[1]:
				var box := BoxShape3D.new()
				box.size = Vector3(2.6, 1.2, 5.0)
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape = box
				q.transform = Transform3D(Basis(Vector3.UP, v[5]), Vector3(x, main.world.ground_at(x, z) + 1.0, z))
				q.collision_mask = 3
				line += "." if space.intersect_shape(q, 1).is_empty() else "#"
				x += v[4]
			print("%7.1f  %s" % [z, line])
			z += v[4]
	OS.kill(OS.get_process_id())
