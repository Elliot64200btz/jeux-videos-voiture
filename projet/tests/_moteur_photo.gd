extends Node3D
## Photos d'un moteur de l'établi. -- <dossier> <code> [vue…]   vue : nom,angle,hauteur,distance,champ[,pièces séparées par +]
const Model := preload("res://scripts/motor/motor_model.gd")


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.20, 0.21, 0.23)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	var sky := Sky.new()
	var p := ProceduralSkyMaterial.new()
	p.sky_top_color = Color(0.75, 0.78, 0.82)
	p.sky_horizon_color = Color(0.42, 0.43, 0.45)
	p.ground_horizon_color = Color(0.16, 0.16, 0.17)
	p.ground_bottom_color = Color(0.05, 0.05, 0.055)
	p.sun_angle_max = 0.0
	sky.sky_material = p
	env.sky = sky
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.25
	env.ssao_enabled = true
	env.ssao_radius = 0.06
	env.ssao_intensity = 2.0
	var w := WorldEnvironment.new()
	w.environment = env
	add_child(w)
	for l: Array in [[Vector3(-1.4, 2.2, 1.6), 5.0, Color(1.0, 0.96, 0.90)], [Vector3(1.8, 1.2, 1.2), 2.2, Color(0.80, 0.88, 1.0)], [Vector3(0.2, 1.4, -2.0), 2.6, Color(1, 1, 1)]]:
		var s := SpotLight3D.new()
		s.light_energy = l[1]
		s.light_color = l[2]
		s.light_size = 0.12
		s.spot_range = 7.0
		s.spot_angle = 40.0
		s.shadow_enabled = true
		add_child(s)
		s.look_at_from_position(l[0], Vector3.ZERO)
	var m := Model.new()
	add_child(m)
	m.setup(args[1])
	m.demo()
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.near = 0.02
	for v: String in args.slice(2):
		var q := v.split(",")
		var a := deg_to_rad(float(q[1]))
		var e := deg_to_rad(float(q[2]))
		var d := float(q[3])
		cam.fov = float(q[4])
		var mode := q[5] if q.size() > 5 else ""
		m.look(mode, float(q[6]) if q.size() > 6 else 35.0)
		var mid := m.middle()
		cam.look_at_from_position(mid + Vector3(sin(a) * cos(e), sin(e), cos(a) * cos(e)) * d, mid)
		RenderingServer.render_loop_enabled = true
		for i in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [args[0], args[1], q[0]], 0.92)
		RenderingServer.render_loop_enabled = false
	print("photos faites")
	OS.kill(OS.get_process_id())
