extends Node
## Rendu d'une épave sur fond transparent, pour l'icône du jeu. Arguments : dossier, puis « voiture:cap,hauteur,distance,champ,visée_x,visée_y » …

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var vp := SubViewport.new()
	vp.size = Vector2i(1024, 1024)
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.82, 1.0)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	vp.add_child(env)
	for l: Array in [[Vector3(-34, 38, 0), Color(1.0, 0.90, 0.74), 3.0], [Vector3(-12, -128, 0), Color(1.0, 0.55, 0.25), 1.6]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = l[0]
		sun.light_color = l[1]
		sun.light_energy = l[2]
		sun.shadow_enabled = l[2] > 2.0
		vp.add_child(sun)
	var cam := Camera3D.new()
	vp.add_child(cam)
	cam.current = true
	var car: Node3D
	var before := ""
	for arg in args.slice(1):
		var id := arg.get_slice(":", 0)
		var a := arg.get_slice(":", 1).split(",")
		if id != before:
			if car != null:
				car.queue_free()
			car = ParkedCar.new()
			vp.add_child(car)
			car.setup(id, State.wreck_slots(id), State.wreck_look(id))
			before = id
		var ang := deg_to_rad(float(a[0]))
		var aim := Vector3(float(a[4]), float(a[5]), -float(car.info["half_length"]) * 0.55)
		cam.fov = float(a[3])
		cam.position = aim + Vector3(sin(ang), 0, -cos(ang)) * float(a[2]) + Vector3.UP * float(a[1])
		cam.look_at(aim)
		for back: Array in [["n", Color.BLACK], ["b", Color.WHITE]]:          # deux fonds : on en déduit la transparence
			env.environment.background_color = back[1]
			for i in 6:
				await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png("%s/%s_%s.png" % [args[0], back[0], arg.replace(":", "_").replace(",", "_")])
		print("photo ", arg)
	OS.kill(OS.get_process_id())
