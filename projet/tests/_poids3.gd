extends Node
## Coût de plusieurs vues en une seule instance, puis mémoire occupée.
## Arguments : dossier inutilisé, puis « voiture:x,z,cap,heure,vue » …
var main: Node

func measure() -> Array:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	var out := [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]
	RenderingServer.render_loop_enabled = false
	return out

func _ready() -> void:
	seed(7)                                 # même tenue, même circulation : deux mesures se comparent
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://poids3.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 4:
		await get_tree().process_frame
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	var before := ""
	for arg in OS.get_cmdline_user_args().slice(1):
		var car: String = arg.get_slice(":", 0)
		var a: PackedStringArray = arg.get_slice(":", 1).split(",")
		if car != before:
			main._on_new_game(car, Humanoid.random_look())
			before = car
		main.world.weather.running = false
		main.world.weather.set_hour(float(a[3]))
		main.world.weather.choose("clair", true)
		var x := float(a[0])
		var z := float(a[1])
		main.car.teleport(Transform3D(Basis(Vector3.UP, deg_to_rad(float(a[2]))), Vector3(x, main.world.ground_at(x, z) + 0.15, z)))
		main._set_driving(true)
		main.camera.car_view = int(a[4])
		main.camera.snap()
		for i in 90:
			await get_tree().physics_frame
		var all: Array = await measure()
		main.car.visible = false
		var less: Array = await measure()
		main.jobs.yard.visible = false
		var bare: Array = await measure()
		main.jobs.yard.visible = true
		main.car.visible = true
		if OS.get_environment("DETAIL") != "":
			for c in main.traffic.cars:
				c.visible = false
			var calm: Array = await measure()
			main.world.city.visible = false
			var village: Array = await measure()
			for n in main.walkers:
				n.body.visible = false
			var empty: Array = await measure()
			for n in main.walkers:
				n.body.visible = true
			main.world.city.visible = true
			for c in main.traffic.cars:
				c.visible = true
			print("  dont la circulation %d appels, dont Grandval %d appels, dont les passants du village %d appels" % [all[0] - calm[0], calm[0] - village[0], village[0] - empty[0]])
		print("VUE %s : %d appels, %.2f M triangles ; dont ta voiture %d appels, %.2f M ; dont les patrons des boulots %d appels, %.2f M" % [arg, all[0], all[1] / 1e6,
			all[0] - less[0], (all[1] - less[1]) / 1e6, less[0] - bare[0], (less[1] - bare[1]) / 1e6])
	var mo := 1048576.0
	print("VIDEO %.0f Mo  textures %.0f Mo  tampons %.0f Mo  programme %.0f Mo" % [
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / mo,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / mo,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / mo,
		OS.get_static_memory_usage() / mo])
	OS.kill(OS.get_process_id())
