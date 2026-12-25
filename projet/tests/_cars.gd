extends Node
## Vues de contrôle d'une voiture dans le jeu : -- <dossier> <voiture> [vues]
var main: Node
func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var id: String = args[1]
	var views: PackedStringArray = args[2].split(",") if args.size() > 2 else PackedStringArray(["av", "ar", "vol", "mot"])
	State.save_path = "user://test_cars_%s.json" % id
	DirAccess.remove_absolute(State.save_path)
	var cam := Camera3D.new()
	cam.fov = 42.0
	add_child(cam)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait(0.4)
	main._on_new_game(id, {"gender": 0, "skin": 1, "hair": 1, "hair_style": 0, "outfit": 0, "top": 0, "bottom": 0})
	await _wait(0.6)
	var car: GameCar = main.car
	if args.has("neuve"):
		for slot in car.slots:
			if car.slots[slot] != null or not (slot in ["turbo", "spoiler"]):
				car.slots[slot] = State.make_part(slot, "std", 1.0)
		car.clear_impacts()
		for key in {"rust": 0.0, "dirt": 0.0, "age": 0.0}:
			car.look[key] = 0.0
		car.look["finish"] = "metal"
		car.look["rim"] = Color(0.62, 0.63, 0.66)
		car.refresh_look()
		car.refresh_parts()
	car.teleport(Transform3D(Basis(Vector3.UP, -PI * 0.78), Vector3(-75, 0.1, 58)))
	await _wait(0.8)
	var h: float = car.info["half_length"]
	main.hud.visible = false
	for v in views:
		cam.current = true
		match v:
			"av":
				cam.global_position = car.global_transform * Vector3(-3.3, 1.35, -h - 2.7)
				cam.look_at(car.global_position + Vector3(0, 0.55, 0))
			"ar":
				cam.global_position = car.global_transform * Vector3(3.2, 1.5, h + 2.8)
				cam.look_at(car.global_position + Vector3(0, 0.55, 0))
			"mot":
				car.model.opening["hood"] = 1.0
				await _wait(0.8)
				cam.global_position = car.global_transform * Vector3(-0.9, 1.75, -h - 1.0)
				cam.look_at(car.global_transform * Vector3(0, 0.6, -h + 0.7))
			"por":
				for n in ["door_l", "door_r", "trunk"]:
					car.model.opening[n] = 1.0
				await _wait(0.8)
				cam.global_position = car.global_transform * Vector3(-3.6, 1.5, h * 0.9)
				cam.look_at(car.global_transform * Vector3(0, 0.6, 0.2))
			"vol":
				main.camera.cam.current = true
				main._set_driving(true)
				main.camera.car_view = 3
				await _wait(0.6)
			"nuit":
				car.set_lights(true)
				main.world.environment.background_energy_multiplier = 0.02
				main.world.sun.light_energy = 0.0
				cam.global_position = car.global_transform * Vector3(-3.3, 1.35, -h - 2.7)
				cam.look_at(car.global_position + Vector3(0, 0.55, 0))
			"choc":
				car.apply_damage("front", 13.0)
				car.apply_damage("left", 8.0)
				await _wait(1.6)
				cam.global_position = car.global_transform * Vector3(-3.3, 1.35, -h - 2.7)
				cam.look_at(car.global_position + Vector3(0, 0.55, 0))
		await _shot(out, id + "_" + v)
	get_tree().quit()

func _wait(s: float) -> void:
	for i in int(s * 120.0):
		await get_tree().physics_frame

func _shot(out: String, n: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + n + ".png")
	RenderingServer.render_loop_enabled = false
