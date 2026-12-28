extends Node3D
## Le village seul, sans partie : photos rapides d'un endroit. Arguments : dossier, heure, puis x,y,z,vers x,y,z,angle[,nom]
## MAISON=n : cette maison est la mienne, garage ouvert, voiture dedans. GROUPE : scène ajoutée (script res://…).

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	RenderingServer.render_loop_enabled = false
	var world := World.new()
	add_child(world)
	world.build()
	var view := View3D.new()
	add_child(view)
	Graphics.apply(int(OS.get_environment("QUALITE")) if OS.get_environment("QUALITE") != "" else Graphics.HIGH, view, world.environment, world.sun)
	world.scenery.set_quality(Graphics.HIGH)
	for probe in world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	var cam := Camera3D.new()
	cam.near = 0.05
	cam.far = 12000.0
	add_child(cam)
	cam.make_current()
	world.weather.camera = cam
	world.weather.running = false
	world.weather.set_hour(float(args[1]))
	world.weather.choose("clair", true)
	if OS.get_environment("MAISON") != "":
		var i := int(OS.get_environment("MAISON"))
		world.homes.settle(i, "Élodie")
		world.homes.hold_open(i, true)
		var car := ParkedCar.new()
		add_child(car)
		car.setup("citadine", State.wreck_slots("citadine"), State.wreck_look("citadine"), State.wreck_impacts("citadine"))
		car.global_transform = world.homes.bay(i) if OS.get_environment("DEHORS") == "" else world.homes.drive(i)
	if OS.get_environment("GROUPE") != "":
		var extra: Node = load(OS.get_environment("GROUPE")).new()
		add_child(extra)
		extra.call("photo", world)
	for i in 100:
		world.homes._process(0.03)
	for n in range(2, args.size()):
		var a := args[n].split(",")
		var at := Vector3(float(a[0]), float(a[1]), float(a[2]))
		cam.global_position = at
		cam.look_at(Vector3(float(a[3]), float(a[4]), float(a[5])), Vector3.UP)
		cam.fov = float(a[6])
		world.region.track(at)
		for i in 40:
			await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		for i in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [args[0], a[7] if a.size() > 7 else "lieu%d" % n], 0.92)
		RenderingServer.render_loop_enabled = false
		print("VUE ", n)
	OS.kill(OS.get_process_id())
