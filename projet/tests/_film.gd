extends Node
## Aperçu d'un film, plan par plan. Arguments : <dossier> <script du film> <premier plan> <dernier plan> <images par plan> [taille du pas]
var film: CineFilm


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	RenderingServer.render_loop_enabled = false
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main._menu.visible = false
	main._preview.visible = false
	main._preview_person.visible = false
	main.camera.set_process(false)
	Graphics.apply(int(OS.get_environment("QUALITE")) if OS.get_environment("QUALITE") != "" else Graphics.BALANCED, main.view, main.world.environment, main.world.sun)
	main.view.sub.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	main.view.sub.scaling_3d_scale = 1.0
	main.view.sub.msaa_3d = Viewport.MSAA_2X
	film = load("res://scripts/cine/%s.gd" % args[1]).new()
	add_child(film)
	film.setup(main.world)
	await film.load_cast()
	if film.has_method("prepare"):
		await film.prepare(main)
	var first := int(args[2])
	var last := mini(int(args[3]), film.shots.size() - 1)
	var wanted := int(args[4])
	if DisplayServer.get_name() == "headless":
		film.play(first)
		while film.running and film.index <= last:
			await get_tree().process_frame
		var starts: Array = []
		for i in film.shots.size():
			starts.append([film.start_time(i), film.shots[i]["name"], film.shots[i]["act"], film.shots[i]["for"]])
		FileAccess.open(out + "/reperes.json", FileAccess.WRITE).store_string(JSON.stringify({"plans": starts, "chocs": film.cues, "duree": film.length()}))
		print("traces de pneus posées : %d" % SkidMarks.here.multimesh.visible_instance_count)
		for v: Vector2 in [Vector2(-600, -645), Vector2(-598, -650), Vector2(-604, -640), Vector2(-616, -650), Vector2(-613, -655), Vector2(-590, -676), Vector2(-588, -664)]:
			print("sol en %s : %.1f" % [v, main.world.ground_at(v.x, v.y)])
		print("film lu sans image : %.1f s, %d plans" % [film.clock, film.shots.size()])
		OS.kill(OS.get_process_id())
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	RenderingServer.render_loop_enabled = false
	film.play(first)
	for n in range(first, last + 1):
		var shot: Dictionary = film.shots[n]
		for k in wanted:
			var goal := film.start_time(n) + float(shot["for"]) * (k + 0.5) / wanted
			while film.running and film.clock < goal:
				await get_tree().process_frame
			RenderingServer.render_loop_enabled = true
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			RenderingServer.render_loop_enabled = false
			get_viewport().get_texture().get_image().save_jpg("%s/%02d_%d.jpg" % [out, n, k], 0.88)
		print("plan %d fait, %.1f s, appels %d" % [n, film.clock, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	OS.kill(OS.get_process_id())
