extends Node3D
## Vues rapides d'un modèle seul, sans le monde : -- <dossier> <voiture> <vues> [neuve]
var model: CarModel
var cam: Camera3D

func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	RenderingServer.global_shader_parameter_set("wetness", float(OS.get_environment("PLUIE")) if OS.get_environment("PLUIE") != "" else 0.0)
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var args := OS.get_cmdline_user_args()
	var id: String = args[1]
	var neuve := args.has("neuve")
	var env := Environment.new()
	var sky := Sky.new()
	var sm := PanoramaSkyMaterial.new()
	sm.panorama = load("res://assets/sky/sky.hdr")
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(40), 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	add_child(sun)
	var floor_ := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	floor_.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.22, 0.22, 0.225)
	fm.roughness = 0.9
	floor_.material_override = fm
	add_child(floor_)
	cam = Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	model = CarModel.new()
	add_child(model)
	var slots := State.wreck_slots(id)
	var look := State.wreck_look(id)
	var dents := State.wreck_impacts(id)
	if neuve:
		for slot in slots:
			if slots[slot] != null or not (slot in ["turbo", "spoiler"]):
				slots[slot] = State.make_part(slot, "std", 1.0)
		dents = []
		look.merge({"rust": 0.0, "dirt": 0.0, "age": 0.0, "finish": "metal", "rim": Color(0.62, 0.63, 0.66)}, true)
	model.setup(id, slots, look, dents)
	model.add_static_wheels()
	model.set_process(false)
	var h: float = model.info["half_length"]
	for v in args[2].split(","):
		cam.fov = 40.0
		match v:
			"av": _look(Vector3(-3.1, 1.25, -h - 2.6), Vector3(0, 0.58, -0.1))
			"ar": _look(Vector3(3.1, 1.45, h + 2.6), Vector3(0, 0.58, 0.1))
			"cote": _look(Vector3(-7.2, 0.95, 0), Vector3(0, 0.66, 0))
			"face": _look(Vector3(0, 0.9, -h - 4.6), Vector3(0, 0.62, 0))
			"dos": _look(Vector3(0, 1.0, h + 4.6), Vector3(0, 0.62, 0))
			"mot":
				model.opening["hood"] = 1.0
				await _settle()
				_look(Vector3(-0.9, 1.75, -h - 1.0), Vector3(0, 0.6, -h + 0.7))
			"x_body", "x_bay", "x_radiator", "x_floor", "x_hood", "x_air_filter":
				model.opening["hood"] = 1.0
				await _settle()
				for n in model.nodes:
					model.nodes[n].visible = n == v.trim_prefix("x_") or n == "bumper_f"
				_look(Vector3(-0.9, 1.75, -h - 1.0), Vector3(0, 0.6, -h + 0.7))
			"por":
				for n in ["door_l", "door_r", "trunk"]:
					model.opening[n] = 1.0
				await _settle()
				_look(Vector3(-3.6, 1.5, h * 0.9), Vector3(0, 0.6, 0.2))
			"vol":
				_look(model.info["eye"], model.info["eye"] + Vector3(0.05, -0.22, -1))
				cam.fov = 70.0
			"nuit":
				env.background_energy_multiplier = 0.02
				sun.light_energy = 0.0
				model.set_signals(true, false, false)
				_look(Vector3(-3.1, 1.25, -h - 2.6), Vector3(0, 0.58, -0.1))
			"nuitar":
				model.blinker = 1
				model.set_signals(true, true, false)
				await _settle()
				_look(Vector3(3.1, 1.45, h + 2.6), Vector3(0, 0.58, 0.1))
			"choc":
				for slot in ["hood", "bumper_f", "fender_l", "fender_r", "headlight_l", "door_l"]:
					model.slots[slot]["cond"] = 0.2
				model.add_impact(Vector3(-0.35, 0.6, -h), Vector3(0.05, 0, 1), 0.16, 0.8)
				model.add_impact(Vector3(-0.8, 0.65, 0.2), Vector3(1, 0, 0), 0.10, 0.6)
				model.refresh_parts()
				_look(Vector3(-3.1, 1.25, -h - 2.6), Vector3(0, 0.58, -0.1))
		await _shot(args[0], id + ("n_" if neuve else "_") + v)
	get_tree().quit()

func _look(from: Vector3, to: Vector3) -> void:
	cam.look_at_from_position(from, to)

func _settle() -> void:
	for i in 80:
		model._process(0.02)

func _shot(out: String, n: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + n + ".png")
	RenderingServer.render_loop_enabled = false
