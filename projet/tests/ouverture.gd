extends "res://tests/input.gd"
## Le film d'ouverture dans le vrai jeu : il se prépare, on le passe, on le passe pendant qu'il se prépare, on le revoit
## jusqu'au bout, puis on joue. godot --headless --fixed-fps 60 --path . res://tests/ouverture.tscn


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func projector() -> Cinema:
	for c in main.get_children():
		if c is Cinema and not c.is_queued_for_deletion():
			return c
	return null


## Les objets du jeu, sans le paysage : ses arbres se chargent et se rangent quand la caméra bouge.
func count() -> int:
	return get_tree().get_node_count() - main.world.region.find_children("*", "", true, false).size()


func films() -> int:
	var n := 0
	for c in main.get_children():
		if (c is CineFilm or c is Cinema) and not c.is_queued_for_deletion():
			n += 1
	return n


## Lance le film depuis l'accueil et attend le premier plan.
func launch() -> Cinema:
	main._menu.watch_film.emit()
	var c := projector()
	for i in 2400:
		if c == null or not is_instance_valid(c) or c._film != null and c._film.running:
			break
		await get_tree().process_frame
	return c


func same_world(label: String) -> void:
	var w: Weather = main.world.weather
	check(label + " : temps, caméra et météo normaux", Engine.time_scale == 1.0 and Engine.physics_ticks_per_second == 120 and main.camera.cam.current
		and w.film_exposure == 0.0 and w.camera == main.camera.cam and absf(w.hour - 16.2) < 0.2 and main.is_processing() and main.is_physics_processing(), "%.1f h" % w.hour)


func _run() -> void:
	get_tree().current_scene = null
	get_tree().change_scene_to_file("res://main.tscn")
	await wait(1.5)
	main = get_tree().current_scene
	var nodes := count()
	var cinema := await launch()
	check("le film démarre", cinema != null and is_instance_valid(cinema) and cinema._film.running and main._menu == null)
	var limit := Time.get_ticks_msec() + 12000          # le film suit la musique, donc l'heure de la vraie vie
	while cinema._film.index < 2 and Time.get_ticks_msec() < limit:
		await get_tree().process_frame
	check("les plans s'enchaînent avec la musique", cinema._film.index >= 2, "plan %d" % cinema._film.index)
	await tap(KEY_SPACE)
	check("Espace le passe, l'accueil revient", main._menu != null and films() == 0)
	same_world("après le passage")
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	check("il ne se relancera pas tout seul", bool(cfg.get_value("jeu", "film_vu", false)))
	await wait(1.0)
	check("rien du film ne reste dans le monde", count() <= nodes + 12, "%d nœuds, %d avant" % [count(), nodes])

	main._menu.watch_film.emit()
	await frames(40)
	await tap(KEY_ESCAPE)
	check("on peut le passer pendant qu'il se prépare", main._menu != null and films() == 0)
	await wait(1.5)
	check("il ne revient pas après coup", main._menu != null and films() == 0 and count() <= nodes + 12, "%d nœuds" % count())

	cinema = await launch()
	cinema._film.soundtrack = null                      # sans la musique, il avance au rythme des images calculées
	var seen := {}
	var burnt := false
	var title := false
	var blinks := 0                                      # images où la météo a repris la clarté réglée par le film
	for i in 60 * 110:
		if not is_instance_valid(cinema) or cinema.is_queued_for_deletion() or cinema._film == null or cinema._film.is_queued_for_deletion():
			break
		var film: Opening = cinema._film
		seen[film.index] = true
		burnt = burnt or film._fire != null
		title = title or film._title.visible
		if film.running and film.clock > 0.0 and absf(main.world.environment.tonemap_exposure - main.world.weather.film_exposure) > 0.001:
			blinks += 1
		await get_tree().process_frame
	check("revu jusqu'au bout : tous les plans, le feu et le titre", seen.size() == 40 and burnt and title, "%d plans" % seen.size())
	check("la météo ne fait pas clignoter le film", blinks == 0, "%d images" % blinks)
	await frames(4)
	check("à la fin, l'accueil revient tout seul", main._menu != null and films() == 0)
	same_world("après la fin")

	check("bouton « Nouvelle partie »", await press(main._menu, "Nouvelle partie"))
	await wait(0.3)
	var editor: Node = main._modal_layer.get_child(main._modal_layer.get_child_count() - 1)
	check("elle commence par le personnage", editor is CharacterEditor)
	editor.queue_free()
	main._on_new_game("citadine", Humanoid.known("Kévin"))      # la suite (taxi, casse) a son propre essai : histoire.gd
	await wait(1.5)
	var hour: float = main.world.weather.hour
	await wait(6.0)
	check("la partie commence et l'heure tourne", main.playing and main.world.weather.hour > hour, "%.3f puis %.3f" % [hour, main.world.weather.hour])
	main.traffic.set_open(false)
	var car: GameCar = main.car
	car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-30, 0.1, 93)))
	await wait(0.6)
	main.avatar.global_position = car.global_position + Vector3(0, 0, 1.8)
	await wait(0.4)
	await tap(KEY_F)
	for i in 80:
		if main.driving and main.entry == null and car.engine_running:
			break
		await wait(0.1)
	await hold(KEY_W, 4.0)
	check("la voiture roule normalement", main.driving and car.linear_velocity.length() > 5.0, "%.0f km/h" % (car.linear_velocity.length() * 3.6))
	print("--- %d échec(s) ---" % failures)
	OS.kill(OS.get_process_id())
