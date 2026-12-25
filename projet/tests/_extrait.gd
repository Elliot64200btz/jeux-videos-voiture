extends Node
## Tourne un morceau du film pour en faire une vidéo (Godot --write-movie). Variables : PREMIER (plan), SECONDES, QUALITE, FILM.


func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main._menu.visible = false
	main._preview.visible = false
	main._preview_person.visible = false
	main.camera.set_process(false)
	var level := OS.get_environment("QUALITE")
	Graphics.apply(int(level) if level != "" else Graphics.BALANCED, main.view, main.world.environment, main.world.sun)
	main.view.sub.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	main.view.sub.scaling_3d_scale = 1.0
	main.view.sub.msaa_3d = Viewport.MSAA_4X if level == "0" else Viewport.MSAA_2X
	var name_ := OS.get_environment("FILM")
	var film: CineFilm = load("res://scripts/cine/%s.gd" % (name_ if name_ != "" else "opening")).new()
	add_child(film)
	film.setup(main.world)
	await film.load_cast()
	await film.prepare(main)
	film.play(int(OS.get_environment("PREMIER")))
	var until := film.clock + float(OS.get_environment("SECONDES"))
	print("extrait : départ à l'image %d" % Engine.get_frames_drawn())
	print("extrait : mémoire %.2f Go, images %.2f Go, formes %.2f Go" % [OS.get_static_memory_usage() / 1e9, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1e9, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1e9])
	while film.running and film.clock < until:
		await get_tree().process_frame
	print("extrait : fin à l'image %d" % Engine.get_frames_drawn())
	get_tree().quit()
