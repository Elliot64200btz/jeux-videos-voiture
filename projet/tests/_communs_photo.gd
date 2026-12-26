extends Node3D
## Planches des pièces communes de l'établi, toutes ramenées à la même taille : godot … _communs_photo.tscn -- <dossier> <code> [angle] [hauteur]

const Model := preload("res://scripts/motor/motor_model.gd")


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var lib: MeshLibrary = load("res://assets/moteurs/%s.res" % args[1])
	var model := Model.new()
	add_child(model)
	model.whole = model.skin({}, false)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.045, 0.05, 0.06)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.environment.ambient_light_energy = 0.35
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.55, 0.6, 0.7)
	mat.sky_horizon_color = Color(0.9, 0.9, 0.9)
	mat.ground_bottom_color = Color(0.1, 0.1, 0.1)
	mat.ground_horizon_color = Color(0.4, 0.4, 0.4)
	sky.sky_material = mat
	env.environment.sky = sky
	env.environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	add_child(env)
	for d: Vector3 in [Vector3(-0.6, -1.0, -0.7), Vector3(0.9, -0.4, -0.5), Vector3(0.1, -0.3, 1.0)]:
		var sun := DirectionalLight3D.new()
		sun.look_at_from_position(-d, Vector3.ZERO)
		sun.light_energy = 1.5 if d.x < 0 else 0.7
		add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 30
	add_child(cam)
	var angle := deg_to_rad(float(args[2])) if args.size() > 2 else 0.6
	var high := deg_to_rad(float(args[3])) if args.size() > 3 else 0.45
	var dir := Vector3(sin(angle) * cos(high), sin(high), cos(angle) * cos(high))
	cam.look_at_from_position(dir * 9.6, Vector3.ZERO)
	var right := cam.basis.x
	var up := cam.basis.y
	var ids := lib.get_item_list()
	var page := 0
	while page * 20 < ids.size():
		var shown: Array[Node3D] = []
		for k in range(20):
			var i := page * 20 + k
			if i >= ids.size():
				break
			var node := MeshInstance3D.new()
			node.mesh = lib.get_item_mesh(ids[i])
			node.material_override = model.whole
			var box := node.mesh.get_aabb()
			var s := 1.12 / box.size.length()
			node.scale = Vector3.ONE * s
			var cell := right * ((k % 5) - 2.0) * 1.32 + up * (1.5 - floorf(k / 5.0)) * 1.16
			node.position = cell - box.get_center() * s
			add_child(node)
			shown.append(node)
			var name_ := Label3D.new()
			name_.text = lib.get_item_name(ids[i])
			name_.font_size = 40
			name_.pixel_size = 0.0022
			name_.position = cell - up * 0.52 + dir * 0.6
			name_.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			add_child(name_)
			shown.append(name_)
		for i in range(5):
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/%s_%d.jpg" % [args[0], args[1], page], 0.9)
		for n in shown:
			n.queue_free()
		page += 1
	print("photos ", page)
	get_tree().quit()
