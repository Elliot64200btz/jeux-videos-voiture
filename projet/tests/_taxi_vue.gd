extends Node3D
## Photos du film de l'arrivée, sans le reste du jeu. Arguments : dossier, puis « plan:part » (part du plan, 0 à 1)…
const Arrival := preload("res://scripts/story/arrival.gd")
const Story := preload("res://scripts/story/story.gd")

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	RenderingServer.render_loop_enabled = false
	var world := World.new()
	add_child(world)
	world.build()
	var view := View3D.new()
	add_child(view)
	Graphics.apply(int(OS.get_environment("QUALITE")) if OS.get_environment("QUALITE") != "" else Graphics.BALANCED, view, world.environment, world.sun)
	world.scenery.set_quality(int(OS.get_environment("QUALITE")) if OS.get_environment("QUALITE") != "" else Graphics.BALANCED)
	for probe in world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	State.story = {"step": "choix"}
	var row := Story.new()
	row.set_process(false)
	row._mine = -1
	add_child(row)
	for i in Story.CARS.size():
		row._heaps.append(null)
		row._park(i)
	var film: CineFilm = Arrival.Ride.new()
	add_child(film)
	film.setup(world)
	await film.load_cast()
	film.prepare(Humanoid.known(OS.get_environment("QUI") if OS.get_environment("QUI") != "" else "Inès"))
	for a in args.slice(1):
		var bits := a.split(":")
		var shot := int(bits[0])
		if bits.size() == 9:                     # vue libre : « 5:part:x:y:z:vers x:y:z:ouverture », le jeu à cet instant du film
			film.set_process(false)
			film._screen.visible = false
			film.cam.fov = float(bits[8])
			film.cam.look_at_from_position(Vector3(float(bits[2]), float(bits[3]), float(bits[4])), Vector3(float(bits[5]), float(bits[6]), float(bits[7])))
		elif not film.running or film.index != shot:
			film.play(shot)
		while bits.size() == 2 and film.running and film.index == shot and film._shot_time < float(film.shots[shot]["for"]) * float(bits[1]):
			await get_tree().process_frame
		get_tree().paused = true
		RenderingServer.render_loop_enabled = true
		for i in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/plan%d_%s.jpg" % [args[0], shot, bits[1]], 0.92)
		RenderingServer.render_loop_enabled = false
		get_tree().paused = false
		print("PLAN ", a, " ", film.cam.global_position)
	OS.kill(OS.get_process_id())
