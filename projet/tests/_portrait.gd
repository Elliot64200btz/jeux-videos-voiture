extends Node3D
## Portraits rapides, sans le monde. Arguments : dossier, puis « qui|cadrage|angle|réglages JSON|nom du fichier|lumière ».
## Cadrages : visage, oeil, tete, buste, corps, mains, tenue, pieds, 3m, 12m. Lumières : jour (sinon), ombre, nuit, contre.
## Le réglage JSON « niveau » choisit la qualité (0 : Ultra … 4 : Mobile) ; « mine » une expression.
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var lamp: OmniLight3D


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_4X
	env = Environment.new()
	var sky := Sky.new()
	var sm := PanoramaSkyMaterial.new()
	sm.panorama = load("res://assets/sky/sky.hdr")
	sky.sky_material = sm
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.20, 0.215, 0.23)
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.tonemap_agx_contrast = 1.3
	env.ssao_enabled = true
	env.ssao_radius = 0.9
	env.ssao_intensity = 2.4
	env.ssao_power = 1.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-38), deg_to_rad(215), 0)
	sun.light_energy = 1.5
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.shadow_enabled = true
	sun.shadow_normal_bias = 2.0
	sun.shadow_bias = 0.03
	sun.directional_shadow_max_distance = 12.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	add_child(sun)
	lamp = OmniLight3D.new()
	lamp.position = Vector3(-1.4, 2.9, -1.6)
	lamp.omni_range = 9.0
	lamp.light_energy = 3.0
	lamp.light_color = Color(1.0, 0.72, 0.42)
	lamp.shadow_enabled = true
	add_child(lamp)
	cam = Camera3D.new()
	add_child(cam)
	var args := OS.get_cmdline_user_args()
	for what in args.slice(1):
		var q: PackedStringArray = what.split("|")
		var look: Dictionary = Humanoid.known(q[0]) if Humanoid.KNOWN.has(q[0]) else Humanoid.random_look()
		if q.size() > 3 and q[3] != "":
			look.merge(JSON.parse_string(q[3]), true)
		light(q[5] if q.size() > 5 else "jour")
		Graphics.level = int(look.get("niveau", Graphics.HIGH))
		HairCards.trial = look.has("temporel")          # comme sur le Mac : transparence tramée, lissée dans le temps
		get_viewport().use_taa = HairCards.trial
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED if HairCards.trial else Viewport.MSAA_4X
		seed(7)
		var body := Humanoid.new()
		add_child(body)
		body.build(look)
		body.stand_still()
		body._blink = 60.0
		if look.has("mine"):
			body.expression(look["mine"], 60.0)
		for i in 20:
			await get_tree().process_frame
		var yaw := deg_to_rad(float(q[2])) if q.size() > 2 else 0.0
		var h := body.eye_height()
		var shot: Array = {"visage": [h - 0.03, 0.62, 24.0], "tete": [h + 0.01, 0.80, 24.0], "3m": [h * 0.60, 3.0, 45.0], "12m": [h * 0.60, 12.0, 45.0], "oeil": [h, 0.30, 17.0], "buste": [h - 0.22, 1.35, 28.0], "corps": [h * 0.54, 3.7, 32.0],
			"mains": [h * 0.52, 1.0, 30.0], "tenue": [h * 0.66, 1.6, 34.0], "pieds": [0.22, 1.3, 34.0]}[q[1] if q.size() > 1 else "visage"]
		cam.fov = shot[2]
		var eyes := body.to_global(body.eye_position())
		var at := Vector3(eyes.x if float(shot[0]) > h * 0.7 else 0.0, float(shot[0]) + eyes.y - h, eyes.z if float(shot[0]) > h * 0.7 else 0.0)
		cam.position = at + Vector3(sin(yaw), 0.02, -cos(yaw)) * float(shot[1])
		cam.look_at(at)
		RenderingServer.render_loop_enabled = true
		for i in (16 if HairCards.trial else 3):
			await RenderingServer.frame_post_draw
		var title := "%s_%s_%s" % [q[0], q[1] if q.size() > 1 else "visage", q[2] if q.size() > 2 else "0"]
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args[0], q[4] if q.size() > 4 and q[4] != "" else title])
		print("photo ", what)
		RenderingServer.render_loop_enabled = false
		remove_child(body)
		body.free()
	OS.kill(OS.get_process_id())


func light(kind: String) -> void:
	sun.visible = kind != "nuit"
	lamp.visible = kind == "nuit"
	sun.light_energy = {"ombre": 0.0}.get(kind, 1.5)
	sun.rotation = Vector3(deg_to_rad(-38), deg_to_rad(20 if kind == "contre" else 215), 0)
	env.ambient_light_energy = 0.12 if kind == "nuit" else 1.0
	env.background_energy_multiplier = 0.12 if kind == "nuit" else 1.0
