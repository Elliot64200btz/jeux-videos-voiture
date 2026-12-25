extends Node
## Photos de l'interface : tableau de bord, carte, pause, magasin.
var main: Node

func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame

func shot(name_: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OS.get_cmdline_user_args()[0], name_])
	print("photo ", name_)
	RenderingServer.render_loop_enabled = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://ecran.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 4:
		await get_tree().process_frame
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	main._on_new_game("sechs", Humanoid.random_look())
	await wait(0.5)
	State.races = 1
	main._set_driving(true)
	var car: GameCar = main.car
	for slot in car.slots:
		if car.slots[slot] == null and not slot in ["turbo", "spoiler"]:
			car.slots[slot] = State.make_part(slot, "std", 1.0)
	car.refresh_parts()
	for what in OS.get_cmdline_user_args().slice(1):
		match what:
			"route":
				car.teleport(Transform3D(Basis(Vector3.UP, PI / 2), Vector3(60, 0.1, 10)))
				main.camera.snap()
				car.start_engine()
				await wait(1.0)
				Input.action_press("throttle")
				await wait(4.0)
				car.toggle_lights()
				car.blink(1)
				await wait(0.2)
				await shot(what)
				Input.action_release("throttle")
			"carte":
				main._open_map()
				for i in 6:
					await get_tree().process_frame
				await shot(what)
				main.modal.close()
			"pause":
				main._open_pause()
				await get_tree().process_frame
				await shot(what)
				main.modal.close()
			"garage":
				car.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(-80, 0.12, 36)))
				await wait(0.3)
				main._open_garage()
				await get_tree().process_frame
				await shot(what)
				main.modal.close()
		await get_tree().process_frame
	OS.kill(OS.get_process_id())
