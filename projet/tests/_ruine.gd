extends Node
## Vues rapprochées d'une voiture. Arguments : <dossier> <voiture> <vues séparées par ,> [sans=a,b] [rust=1] [growth=1] [chocs] [epave] [neuve]
var main: Node
var cam: Camera3D

func _wait(s: float) -> void:
	for i in int(s * 120.0):
		await get_tree().physics_frame

func _shot(out: String, n: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + n + ".png")
	RenderingServer.render_loop_enabled = false

func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var id: String = args[1]
	State.save_path = "user://test_ruine_%s.json" % id
	DirAccess.remove_absolute(State.save_path)
	cam = Camera3D.new()
	cam.fov = 42.0
	add_child(cam)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait(0.4)
	main._on_new_game(id, {"gender": 0, "skin": 1, "hair": 1, "hair_style": 0, "outfit": 0, "top": 0, "bottom": 0})
	await _wait(0.5)
	main.view.sub.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	main.view.sub.scaling_3d_scale = 1.0
	main.view.sub.msaa_3d = Viewport.MSAA_4X
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	var car: GameCar = main.car
	main.avatar.visible = false
	main.avatar.global_position = Vector3(-60, 0.2, 40)
	main.hud.visible = false
	if args.has("neuve"):
		for slot in car.slots:
			if car.slots[slot] != null or not (slot in ["turbo", "spoiler"]):
				car.slots[slot] = State.make_part(slot, "std", 1.0)
		car.clear_impacts()
		for key in {"rust": 0.0, "dirt": 0.0, "age": 0.0, "growth": 0.0}:
			car.look[key] = 0.0
		car.look["windows"] = []
		car.look["lost_caps"] = []
	for a in args:
		if a.begins_with("sans="):
			for slot in a.trim_prefix("sans=").split(","):
				car.slots[slot] = null
		elif a.contains("="):
			var kv := a.split("=")
			if kv[0] in ["rust", "dirt", "age", "growth"]:
				car.look[kv[0]] = float(kv[1])
	car.refresh_look()
	car.refresh_parts()
	car.teleport(Transform3D(Basis(Vector3.UP, -PI * 0.78), Vector3(-75, 0.1, 58)))
	await _wait(0.8)
	if args.has("chocs"):
		car.apply_damage("front", 11.0)
		car.apply_damage("left", 9.0)
		car.apply_damage("rear", 8.0)
		await _wait(1.0)
	if args.has("leger"):
		car.apply_damage("front", 4.5)
		car.apply_damage("left", 4.0)
		await _wait(1.0)
	var h: float = car.info["half_length"]
	var w: float = float(car.info["width"]) * 0.5
	var b: float = car.info["belt"]
	var axle: float = -float(car.info["front_axle"])
	var table := {
		"avg": [Vector3(-3.1, 1.45, -h - 2.4), Vector3(0, 0.55, 0), 42.0], "avd": [Vector3(3.1, 1.45, -h - 2.4), Vector3(0, 0.55, 0), 42.0],
		"arg": [Vector3(-3.1, 1.55, h + 2.5), Vector3(0, 0.55, 0), 42.0], "ard": [Vector3(3.1, 1.55, h + 2.5), Vector3(0, 0.55, 0), 42.0],
		"face": [Vector3(0, 1.0, -h - 3.0), Vector3(0, 0.6, -h), 42.0], "dos": [Vector3(0, 1.1, h + 3.0), Vector3(0, 0.6, h), 42.0],
		"flg": [Vector3(-4.2, 1.2, 0), Vector3(0, 0.6, 0), 48.0], "fld": [Vector3(4.2, 1.2, 0), Vector3(0, 0.6, 0), 48.0],
		"haut": [Vector3(-1.8, 3.4, -h - 1.0), Vector3(0, 0.7, -0.4), 42.0],
		"capot": [Vector3(-1.3, 1.75, -h - 0.5), Vector3(0.1, 0.8, -h + 0.9), 42.0],
		"baie": [Vector3(-w - 0.75, 1.55, -h + 0.7), Vector3(0.0, b, float(car.info["cowl"][1])), 42.0],
		"optique": [Vector3(-w * 0.4, 0.95, -h - 1.15), Vector3(-w * 0.45, 0.58, -h), 40.0],
		"optiqued": [Vector3(w * 0.9, 0.95, -h - 1.15), Vector3(w * 0.55, 0.58, -h), 40.0],
		"roue": [Vector3(-w - 1.5, 0.75, axle - 0.5), Vector3(-w, 0.42, axle), 40.0], "roued": [Vector3(w + 1.5, 0.75, axle - 0.5), Vector3(w, 0.42, axle), 40.0],
		"bas": [Vector3(-w - 1.2, 0.60, 0.9), Vector3(-w, 0.35, 0.0), 45.0], "porte": [Vector3(-w - 1.7, 1.15, 0.3), Vector3(-w, 0.68, 0.15), 45.0],
		"feu": [Vector3(-w - 0.5, 1.15, h + 1.1), Vector3(-w * 0.75, 0.7, h), 42.0], "toit": [Vector3(-w - 0.9, 2.3, 1.0), Vector3(0, 1.3, 0.1), 45.0],
		"vitre": [Vector3(-w - 1.1, 1.35, 0.9), Vector3(-w * 0.8, 1.05, 0.5), 45.0]}
	for v in args[2].split(","):
		if v == "vol":
			main.camera.cam.current = true
			main._set_driving(true)
			main.camera.car_view = 3
			await _wait(0.6)
		elif v == "conduite":
			main.camera.cam.current = true
			main._set_driving(true)
			main.camera.car_view = 0
			await _wait(1.2)
		elif v == "mot":
			cam.current = true
			car.model.opening["hood"] = 1.0
			await _wait(0.9)
			cam.fov = 42.0
			cam.global_position = car.global_transform * Vector3(-0.9, 1.75, -h - 1.0)
			cam.look_at(car.global_transform * Vector3(0, 0.6, -h + 0.7))
		else:
			cam.current = true
			cam.fov = table[v][2]
			cam.global_position = car.global_transform * table[v][0]
			cam.look_at(car.global_transform * table[v][1])
		await _shot(out, id + "_" + v)
	print("photos ", id)
	OS.kill(OS.get_process_id())
