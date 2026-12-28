extends Node
## Essai : le rassemblement du soir, son garage ouvert, sa bourse et son concours.
var main: Node
var failures := 0


func check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		failures += 1
	print("%s  %s  %s" % ["OK  " if ok else "ECHEC", label, detail])


func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func _ready() -> void:
	State.save_path = "user://test_rassemblement.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(0.4)
	main._on_new_game("citadine", Humanoid.random_look())
	await wait(0.4)
	var meet: Meet = main.meet
	State.add_money(3000)
	State.races = 1
	var car: GameCar = main.car
	check("fermé dans la journée", not meet.hour_open() and meet._stage == null)
	main._open_garage()
	main._rest_menu(main.modal, "", main._garage_home.bind(main.modal))
	main._rest(main.modal, 18.1)
	await wait(0.3)
	check("ouvert à 18 h", meet.hour_open(), "%.1f h" % main.world.weather.hour)
	check("sur la carte", main._markers().any(func(m): return m[2] == "Rassemblement"))
	check("rien n'est chargé tant qu'on est loin", meet._stage == null)
	car.teleport(Transform3D(Basis(Vector3.UP, PI), Meet.TENT + Vector3(0, 0.12, -10.0)))
	main._set_driving(true)
	await wait(2.5)
	check("voitures et passionnés en place", meet._stage != null and meet._owners.size() == Meet.SPOTS.size(), "%d participants" % meet._owners.size())
	for k in meet._owners.size():
		var n: NPC = meet._owners[k]
		var y: float = main.world.ground_at(n.global_position.x, n.global_position.z)
		if absf(n.global_position.y - y) > 0.12:
			check("%s posé au sol" % meet._crew[k][2], false, "%.2f" % (n.global_position.y - y))
	car.teleport(Transform3D(Basis(Vector3.UP, PI), Meet.TENT + Vector3(0, 0.12, 0.2)))
	await wait(1.2)
	check("voiture sous le barnum", meet.has_car() and main._car_in_garage(), "%s" % car.global_position.snappedf(0.1))
	var found: Array = main._find_interaction()
	check("garage ouvert proposé", str(found[0]).contains("Garage ouvert"), str(found[0]))
	main._open_workshop("Peinture")
	var w: Workshop = main.modal
	var money: int = State.money
	w._try("paint", Color(0.1, 0.35, 0.3))
	w._try("finish", "nacre")
	w._pay(int(Workshop.PRICES["paint"] * w.rate), "peinture", "")
	check("peinture à moitié prix", money - State.money == 60, "%d €" % (money - State.money))
	w._serve("wash")
	w.close()
	await wait(0.2)
	var before: Dictionary = meet.score()
	main._set_driving(false)
	await wait(0.2)
	main.avatar.global_position = Meet.HOST + Vector3(0, 0.1, -1.6)
	await wait(0.2)
	found = main._find_interaction()
	check("Nina répond", str(found[0]).contains("Nina"), str(found[0]))
	found[1].call()
	meet._contest(main.modal)
	check("concours jugé", meet._judged and State.records.has("concours"), "note %d/100 %s" % [before.total, before])
	for l in main.modal.content.find_children("*", "Label", true, false):
		print("      | ", l.text)
	main.modal.close()
	await wait(0.2)
	meet._open_parts()
	var stock: int = meet._parts.size()
	var row: Array = meet._parts[0]
	meet._buy(main.modal, row)
	check("pièce achetée à la bourse", meet._parts.size() == stock - 1 and State.inventory.has(row[0]), "%s %d €" % [Data.part_label(row[0]), row[1]])
	main.modal.close()
	meet._open_owner(2)
	check("un passionné donne son avis", main.modal != null, meet._remark())
	main.modal.close()
	await wait(0.2)
	main.world.weather.set_hour(2.0)
	await wait(0.4)
	check("tout le monde rentre la nuit", meet._stage == null)
	print("--- %d échec(s) ---" % failures)
	OS.kill(OS.get_process_id())
