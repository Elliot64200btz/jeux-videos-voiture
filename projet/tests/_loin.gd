extends Node3D
## Compare la voiture détaillée et ses silhouettes lointaines, côte à côte, dans le studio : -- <dossier> <voitures> [nuit]
var cam: Camera3D

func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var args := OS.get_cmdline_user_args()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := PanoramaSkyMaterial.new()
	sm.panorama = load("res://assets/sky/sky.hdr")
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	var night := args.has("nuit")
	if night:
		env.background_energy_multiplier = 0.04
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(40), 0)
	sun.light_energy = 0.0 if night else 1.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)
	var floor_ := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	floor_.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.22, 0.22, 0.225)
	fm.roughness = 0.9
	floor_.material_override = fm
	add_child(floor_)
	cam = Camera3D.new()
	add_child(cam)
	var row := 0
	for entry in args[1].split(","):
		var id := entry.trim_suffix("+")
		var stage := Node3D.new()
		add_child(stage)
		for k in 3:
			var model := CarModel.new()
			stage.add_child(model)
			var slots := State.wreck_slots(id)
			var look := State.wreck_look(id)
			var dents := State.wreck_impacts(id)
			if not entry.ends_with("+"):
				for slot in slots:
					if slots[slot] != null or not (slot in ["turbo", "spoiler"]):
						slots[slot] = State.make_part(slot, "std", 1.0)
				dents = []
				look.merge({"rust": 0.0, "dirt": 0.15, "age": 0.1, "growth": 0.0, "finish": "metal", "rim": Color(0.62, 0.63, 0.66), "windows": [], "stars": [], "lost_caps": []}, true)
			model.setup(id, slots, look, dents)
			model.add_static_wheels()
			model.position.x = (k - 1) * 3.0
			if night:
				model.blinker = 2
				model.set_signals(true, k == 0 and false, false)
				model._show_blink(true)
			model.set_process(false)
			for node: GeometryInstance3D in model.find_children("*", "GeometryInstance3D", true, false):
				var n := str(node.name)
				node.visibility_range_begin = 0.0
				node.visibility_range_end = 0.0
				if node == model._halo or node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
					continue
				if n in ["far", "fond"]:
					node.visible = n == ["", "far", "fond"][k]
				elif k > 0:
					node.visible = false
			for wheel: Node3D in model._static_wheels:
				wheel.visible = k == 0
		var h: float = 2.0
		for v in ["avant", "arriere", "cote"]:
			var turn: float = {"avant": 2.6, "arriere": 0.55, "cote": 1.5708}[v]
			for m: Node3D in stage.get_children():
				m.rotation.y = turn
			for d in [14.0, 40.0]:
				cam.fov = 60.0 if d > 20.0 else 34.0
				cam.look_at_from_position(Vector3(0, 2.1 if d < 20.0 else 1.6, -d), Vector3(0, 0.65, 0))
				await _shot(args[0], "%s_%s_%d" % [entry.replace("+", "x"), v, d])
		stage.free()
		row += 1
	get_tree().quit()

func _shot(dir: String, name_: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 6:
		await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name_])
