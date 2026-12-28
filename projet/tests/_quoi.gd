extends "res://tests/boulots.gd"
## Ce qui occupe un endroit. Arguments : x,z,rayon…


func _ready() -> void:
	await begin("user://test_quoi.json")
	await go(Vector3(490, 4.1, 212), 0.5)
	await wait(3.0)
	for arg in OS.get_cmdline_user_args():
		var a := arg.split_floats(",")
		var q := PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = a[2]
		q.shape = ball
		q.transform.origin = Vector3(a[0], main.world.ground_at(a[0], a[1]) + a[2] + 0.5, a[1])
		q.collision_mask = 7
		for hit in main.get_world_3d().direct_space_state.intersect_shape(q):
			var who: CollisionObject3D = hit["collider"]
			var shape: Node3D = who.shape_owner_get_owner(who.shape_find_owner(hit["shape"]))
			print("ok ", arg, " ", who.get_path(), " ", shape.name, " ", shape.global_position, " ", (shape as CollisionShape3D).shape)
	print("--- 0 échec(s) ---")
	OS.kill(OS.get_process_id())
