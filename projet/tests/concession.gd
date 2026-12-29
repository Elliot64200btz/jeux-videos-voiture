extends "res://tests/boulots.gd"
## La concession de Grandval : entrer, configurer, essayer, abîmer, commander, faire reprendre, et le jeu fermé en plein essai.

const Order := preload("res://scripts/dealer/order.gd")
const Showroom := preload("res://scripts/world/city_showroom.gd")


func _ready() -> void:
	await begin("user://test_concession.json")
	prices()
	await visit()
	await trial()
	await closed_in_trial()
	await purchase()
	print("--- %d échec(s) ---" % failures)
	OS.kill(OS.get_process_id())


func prices() -> void:
	var o := Order.plain("pivert")
	check("prix catalogue", Order.price(o) == int(Data.CARS["pivert"]["price"]) and Order.lines(o).size() == 1, Order.price(o))
	o.merge({"finish": "nacre", "tint": 0.72, "packs": ["pneus", "becquet"], "rim_style": "nid"}, true)
	var wanted: int = int(Data.CARS["pivert"]["price"]) + 890 + 290 + 820 + 490 + Order.RIM_STYLE
	check("prix avec options", Order.price(o) == wanted, "%d pour %d" % [Order.price(o), wanted])
	var e := Order.entry(o)
	check("options montées", e["slots"]["tires"]["tier"] == "sport" and e["slots"]["spoiler"] != null and e["finish"] == "nacre" and e["rim_style"] == "nid")
	var fields: Array = State.CAR_FIELDS.filter(func(f: String) -> bool: return not e.has(f))
	check("fiche complète", fields.is_empty(), fields)
	var full := State.car_value(e)
	e["odometer"] = 1500.0
	var used := State.car_value(e)
	e["odometer"] = 100000.0
	check("la cote baisse avec les kilomètres", used < full * 0.86 and used > full * 0.76 and State.car_value(e) < used * 0.65 and State.car_value(e) > used * 0.45, "%d, %d, %d" % [full, used, State.car_value(e)])


func visit() -> void:
	main.avatar.global_position = Vector3(Showroom.GATE, Showroom.FLOOR + 0.1, 293.0)
	await wait(4.0)
	var place: Node = main.dealership
	check("trois voitures exposées", place.cars.size() == 3, place.cars.keys())
	var hulls := 0                         # coques qui ne servent qu'à l'ombre : jamais dessinées en vrai
	for g: MeshInstance3D in place.find_children("*", "MeshInstance3D", true, false):
		if g.is_visible_in_tree() and g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and g.get_surface_override_material_count() > 0 and g.get_surface_override_material(0) == CarModel._shared["ombre"]:
			hulls += 1
	check("aucune coque d'ombre ne dépasse", hulls == 0, hulls)
	main.avatar.body.rotation.y = PI
	main.camera.yaw = PI
	await wait(0.2)
	hold("move_forward" if InputMap.has_action("move_forward") else "throttle", true)
	if Plateforme.touch != null:
		Plateforme.touch._stick.way = Vector2(0, -1)         # au doigt, une touche simulée serait relâchée aussitôt
	await wait(3.0)
	if Plateforme.touch != null:
		Plateforme.touch._stick.way = Vector2.ZERO
	release_all()
	var p: Vector3 = main.avatar.global_position
	check("on entre par la porte vitrée", p.z > Showroom.ROOM.position.y + 0.6 and absf(p.y - Showroom.FLOOR) < 0.2, p)
	main.avatar.global_position = place.seller.global_position + Vector3(-2.2, 0.1, 0)
	await wait(0.3)
	var said: Array = main._find_interaction()
	check("Solène répond", str(said[0]).contains("Solène"), said[0])
	for id: String in place.cars:
		var c: ParkedCar = place.cars[id]
		main.avatar.global_position = c.global_position + c.global_basis * Vector3(-1.9, 0.15, 0)
		await wait(0.3)
		said = main._find_interaction()
		check("voiture exposée : %s" % id, str(said[0]).contains("Configurer"), said[0])
	(said[1] as Callable).call()
	await wait(0.3)
	var m: Control = main.modal
	for page: String in ["Jantes", "Intérieur", "Équipement", "Couleur"]:
		m._go(page)
		await wait(0.1)
		check("page %s" % page, m._list.get_child_count() > 2, m._list.get_child_count())
	m._choose("paint", Data.PAINT_COLORS["Bleu nuit"])
	check("la teinte se voit", (m._car.model.look["paint"] as Color).to_html() == (Data.PAINT_COLORS["Bleu nuit"] as Color).to_html())
	m.close()
	await wait(0.2)
	check("caméra rendue au joueur", main.camera.mode == "foot" and main.avatar.enabled, main.camera.mode)


