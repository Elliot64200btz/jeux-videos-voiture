extends "res://tests/boulots.gd"
## Lieux abandonnés : on y accède, chaque voiture oubliée a sa place, se dégage, s'examine, s'achète, et repart (sur place ou sur le plateau).

const Finds := preload("res://scripts/dealer/finds.gd")


func _ready() -> void:
	await begin("user://test_ruines.json")
	check("huit zones de reflets au plus", get_tree().root.find_children("*", "ReflectionProbe", true, false).size() <= 8)
	await rumours()
	await room()
	await rescue()
	await tow()
	State.save_game()
	State.load_game()
	check("retenu après rechargement", Finds.step_of(2) == Finds.TAKEN and Finds.step_of(4) == Finds.TAKEN and "chateau" in Finds.known())
	print("--- %d échec(s) ---" % failures)
	OS.kill(OS.get_process_id())


func rumours() -> void:
	check("rien le premier jour", Finds.known().is_empty(), Finds.known())
	JobBook.next_day()
	await wait(2.0)
	check("une rumeur le lendemain", Finds.known().size() == 1 and main.finds.markers().size() == 1, Finds.known())
	await wait(2.0)
	check("une seule par jour", Finds.known().size() == 1)


## Chaque voiture tient à sa place, et une voiture peut rouler de là jusqu'à la route.
func room() -> void:
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	for i in Finds.CARS.size():
		var row: Array = Finds.CARS[i]
		main.avatar.global_position = row[2] + Basis(Vector3.UP, row[3]) * Vector3(0, 0.3, -5.5)
		await wait(6.5)
		check("présente : %s" % row[1], main.finds._cars.has(i), main.finds._cars.keys())
		if not main.finds._cars.has(i):
			continue
		var car: ParkedCar = main.finds._cars[i]
		var box := BoxShape3D.new()
		box.size = Vector3(float(car.info["width"]) + 0.1, 0.9, float(car.info["half_length"]) * 2.0 + 0.1)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = box
		q.collision_mask = 3
		q.exclude = [car.get_rid(), main.avatar.get_rid()]
		var stuck: Array = []
		for ahead: float in [0.0, 1.5, 3.0, 4.5, 6.0]:
			q.transform = car.global_transform.translated_local(Vector3(0, 0.75, -ahead))
			if not space.intersect_shape(q, 1).is_empty():
				stuck.append(ahead)
		check("de la place pour elle et pour sortir : %s" % row[1], stuck.is_empty(), stuck)
		var ray := PhysicsRayQueryParameters3D.create(row[2] + Vector3(0, 0.6, 0), row[2] - Vector3(0, 1, 0), 1, [car.get_rid()])
		var ground: float = (space.intersect_ray(ray).get("position", Vector3.ZERO) as Vector3).y
		check("posée au sol : %s" % row[1], absf(ground - row[2].y) < 0.12, "%.2f au lieu de %.2f" % [row[2].y, ground])
	check("les trois lieux découverts en y allant", Finds.known().size() == 3, Finds.known())


func beside(i: int) -> void:
	main.avatar.global_position = Finds.CARS[i][2] + Basis(Vector3.UP, Finds.CARS[i][3]) * Vector3(-1.9, 0.2, -0.5)
	await wait(3.0)


func act(word: String, seconds: float) -> void:
	var said: Array = main._find_interaction()
	check("proposé : " + word, str(said[0]).contains(word), said[0])
	if (said[1] as Callable).is_valid():
		(said[1] as Callable).call()
	await wait(seconds)


func buy(i: int) -> void:
	await beside(i)
	await act("Couper les ronces", 4.2)
	check("ronces coupées", Finds.step_of(i) == Finds.CLEARED and not main.finds._brush.has(i))
	await act("Examiner", 4.0)
	check("examinée", Finds.step_of(i) == Finds.SEEN and main.modal != null)
	var cash := State.money
	main.finds._call(main.modal, i)
	await wait(0.2)
	main.finds._soften(main.modal, i)
	main.finds._pay(main.modal, i, 1000)
	await wait(0.2)
	check("achetée à son propriétaire", Finds.step_of(i) == Finds.AGREED and State.money == cash - 1000, State.money)


func rescue() -> void:
	State.money = 9000
	State.inventory.clear()
	await buy(2)
	check("il manque des pièces", Finds.missing(2) == ["battery", "tires"], Finds.missing(2))
	State.add_to_inventory(State.make_part("battery", "std", 0.6))
	State.add_to_inventory(State.make_part("tires", "std", 0.5))
	check("tout est là", Finds.missing(2).is_empty())
	var mine := State.plate
	main.finds._repair(main.modal, 2)
	await wait(7.0)
	check("elle démarre et je suis au volant", State.car_id == "zenith" and main.driving and State.garage.size() == 1 and State.garage[0]["plate"] == mine, State.car_id)
	check("mes pièces sont dessus", State.inventory.is_empty() and State.slots["battery"] != null)
	var from: Vector3 = main.car.global_position
	hold("throttle", true)
	await wait(4.0)
	release_all()
	check("elle sort de son trou", main.car.global_position.distance_to(from) > 5.0, main.car.global_position.distance_to(from))
	main._set_driving(false)
	await wait(1.5)


func tow() -> void:
	await buy(4)
	var cash := State.money
	main.finds._tow(main.modal, 4)
	await wait(1.0)
	check("remorquée au garage", State.garage.size() == 2 and State.garage[1]["car_id"] == "tempesta" and State.money == cash - Finds.TOW and not main.finds._cars.has(4))
	check("toujours une ruine", float(State.garage[1]["rust"]) > 0.6 and State.garage[1]["slots"]["battery"] == null)
	State.save_game()
