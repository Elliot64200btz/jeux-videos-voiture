extends Node
## Photos de ce qu'on fait à Grandval : entrée, terrasse, longue-vue, nacelle, course. Arguments : dossier, puis leurs noms.

const Tower := preload("res://scripts/world/city_tower.gd")

var main: Node
var out := ""
var eye: Camera3D


func wait(seconds: float) -> void:
	for i in maxi(1, int(seconds * 120.0)):
		await get_tree().physics_frame


func shot(label: String, at := Vector3.INF, to := Vector3.ZERO, fov := 62.0) -> void:
	eye.current = at != Vector3.INF
	if eye.current:
		eye.fov = fov
		eye.look_at_from_position(at, to)
	else:
		main.camera.cam.current = true
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, label])
	print("VUE ", label, " appels ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	RenderingServer.render_loop_enabled = false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://vue_ville.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(0.2)
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	main._on_new_game("sechs", Humanoid.known("Kévin"))
	await wait(0.4)
	main._set_driving(false)
	var w: Weather = main.world.weather
	w.running = false
	w.choose("clair", true)
	w.set_hour(16.0)
	State.money = 500
	eye = Camera3D.new()
	eye.far = 9000.0
	add_child(eye)
	var tower: Tower = main.world.city.tower
	var a: Node3D = main.avatar
	for what in args.slice(1):
		match what:
			"entree":
				tower.set_down(Tower.DOOR + Vector3(-3.0, 0, 7.0), 0.0)
				await wait(2.0)
				await shot("entree", Vector3(468.5, 6.0, 205.0), Vector3(478.0, 8.0, 189.0))
			"terrasse":
				tower.set_down(Tower.TOP + Vector3(-7.0, 0, 0.8), PI * 0.8)
				await wait(1.0)
				await shot("terrasse", Tower.TOP + Vector3(9.0, 1.9, 0.6), Tower.TOP + Vector3(-6.0, 0.8, 0.0), 70.0)
				await shot("terrasse_vue")
				w.set_hour(22.5)
				await wait(0.3)
				await shot("terrasse_nuit")
				w.set_hour(16.0)
			"longuevue":
				tower.set_down(Tower.TOP + Vector3(-13.0, 0, -8.0), PI * 0.5)
				tower._look(tower._glasses[6])
				await wait(0.6)
				await shot("longuevue")
				tower.stop_looking()
			"nacelle":
				main.jobs.start("tower")
				await wait(3.0)
				var c: Vector3 = main.jobs.current._cradle.global_position
				await shot("nacelle")
				await shot("nacelle_dehors", c + Vector3(-9.0, 5.0, 7.0), c + Vector3(0, 0.6, 0), 60.0)
				main.jobs.stop("choix")
				await wait(0.3)
			"course":
				main._set_driving(true)
				main.events.launch("grandval")
				for i in 80:
					await wait(0.1)
					if main.race.state == "countdown":
						break
				await wait(0.6)
				await shot("course")
				await shot("course_devant", Vector3(503, 6.0, 199.0), Vector3(470, 7.0, 203.0))
		print("       perso ", a.global_position)
	OS.kill(OS.get_process_id())
