extends "res://tests/_amis_vue.gd"
## Ce que coûtent les voitures des amis : appels de dessin et triangles avec 0, 3 puis 7 amis autour de moi.


func measure() -> Array:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	var o := [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)]
	RenderingServer.render_loop_enabled = false
	return o


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://poids_amis.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 4:
		await get_tree().process_frame
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	main._on_new_game("citadine", Humanoid.known("Kévin"))
	main.world.weather.running = false
	main.world.weather.set_hour(15.0)
	main.traffic.set_open(false)
	main.online.link.mode = "host"
	main.online.link.me = 1
	main.online.link.cards = {1: {"nom": "Lucas"}}
	main.online._on_opened()
	var ids := ["tsubame", "coupe", "levant", "berline", "kompakt", "sechs", "griffe"]
	var names := ["Nina", "Karim", "Bernard", "Kévin", "Marcel", "Nina", "Karim"]
	# une ligne droite de campagne : les amis devant moi, comme sur une grille puis étirés
	var pts: PackedVector3Array = main.world.race_path
	var n := pts.size()
	var base: int = main.world.start_index
	for wild in [true]:
		for id in main.online.players.keys():
			main.online._on_player_out(id, "part")
		fakes.clear()
		for i in 7:
			friend(i + 2, "Ami %d" % i, ids[i], {}, Humanoid.known(names[i]), wild and i < 3)
		var a := pts[posmod(base - 20, n)]
		var way := (pts[posmod(base - 19, n)] - a).normalized()
		main._set_driving(true)
		main.car.teleport(Transform3D(Basis.looking_at(way, Vector3.UP), ground(a.x, a.z)))
		main.camera.car_view = 0
		for spread in [["serrés", 3]]:
			for i in 7:
				var k := posmod(base - 20 + int(spread[1]) * (1 + i / 2) , n)
				var way2 := (pts[posmod(k + 1, n)] - pts[k]).normalized()
				var p := pts[k] + way2.cross(Vector3.UP) * (1.9 if i % 2 == 0 else -1.9)
				fakes[i + 2] = [ground(p.x, p.z), atan2(-way2.x, -way2.z), true]
			await wait(1.5)
			main.camera.snap()
			await wait(0.3)
			var kept := fakes
			fakes = {}                               # plus de nouvelles d'eux : ce que je cache reste caché
			var full: Array = await measure()
			for id: int in main.online.players:
				if id > 4:
					main.online.players[id].car.visible = false
			var three: Array = await measure()
			for id: int in main.online.players:
				main.online.players[id].car.visible = false
			var none: Array = await measure()
			for id: int in main.online.players:
				main.online.players[id].car.visible = true
			fakes = kept
			var far: float = fakes[2][0].distance_to(main.car.global_position)
			var last: float = fakes[8][0].distance_to(main.car.global_position)
			print("POIDS %s, %s (%.0f à %.0f m) : seul %d appels %.2f M ; +3 amis %d appels %.2f M ; +7 amis %d appels %.2f M" % ["épaves" if wild else "voitures propres", spread[0], far, last,
				none[0], none[1] / 1e6, three[0] - none[0], (three[1] - none[1]) / 1e6, full[0] - none[0], (full[1] - none[1]) / 1e6])
	OS.kill(OS.get_process_id())
