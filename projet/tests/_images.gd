extends Node3D
## Le monde seul, à toute heure et par tous les temps : juger la lumière, les matières et les reflets sans lancer une partie.
## Arguments : dossier, puis nom:x,y,z:x,y,z:angle:heure:temps[:qualité[:voiture,x,z,cap]]   (hauteurs au-dessus du sol)
## SONDES=1 calcule les reflets de l'atelier et du village (lent). NEUVE=1 : la voiture a toutes ses pièces, phares compris.

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	RenderingServer.render_loop_enabled = false
	var world := World.new()
	add_child(world)
	world.build()
	var view := View3D.new()
	add_child(view)
	view.env = world.environment
	view.sun = world.sun
	if OS.get_environment("SONDES") == "":
		for probe in world.find_children("*", "ReflectionProbe", true, false):
			probe.visible = false
	var cam := Camera3D.new()
	cam.near = 0.05
	cam.far = 12000.0
	add_child(cam)
	cam.make_current()
	world.weather.camera = cam
	world.weather.running = false
	var car: ParkedCar = null
	for n in range(1, args.size()):
		var q := args[n].split(":")
		var at := q[1].split_floats(",")
		var to := q[2].split_floats(",")
		var level := int(q[6]) if q.size() > 6 else Graphics.BALANCED
		Graphics.apply(level, view, world.environment, world.sun)
		world.scenery.set_quality(level)
		if car != null:
			car.free()
			car = null
		if q.size() > 7:
			var c := q[7].split(",")
			car = ParkedCar.new()
			add_child(car)
			if OS.get_environment("NEUVE") != "":
				car.setup(c[0], State.stock_slots(c[0], 1.0), State.wreck_look(c[0]), [])
			else:
				car.setup(c[0], State.wreck_slots(c[0]), State.wreck_look(c[0]), State.wreck_impacts(c[0]))
			var x := float(c[1])
			var z := float(c[2])
			car.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(float(c[3]))), Vector3(x, world.ground_at(x, z), z))
			car.model.set_signals(true, false, false)
		cam.global_position = Vector3(at[0], world.ground_at(at[0], at[2]) + at[1], at[2])
		cam.look_at(Vector3(to[0], world.ground_at(to[0], to[2]) + to[1], to[2]))
		cam.fov = float(q[3])
		world.weather.set_hour(float(q[4]))
		world.weather.choose(q[5], true)
		world.region.track(cam.global_position)
		for i in 30:
			await get_tree().process_frame
		# le ciel et sa lumière ambiante se calculent d'un coup, sinon il faut trente images pour passer du jour à la nuit
		world.environment.sky.process_mode = Sky.PROCESS_MODE_QUALITY
		RenderingServer.render_loop_enabled = true
		for i in 2:
			await RenderingServer.frame_post_draw
		world.environment.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		for i in int(OS.get_environment("IMAGES")) if OS.get_environment("IMAGES") != "" else 6:
			await RenderingServer.frame_post_draw
		print("VUE %s : %d appels, %d triangles" % [q[0], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
		view.sub.get_texture().get_image().save_jpg("%s/%s.jpg" % [args[0], q[0]], 0.93)
		RenderingServer.render_loop_enabled = false
	OS.kill(OS.get_process_id())
