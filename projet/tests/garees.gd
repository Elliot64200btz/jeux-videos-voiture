extends Node
## Voitures garées du village : posées au bon endroit, immobiles, puis poussées et cabossées par un choc.
var main: Node
var fails := 0

func check(ok: bool, text: String) -> void:
	print(("ok      " if ok else "ÉCHEC   ") + text)
	if not ok:
		fails += 1

func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame

func _ready() -> void:
	State.save_path = "user://garees.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 4:
		await get_tree().process_frame
	main._on_new_game("berline", Humanoid.random_look())
	for i in 40:
		await get_tree().process_frame
	var cars: Array = main.street.cars
	check(cars.size() == StreetCars.SPOTS.size() + 3, "%d voitures garées" % cars.size())
	var starts := []
	for c in cars:
		starts.append(c.global_position)
		var space: PhysicsDirectSpaceState3D = main.world.get_world_3d().direct_space_state
		var query := PhysicsShapeQueryParameters3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(float(c.info["width"]), 0.9, float(c.info["length"]))
		query.shape = shape
		query.transform = c.global_transform.translated_local(Vector3(0, 0.75, 0))
		query.collision_mask = 1
		var hits := space.intersect_shape(query)
		for h in hits:
			var owners: Node3D = h.collider
			var cs: Node3D = owners.shape_owner_get_owner(owners.shape_find_owner(h.shape))
			print("   touche ", cs.global_position, " ", cs.shape.size if cs.shape is BoxShape3D else cs.shape)
		check(hits.is_empty(), "place libre pour %s en (%.0f, %.0f)" % [c.info["name"], c.global_position.x, c.global_position.z])
	await wait(2.0)
	var moved := 0.0
	for i in cars.size():
		moved = maxf(moved, cars[i].global_position.distance_to(starts[i]))
	check(moved < 0.01, "aucune ne bouge toute seule (%.3f m)" % moved)
	# un choc à 45 km/h dans la berline de la place
	State.money = 300
	var target: Node3D = cars[0]
	var before: Vector3 = target.global_position
	var car: GameCar = main.car
	main.world.weather.running = false
	car.teleport(Transform3D(Basis(Vector3.UP, PI), before + Vector3(0.3, 0.15, -11.0)))
	main._set_driving(true)
	await wait(0.4)
	car.linear_velocity = Vector3(0, 0, 12.5)
	var alarm := false
	var top := 0.0
	for i in 480:
		await get_tree().physics_frame
		alarm = alarm or target._alarm > 0.0
		top = maxf(top, target.linear_velocity.length())
	check(top > 2.0, "poussée par le choc (%.1f m/s)" % top)
	check(target.global_position.distance_to(before) > 0.4, "déplacée de %.2f m" % target.global_position.distance_to(before))
	check(alarm, "alarme déclenchée")
	check(State.money < 300, "constat payé (%d €)" % (300 - State.money))
	check(target.global_position.y > before.y - 0.15 and absf(target.global_basis.y.y) > 0.95, "toujours posée sur ses roues")
	car.teleport(Transform3D(Basis.IDENTITY, Vector3(-75, 0.3, 58)))
	await wait(3.0)
	check(target.freeze, "se repose une fois tranquille")
	print("GARÉES : %d échec(s)" % fails)
	OS.kill(OS.get_process_id())
