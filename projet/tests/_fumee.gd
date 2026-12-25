extends Node3D
## Studio de la fumée des pneus : à contre-jour, à l'ombre, de face, puis au ras du sol. Argument : dossier.
## MSAA=0..2 : lissage de la vue (la profondeur lue par la fumée en dépend)

func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var sub := SubViewport.new()
	sub.size = Vector2i(800, 450)
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub.msaa_3d = int(OS.get_environment("MSAA")) as Viewport.MSAA
	add_child(sub)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sm := PanoramaSkyMaterial.new()
	sm.panorama = load("res://assets/sky/sky.hdr")
	env.sky.sky_material = sm
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	sub.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.4
	sub.add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	var tar := StandardMaterial3D.new()
	tar.albedo_color = Color(0.12, 0.12, 0.125)
	tar.roughness = 0.9
	plane.material = tar
	ground.mesh = plane
	sub.add_child(ground)
	var post := MeshInstance3D.new()
	post.mesh = CylinderMesh.new()
	post.scale = Vector3(0.3, 0.6, 0.3)
	post.position = Vector3(-0.5, 0.6, -0.6)
	sub.add_child(post)
	var cam := Camera3D.new()
	sub.add_child(cam)
	var puff := TireSmoke.new()
	sub.add_child(puff)
	puff.position = Vector3(0, 0.1, 0)
	for i in 80:
		puff.smoke(1.0, Vector3(4, 0, 0), 1.0 / 30.0)
		await get_tree().process_frame
	for view: Array in [["contre_jour", Vector3(4, 1.4, 6), Vector3(-14, 212, 0), 1.4], ["ombre", Vector3(4, 1.4, 6), Vector3(-48, 40, 0), 0.0],
			["de_face", Vector3(4, 1.4, 6), Vector3(-40, 20, 0), 1.4], ["ras_du_sol", Vector3(0.6, 0.28, 2.6), Vector3(-40, 20, 0), 1.4]]:
		cam.look_at_from_position(view[1], Vector3(1.0, 0.5, 0))
		sun.rotation_degrees = view[2]
		sun.light_energy = view[3]
		puff.smoke(1.0, Vector3(4, 0, 0), 1.0 / 30.0)
		for i in 3:
			await RenderingServer.frame_post_draw
		sub.get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [out, view[0], OS.get_environment("MSAA")], 0.92)
	# le pneu s'arrête de glisser : la fumée doit s'effacer en restant blanche
	cam.look_at_from_position(Vector3(4, 1.4, 6), Vector3(1.0, 0.5, 0))
	for i in 40:
		puff.smoke(0.0, Vector3(4, 0, 0), 1.0 / 30.0)
		await get_tree().process_frame
		if i % 13 == 0:
			_tell(puff, "arrêt %d" % i)
	await RenderingServer.frame_post_draw
	sub.get_texture().get_image().save_jpg("%s/z_arret_%s.jpg" % [out, OS.get_environment("MSAA")], 0.92)
	print("fini")
	OS.kill(OS.get_process_id())


func _tell(p: CPUParticles3D, what: String) -> void:
	var data := RenderingServer.multimesh_get_buffer(p.get_base())
	var out := PackedStringArray()
	for i in p.amount:
		var o := i * 20
		if Vector3(data[o], data[o + 4], data[o + 8]).length() > 0.001 and out.size() < 3:
			out.append("(%.2f %.2f %.2f %.2f)" % [data[o + 12], data[o + 13], data[o + 14], data[o + 15]])
	print(what, " émet ", p.emitting, " couleurs ", ", ".join(out))
