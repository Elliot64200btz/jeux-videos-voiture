extends Node3D
## Photos d'un dialogue, sans le monde. Arguments : dossier, puis « qui|humeur|où est le joueur (degrés)|cadrage|secondes|nom du fichier ».
## Cadrages : face (par les yeux du joueur), gros (les mêmes, au téléobjectif), cote (un témoin, à 50° du joueur), deux (on voit
## aussi le joueur). Humeur « regard » : la tête part seulement, personne ne parle.
var cam: Camera3D


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	get_viewport().scaling_3d_scale = 1.0
	get_viewport().msaa_3d = Viewport.MSAA_4X
	Graphics.level = Graphics.HIGH
	var env := Environment.new()
	var sm := PanoramaSkyMaterial.new()
	sm.panorama = load("res://assets/sky/sky.hdr")
	env.sky = Sky.new()
	env.sky.sky_material = sm
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.20, 0.215, 0.23)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.tonemap_agx_contrast = 1.3
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-38), deg_to_rad(215), 0)
	sun.light_energy = 1.5
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 12.0
	add_child(sun)
	cam = Camera3D.new()
	add_child(cam)
	var args := OS.get_cmdline_user_args()
	for what in args.slice(1):
		var q: PackedStringArray = what.split("|")
		seed(11)
		var turn := deg_to_rad(float(q[2]))
		var toward := Vector3(sin(turn), 0, -cos(turn))
		var player := PlayerAvatar.new()
		add_child(player)
		player.setup(Humanoid.known("Karim"))
		player.position = toward * 1.5
		player.rotation.y = atan2(toward.x, toward.z)
		player.process_mode = Node.PROCESS_MODE_DISABLED
		player.body.visible = q[3] == "deux"
		var npc := NPC.new()
		add_child(npc)
		npc.setup(Humanoid.known(q[0]))
		npc.player = player
		npc._greeted = true
		if q[1] == "regard":
			npc.process_mode = Node.PROCESS_MODE_DISABLED
			npc.body.process_mode = Node.PROCESS_MODE_ALWAYS
		var eyes := Vector3(0, npc.body.eye_height(), 0)
		var mine := player.position + Vector3.UP * player.body.eye_height()
		var at := mine
		cam.position = mine
		cam.fov = {"gros": 11.0, "deux": 46.0}.get(q[3], 15.0)
		if q[3] == "cote" or q[3] == "deux":
			at = eyes + toward.rotated(Vector3.UP, deg_to_rad(50)) * (1.5 if q[3] == "cote" else 2.6)
		for i in 30:
			await get_tree().process_frame
		if q[1] != "regard":
			# l'ancienne version ne connaît pas les humeurs
			npc.callv("converse", [6.0, q[1]] if npc.get_method_argument_count("converse") > 1 else [6.0])
		for i in int(float(q[4]) * 30.0):
			if q[1] == "regard":
				npc.body.look_toward(mine, 1.0 / 30.0)
			npc.body._blink = 9.0
			if "_aside" in npc.body._life:
				npc.body._life.set("_aside", Vector2.ZERO)     # le regard posé, sans ses petits écarts
			await get_tree().process_frame
		# on cadre la tête là où le geste l'a menée, sans bouger l'œil du joueur
		var head := npc.body.to_global(npc.body.eye_position())
		cam.look_at_from_position(at, eyes + toward * 0.75 if q[3] == "deux" else head + Vector3.DOWN * 0.03)
		RenderingServer.render_loop_enabled = true
		for i in 3:
			if q[1] == "regard":
				npc.body.look_toward(mine, 0.0)
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [args[0], q[5]])
		print("photo ", what)
		RenderingServer.render_loop_enabled = false
		npc.free()
		player.free()
	OS.kill(OS.get_process_id())
