extends Node
## Le début du jeu, joué en entier : film du taxi, choix de l'épave, réparation, premier démarrage, retour à la maison.
var main: Node
var fails := 0


func check(ok: bool, what: String) -> void:
	print("%s %s" % ["OK   " if ok else "ECHEC", what])
	fails += 0 if ok else 1


func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func walk(at: Vector3) -> void:
	main.avatar.global_position = at
	await wait(0.2)


func use(word: String) -> bool:
	var found: Array = main._find_interaction()
	var ok: bool = word in str(found[0]) and (found[1] as Callable).is_valid()
	if not ok:
		print("   ici : ", found[0])
	else:
		(found[1] as Callable).call()
	return ok


func _ready() -> void:
	var pick := int(OS.get_cmdline_user_args()[0]) if not OS.get_cmdline_user_args().is_empty() else 4
	seed(5)
	State.save_path = "user://histoire%d.json" % pick
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 4:
		await get_tree().process_frame
	check(main._menu != null and not main._menu.mine, "accueil sans partie")
	main._menu._new_pressed()
	await get_tree().process_frame
	var editor: Node = main._modal_layer.get_child(main._modal_layer.get_child_count() - 1)
	check(editor is CharacterEditor, "une nouvelle partie commence par le personnage")
	var mine := Humanoid.known("Inès")
	editor.look = mine.duplicate(true)
	editor._finish()
	await get_tree().process_frame
	check(main.playing and main.story != null and State.money == 800, "la partie s'ouvre, 800 euros en poche")
	var film: Node = main.get_children().filter(func(n: Node) -> bool: return n is CanvasLayer and n.has_signal("over"))[0]
	for i in 400:
		if film.ride != null and film.ride.running:
			break
		await get_tree().process_frame
	check(film.ride != null and film.ride.running, "le film du taxi tourne")
	var length: float = film.ride.length()
	check(length > 30.0 and length < 50.0, "il dure %.0f s" % length)
	check(State.character == mine and film.ride.person.gender() == main.avatar.body.gender() and film.ride.person.gender() != film.ride.driver_of(0).gender(), "le passager est mon personnage")
	var seen := {}
	var spent := 0.0
	while is_instance_valid(film) and film.ride != null and film.ride.running and spent < 60.0:
		seen[film.ride.index] = true
		await get_tree().process_frame
		spent += get_process_delta_time()
	check(seen.size() == 7, "les sept plans passent (%d)" % seen.size())
	await wait(0.3)
	check(main.story.step() == "choix" and main.hud.visible and main.avatar.visible, "je me retrouve à pied à la casse")
	check(main.avatar.global_position.distance_to(main.story.ENTRY) < 1.0, "à l'entrée")
	main._toggle_vehicle()
	check(not main._boarding, "impossible de monter avant d'avoir choisi")
	var spot: Vector3 = main.story._spot(pick)
	await walk(spot + Vector3(0, 0, 3.0))
	check(use("Regarder"), "je regarde une épave")
	check(main.modal != null, "sa fiche s'ouvre")
	main.modal.close()
	await get_tree().process_frame
	main.story.take(pick)
	await wait(0.4)
	var row: Array = main.story.ROW[pick]
	check(State.car_id == row[0] and main.car.car_id == row[0] and State.money == 800 - int(row[1]), "achetée : %s, il reste %d euros" % [row[0], State.money])
	check(main.car.global_position.distance_to(spot) < 0.6, "elle est à sa place")
	check(main.car.start_engine() != "", "elle ne démarre pas")
	var door: Vector3 = main.car.global_transform * Vector3(-1.7, 0, 0)
	await walk(door)
	check(use("clé"), "j'essaie la clé")
	await wait(2.0)
	check(main.story.step() == "batterie", "il faut une batterie")
	await walk(Vector3(26.4, 0.05, -8.4))
	check(use("Prendre la batterie"), "je prends la batterie")
	await walk(door)
	State.save_game()
	check(use("Poser"), "je la pose")
	await wait(3.6)
	check(main.story.step() == "bougies" and main.car.has_part("battery"), "du courant")
	check(use("bougies"), "je nettoie les bougies")
	await wait(4.4)
	check(main.story.step() == "essence", "il faut de l'essence")
	await walk(Vector3(24.6, 0.05, -5.9))
	check(use("jerrican"), "je prends le jerrican")
	await walk(door)
	check(use("Verser"), "je verse")
	await wait(4.0)
	check(main.story.step() == "contact" and main.car.fuel > 8.0, "le plein de courage")
	# la partie reprise ici doit repartir au même point
	main._save()
	var kept: Dictionary = JSON.parse_string(Plateforme.service.read(State.save_path))
	check(kept["story"]["step"] == "contact" and int(kept["home"]) == State.home, "l'étape est enregistrée")
	main._set_driving(true)
	await wait(1.0)
	check(not main.car.engine_running, "premier essai : elle tousse")
	check(main.car.start_engine() == "" and not main.car.engine_running, "deuxième essai : encore")
	await wait(0.8)
	main.car.start_engine()
	await wait(1.4)
	check(main.car.engine_running and main.story.step() == "rentrer", "troisième essai : elle démarre")
	var goal: Array = main._target()
	check(not goal.is_empty() and goal[0] == "Chez toi", "le GPS mène à la maison")
	var o: Vector3 = main.car.global_position
	check(main.guide.way(Vector2(o.x, o.z), goal[1]).size() > 4, "par la route")
	for i in 8:                              # quelle que soit la maison, on passe par l'impasse, jamais à travers champs
		var way: PackedVector2Array = main.guide.way(Vector2(o.x, o.z), Vector2(main.Homes.bay(i).origin.x, main.Homes.bay(i).origin.z))
		var last: Vector2 = way[maxi(0, way.size() - 2)]
		check(absf(last.y + 53.0) < 4.0 and absf(last.x - way[-1].x) < 9.0, "maison %d : par l'impasse (%.0f, %.0f)" % [main.Homes.number(i), last.x, last.y])
	var home: Transform3D = main.Homes.drive(State.home)
	main.car.teleport(home * Transform3D(Basis(), Vector3(0, 0, 1.0)))
	await wait(3.0)
	check(main.world.homes.is_open(State.home), "la porte de mon garage se lève")
	main.car.start_engine()
	await wait(0.6)
	main.car.controlled = false
	for i in 1200:
		var at: Vector3 = main.Homes.plot(State.home).affine_inverse() * main.car.global_position
		main.car.throttle_input = 0.35 if at.z > -3.0 and main.car.speed < 2.0 else 0.0
		main.car.brake_input = 1.0 if at.z < -3.0 else 0.0
		main.car.handbrake_input = 0.0
		if main.story == null:
			break
		await get_tree().physics_frame
	var at: Vector3 = main.Homes.plot(State.home).affine_inverse() * main.car.global_position
	check(main.story == null and State.story["step"] == "fini", "rentrée au garage, dedans (%.2f, %.2f)" % [at.x, at.z])
	check(main.car.notes.is_empty() if "notes" in main.car else true, "sans toucher les murs")
	main._set_driving(false)
	await wait(0.3)
	check(main.avatar.global_position.distance_to(main.car.global_position) < 4.0, "je descends dans le garage")
	await walk(main.Homes.doorstep(State.home))
	check(use("Rentrer chez toi"), "je rentre chez moi")
	check(main.modal != null, "la maison s'ouvre")
	main._rest(main.modal, 8.0)
	await wait(4.0)
	check(not main.world.homes.is_open(State.home) or main.Homes.around(State.home, main.avatar.global_position), "la porte attend")
	await walk(Vector3(-60, 0.1, 12))
	await wait(3.0)
	check(not main.world.homes.is_open(State.home), "elle se referme derrière moi")
	State.load_game()
	check(State.story["step"] == "fini", "l'histoire est finie pour de bon")
	print("BILAN histoire : %d échec(s)" % fails)
	OS.kill(OS.get_process_id())
