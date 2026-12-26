extends Node
## Captures : le jeu vu sur chaque machine, une seule partie pour toutes.
## xvfb-run … godot --path . res://tests/_machines.tscn -- <dossier/préfixe> <image,image…>

var main: Node
var out := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	State.save_path = "user://machines.json"
	Plateforme.service.erase(State.save_path)
	_run.call_deferred()


func wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func become(id: String) -> void:
	Plateforme.choose(id)
	Plateforme._swap()
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Plateforme.profile.screen
	await wait(8)
	Plateforme._measure()
	await wait(4)


func shot(title: String) -> void:
	await wait(20)
	RenderingServer.render_loop_enabled = true
	await wait(7)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + title + ".png")
	RenderingServer.render_loop_enabled = false
	print("image %s  %s  images de matières %d Mo, vidéo %d Mo, mémoire %d Mo" % [title, get_window().size,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576, OS.get_static_memory_usage() / 1048576])


func closed() -> void:
	if main.modal != null:
		main.modal.close()
	get_tree().paused = false
	await wait(10)


func foot() -> void:
	main._set_driving(false)
	main.avatar.global_position = main.car.global_transform * Vector3(-1.5, 0.05, 0.2)
	main.camera.yaw = main.car.global_rotation.y + 0.5
	await wait(20)


func wheel() -> void:
	main.car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-30, 0.1, 93)))
	main._set_driving(true)
	await wait(25)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var wanted: Array[String] = []
	for title in args[1].split(","):
		if not FileAccess.file_exists(out + title + ".png"):
			wanted.append(title)
	get_tree().current_scene = null
	RenderingServer.render_loop_enabled = false
	await become(wanted[0].get_slice("-", 0))
	get_tree().change_scene_to_file("res://main.tscn")
	await wait(30)
	main = get_tree().current_scene
	for probe: Node3D in get_tree().root.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	main.view.max_pixels = float(args[2]) if args.size() > 2 else 2.6e5
	main.view.resize()
	var now := ""
	for title in wanted:
		var id := title.get_slice("-", 0)
		var what := title.get_slice("-", 1)
		if id != now:
			await closed()
			await become(id)
			now = id
		if what != "accueil" and not main.playing:
			main._on_new_game("citadine", Humanoid.random_look())
			await wait(60)
			main.world.weather.set_hour(10.0)
			State.tips_seen.append_array(["controls", "welcome"])
			main.hud._tip_queue.clear()
		if what != "accueil":
			await closed()
		match what:
			"pied":
				await foot()
			"volant":
				await wheel()
			"nuit":
				main.world.weather.set_hour(22.5)
				await wheel()
				await wait(60)
			"atelier":
				await foot()
				main._open_workshop("Électricité")
				main.modal._select("headlight_l")
				await wait(70)
			"vis":
				await foot()
				main._open_workshop("Électricité")
				main.modal._select("headlight_l")
				await wait(40)
				main.modal._begin("headlight_l", -1)
				await wait(70)
			"pause":
				main._open_pause()
			"commandes":
				main._open_pause()
				main._pause_controls(main.modal)
			"carte":
				main._open_map()
			"amis":
				main._open_online()
			"clavier":
				main._open_online()
				await wait(10)
				Plateforme.open_keyboard(main.modal.find_children("*", "LineEdit", true, false)[0])
			"perso":
				await foot()
				main._edit_person()
				await wait(60)
		await shot(title)
		for c in get_tree().root.get_children():
			if c is ClavierEcran:
				c.queue_free()
		if what == "perso":
			for e in main._modal_layer.get_children():
				if e is CharacterEditor:
					e._finish()
	OS.kill(OS.get_process_id())
