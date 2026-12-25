extends Node
## Photos du film à des instants précis : on joue le film en accéléré, sans image, et on ne calcule que les images voulues.
## Arguments : dossier, puis « plan:part » (part du plan, 0 à 1)… Variables : TAILLE (largeurxhauteur), QUALITE, AVANCE (secondes jouées avant la photo).


func _memory(what: String) -> void:
	var m := 0.0
	var f := FileAccess.open("/proc/self/statm", FileAccess.READ)
	if f != null:
		m = float(f.get_line().split(" ")[1]) * 4096.0 / 1e9
	print("mémoire %-10s total %.2f Go, scripts et objets %.2f, images %.2f, formes %.2f" % [what, m, OS.get_static_memory_usage() / 1e9, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1e9, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1e9])


## Des images calculées pour rien, le monde arrêté : la brume, les reflets et l'exposition ont besoin de quelques images.
func settle(images: int) -> void:
	get_tree().paused = true
	for i in images:
		await RenderingServer.frame_post_draw
	get_tree().paused = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RenderingServer.render_loop_enabled = false
	var args := OS.get_cmdline_user_args()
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
	main.view.sub.msaa_3d = Viewport.MSAA_2X
	_memory("monde")
	# Sans image du tout, le moteur garde en mémoire tout ce qu'il aurait envoyé à la carte graphique : on laisse donc
	# passer des images vides (la vue 3D est arrêtée), et on ne la rallume que pour les photos
	var sub: SubViewport = main.view.sub
	var blind := OS.get_environment("MUET") != ""      # sans image : seulement la liste de ce qui fume
	RenderingServer.render_loop_enabled = not blind
	if not blind:
		await settle(16)                   # le ciel et les capteurs de reflets se calculent avec la vue allumée, sinon ils gardent n'importe quoi
	sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var film := Opening.new()
	add_child(film)
	film.setup(main.world)
	await film.load_cast()
	_memory("voitures")
	await film.prepare(main)
	_memory("plateau")
	var want: Array = []
	for a in args.slice(1):
		var bits := a.split(":")
		want.append([int(bits[0]), float(bits[1]) if bits.size() > 1 else 0.5])
	want.sort()
	var at := 0
	for w: Array in want:
		var shot: int = w[0]
		if not film.running or film.index != shot:
			film.play(maxi(0, shot - 1))      # le plan d'avant, pour que la fumée soit déjà là
		while film.running and (film.index < shot or film.index == shot and film._shot_time < float(film.shots[shot]["for"]) * float(w[1])):
			await get_tree().process_frame
		_puffs(film)
		if blind:
			continue
		sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		await settle(8 if OS.get_environment("DESSIN") == "" else 2)
		if OS.get_environment("DESSIN") != "":
			_puffs(film)
		get_viewport().get_texture().get_image().save_jpg("%s/%02d_%02d.jpg" % [args[0], shot, int(float(w[1]) * 100)], 0.9)
		sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_memory(film.shots[shot]["name"])
		print("photo ", film.shots[shot]["name"])
		at += 1
	print("fini")
	OS.kill(OS.get_process_id())


## Ce qui fume ou brûle autour des voitures du plan.
func _puffs(film: Opening) -> void:
	var out := PackedStringArray()
	for car: GameCar in film.find_children("*", "RigidBody3D", true, false):
		if not car.visible:
			continue
		for p: CPUParticles3D in car.find_children("*", "CPUParticles3D", true, false):
			if p.emitting:
				var what := "pneu" if p is TireSmoke else ("vapeur" if p == car._steam else ("étincelles" if p == car._sparks else "feu"))
				out.append("%s:%s" % [car.car_id, what])
		if car.blaze.alight or car.blaze._fire != null:
			out.append("%s EN FEU %.2f (%s)" % [car.car_id, car.blaze.level, car.blaze.why])
	print("fumées ", film.shots[film.index]["name"], " : ", ", ".join(out))
	if OS.get_environment("DESSIN") == "":
		return
	# ce que la carte graphique dessine vraiment, où que ce soit dans le jeu
	for p: CPUParticles3D in get_tree().root.find_children("*", "CPUParticles3D", true, false):
		var drawn := RenderingServer.multimesh_get_visible_instances(p.get_base())
		if drawn == 0 or not p.is_visible_in_tree():
			continue
		var data := RenderingServer.multimesh_get_buffer(p.get_base())
		var step := data.size() / maxi(1, p.amount)
		var seen := 0
		var sample := ""
		for i in p.amount:
			var o := i * step
			var size := Vector3(data[o], data[o + 4], data[o + 8]).length()
			if size > 0.001:
				seen += 1
				if sample == "":
					sample = "ex. (%.1f, %.1f, %.1f) taille %.2f couleur (%.2f, %.2f, %.2f, %.2f)" % [data[o + 3], data[o + 7], data[o + 11], size, data[o + 12], data[o + 13], data[o + 14], data[o + 15]]
		if p is TireSmoke:
			print("      teinte ", p.color, " dégradé ", (p.color_ramp as Gradient).colors, " ", (p.color_ramp as Gradient).offsets, " force ", p._much, " taille du tampon ", data.size(), " traite ", p.is_processing_internal())
			var o := 0
			for i in p.amount:
				if Vector3(data[i * step], data[i * step + 4], data[i * step + 8]).length() > 0.001:
					o = i * step
					break
			print("      ligne ", data.slice(o, o + step))
		print("   dessiné : ", p.get_path(), " amount ", p.amount, " visibles ", drawn, " avec une taille ", seen, " émet ", p.emitting, " ", sample)
