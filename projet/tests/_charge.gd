extends Node
## Qui coûte cher à l'image ? Compte les triangles en cachant chaque famille d'objets.
var main: Node

func shot() -> Array:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	return [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]

func _ready() -> void:
	var a := OS.get_cmdline_user_args()[1].split(",")
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://charge.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 4:
		await get_tree().process_frame
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	main._on_new_game("citadine", Humanoid.random_look())
	main.world.weather.set_hour(float(a[3]))
	var x := float(a[0])
	var z := float(a[1])
	main.car.teleport(Transform3D(Basis(Vector3.UP, deg_to_rad(float(a[2]))), Vector3(x, main.world.ground_at(x, z) + 0.15, z)))
	main._set_driving(true)
	main.camera.snap()
	for i in 120:
		await get_tree().physics_frame
	get_tree().paused = true
	var all: Array = await shot()
	print("TOTAL appels %d triangles %d" % all)
	var groups := {"circulation": main.traffic.cars, "ma voiture": [main.car], "passants": main.traffic.walkers, "décor (scenery)": [main.world.scenery], "région": [main.world.region], "lieux": [main.world.places], "soleil (ombres)": [main.world.sun]}
	for g in groups:
		var shown: Array = []
		for n in groups[g]:
			shown.append(n.visible)
			n.visible = false
		var less: Array = await shot()
		print("COUT %-18s appels %5d triangles %8d" % [g, all[0] - less[0], all[1] - less[1]])
		for i in shown.size():
			groups[g][i].visible = shown[i]
	var rows: Array = []
	for n in main.world.get_children():
		if n is Node3D and n.visible and not n in [main.world.scenery, main.world.region, main.world.places, main.world.sun] and n.find_children("*", "GeometryInstance3D", true, false).size() + (1 if n is GeometryInstance3D else 0) > 0:
			var tri := 0
			for m in n.find_children("*", "MeshInstance3D", true, false) + ([n] if n is MeshInstance3D else []):
				if m.mesh:
					for s in m.mesh.get_surface_count():
						var idx = m.mesh.surface_get_array_index_len(s) if m.mesh is ArrayMesh else 0
						tri += idx / 3
			rows.append([tri, n.name])
	rows.sort_custom(func(p, q): return p[0] > q[0])
	for r in rows.slice(0, 8):
		print("NOEUD ", r[1], " ", r[0], " triangles")
	OS.kill(OS.get_process_id())
