extends Node
## Cinquième banc : la 0.3.1 avec sa correction, réglages définitifs.
var main: Node
var sub: SubViewport


func settle(seconds: float) -> void:
	var t := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t < seconds * 1000000.0:
		await get_tree().process_frame


func measure(title: String) -> void:
	await get_tree().process_frame
	for i in 6:
		RenderingServer.force_draw(false, 0.016)
	var begin := Time.get_ticks_usec()
	var n := 0
	while n < 4 or Time.get_ticks_usec() - begin < 380000:
		RenderingServer.force_draw(false, 0.016)
		n += 1
	print("%-30s %6.2f ms %5d appels %8d triangles" % [title, (Time.get_ticks_usec() - begin) / 1000.0 / n,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])


func capture(title: String) -> void:
	for i in 24:
		RenderingServer.force_draw(false, 0.016)
	sub.get_texture().get_image().save_jpg(OS.get_cmdline_user_args()[0] + "/" + title + ".jpg", 0.9)


func quality(level: int) -> void:
	Graphics.apply(level, main.view, main.world.environment, main.world.sun)
	main.world.scenery.set_quality(level)


func place(x: float, z: float, heading: float) -> void:
	get_tree().paused = false
	main.car.teleport(Transform3D(Basis(Vector3.UP, deg_to_rad(heading)), Vector3(x, main.world.ground_at(x, z) + 0.15, z)))
	main.camera.snap()
	await settle(1.0)
	get_tree().paused = true


func close_up(from: Vector3, to: Vector3) -> void:
	var t: Transform3D = main.car.global_transform
	main.camera.cam.global_transform = Transform3D(Basis.looking_at(t.basis * (to - from), Vector3.UP), t * from)


func _ready() -> void:
	State.save_path = "user://banc.json"
	main = load("res://main.tscn").instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await get_tree().process_frame
	print("BANC5 échelle %.2f, démarrage %d ms" % [Graphics.scale_of(1), Time.get_ticks_msec()])
	await settle(1.0)
	main._on_new_game("coupe", Humanoid.random_look())
	await settle(0.5)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main._set_driving(true)
	sub = main.view.sub
	quality(1)
	var i: int = main.world.start_index
	var path: PackedVector3Array = main.world.race_path
	var ahead: Vector3 = path[(i + 1) % path.size()] - path[i]
	await place(path[i].x, path[i].z, rad_to_deg(atan2(-ahead.x, -ahead.z)))
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("fenêtre ", get_window().size, " image ", sub.size, " formes ", sub.mesh_lod_threshold)
	await measure("équilibrée")
	capture("5_depart")
	sub.scaling_3d_scale = 0.62
	await measure("  finesse 0,62")
	sub.scaling_3d_scale = 0.67
	main.view.glow = 2
	await measure("  halo de jour")
	quality(0)
	await measure("élevée")
	capture("5_elevee")
	quality(2)
	await measure("légère")
	quality(1)
	for spot in [["village", -20.0, 11.0, 90.0], ["casse", 45.0, -13.0, -62.0], ["campagne", 228.0, 402.0, 0.0], ["col", 838.0, -467.0, 40.0]]:
		await place(spot[1], spot[2], spot[3])
		await measure(spot[0])
	close_up(Vector3(-2.4, 1.5, 3.2), Vector3(0, 0.7, 0))
	capture("5_plantes")
	main.world.weather.running = false
	main.world.weather.set_hour(22.5)
	main.world.weather.choose("pluie", true)
	await place(-20.0, 11.0, 90.0)
	await measure("village, nuit et pluie")
	capture("5_nuit")
	close_up(Vector3(1.9, 1.5, -2.6), Vector3(0, 0.95, -0.2))
	capture("5_vitre")
	print("BANC5 FINI")
	DirAccess.remove_absolute(State.save_path)
	get_tree().quit()
