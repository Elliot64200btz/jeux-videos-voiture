extends Node3D
## Les carcasses de la casse côte à côte : -- <dossier> x,y,z,vers x,y,z,ouverture …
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
	var hand := RandomNumberGenerator.new()
	hand.seed = 4
	var names: Array = Scrapyard.library().keys().filter(func(n: String) -> bool: return not n.begins_with("ombre") and not n.begins_with("loin"))
	var only := OS.get_cmdline_user_args().slice(1)
	for i in names.size():
		var n: String = names[i]
		var node := Scrapyard.shell(n, Scrapyard.PAINTS[i % Scrapyard.PAINTS.size()], hand.randf_range(0.62, 1.0), 0.6, i * 3.7)
		node.position = Vector3((i % 7 - 3) * 3.1, 0.0 if n.begins_with("tas") else -0.15, (i / 7) * 5.6)
		node.rotation.y = 0.5
		add_child(node)
		node.set_meta("n", n)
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
		get_viewport().get_texture().get_image().save_png("%s/carcasses_%s.png" % [out, shot.replace(",", "_").replace("-", "m")])
		RenderingServer.render_loop_enabled = false
	OS.kill(OS.get_process_id())
