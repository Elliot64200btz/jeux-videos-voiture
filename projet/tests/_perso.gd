extends Node
## Photos de l'écran d'accueil et de l'éditeur de personnage. Arguments : dossier, puis « accueil »,
## ou « onglet|qui|réglages en JSON ».
var main: Node

func shot(name_: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [OS.get_cmdline_user_args()[0], name_])
	print("photo ", name_)
	RenderingServer.render_loop_enabled = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://perso.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 8:
		await get_tree().process_frame
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	main.view.sub.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	main.view.sub.scaling_3d_scale = 1.0
	var n := 0
	for what in OS.get_cmdline_user_args().slice(1):
		n += 1
		if what == "accueil":
			for i in 30:
				await get_tree().process_frame
			await shot("%02d_accueil" % n)
			continue
		var q: PackedStringArray = what.split("|")
		var look: Dictionary = Humanoid.known(q[1]) if Humanoid.KNOWN.has(q[1]) else main._menu.look.duplicate(true)
		if q.size() > 2:
			look.merge(JSON.parse_string(q[2]), true)
		main._menu.look = look
		main._menu._edit()
		var editor: CharacterEditor = main._modal_layer.get_child(-1)
		await get_tree().process_frame
		editor._go(q[0].replace("_", " "))
		for i in 90:
			await get_tree().process_frame
		await shot("%02d_%s_%s" % [n, q[0].substr(0, 4), q[1]])
		editor._finish()
		await get_tree().process_frame
		await get_tree().process_frame
	OS.kill(OS.get_process_id())
