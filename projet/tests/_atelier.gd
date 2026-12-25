extends Node
## Photos de l'atelier (temporaire). Arguments : dossier, voiture, étapes…
var main: Node

func wait(seconds: float) -> void:
	for i in int(seconds * 30.0):
		await get_tree().process_frame

func shot(name_: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OS.get_cmdline_user_args()[0], name_])
	print("photo ", name_)
	RenderingServer.render_loop_enabled = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://atelier.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 4:
		await get_tree().process_frame
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	var args := OS.get_cmdline_user_args()
	main._on_new_game(args[1], Humanoid.random_look())
	await wait(0.5)
	State.money = 5000
	State.add_to_inventory(State.make_part("spark_plugs", "sport", 1.0))
	State.add_to_inventory(State.make_part("headlight_r", "std", 0.8))
	State.add_to_inventory(State.make_part("tires", "sport", 0.9))
	State.add_to_inventory(State.make_part("door_l", "std", 0.9))
	var car: GameCar = main.car
	car.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(-80, 0.1, 38)))
	await wait(1.0)
	main._open_workshop()
	var w: Workshop = main.modal
	print("garage ", w.in_garage)
	await wait(1.6)
	for what in args.slice(2):
		if what.begins_with("="):
			w._begin(what.substr(1), State.inventory.find_custom(func(p): return p["type"] == what.substr(1)))
			Input.action_press("interact")
			for i in 400:
				await get_tree().process_frame
				if w._job.fly == 0.0 and w._job.bolts.size() > 1 and w._job.bolts[1]["in"] != w._job.bolts[1].goal and absf(w._job.bolts[1]["in"] - 0.5) < 0.35:
					break
			await shot("vis_" + what.substr(1))
			Input.action_release("interact")
			w._cancel_job()
			w.refresh()
		elif what.begins_with("-"):
			w._pick_tab(what.substr(1))
			await wait(1.6)
			await shot("piece_" + what.substr(1))
		else:
			what = what.replace("_", " ")
			if what == "Réglages moteur":
				State.slots["turbo"] = State.make_part("turbo", "std", 0.8)
				car.look["tune"] = {"mix": 3.0, "spark": 4.0, "boost": 0.1}
				car.retune()
			w._go(what)
			if what == "Peinture":
				w._try("paint", Color(0.02, 0.18, 0.62))
				w._try("stripes", 1)
				w._try("finish", "nacre")
				w.refresh()
			await wait(1.6)
			await shot("onglet_" + what)
			if what == "Autocollants":
				for kind in ["flammes", "numero", "texte", "gommard"]:
					w._add_sticker(kind)
				w._sticker = 2
				w._set_sticker("text", "LA PUCE", true)
				w._set_sticker("x", 0.95)
				w._set_sticker("font", "enseigne", true)
				await wait(1.0)
				await shot("stickers_gauche")
				w._add_sticker("texte")
				w._set_sticker("text", "KÉVIN")
				w._move_side("dessus")
				w._set_sticker("size", 0.3)
				await wait(1.6)
				await shot("stickers_dessus")
				w._sticker = 1
				w._see_sticker()
				w._aim(Vector3(0, 0.66, 0), w.SIDE_VIEWS["droite"], 5.0)
				await wait(1.6)
				await shot("stickers_droite")
				print("sous la souris ", w._touch(Vector2(760, 420)), " prise ", w._seize(Vector2(760, 420)))
	OS.kill(OS.get_process_id())
