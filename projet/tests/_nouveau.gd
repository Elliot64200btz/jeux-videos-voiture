extends "res://tests/boulots.gd"
## Photos des nouveautés de la 0.5, en une seule partie. Arguments : dossier, puis les vues voulues, séparées par des virgules :
## tableau, livraison, tri, feu_jour, feu_nuit, carcasse, reglages, saut, portiere, volant, dessous, accueil, atelier, telephone

var out := ""


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	get_tree().node_added.connect(func(n: Node) -> void:
		if n is ReflectionProbe:             # chaque capteur recalcule tout le décor six fois : trop long sans carte graphique
			(n as ReflectionProbe).visible = false)
	await begin("user://photos_nouveau.json")
	State.money = 640
	State.tips_seen = ["welcome", "controls", "boulots", "junkyard", "bought", "garage", "workshop", "fire"]
	main.view.sub.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	main.view.sub.scaling_3d_scale = 1.0
	main.view.sub.msaa_3d = Viewport.MSAA_2X
	main.view.sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for what in args[1].split(","):
		await call(what)
	print("fini")
	OS.kill(OS.get_process_id())


func shot(n: String, settle := 0.3) -> void:
	await wait(settle)
	main.view.sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, n], 0.92)
	main.view.sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
	print("photo ", n, "  ", snappedf(Time.get_ticks_msec() / 1000.0, 0.1), " s, tuyaux ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH), " + ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE), " + ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW), " + ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION))


## Une caméra à part, posée où l'on veut.
func look(from: Vector3, to: Vector3, fov := 50.0) -> void:
	main.camera.set_process(false)
	var cam: Camera3D = main.camera.cam
	cam.fov = fov
	cam.global_position = from
	cam.look_at(to, Vector3.UP)


func normal_view() -> void:
	main.camera.set_process(true)


func close_modal() -> void:
	if main.modal != null:
		main.modal.close()
	await wait(0.2)


func on_foot(at: Vector3, yaw: float) -> void:
	if main.driving:
		main._set_driving(false)
	main.avatar.global_position = at
	main.avatar.velocity = Vector3.ZERO
	main.camera.yaw = yaw
	main.avatar.body.rotation.y = yaw


func tableau() -> void:
	on_foot(Jobs.BOARD + Vector3(-3.1, 0.1, 0.4), -1.29)       # devant l'affichage, tourné vers la cour
	await shot("tableau_1", 0.8)
	jobs.open_board()
	await shot("tableau_2", 0.4)
	await close_modal()


func livraison() -> void:
	main.world.weather.set_hour(7.4)
	jobs.start("bread")
	await wait(0.6)
	await close_modal()
	on_foot(Vector3(-20, 0.1, 47), -PI / 2)
	press("move_forward", true)
	await shot("livraison_1", 0.9)
	press("move_forward", false)
	jobs.stop("quitte")
	await close_modal()
	main.world.weather.set_hour(14.5)


func tri() -> void:
	main.world.weather.set_hour(10.0)
	on_foot(Vector3(86.0, 0.4, 285.0), PI)
	await wait(1.0)
	jobs.start("scrap")
	await wait(0.8)
	print("tri : ", jobs.current, "  fenêtre : ", main.modal)
	await shot("tri_0", 0.2)
	await close_modal()
	await shot("tri_1", 0.8)
	if jobs.current is ScrapJob:
		(jobs.current as ScrapJob)._take(0)
		await shot("tri_2", 0.8)
	jobs.stop("quitte")
	await close_modal()


func _burn(level: float) -> GameCar:
	var car: GameCar = main.car
	car.teleport(Transform3D(Basis(Vector3.UP, 0.5), Vector3(-30, 0.15, 90)))
	await wait(0.6)
	car.look["extinguisher"] = 1.0
	if not car.blaze.alight:
		car.blaze.ignite(car, "essai", level)
	car.blaze.level = level
	await wait(3.0)
	return car


func feu_jour() -> void:
	var car := await _burn(0.62)
	on_foot(car.global_transform * Vector3(-2.3, 0.1, -3.2), 0.0)
	press("interact", true)
	await wait(1.6)
	look(car.global_transform * Vector3(-5.6, 1.7, -6.2), car.global_transform * Vector3(0, 0.9, -0.6))
	await shot("feu_jour_poudre", 0.3)
	press("interact", false)
	look(car.global_transform * Vector3(7.5, 2.2, 7.5), car.global_transform * Vector3(0, 1.5, 0))
	await shot("feu_jour_loin", 0.8)
	normal_view()


func feu_nuit() -> void:
	main.world.weather.set_hour(22.6)
	var car := await _burn(0.85)
	on_foot(car.global_transform * Vector3(-4.6, 0.1, -3.6), 0.9)
	look(car.global_transform * Vector3(-6.4, 1.6, -5.4), car.global_transform * Vector3(0, 1.0, 0))
	await shot("feu_nuit", 0.6)
	normal_view()
	main.world.weather.set_hour(14.5)


func carcasse() -> void:
	var car := await _burn(0.95)
	for i in 60:
		if not car.blaze.alight:
			break
		await wait(1.0)
	look(car.global_transform * Vector3(-4.6, 1.8, -4.6), car.global_transform * Vector3(0, 0.6, 0))
	await shot("carcasse", 1.0)
	car.teleport(car.global_transform.translated(Vector3(9, 0.1, 0)))
	await shot("trace_au_sol", 1.0)
	normal_view()


func reglages() -> void:
	main.car.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(-72, 0.2, 40)))
	await wait(0.4)
	on_foot(main.car.global_transform * Vector3(-1.6, 0.1, -1.0), 0.0)
	main._open_workshop()
	await wait(0.6)
	await shot("atelier", 0.4)
	for b: Button in main.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text.begins_with("Réglages"):
			b.pressed.emit()
			break
	await shot("reglages", 0.5)


func saut() -> void:
	on_foot(Vector3(-20, 0.1, 60), -PI / 2)
	press("move_forward", true)
	press("run", true)
	await wait(1.2)
	press("jump", true)
	await wait(0.22)
	press("jump", false)
	var a: Node3D = main.avatar
	look(a.global_position + Vector3(0.8, 0.9, 3.4), a.global_position + Vector3(0.6, 0.9, 0))
	await shot("saut", 0.05)
	press("move_forward", false)
	press("run", false)
	normal_view()


func portiere() -> void:
	var car: GameCar = main.car
	car.teleport(Transform3D(Basis(Vector3.UP, 0.4), Vector3(-30, 0.15, 90)))
	main._set_driving(true)
	await wait(0.8)
	main._alight()
	await wait(0.62)
	look(car.global_transform * Vector3(-3.6, 1.5, -2.4), car.global_transform * Vector3(-0.6, 0.8, 0.2))
	await shot("portiere", 0.02)
	await wait(1.6)
	normal_view()


func volant() -> void:
	var car: GameCar = main.car
	car.teleport(Transform3D(Basis(Vector3.UP, 0.4), Vector3(-30, 0.15, 90)))
	main._set_driving(true)
	await wait(1.0)
	look(car.global_transform * Vector3(-2.0, 1.25, -1.5), car.global_transform * Vector3(-0.3, 0.85, 0.15), 42.0)
	await shot("volant_dehors", 0.3)
	look(car.global_transform * Vector3(-2.2, 0.25, -2.0), car.global_transform * Vector3(0, 0.35, 0.0), 45.0)
	await shot("volant_dessous", 0.3)
	normal_view()
	main.camera.mode = "hood"
	main.camera.next_view()
	await shot("volant_dedans", 0.8)
