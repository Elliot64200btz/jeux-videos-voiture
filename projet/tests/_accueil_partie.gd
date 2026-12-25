extends Node
## Photos de l'accueil avec une partie enregistrée : ma voiture en arrivant, sept secondes plus tard, puis une épave. _accueil_partie.tscn -- <dossier> [partie.json]
## Sans fichier, une voiture réparée et repeinte est inventée.
var main: Node
var folder := ""


func shot(title: String) -> void:
	for i in 20:
		await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, title])
	print("photo ", title)
	RenderingServer.render_loop_enabled = false


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
	folder = args[0]
	State.save_path = "user://photo_accueil.json"
	if args.size() > 1:
		Plateforme.service.write(State.save_path, FileAccess.get_file_as_string(args[1]))
	else:
		State.new_game("citadine", Humanoid.known("Inès"))
		State.unpack_car(State.used_car("kompakt", 0.95))
		State.set_look({"paint": Color("1d4f91"), "rust": 0.0, "dirt": 0.1, "age": 0.1, "stripes": 1, "finish": "metal"})
		State.save_game()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 8:
		await get_tree().process_frame
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	main.view.sub.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	main.view.sub.scaling_3d_scale = 1.0
	await shot("1_ma_voiture")
	main.camera._orbit += 0.9
	await shot("2_plus_tard")
	main._menu._select_car("coupe")
	main.camera._orbit -= 0.9
	await shot("3_epave")
	OS.kill(OS.get_process_id())
