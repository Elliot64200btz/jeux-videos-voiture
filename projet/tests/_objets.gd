extends Node3D
## Les objets des petits boulots, rangés par taille : -- <dossier> <nom de l'image> <objet,objet,…>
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
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.32, 0.34, 0.37)
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-48), deg_to_rad(155), 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(80, 80)
	ground.material_override = JobProps.paint(Color(0.24, 0.23, 0.22), 0.9)
	add_child(ground)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 34.0
	cam.current = true
	for i in range(1, args.size(), 2):
		var row := Node3D.new()
		add_child(row)
		var x := 0.0
		var tallest := 0.1
		for id in args[i + 1].split(","):
			var m := JobProps.put(row, id, Vector3.ZERO)
			var box := m.mesh.get_aabb()
			m.position = Vector3(x - box.position.x, 0.0, 0.0)
			x += box.size.x + 0.05 + box.size.x * 0.12
			tallest = maxf(tallest, maxf(box.end.y, box.size.z))
		var w := maxf(x, tallest * 1.6)
		cam.position = Vector3(x * 0.5 + w * 0.12, w * 0.62 + tallest * 0.3, -w * 1.28)
		cam.look_at(Vector3(x * 0.5, tallest * 0.38, 0))
		for k in 6:
			await get_tree().process_frame
		RenderingServer.force_draw(false)
		RenderingServer.force_draw(false)
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args[0], args[i]])
		row.queue_free()
		await get_tree().process_frame
	OS.kill(OS.get_process_id())
