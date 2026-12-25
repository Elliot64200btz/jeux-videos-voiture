extends Node
## Compte les triangles de chaque voiture autour du départ, et des pièces de celle du joueur.
func tris(mi: MeshInstance3D) -> int:
	var n := 0
	for s in mi.mesh.get_surface_count():
		var a := (mi.mesh as ArrayMesh).surface_get_array_index_len(s) if mi.mesh is ArrayMesh else 0
		n += a / 3
	return n

func _ready() -> void:
	State.save_path = "user://poids_autos.json"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 5: await get_tree().physics_frame
	main._on_new_game("coupe", Humanoid.random_look())
	main._set_driving(true)
	var i: int = main.world.start_index
	var path: PackedVector3Array = main.world.race_path
	main.car.teleport(Transform3D(Basis.looking_at(path[(i + 1) % path.size()] - path[i], Vector3.UP), path[i] + Vector3.UP * 0.1))
	main.camera.snap()
	for k in 240: await get_tree().physics_frame
	var eye: Vector3 = main.camera.cam.global_position
	var cars := {}
	for mi: MeshInstance3D in main.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree(): continue
		var p: Node = mi
		var model: Node = null
		while p != null:
			if p is CarModel: model = p
			p = p.get_parent()
		if model == null: continue
		if not cars.has(model): cars[model] = {"n": 0, "t": 0, "parts": {}, "loin": 0}
		var t := tris(mi)
		if mi.visibility_range_end > 0.0 and eye.distance_to(mi.global_position) > mi.visibility_range_end:
			cars[model].loin += t
			continue
		if mi.visibility_range_begin > 0.0 and eye.distance_to(mi.global_position) < mi.visibility_range_begin:
			continue
		cars[model].n += 1
		cars[model].t += t
		cars[model].parts[str(model.get_path_to(mi)) + " [%d-%d]" % [mi.visibility_range_begin, mi.visibility_range_end]] = t
	var list := cars.keys()
	list.sort_custom(func(a: Node3D, b: Node3D) -> bool: return a.global_position.distance_to(eye) < b.global_position.distance_to(eye))
	for m: Node3D in list:
		print("%-22s %-10s %6.1f m  %3d objets %7d triangles (cachés loin %d)" % [m.get_parent().name, m.get("car_id") if "car_id" in m else "", m.global_position.distance_to(eye), cars[m].n, cars[m].t, cars[m].loin])
	var first: Dictionary = cars[main.car.model].parts
	var names := first.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return first[a] > first[b])
	for n in names.slice(0, 45):
		print("   %-60s %6d" % [n, first[n]])
	get_tree().quit()
