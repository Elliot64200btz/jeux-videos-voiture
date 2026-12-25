extends Node3D
## Toutes les pièces à vendre, chacune sur sa palette : -- <dossier> x,y,z,vers x,y,z,ouverture …
func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var out: String = OS.get_cmdline_user_args()[0]
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.45, 0.48, 0.52)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.8)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(25), 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(80, 80)
	ground.material_override = StandardMaterial3D.new()
	ground.material_override.albedo_color = Color(0.24, 0.21, 0.17)
	add_child(ground)
	var only := OS.get_cmdline_user_args().slice(1)
	var main: Node = load("res://scripts/main.gd").new()
	State.car_id = "citadine"
	var types: Array = Data.PARTS.keys()
	var wood := MultiMeshInstance3D.new()
	wood.multimesh = MultiMesh.new()
	wood.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	wood.multimesh.mesh = Pallet.mesh()
	wood.multimesh.instance_count = types.size()
	wood.material_override = Pallet.wood()
	add_child(wood)
	for i in types.size():
		var part := State.make_part(types[i], "std", [0.85, 0.6, 0.35][i % 3])
		if types[i] in CarModel.PAINTED:
			part["paint"] = (Data.PAINT_COLORS.values()[i % 7] as Color).to_html(false)
			part["rust"] = 0.4
		var node: Node3D = main._part_visual(part, 100)
		var at := Vector3((i % 6 - 2.5) * 2.2, 0, (i / 6) * 3.2)
		node.position = at + Vector3(0, Pallet.HEIGHT, 0)
		add_child(node)
		wood.multimesh.set_instance_transform(i, Transform3D(Basis(), at))
		print(types[i], " ", at)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 40.0
	cam.current = true
	for i in 30:
		await get_tree().physics_frame
	for shot in only:
		var c: PackedStringArray = shot.split(",")
		var at := Vector3(float(c[0]), float(c[1]), float(c[2]))
		cam.position = at
		cam.look_at(Vector3(float(c[3]), float(c[4]), float(c[5])))
		cam.fov = float(c[6])
		await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		for i in 5:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/pieces_%s.png" % [out, shot.replace(",", "_").replace("-", "m")])
		RenderingServer.render_loop_enabled = false
	OS.kill(OS.get_process_id())
