extends Node3D
## Vues du feu sur une voiture seule, sans le monde : -- <dossier> <voiture> <vues>
## Une vue : <niveau en %>_<jour|soir|nuit>_<av|ar|cote|pres|haut|loin|dedans>[_<part brûlée en %>][_<vent en m/s>]     ex. 70_nuit_av
var model: CarModel
var fire: CarFire
var cam: Camera3D
var env: Environment
var sun: DirectionalLight3D


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	RenderingServer.global_shader_parameter_set("wetness", 0.0)
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_2X
	var args := OS.get_cmdline_user_args()
	var id: String = args[1]
	env = Environment.new()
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
	sun = DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(40), 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	ground.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_texture = load("res://assets/textures/road_diff.jpg")
	fm.uv1_scale = Vector3(90, 90, 1)
	fm.roughness = 0.9
	ground.material_override = fm
	add_child(ground)
	cam = Camera3D.new()
	add_child(cam)
	if OS.get_environment("QUALITE") != "":
		Graphics.level = int(OS.get_environment("QUALITE"))
	for shot: String in args[2].split(","):
		await _view(args[0], id, shot)
	get_tree().quit()


func _view(folder: String, id: String, shot: String) -> void:
	var words := shot.split("_")
	if model != null:
		model.free()
	model = CarModel.new()
	add_child(model)
	var slots := State.wreck_slots(id)
	var look := State.wreck_look(id)
	for slot: String in slots:
		if slots[slot] != null or not (slot in ["turbo", "spoiler"]):
			slots[slot] = State.make_part(slot, "std", 1.0)
	look.merge({"rust": 0.0, "dirt": 0.1, "age": 0.0, "finish": "metal", "growth": 0.0, "rim": Color(0.62, 0.63, 0.66), "windows": [], "stars": []}, true)
	model.setup(id, slots, look, [])
	model.add_static_wheels()
	match words[1]:
		"jour":
			env.background_energy_multiplier = 1.0
			sun.light_energy = 1.6
			sun.light_color = Color.WHITE
		"soir":
			env.background_energy_multiplier = 0.22
			sun.light_energy = 0.30
			sun.light_color = Color(1.0, 0.62, 0.38)
		_:
			env.background_energy_multiplier = 0.015
			sun.light_energy = 0.0
	CarFire.breeze = Vector3(0.8, 0, 0.35) if words.size() < 5 else Vector3(float(words[4]), 0, 0)
	CarFire.day = {"jour": 1.0, "soir": 0.3}.get(words[1], 0.0)
	fire = CarFire.new()
	fire.quiet = true
	fire.chars = false
	model.add_child(fire)
	fire.setup(model)
	fire.level = float(words[0]) * 0.01
	var burnt := float(words[3]) * 0.01 if words.size() > 3 else maxf(0.0, (fire.level - 0.35) * 0.9)
	if burnt > 0.0:
		model.set_burnt(burnt)
		if burnt > 0.5:
			for w in [6, 5, 4, 3, 2]:
				if model.has_window(w):
					model.break_window(w)
	if words[2] == "toit":
		model.transform = Transform3D(Basis(Vector3.BACK, PI), Vector3(0, float(model.info["height"]), 0))
	fire.snap()
	var h: float = model.info["half_length"]
	if words[2] == "poudre":
		var person := Humanoid.new()
		model.add_child(person)
		person.build(Humanoid.random_look())
		person.stand_still()
		person.position = Vector3(-1.7, 0, -h - 1.7)
		var hearth := Vector3(0, 0.75, float(model.info["cowl"][1]) - 0.35)
		person.rotation.y = atan2(person.position.x - hearth.x, person.position.z - hearth.z)
		var care := FireCare.new()
		model.add_child(care)
		for i in 50:
			care.aim(person.position, hearth, true)
			await get_tree().process_frame
	cam.fov = 45.0
	match words[2]:
		"av", "toit": _look(Vector3(-3.4, 1.45, -h - 3.0), Vector3(0, 1.05, -0.3))
		"ar": _look(Vector3(3.4, 1.6, h + 3.2), Vector3(0, 1.0, 0.0))
		"cote": _look(Vector3(-8.0, 1.5, -0.3), Vector3(0, 1.5, 0))
		"pres": _look(Vector3(-1.9, 1.5, -h - 1.1), Vector3(0.1, 0.95, -h + 0.9))
		"poudre": _look(Vector3(-5.6, 1.6, -h - 1.4), Vector3(-0.7, 1.05, -h - 0.2))
		"haut": _look(Vector3(-4.0, 5.2, -h - 3.6), Vector3(0, 0.8, -0.4))
		"loin":
			cam.fov = 42.0
			_look(Vector3(-22, 2.2, -62), Vector3(0, 9.5, 0))
		"dedans":
			cam.fov = 70.0
			_look(model.info["eye"], model.info["eye"] + Vector3(0.05, -0.10, -1))
	for i in 5:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [folder, id, shot])
	RenderingServer.render_loop_enabled = false


func _look(from: Vector3, to: Vector3) -> void:
	cam.look_at_from_position(from, to)
