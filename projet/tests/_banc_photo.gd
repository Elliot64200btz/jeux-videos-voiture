extends Node3D
## Photos et essai du banc moteur seul. -- <dossier> <code> <options> <régime|casse|passage> [vue]
const Stand := preload("res://scripts/motor/motor_stand.gd")
const Build := preload("res://scripts/motor/motor_build.gd")
const Yard := preload("res://scripts/motor/motor_yard.gd")
const Studio := preload("res://tests/_montage_photo.gd")


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1100, 688)
	add_child(Studio.studio())
	var b := Build.fresh(args[1])
	for word: String in args[2].split("+"):
		var w := word.split(":")
		if w.size() > 1 and w[1] == "-":
			b["parts"].erase(w[0])
		elif w.size() > 1:
			b["parts"][w[0]] = Build.new_part(b, w[0], w[1])
	State.motor = {}
	Yard.add_engine(b)
	var stand := Stand.new()
	add_child(stand)
	stand.set_process(false)                  # le temps n'avance que quand l'essai le demande, même si une photo prend une seconde
	stand.wake(true)
	if args.size() > 4:
		stand.look(args[4])
	stand.pulled.connect(func(d: Stand.Dyno) -> void: print("passage : %s, %.0f ch à %.0f, %.0f Nm à %.0f" % [d.stage, d.peak["ch"], d.peak["ch_rpm"], d.peak["nm"], d.peak["nm_rpm"]]))
	stand.broke.connect(func(slot: String) -> void: print("cassé : ", slot))
	print("départ : « %s »" % stand.start_engine())
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.fov = 40.0
	cam.look_at_from_position(Vector3(-2.1, 1.3, -1.9), Vector3(-0.25, 0.66, -0.55))
	var t := 0.0
	var spent := 0
	var frames := 0
	var next := 0
	while t < 14.0:
		if t > 2.5 and args[3] == "passage" and stand.dyno == null and next == 0:
			stand.pull()
			next = 1
		elif t > 2.5 and args[3] == "casse":
			stand.gas = 1.0
			if t > 5.0 and next == 0:
				next = 1
				stand.run.break_part("bielles")
		elif t > 2.5 and args[3] != "passage":
			stand.gas = 1.0 if fmod(t, 2.0) < 1.2 else 0.0
		var a := Time.get_ticks_usec()
		stand._process(1.0 / 60.0)
		spent += Time.get_ticks_usec() - a
		frames += 1
		t += 1.0 / 60.0
		if stand._burst > 0.45 and next < 3 and args[3] != "passage" and args[3] != "casse":
			next += 1
			await _shot("%s/%s_feu%d.jpg" % [args[0], args[1], next])
	print("%.0f tr/min, eau %.0f°, %.2f ms par image" % [stand.run.rpm, stand.run.water, spent / 1000.0 / frames])
	await _shot("%s/%s_fin.jpg" % [args[0], args[1]])
	OS.kill(OS.get_process_id())


func _shot(path: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 2:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(path, 0.92)
	RenderingServer.render_loop_enabled = false
