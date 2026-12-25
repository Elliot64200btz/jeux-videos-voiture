extends Node3D
## Chocs réglés à la main sur une voiture seule, sans le monde.
## Arguments : <dossier> <voiture> <vues,…> <face:force[:largeur[:x]]> … [epave]    (face : front rear left right roof, ou glisse:<force>:<angle>, racle:<force>)
var cam: Camera3D


func _wait(s: float) -> void:
	for i in int(s * 120.0):
		await get_tree().physics_frame


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var args := OS.get_cmdline_user_args()
	var id: String = args[1]
	var env := Environment.new()
	var sky := Sky.new()
	var sm := PanoramaSkyMaterial.new()
	sm.panorama = load("res://assets/sky/sky.hdr")
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.tonemap_agx_contrast = 1.3
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-42), deg_to_rad(150), 0)
	sun.light_energy = 1.6
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 30.0
	add_child(sun)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	cs.shape = box
	cs.position.y = -0.5
	ground.add_child(cs)
	ground.add_to_group("Road")
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	mi.mesh = plane
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.20, 0.20, 0.205)
	fm.roughness = 0.92
	mi.material_override = fm
	ground.add_child(mi)
	add_child(ground)
	cam = Camera3D.new()
	cam.fov = 40.0
	add_child(cam)
	var slots := State.wreck_slots(id)
	var look := State.wreck_look(id)
	var dents: Array = State.wreck_impacts(id) if args.has("epave") else []
	if not args.has("epave"):
		for slot in slots:
			if slots[slot] != null or not (slot in ["turbo", "spoiler"]):
				slots[slot] = State.make_part(slot, "std", 1.0)
		look.merge({"rust": 0.0, "dirt": 0.05, "age": 0.0, "growth": 0.0, "leaves": 0.0, "torn": 0.0, "windows": [], "stars": [], "lost_caps": [], "alignment": 0.0}, true)
	var car := GameCar.new()
	car.configure(id, slots, look, dents)
	add_child(car)
	car.global_position = Vector3(0, 0.05, 0)
	await _wait(1.0)
	var h: float = car.info["half_length"]
	var w: float = float(car.info["width"]) * 0.5
	for a in args.slice(3):
		var q: PackedStringArray = a.split(":")
		if q.size() < 2:
			continue
		if q[0] in ["glisse", "racle"]:
			# glisse:<force>:<angle> sur le toit ; racle:<force>:<z> le long d'un mur à gauche
			var much := float(q[1])
			if q[0] == "glisse":
				var turn := deg_to_rad(float(q[2]) if q.size() > 2 else 0.0)
				for spot in [Vector3(-0.42, 1.34, -0.15), Vector3(0.40, 1.36, 0.35), Vector3(-0.05, 1.32, 0.85)]:
					car.rub(spot, 0.80, Vector3.DOWN, much, Vector3(sin(turn), 0, cos(turn)))
			else:
				for k in 6:
					car.rub(Vector3(-w, 0.55, -1.4 + k * 0.5), 0.42, Vector3.ZERO, much, Vector3.BACK)
					car.rub(Vector3(-w, 0.55, -1.4 + k * 0.5), 0.42, Vector3.ZERO, 0.05, Vector3.BACK)
			continue
		var x := float(q[3]) if q.size() > 3 else 0.0
		var at: Vector3 = {"front": Vector3(x, 0.55, -h), "rear": Vector3(x, 0.6, h), "left": Vector3(-w, 0.6, x), "right": Vector3(w, 0.6, x), "roof": Vector3(x, 1.35, 0.2)}[q[0]]
		var push: Vector3 = {"front": Vector3.BACK, "rear": Vector3.FORWARD, "left": Vector3.RIGHT, "right": Vector3.LEFT, "roof": Vector3.DOWN}[q[0]]
		car.hit_at(at, push, float(q[1]), float(q[2]) if q.size() > 2 else 0.0)
		await _wait(0.2)
	await _wait(1.6)
	print(car.impacts, " vitres ", car.look.get("windows", []), " roues ", car.look.get("bent", []))
	var views := {"av": [Vector3(3.0, 1.45, -h - 2.4), Vector3(0.1, 0.55, -h * 0.4)], "avg": [Vector3(-3.0, 1.45, -h - 2.4), Vector3(-0.1, 0.55, -h * 0.4)],
		"ar": [Vector3(-3.0, 1.5, h + 2.4), Vector3(0, 0.6, h * 0.4)], "ard": [Vector3(3.0, 1.5, h + 2.4), Vector3(0, 0.6, h * 0.4)],
		"fl": [Vector3(-4.6, 1.2, 0.0), Vector3(0, 0.62, 0)], "fd": [Vector3(4.6, 1.2, 0.0), Vector3(0, 0.62, 0)],
		"pres": [Vector3(1.0, 1.45, -h - 1.0), Vector3(0.1, 0.62, -h + 0.45)], "presar": [Vector3(-1.0, 1.45, h + 1.1), Vector3(-0.1, 0.65, h - 0.45)],
		"presg": [Vector3(-w - 1.5, 1.1, 0.4), Vector3(-w, 0.6, 0.0)], "haut": [Vector3(-1.8, 3.2, -h - 0.6), Vector3(0, 0.7, -0.5)],
		"toit": [Vector3(-w - 0.7, 2.25, -0.9), Vector3(0, 1.2, 0.25)], "roue": [Vector3(w + 1.4, 0.7, -h - 0.2), Vector3(w, 0.38, -h + 0.85)]}
	if args.has("couleurs"):
		# fausses couleurs : une teinte par matière et par pièce, pour savoir ce qu'on regarde
		var hue := 0.0
		for n in car.model.nodes:
			var node: MeshInstance3D = car.model.nodes[n]
			if not node.is_visible_in_tree():
				continue
			for i in node.mesh.get_surface_count():
				var m := node.get_surface_override_material(i) as ShaderMaterial
				if m == null:
					continue
				var own := m.duplicate() as ShaderMaterial
				hue = fposmod(hue + 0.137, 1.0)
				var c := Color.from_hsv(hue, 0.9, 1.0)
				own.set_shader_parameter("glow", c)
				own.set_shader_parameter("glow_strength", 1.0)
				own.set_shader_parameter("paint_color", c)
				node.set_surface_override_material(i, own)
				print("COULEUR %s %s = %s" % [n, node.mesh.surface_get_material(i).resource_name, c.to_html(false)])
	for v in args[2].split(","):
		cam.look_at_from_position(car.global_transform * views[v][0], car.global_transform * views[v][1])
		await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		for i in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [args[0], id, v])
		RenderingServer.render_loop_enabled = false
	print("photos ", id)
	OS.kill(OS.get_process_id())
