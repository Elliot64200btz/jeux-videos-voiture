extends Node3D
## Studio des étincelles et de la vapeur d'une voiture : elle frotte un mur, vue de près puis de loin. Argument : dossier.

func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var sub := SubViewport.new()
	sub.size = Vector2i(960, 540)
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(sub)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.04, 0.06)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.4, 0.5)
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.glow_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	sub.add_child(we)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(300, 300)
	ground.mesh = plane
	sub.add_child(ground)
	var car := GameCar.new()
	car.wear.held = true
	car.configure("coupe", State.wreck_slots("coupe"), State.wreck_look("coupe"), [])
	car.freeze = true
	sub.add_child(car)
	car.set_physics_process(false)
	car.set_process(false)
	var cam := Camera3D.new()
	sub.add_child(cam)
	var p: CPUParticles3D = car._sparks
	for f in 40:
		car.position.z -= 15.0 / 30.0
		var fling := Vector3(0, 0, -15) * 0.42 + Vector3.UP * 1.85
		p.position = Vector3(0.85, 0.55, -0.4)
		p.direction = car.global_basis.inverse() * fling.normalized()
		p.initial_velocity_min = fling.length() * 0.45
		p.initial_velocity_max = fling.length() * 1.35
		p.emitting = true
		await get_tree().process_frame
	for view: Array in [["pres", Vector3(3.2, 0.9, 1.5)], ["loin", Vector3(9.0, 1.6, 7.0)]]:
		cam.look_at_from_position(car.position + view[1], car.position + Vector3(0.8, 0.6, 0.8))
		for i in 3:
			await RenderingServer.frame_post_draw
		sub.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, view[0]], 0.92)
	print("fini")
	OS.kill(OS.get_process_id())
