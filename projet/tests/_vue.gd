extends Node
## Partie réelle, photographiée. Arguments : x,z,cap,heure,temps,voiture,vue,vitesse (km/h) ; vue : 0-3 caméra, p à pied, m menu
var main: Node

func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://vue.json"
	DirAccess.remove_absolute(State.save_path)
	var first := args[1].split(",")
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 4:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	if OS.get_environment("REFLETS") != "" or first.size() > 8 and first[8] == "reflets":
		for i in 9:
			await RenderingServer.frame_post_draw       # reflets calculés de jour
	else:
		for probe in main.world.find_children("*", "ReflectionProbe", true, false):
			probe.visible = false
	RenderingServer.render_loop_enabled = false
	main._on_new_game(first[5] if first.size() > 5 else "citadine", Humanoid.random_look())
	if OS.get_environment("PATROUILLE") != "":
		main.police._place_patrol(int(OS.get_environment("PATROUILLE")))
	if OS.get_environment("ECHELLE") != "":
		main.view.sub.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		main.view.sub.scaling_3d_scale = float(OS.get_environment("ECHELLE"))
		main.view.sub.msaa_3d = Viewport.MSAA_4X
	for n in range(1, args.size()):
		var a := args[n].split(",")
		var x := float(a[0])
		var z := float(a[1])
		var car: GameCar = main.car
		main.world.weather.running = false
		main.world.weather.set_hour(float(a[3]) if a.size() > 3 else 16.2)
		main.world.weather.choose(a[4] if a.size() > 4 else "clair", true)
		var view: String = a[6] if a.size() > 6 else "0"
		car.look["rust"] = 0.05
		car.look["dirt"] = 0.15
		car.refresh_look()
		var at := Transform3D(Basis(Vector3.UP, deg_to_rad(float(a[2]))), Vector3(x, main.world.ground_at(x, z) + 0.15, z))
		car.teleport(at)
		for slot in ["headlight_l", "headlight_r", "taillight_l", "taillight_r"]:
			car.model.slots[slot] = State.make_part(slot, "std", 1.0)
		car.refresh_parts()
		car.set_lights(false)
		car.set_lights(main.world.night > 0.3 or main.world.rain > 0.2)
		if not view in ["p", "c", "r"]:
			main._set_driving(true)
			main.camera.car_view = int(view)
			main.camera.snap()
			var speed := float(a[7]) / 3.6 if a.size() > 7 else 0.0
			car.linear_velocity = -car.global_basis.z * speed
		main.hud.visible = a.size() > 8
		if view in ["p", "r"]:
			# à pied, la voiture garée derrière ; "r" : regard seul, à hauteur d'yeux
			var aim := Basis(Vector3.UP, deg_to_rad(float(a[2])))
			car.teleport(Transform3D(aim, Vector3(x, main.world.ground_at(x, z) + 0.15, z) + aim * Vector3(3.0, 0, 6.5)))
			main._set_driving(false)
			main.avatar.global_position = Vector3(x, main.world.ground_at(x, z) + 0.05, z)
			main.avatar.body.rotation.y = deg_to_rad(float(a[2]))
			main.camera.yaw = deg_to_rad(float(a[2]))
			main.camera.pitch = deg_to_rad(float(a[7])) if a.size() > 7 else -0.05
			main.camera.snap()
		await wait(1.6)
		if view == "r":
			var look := Camera3D.new()
			add_child(look)
			look.fov = 62.0
			look.far = 9000.0
			look.global_position = Vector3(x, main.world.ground_at(x, z) + 1.65, z)
			look.rotation = Vector3(deg_to_rad(float(a[7])) if a.size() > 7 else 0.0, deg_to_rad(float(a[2])), 0)
			look.current = true
			main.avatar.visible = false
		if view == "c":
			var eye := Camera3D.new()
			add_child(eye)
			eye.fov = 45.0
			eye.far = 9000.0
			eye.global_position = car.global_transform * Vector3(3.6, 1.1, -3.4)
			eye.look_at(car.global_transform * Vector3(0, 0.55, -0.2))
			eye.current = true
		RenderingServer.render_loop_enabled = true
		var shots := int(OS.get_environment("IMAGES")) if OS.get_environment("IMAGES") != "" else 12
		var t0 := Time.get_ticks_msec()
		for i in shots:
			await RenderingServer.frame_post_draw
		print("  %.1f s par image" % ((Time.get_ticks_msec() - t0) / 1000.0 / shots))
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, ("v" + args[n]).replace(",", "_").replace("-", "m")])
		if OS.get_environment("ESSAIS") != "":
			for what in ["sans_halo", "formes"]:
				main.world.environment.glow_enabled = what != "sans_halo"
				main.view.sub.mesh_lod_threshold = 0.577 if what == "formes" else 1.0
				for i in 4:
					await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, ("v" + args[n]).replace(",", "_").replace("-", "m"), what])
		if OS.get_environment("COMPARE") != "":
			for q in OS.get_environment("COMPARE").split(","):
				Graphics.apply(int(q), main.view, main.world.environment, main.world.sun)
				main.view.sub.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
				main.view.sub.scaling_3d_scale = 1.0
				main.view.sub.msaa_3d = Viewport.MSAA_4X
				for i in 4:
					await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/%s_q%s.png" % [out, ("v" + args[n]).replace(",", "_").replace("-", "m"), q])
		print("VUE ", args[n], " appels ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " triangles ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		RenderingServer.render_loop_enabled = false
		for extra in get_children():
			if extra is Camera3D:
				extra.queue_free()
		main.camera.cam.current = true
		main.avatar.visible = true
	OS.kill(OS.get_process_id())
