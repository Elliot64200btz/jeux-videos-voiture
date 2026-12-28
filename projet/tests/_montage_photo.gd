extends Node3D
## Photos de moteurs montés sur leur banc. -- <dossier> "<nom> <code> <options> <vue> <vue>…" …
## options : « turbo:t62+echangeur:frontal+silencieux:- » (- enlève la pièce, « neuf » garde tout d'origine, « usure:0.4 » vieillit tout)
## vue : nom,angle,hauteur,distance,champ[,mode[,vilebrequin[,x[,y[,z]]]]]  (x y z : point visé)
const Rig := preload("res://scripts/motor/motor_rig.gd")
const Build := preload("res://scripts/motor/motor_build.gd")

var _folder := ""


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	var wide := int(OS.get_environment("LARGEUR")) if OS.has_environment("LARGEUR") else 1920
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(wide, wide * 5 / 8)
	get_viewport().msaa_3d = Viewport.MSAA_4X
	add_child(studio())
	_folder = args[0]
	for job: String in args.slice(1):
		await _shoot(job.split(" ", false))
	print("photos faites")
	OS.kill(OS.get_process_id())


func _shoot(job: PackedStringArray) -> void:
	var b := Build.fresh(job[1])
	var after := {}
	for word: String in job[2].split("+"):
		var w := word.split(":")
		if w[0] == "usure":
			for id: String in b["parts"]:
				b["parts"][id]["cond"] = float(w[1])
		elif w[0] == "peint":                          # peint:cache/0.5/0.02/0.02
			var c := w[1].split("/")
			b["parts"][c[0]]["paint"] = [float(c[1]), float(c[2]), float(c[3])]
		elif w[0] in ["brille", "rouge"]:              # brille:turbo, rouge:0.8
			after[w[0]] = w[1]
		elif w.size() > 1 and w[1] == "-":
			b["parts"].erase(w[0])
		elif w.size() > 1:
			b["parts"][w[0]] = Build.new_part(b, w[0], w[1].replace("p", "+") if w[0] == "turbo" else w[1])
	var rig := Rig.new()
	add_child(rig)
	var t := Time.get_ticks_msec()
	rig.show_build(b)
	var spent := Time.get_ticks_msec() - t
	var count := 0
	var corners := 0
	for slot: String in rig.groups:
		for n in rig.pieces(slot):
			count += 1
			corners += (n as MeshInstance3D).mesh.surface_get_array_len(0) if n is MeshInstance3D else 0
	print("%s %s : %d pièces, %d sommets, montées en %d ms" % [job[0], job[1], count, corners, spent])
	if after.has("brille"):
		rig.mark(after["brille"], 1.0)
	if after.has("rouge"):
		rig.heat_up(float(after["rouge"]))
	for i in 5:
		rig.live(0.016, 4000.0, 0.7, 0.8)
	print("visé : ", rig.pick(Vector3(0, 0.1, 3), Vector3(0, 0, -1)), " / ", rig.pick(Vector3(3, 0.05, 0), Vector3(-1, 0, 0)), " / ", rig.pick(Vector3(0, 3, 0), Vector3(0, -1, 0)))
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.near = 0.02
	for v: String in job.slice(3):
		var q := v.split(",")
		var a := deg_to_rad(float(q[1]))
		var e := deg_to_rad(float(q[2]))
		var d := float(q[3])
		cam.fov = float(q[4])
		var mode := q[5] if q.size() > 5 else ""
		rig.turn(deg_to_rad(float(q[6]) if q.size() > 6 and q[6] != "" else 35.0))
		rig.view(mode)
		if mode not in ["", "coupe", "face", "eclate"]:
			rig.only(mode)
		var mid := rig.middle()
		for i in 3:
			if q.size() > 7 + i and q[7 + i] != "":
				mid[i] = float(q[7 + i])
		cam.look_at_from_position(mid + Vector3(sin(a) * cos(e), sin(e), cos(a) * cos(e)) * d, mid)
		RenderingServer.render_loop_enabled = true
		for i in 2:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [_folder, job[0], q[0]], 0.92)
		RenderingServer.render_loop_enabled = false
	cam.queue_free()
	rig.queue_free()
	await get_tree().process_frame


## Fond neutre et trois lampes, comme chez un photographe.
static func studio() -> Node3D:
	var room := Node3D.new()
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
	room.add_child(w)
	for l: Array in [[Vector3(-1.4, 2.2, 1.6), 5.0, Color(1.0, 0.96, 0.90)], [Vector3(1.8, 1.2, 1.2), 2.2, Color(0.80, 0.88, 1.0)], [Vector3(0.2, 1.4, -2.0), 2.6, Color(1, 1, 1)]]:
		var s := SpotLight3D.new()
		s.light_energy = l[1]
		s.light_color = l[2]
		s.light_size = 0.12
		s.spot_range = 7.0
		s.spot_angle = 40.0
		s.shadow_enabled = true
		s.transform = Transform3D(Basis.IDENTITY, l[0]).looking_at(Vector3.ZERO)
		room.add_child(s)
	return room