func trial() -> void:
	var mine := State.car_id
	var plate := State.plate
	var before: Vector3 = main.car.global_position
	main.dealership.try_out(Order.plain("raiju"))
	await wait(3.0)
	check("on part au volant de la voiture d'essai", State.car_id == "raiju" and main.driving and State.garage.size() == 1, State.car_id)
	check("impossible de travailler pendant l'essai", main.jobs.refusal(JobBook.JOBS.keys()[0]).contains("essaies"))
	hold("throttle", true)
	await wait(2.5)
	check("elle roule", main.car.linear_velocity.length() > 4.0, main.car.linear_velocity.length())
	release_all()
	main.car.look["rust"] = 0.0
	main.car.slots["hood"]["cond"] = 0.1
	main.car.slots["bumper_f"]["cond"] = 0.0
	main.car.slots["headlight_l"]["cond"] = 0.0
	State.money = 5000
	main.trial.finish()
	await wait(3.0)
	check("ma voiture est revenue à sa place", State.car_id == mine and State.plate == plate and State.garage.is_empty() and main.car.global_position.distance_to(before) < 1.0, main.car.global_position)
	check("à pied devant la concession", not main.driving and main.avatar.global_position.distance_to(Showroom.FRONT) < 4.0, main.avatar.global_position)
	check("dégâts facturés", State.money < 5000 and State.money >= 4100, State.money)
	main.modal.close()
	await wait(0.2)


func closed_in_trial() -> void:
	var mine := State.car_id
	var plate := State.plate
	main.dealership.try_out(Order.plain("levant2"))
	await wait(3.0)
	main._save()
	var saved := FileAccess.get_file_as_string(ProjectSettings.globalize_path(State.save_path))
	check("l'essai est enregistré", saved.contains("\"trial\""))
	main.trial.set_process(false)
	State.load_game()
	check("rechargé : ma voiture est rendue", State.car_id == mine and State.plate == plate and State.garage.is_empty() and State.trial.is_empty(), State.car_id)
	main._put_player_car(Transform3D(Basis(), Vector3(640, 4.2, 292)))
	if main.driving:
		main._set_driving(false)
	main.trial.set_process(true)
	await wait(0.5)


func purchase() -> void:
	State.money = 100
	var place: Node = main.dealership
	check("pas assez d'argent", place.buy(Order.plain("pivert"), -2, false) != "" and State.garage.is_empty() and State.money == 100)
	State.money = 60000
	check("livrée au garage", place.buy(Order.plain("pivert"), -2, false) == "" and State.garage.size() == 1 and State.garage[0]["car_id"] == "pivert" and State.money == 60000 - int(Data.CARS["pivert"]["price"]), State.money)
	var worth := Order.trade_value(State.garage[0])
	var cash := State.money
	place.buy(Order.plain("levant2"), 0, false)
	check("reprise d'une voiture du garage", State.garage.size() == 1 and State.garage[0]["car_id"] == "levant2" and State.money == cash - int(Data.CARS["levant2"]["price"]) + worth, State.money)
	State.money = 60000
	main.car.teleport(Transform3D(Basis(), Showroom.FRONT + Vector3(20, 0.1, -8)))
	await wait(0.4)
	check("la voiture garée devant peut être reprise", place.trades().size() == 2, place.trades())
	place.buy(Order.plain("raiju"), -1, true)
	await wait(1.0)
	check("je repars avec, l'ancienne reste à la concession", State.car_id == "raiju" and main.driving and State.garage.size() == 1 and State.garage[0]["car_id"] == "levant2", State.car_id)
	State.save_game()
	State.load_game()
	check("tout est encore là après rechargement", State.car_id == "raiju" and State.garage.size() == 1 and float(State.odometer) < 20.0, State.odometer)
	check("compteur neuf, sans rouille", State.rust < 0.01 and float(State.slots["engine"]["cond"]) > 0.98, "%s, %s" % [State.rust, State.slots["engine"]["cond"]])
