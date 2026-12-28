extends Node
## Test automatique : joue une partie sans affichage et vérifie les points clés.
## godot --headless --fixed-fps 60 --path . res://tests/smoke.tscn [-- citadine|berline|coupe]

const CityPlan := preload("res://scripts/world/city_plan.gd")
var main: Node
var failures := 0
var car_id := "citadine"
var autopilot: AIDriver


func check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		failures += 1
	print("%s  %s  %s" % ["OK  " if ok else "ECHEC", label, detail])


func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func _physics_process(_delta: float) -> void:
	if autopilot != null:
		main.car.controlled = false


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if Data.CARS.has(arg):
			car_id = arg
	State.save_path = "user://test_save.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(1.0)
	check("accueil affiché", main.world != null and main._menu != null)
	check("aperçu de la voiture posé au sol", absf(main._preview.global_position.y) < 0.15, "y=%.3f" % main._preview.global_position.y)

	main._on_new_game(car_id, {"skin": 2, "hair": 3, "hair_style": 1, "top": 1, "bottom": 2})
	await wait(2.0)
	var car: GameCar = main.car
	check("partie lancée", main.playing and car != null and not main.driving)
	car.impact.connect(func(kind, strength):
		print("    choc %s %.1f m/s en %s (course: %s)" % [kind, strength, car.global_position.snappedf(0.1), main.race.state]))
	check("voiture stable au départ", car.linear_velocity.length() < 0.3 and absf(car.global_position.y) < 0.15,
		"v=%.3f y=%.3f up=%.3f" % [car.linear_velocity.length(), car.global_position.y, car.global_basis.y.y])
	check("personnage posé au sol", main.avatar.is_on_floor(), "y=%.3f" % main.avatar.global_position.y)

	# À pied
	var before: Vector3 = main.avatar.global_position
	Input.action_press("move_forward")
	await wait(1.5)
	Input.action_release("move_forward")
	check("le personnage marche", main.avatar.global_position.distance_to(before) > 1.5, "%.1f m" % main.avatar.global_position.distance_to(before))

	# Conduite
	main._set_driving(true)
	await wait(0.5)
	check("moteur démarré", car.engine_running)
	before = car.global_position
	Input.action_press("throttle")
	await wait(3.0)
	var speed_3s := car.linear_velocity.length() * 3.6
	await wait(1.0)
	Input.action_release("throttle")
	check("la voiture accélère", speed_3s > 12.0, "%.0f km/h en 3 s, %.0f m parcourus" % [speed_3s, car.global_position.distance_to(before)])
	Input.action_press("brake")
	await wait(2.5)
	Input.action_release("brake")
	check("la voiture freine", absf(car.local_velocity.z) < 6.0, "%.1f m/s" % -car.local_velocity.z)
	await wait(1.0)

	# Déplacement demandé comme depuis un bouton (hors pas de physique), là où aucune voiture ne passe
	for i in 40:
		if not main._taken(Vector3(-40, 0, 93)):
			break
		await wait(0.5)
	await get_tree().process_frame
	car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-40, 0.1, 93)))
	await wait(0.5)
	check("déplacement depuis l'interface", car.global_position.distance_to(Vector3(-40, 0, 93)) < 1.0, str(car.global_position.snappedf(0.1)))

	# Atelier : montage du phare droit
	car.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(-80, 0.1, 38)))
	await wait(1.0)
	main._set_driving(false)
	await wait(0.5)
	State.add_to_inventory(State.make_part("headlight_r", "std", 0.8))
	main._open_workshop()
	await wait(0.3)
	var workshop: Workshop = main.modal
	check("atelier ouvert au garage", workshop != null and workshop.in_garage, workshop.summary())
	await fit(workshop, "headlight_r")
	check("phare droit monté", car.has_part("headlight_r") and car.nodes["headlight_r"].visible)
	var power_before := car.engine_factor()
	State.add_to_inventory(State.make_part("spark_plugs", "sport", 1.0))
	workshop.refresh()
	await fit(workshop, "spark_plugs")
	check("des bougies neuves donnent de la puissance", car.engine_factor() > power_before, "%.3f -> %.3f" % [power_before, car.engine_factor()])
	check("capot ouvert pendant le travail", car.nodes["hood"].rotation.x > 0.5)
	workshop.close()
	await wait(1.5)

	# Garage : lavage, peinture, boutique, outils, vente
	State.add_money(2000)
	# autocollants : essai gratuit, annulation, paiement, puis enregistrés avec la voiture
	main._open_workshop("Autocollants")
	var bench: Workshop = main.modal
	bench._add_sticker("numero")
	bench._set_sticker("text", "27", true)
	bench._drop_draft()
	check("essai d'autocollant annulé", (car.look["stickers"] as Array).is_empty())
	for kind in Livery.KINDS:
		bench._add_sticker(kind)
	bench._set_sticker("angle", 12.0)
	bench._move_side("dessus")
	State.money = maxi(State.money, 60)
	var purse := State.money
	bench._pay(25, "frottement", "Collé")
	bench.close()
	await get_tree().process_frame
	var kept := JSON.stringify(State.pack_car())
	check("autocollants payés et gardés", State.money == purse - 25 and State.stickers.size() == Livery.KINDS.size() and kept.contains("gommard"))
	car.look["stickers"] = JSON.parse_string(kept)["stickers"]       # comme après une reprise de partie
	car.refresh_look()
	State.set_look(car.look)
	check("autocollants relus", State.stickers.size() == Livery.KINDS.size() and float(State.stickers[-1]["y"]) == 0.0)
	main._open_workshop("Entretien")
	var studio: Workshop = main.modal
	for service in Workshop.SERVICES:
		studio._serve(service)
	studio._go("Peinture")
	studio._try("paint", Data.PAINT_COLORS["Jaune citron"])
	studio._go("Jantes")
	check("un essai non payé s'annule", car.look["paint"] != Data.PAINT_COLORS["Jaune citron"])
	studio._try("rim_style", "nid")
	studio._pay(80, "cle_choc", "")
	studio._go("Peinture")
	studio._try("paint", Data.PAINT_COLORS["Violet"])
	studio._try("finish", "nacre")
	studio._try("stripes", 1)
	studio._pay(120, "peinture", "")
	if not car.has_part("hood"):
		# certaines épaves arrivent sans capot : on en pose un de la casse
		State.add_to_inventory(State.make_part("hood", "std", 0.4))
		studio.refresh()
		await fit(studio, "hood")
	studio._go("Tôlerie")
	studio._select("hood")
	studio._fix_panel("hood")
	studio._begin("hood", -1)
	Input.action_press("interact")
	for i in 200:
		await wait(0.1)
		if studio._job.is_empty():
			break
	Input.action_release("interact")
	check("capot démonté", not car.has_part("hood") and State.inventory.any(func(p): return p["type"] == "hood"))
	await fit(studio, "hood")
	check("capot remonté", car.has_part("hood") and car.nodes["hood"].visible)
	studio.close()
	check("jantes et finition gardées", car.look["rim_style"] == "nid" and car.look["finish"] == "nacre" and int(car.look["stripes"]) == 1)
	await wait(0.3)
	main._open_garage()
	var menu: Modal = main.modal
	main._garage_shop(menu)
	main.shops._buy_part(menu, "Moteur", ["std"], main._garage_shop.bind(menu), "turbo", "std", 450)
	main._garage_tools(menu)
	main._buy_tool(menu, "jack")
	main._sell_menu(menu, 0.5, main._garage_home.bind(menu))
	main._garage_home(menu)
	menu.close()
	await wait(0.3)
	check("lavage et peinture", float(car.look["dirt"]) == 0.0 and car.look["paint"] == Data.PAINT_COLORS["Violet"])
	check("outil acheté", State.tools.has("jack"))
	check("turbo en coffre", State.inventory.any(func(p): return p["type"] == "turbo"))

	# Casse
	var count: int = main.junk.size()
	var buried: int = main.junk.filter(func(e: Dictionary) -> bool: return e["node"] == null).size()
	check("des pièces en vue et d'autres enfouies", count == 24 and buried == 18, "%d dont %d enfouies" % [count, buried])
	check("la pièce qui manque est en vue", main.junk.any(func(e: Dictionary) -> bool: return e["part"]["type"] == "headlight_r" and e["node"] != null))
	var walking: bool = not main.driving
	main._dig(0)
	await wait(2.8)
	check("fouiller un tas fait sortir une pièce", main.junk.filter(func(e: Dictionary) -> bool: return e["node"] == null).size() == 17 and not main._digging and walking == (not main.driving))
	var money: int = State.money
	main._buy_junk(main.junk[0])
	check("achat à la casse", main.junk.size() == count - 1 and State.money < money, "%d pièces, %d €" % [count, money - State.money])

	# Sauvegarde
	main._save()
	var saved_money: int = State.money
	State.money = 0
	State.load_game()
	car.slots = State.slots
	check("sauvegarde rechargée", State.money == saved_money and State.slots["headlight_r"] != null and State.tools.has("jack"))

	# Course : un pilote automatique remplace le joueur
	main._set_driving(true)
	car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-40, 0.1, 93)))
	await wait(0.5)
	main.events.launch("course")
	for i in 60:
		await wait(0.1)
		if main.race.state == "countdown" and not main.events.busy:
			break
	check("course lancée", main.race.state == "countdown" and main.race.racers.size() == 4)
	await wait(4.0)
	check("départ donné", main.race.state == "running")
	autopilot = AIDriver.new()
	add_child(autopilot)
	autopilot.others = main.race.racers.map(func(r): return r.car)
	autopilot.setup(car, main.race.path, main.race.player.index, main.race.closed, main.race.road)
	autopilot.a_lat = 6.5
	autopilot.a_brake = 5.0
	autopilot.max_speed = 40.0
	autopilot.active = true
	var top := 0.0
	var rival_top := 0.0
	var hottest := 0.0
	for i in 400:
		await wait(0.5)
		top = maxf(top, car.linear_velocity.length() * 3.6)
		for r in main.race.racers:
			if r.ai != null:
				rival_top = maxf(rival_top, r.car.linear_velocity.length() * 3.6)
		hottest = maxf(hottest, car.temperature)
		if i % 20 == 19:
			print("    t=%.0fs  joueur %d/%d  %s  v=%.0f km/h  temp=%.0f" % [main.race.time, main.race.player.progress,
				main.race.goal, main.race.board().replace("\n", " / "), car.linear_velocity.length() * 3.6, car.temperature])
		if main.race.state == "done":
			break
	autopilot.queue_free()
	autopilot = null
	check("course terminée", main.race.state == "done", "temps %.1f s, max %.0f / %.0f km/h, temp. max %.0f °C, position %d" % [
		main.race.time, top, rival_top, hottest, main.race.position_of_player()])
	check("fenêtre de résultat", main.modal != null)
	if main.modal != null:
		main.modal.close()
	await wait(1.5)
	check("adversaires rangés, organisateur revenu", main.race.state == "idle" and main.events.hosts["course"].npc.visible and main.cars.size() == 1)

	# Vie du quartier
	var active: Array = main.traffic.cars.filter(func(t): return t.mode != "off")
	var t_start: Array = active.map(func(t): return t.global_position)
	var w_start: Array = main.walkers.map(func(w): return w.global_position)
	await wait(8.0)
	var moved_cars := 0
	var astray := 0
	var lost: Array = []
	for i in active.size():
		var t: TrafficCar = active[i]
		if t.global_position.distance_to(t_start[i]) > 10.0:
			moved_cars += 1
		var p := t.global_position
		if t.global_basis.y.y < 0.9 or (not main.world.region.inside_village(p.x, p.z) and CityPlan.street_at(p.x, p.z) == "" and main.world.region.road_distance(p.x, p.z) > 1.2 and p.distance_to(Vector3(760, 14, -440)) > 130.0):
			astray += 1
			lost.append([p.snappedf(0.1), snappedf(t.global_basis.y.y, 0.01)])
	check("trafic sur la route et debout", astray == 0, "%d égarées %s, %d en ville, joueur en %s" % [astray, lost,
		active.filter(func(t: TrafficCar) -> bool: return CityPlan.street_at(t.global_position.x, t.global_position.z) != "").size(), main._player_position().snappedf(1.0)])
	check("le trafic circule", active.size() >= 5 and moved_cars >= active.size() * 0.6, "%d/%d" % [moved_cars, active.size()])
	var moved := 0
	for i in main.walkers.size():
		if main.walkers[i].global_position.distance_to(w_start[i]) > 2.0:
			moved += 1
	check("les passants marchent", moved >= 3, "%d/%d" % [moved, main.walkers.size()])

	# Choc contre un mur
	main._set_driving(true)
	car.teleport(Transform3D(Basis(), Vector3(-88, 0.1, 46)))
	await wait(1.0)
	car.slots["bumper_f"] = State.make_part("bumper_f", "std", 0.8)
	car.refresh_parts()
	var bumper := car.cond("bumper_f")
	car.linear_velocity = Vector3(0, 0, -14.0)
	await wait(2.0)
	check("un choc abîme la voiture", car.cond("bumper_f") < bumper, "pare-chocs %.2f -> %.2f, z=%.1f" % [bumper, car.cond("bumper_f"), car.global_position.z])

	# Pause et reprise
	main._open_pause()
	await get_tree().process_frame
	check("pause", get_tree().paused)
	main.modal.close()
	await get_tree().process_frame
	check("reprise", not get_tree().paused)

	print("--- %d échec(s) ---" % failures)
	get_tree().paused = false
	DirAccess.remove_absolute(State.save_path)
	get_tree().quit(1 if failures > 0 else 0)


## Démonte et remonte une pièce comme le joueur : touche d'action maintenue sur chaque vis.
func fit(workshop: Workshop, slot: String) -> void:
	workshop._begin(slot, State.inventory.size() - 1)
	Input.action_press("interact")
	for i in 200:
		await wait(0.1)
		if workshop._job.is_empty():
			break
	Input.action_release("interact")
	check("montage terminé : " + slot, workshop._job.is_empty())
	await wait(1.0)
