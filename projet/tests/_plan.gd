extends Node
## Plan ASCII des endroits libres : # obstacle, . libre. Arguments : x0,z0,x1,z1,pas …
func _ready() -> void:
	State.save_path = "user://test_plan.json"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().physics_frame
	main._on_new_game("citadine", Humanoid.random_look())
	for i in 60:
		await get_tree().physics_frame
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state if main is Node3D else main.world.get_world_3d().direct_space_state
	for a in OS.get_cmdline_user_args():
		var v := a.split_floats(",")
		print("PLAN ", a)
		var z := v[1]
		while z <= v[3]:
			var row := ""
			var x := v[0]
			while x <= v[2]:
				var q := PhysicsShapeQueryParameters3D.new()
				var s := CapsuleShape3D.new()
				s.radius = 0.3
				s.height = 1.6
				q.shape = s
				q.transform = Transform3D(Basis(), Vector3(x, main.world.ground_at(x, z) + 0.95, z))
				q.collision_mask = 3
				row += "." if space.intersect_shape(q, 1).is_empty() else "#"
				x += v[4]
			print("%7.1f " % z, row)
			z += v[4]
	OS.kill(OS.get_process_id())
