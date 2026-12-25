extends Node
## Essai des commerces : occasions, marchandage, garage, essence, voiture bâchée, pièces arrachées.
var main: Node
var failures := 0


func check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		failures += 1
	print("%s  %s  %s" % ["OK  " if ok else "ECHEC", label, detail])


func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func _press(m: Modal, text: String) -> bool:
	for b in m.find_children("*", "Button", true, false):
		if b.text.contains(text) and not b.disabled:
			b.pressed.emit()
			return true
	return false


func _ready() -> void:
	State.save_path = "user://test_commerces.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(0.3)
	main._on_new_game("citadine", Humanoid.random_look())
	await wait(0.5)
	State.add_money(20000)
	var shops: Shops = main.shops
	check("cinq occasions en vente", shops._lot.size() == 5, ", ".join(shops._lot.map(func(r): return "%s %d €" % [r[0].car_id, r[0].price])))
	check("elles sont au sol", shops._lot.all(func(r): return absf(r[1].global_position.y - 14.0) < 0.1), str(shops._lot[0][1].global_position))
	# à pied, près d'une occasion
	var row: Array = shops._lot[1]
	main.avatar.global_position = row[1].global_position + Vector3(0, 0.1, 2.9)
	await wait(0.2)
	var found: Array = main._find_interaction()
	check("on peut l'examiner", str(found[0]).contains("Examiner"), str(found[0]))
	found[1].call()
	await wait(0.1)
	check("marchandage", _press(main.modal, "Marchander") and row[0].haggled)
	var money: int = State.money
	var bought: String = row[0].car_id
	var plate: String = row[0].plate
	check("achat et départ au volant", _press(main.modal, "repartir avec"))
	await wait(1.0)
	check("on conduit la nouvelle voiture", State.car_id == bought and main.car.car_id == bought and main.driving and main.car.model.plate_text == plate and State.money < money,
		"%s, %d €, moteur %s" % [main.car.car_id, money - State.money, main.car.engine_running])
	check("l'ancienne est au garage", State.garage.size() == 1 and State.garage[0].car_id == "citadine")
	check("une place s'est libérée", shops._lot.size() == 4)
	check("elle tient debout", main.car.global_basis.y.y > 0.98 and absf(main.car.global_position.y - 14.0) < 0.3, str(main.car.global_position))
	# rouler un peu
	if not main.car.engine_running:
		for slot in ["battery", "spark_plugs"]:
			main.car.slots[slot] = State.make_part(slot, "std", 1.0)
		main.car.start_engine()
		await wait(0.7)
	var from: Vector3 = main.car.global_position
	Input.action_press("throttle")
	await wait(2.5)
	Input.action_release("throttle")
	check("elle roule", main.car.global_position.distance_to(from) > 5.0, "%.0f m" % main.car.global_position.distance_to(from))
	# station
	main.car.teleport(Transform3D(Basis(), Vector3(316.4, 0.7, 425)))
	main.car.fuel = 4.0
	await wait(0.8)
	found = main._find_interaction()
	check("pompe proposée", str(found[0]).contains("plein"), str(found[0]))
	money = State.money
	found[1].call()
	await wait(12.0)
	check("réservoir plein", main.car.fuel > Shops.tank(main.car) - 0.5, "%.0f L pour %d €" % [main.car.fuel, money - State.money])
	# consommation
	main._set_driving(true)
	var before: float = main.car.fuel
	main.car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(330, 0.7, 401)))
	await wait(0.3)
	Input.action_press("throttle")
	var trace: Array = []
	for i in 12:
		await wait(1.0)
		trace.append("%.0f/%d%s" % [main.car.linear_velocity.length() * 3.6, main.car.current_gear, "" if main.car.engine_running else "!"])
	Input.action_release("throttle")
	print("    vitesse/rapport chaque seconde : ", " ".join(trace), "   facteur moteur %.2f, x=%.0f z=%.0f" % [main.car.engine_factor(), main.car.global_position.x, main.car.global_position.z])
	check("l'essence baisse", main.car.fuel < before, "%.2f L en 12 s à fond, %.0f km/h" % [before - main.car.fuel, main.car.linear_velocity.length() * 3.6])
	# dépannage et garage
	main._tow()
	await wait(0.6)
	check("dépannage au garage", main._car_in_garage(), str(main.car.global_position))
	main._open_garage()
	check("menu : changer de voiture", _press(main.modal, "Changer de voiture"))
	await wait(0.1)
	check("reprendre l'ancienne", _press(main.modal, "La prendre"))
	await wait(0.8)
	check("retour à la citadine", main.car.car_id == "citadine" and State.garage.size() == 1 and State.garage[0].car_id == bought)
	# rayon de pièces
	main._open_garage()
	_press(main.modal, "Boutique")
	_press(main.modal, "Moteur")
	var parts: int = State.inventory.size()
	check("achat d'une pièce neuve", _press(main.modal, "Bougies") and State.inventory.size() == parts + 1)
	main.modal.close()
	main._set_driving(false)
	# Josiane
	main.avatar.global_position = shops.seller.global_position + Vector3(1.2, 0.1, 1.2)
	await wait(0.2)
	found = main._find_interaction()
	check("Josiane répond", str(found[0]).contains("Josiane"), str(found[0]))
	found[1].call()
	_press(main.modal, "Châssis")
	check("pneus sport", _press(main.modal, "Pneus (les 4) sport") and State.inventory.back().tier == "sport")
	main.modal.close()
	# Firmin
	main.avatar.global_position = Vector3(-652.0, 14.6, 69.5)
	await wait(0.2)
	found = main._find_interaction()
	check("bâche à soulever", str(found[0]).contains("bâche") or str(found[0]).contains("Firmin"), str(found[0]))
	found[1].call()
	check("achat de la voiture bâchée", _press(main.modal, "Promis") and State.garage.any(func(g): return g.car_id == "kaze") and State.barn == 1)
	# pièce arrachée
	main.car.slots["bumper_r"] = State.make_part("bumper_r", "std", 0.04)
	main.car.refresh_parts()
	main.car.apply_damage("rear", 9.0)
	await wait(2.0)
	check("pare-chocs arraché", main.debris.size() >= 1, "%d pièces au sol" % main.debris.size())
	if not main.debris.is_empty():
		main.avatar.global_position = main.debris[0].body.global_position + Vector3(0.6, 0.4, 0.6)
		await wait(0.2)
		found = main._find_interaction()
		parts = State.inventory.size()
		found[1].call()
		check("on la ramasse", State.inventory.size() == parts + 1, str(found[0]))
	# sauvegarde
	main._save()
	var garage: int = State.garage.size()
	var market := JSON.stringify(State.market)
	State.garage = []
	State.market = []
	State.barn = 0
	check("partie rechargée", State.load_game() and State.garage.size() == garage and State.barn == 1 and State.market.size() == 5, "%d voitures au garage" % State.garage.size())
	for i in State.garage.size():
		State.switch_car(i)
		check("  %s relue" % State.car_id, State.paint is Color and State.slots.has("engine"))
	print("--- %d échec(s) ---" % failures)
	DirAccess.remove_absolute(State.save_path)
	OS.kill(OS.get_process_id())
