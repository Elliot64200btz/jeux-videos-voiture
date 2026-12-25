extends Node3D
## Toutes les tenues côte à côte, de dos et de face : -- <dossier> [marche]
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
	var people: Array = []
	for g in 2:
		for k in 7:
			var h := Humanoid.new()
			add_child(h)
			h.position = Vector3((k - 3) * 0.62, 0, 0 if g == 0 else 3.0)
			h.build({"gender": g, "skin": 1, "eyes": 0, "hair": 1, "hair_style": 1, "outfit": k, "top": k, "bottom": k % 4})
			people.append(h)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 40.0
	cam.current = true
	for i in 30:
		await get_tree().physics_frame
	for g in 2:
		for side in 2:
			var z := 0.0 if g == 0 else 3.0
			for h in people:
				h.visible = absf(h.position.z - z) < 0.5
				h.rotation.y = 0.0 if side == 0 else PI
			cam.position = Vector3(0, 0.75, z + 3.6)
			cam.look_at(Vector3(0, 0.55, z))
			await get_tree().process_frame
			RenderingServer.render_loop_enabled = true
			for i in 4:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/tenues_%d_%d.png" % [out, g, side])
			RenderingServer.render_loop_enabled = false
	OS.kill(OS.get_process_id())
