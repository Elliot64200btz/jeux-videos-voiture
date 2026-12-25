extends Node
## Ce que coûte chaque famille d'objets dans une vue donnée.
var main: Node

func measure() -> Array:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	var out := [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]
	RenderingServer.render_loop_enabled = false
	return out

func _ready() -> void:
	var a := OS.get_cmdline_user_args()[1].split(",")
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://poids.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 4:
		await get_tree().process_frame
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	print("charge")
	main._on_new_game("griffe", Humanoid.random_look())
	main.world.weather.running = false
	main.world.weather.set_hour(float(a[3]))
	main.world.weather.choose("clair", true)
	print("temps ok")
	var x := float(a[0])
	var z := float(a[1])
	main.car.teleport(Transform3D(Basis(Vector3.UP, deg_to_rad(float(a[2]))), Vector3(x, main.world.ground_at(x, z) + 0.15, z)))
	main._set_driving(true)
	main.camera.car_view = int(a[4])
	main.camera.snap()
	for i in 90:
		await get_tree().physics_frame
	print("en place")
	var all: Array = await measure()
	print("TOTAL ", all)
	var sun: DirectionalLight3D = main.world.find_children("*", "DirectionalLight3D", true, false)[0]
	sun.shadow_enabled = false
	var r: Array = await measure()
	print("ombres ", all[0] - r[0], " ", all[1] - r[1])
	sun.shadow_enabled = true
	var groups := {"voiture du joueur": [main.car], "voitures garées": main.street.cars, "circulation": main.traffic.cars, "passants": main.walkers + [main.marcel, main.gerard],
		"région": [main.world.region], "décor (herbe, arbres du village, objets)": [main.world.scenery], "lieux": [main.world.places]}
	groups["events"] = [main.events]
	groups["boutiques"] = [main.shops]
	groups["rassemblement"] = [main.meet]
	for g in groups:
		var was := []
		for n in groups[g]:
			was.append(n.visible if n is Node3D else true)
			if n is Node3D:
				n.visible = false
		r = await measure()
		print(g, " : ", all[0] - r[0], " appels, ", all[1] - r[1], " triangles")
		for i in groups[g].size():
			if groups[g][i] is Node3D:
				groups[g][i].visible = was[i]
	OS.kill(OS.get_process_id())
