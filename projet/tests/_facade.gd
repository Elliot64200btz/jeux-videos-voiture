extends Node3D
## Banc d'une façade : quelques murs de Grandval, sans le reste du monde. Arguments : dossier.
const Walls := preload("res://scripts/world/city_walls.gd")

func _ready() -> void:
	var out := OS.get_cmdline_user_args()[0]
	RenderingServer.global_shader_parameter_set("far_light", Vector3(1.6, 1.7, 1.9))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/world/city_facade.gdshader")
	for pair: Array in [["diff", "matieres_diff.jpg"], ["nor", "matieres_nor.jpg"], ["homes", "pieces.jpg"], ["works", "ville.jpg"]]:
		mat.set_shader_parameter(pair[0], load("res://assets/facades/" + pair[1]))
	var noise := NoiseTexture2D.new()
	noise.seamless = true
	noise.generate_mipmaps = true
	noise.noise = FastNoiseLite.new()
	mat.set_shader_parameter("noise", noise)
	var w := Walls.new()
	var looks := [[1, 2.35, 3.25, 4.3, Color(1.02, 0.95, 0.82)], [2, 2.5, 3.05, 4.3, Color(0.92, 0.72, 0.62)], [3, 3.4, 2.75, 3.6, Color(0.86, 0.83, 0.76)], [4, 2.7, 3.5, 4.6, Color(1.1, 1.08, 1.02)],
		[5, 1.5, 3.7, 5.4, Color(0.055, 0.085, 0.105)], [6, 1.6, 3.6, 4.6, Color(0.6, 0.6, 0.57)], [7, 1.8, 3.6, 0.0, Color(0.10, 0.10, 0.108)]]
	for k in looks.size():
		var l: Array = looks[k]
		w.wall(Vector3(k * 15.0, 0, 0), Vector3(14.4, 0, 0), float(l[3]) + float(l[2]) * 5.0 + 0.9, {"style": l[0], "bay": l[1], "floor": l[2], "base": l[3], "tint": l[4], "id": 20 + k})
	var mi := MeshInstance3D.new()
	mi.mesh = w.mesh()
	mi.material_override = mat
	add_child(mi)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0)
	add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 60.0
	add_child(cam)
	for shot: Array in [["large", Vector3(52, 9, 58), 0.0, 0.0], ["pres_a", Vector3(8, 1.7, 9), -0.35, 0.0], ["pres_b", Vector3(62, 8.0, 12), -0.3, 0.0], ["nuit", Vector3(52, 9, 58), 0.0, 1.0], ["nuit_a", Vector3(8, 1.7, 9), -0.35, 1.0]]:
		cam.position = shot[1]
		cam.rotation = Vector3(0.05, shot[2], 0)
		mat.set_shader_parameter("evening", shot[3])
		if shot[3] > 0.5:
			RenderingServer.global_shader_parameter_set("far_light", Vector3(0.02, 0.025, 0.04))
			sun.light_energy = 0.02
			env.background_energy_multiplier = 0.02
		for i in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, shot[0]])
		print("photo ", shot[0], " ", Time.get_ticks_msec())
	OS.kill(OS.get_process_id())
