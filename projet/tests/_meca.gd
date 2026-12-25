extends Node3D
## Planche des voitures, sans le monde : -- <dossier> <voiture[:neuve|epave]:vues>… (plusieurs voitures d'un coup)
var cam: Camera3D
var env := Environment.new()
var sun := DirectionalLight3D.new()
var sky_material := PanoramaSkyMaterial.new()

func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	RenderingServer.global_shader_parameter_set("wetness", float(OS.get_environment("PLUIE")) if OS.get_environment("PLUIE") != "" else 0.0)
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var args := OS.get_cmdline_user_args()
	sky_material.panorama = load("res://assets/sky/sky.hdr")
	var sky := Sky.new()
	sky.sky_material = sky_material
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(40), 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.22, 0.22, 0.225)
	fm.roughness = 0.9
	ground.material_override = fm
	add_child(ground)
	cam = Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	for i in range(1, args.size()):
		var spec := args[i].split(":")
		await _car(args[0], spec[0], spec[1] == "neuve", spec[2].split(","))
	get_tree().quit()

func _car(out: String, id: String, fresh: bool, views: PackedStringArray) -> void:
	var model := CarModel.new()
	add_child(model)
	var slots := State.wreck_slots(id)
	var look := State.wreck_look(id)
	var dents := State.wreck_impacts(id)
	if fresh:
		for slot in slots:
			if slots[slot] != null or not (slot in ["turbo", "spoiler"]):
				slots[slot] = State.make_part(slot, "std", 1.0)
		dents = []
		look.merge({"growth": 0.0, "torn": 0.0, "rust": 0.0, "dirt": 0.0, "age": 0.0, "finish": "metal", "rim": Color(0.62, 0.63, 0.66)}, true)
	model.setup(id, slots, look, dents)
	model.add_static_wheels()
	model.set_process(false)
	var h: float = model.info["half_length"]
	for v in views:
		cam.fov = 40.0
		env.background_energy_multiplier = 1.0
		env.ambient_light_energy = 1.0
		sun.light_energy = 1.6
		model.set_signals(false, false, false)
		RenderingServer.global_shader_parameter_set("ground_light", Vector3.ZERO if v in ["nuit", "volnuit"] else Vector3(0.30, 0.28, 0.25))
		for n in ["hood", "door_l", "door_r", "trunk"]:
			model.opening[n] = 0.0
		var eye: Vector3 = model.info["eye"]
		match v:
			"trois":
				_look(Vector3(-4.6, 0.95, -h - 3.0), Vector3(-0.1, 0.60, -0.55))
				cam.fov = 30.0
			"arriere":
				_look(Vector3(4.6, 1.25, h + 3.0), Vector3(0.1, 0.60, 0.55))
				cam.fov = 30.0
			"optique":
				_look(Vector3(-1.5, 0.95, -h - 1.1), Vector3(-0.45, 0.66, -h + 0.25))
				cam.fov = 30.0
			"dessous":
				_look(Vector3(-2.6, 0.22, -h + 0.2), Vector3(-0.3, 0.32, -h + 1.0))
			"mot", "pres", "mot2":
				model.opening["hood"] = 1.0
				_settle(model)
				if model.has_method("closer"):
					model.closer().force_engine()
					model.refresh_parts()
				if v == "mot":
					_look(Vector3(-0.9, 1.75, -h - 1.0), Vector3(0, 0.6, -h + 0.7))
				elif v == "mot2":
					_look(Vector3(0.55, 1.55, -h - 0.25), Vector3(0.05, 0.6, -h + 0.75))
				else:
					_look(Vector3(-0.25, 1.35, -h + 0.02), Vector3(0.10, 0.62, -h + 0.75))
			"por":
				for n in ["door_l", "door_r", "trunk"]:
					model.opening[n] = 1.0
				_settle(model)
				_look(Vector3(-3.6, 1.5, h * 0.9), Vector3(0, 0.6, 0.2))
			"vol":
				_look(eye, eye + Vector3(0.05, -0.22, -1))
				cam.fov = 70.0
			"tdb":
				_look(eye + Vector3(0.30, 0.02, 0.06), eye + Vector3(0.26, -0.36, -0.72))
				cam.fov = 62.0
			"combine":
				_look(eye + Vector3(0.0, 0.0, -0.10), eye + Vector3(0.02, -0.36, -0.80))
				cam.fov = 36.0
			"siege":
				model.opening["door_l"] = 1.0
				_settle(model)
				_look(Vector3(-1.35, 1.12, -0.55), Vector3(0.30, 0.50, 0.32))
				cam.fov = 55.0
			"volnuit":
				env.background_energy_multiplier = 0.02
				env.ambient_light_energy = 0.02
				sun.light_energy = 0.0
				model.set_signals(true, false, false)
				_look(eye, eye + Vector3(0.05, -0.30, -1))
				cam.fov = 60.0
			"nuit":
				env.background_energy_multiplier = 0.02
				sun.light_energy = 0.0
				model.set_signals(true, false, false)
				_look(Vector3(-3.1, 1.25, -h - 2.6), Vector3(0, 0.58, -0.1))
		if model.has_method("set_cockpit"):
			model.set_cockpit(v in ["vol", "tdb", "volnuit", "combine"])
		if model.has_method("closer") and v in ["por", "vol", "tdb", "siege", "volnuit", "combine"]:
			model.closer().force_cabin()
			model.closer().gauges(0.6, 0.9)
		if v in ["por", "mot", "mot2", "pres", "siege"]:
			pass
		else:
			_settle(model)
		await _shot("%s/%s%s_%s.png" % [out, id, "n" if fresh else "", v])
	model.queue_free()
	await get_tree().process_frame

func _look(from: Vector3, to: Vector3) -> void:
	cam.look_at_from_position(from, to)

func _settle(model: CarModel) -> void:
	for i in 80:
		model._process(0.02)

func _shot(path: String) -> void:
	for i in 4:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	RenderingServer.render_loop_enabled = false
