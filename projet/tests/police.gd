extends Node
## Radars, contrôle de gendarmerie, permis à points.
var main: Node
var bad := 0

func check(title: String, ok: bool, detail := "") -> void:
	print("ok     " if ok else "ECHEC  ", title, "  ", detail)
	if not ok:
		bad += 1

func steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

## Lance la voiture à une vitesse donnée devant un point de contrôle, dans un sens ou dans l'autre.
func run(c: Dictionary, kmh: float, way := 1.0, keep := true) -> void:
	var car: GameCar = main.car
	var d: Vector3 = (c.dir as Vector3) * way
	var from: Vector3 = (c.at as Vector3) - d * 16.0 + d.cross(Vector3.UP) * 1.6
	from.y = main.world.ground_at(from.x, from.z) + 0.12
	car.teleport(Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), from))
	main._set_driving(true)
	c.last = NAN
	for i in 240:
		if keep:
			car.linear_velocity = d * kmh / 3.6 + Vector3(0, minf(car.linear_velocity.y, 0.0), 0)
			car.angular_velocity = Vector3.ZERO
		await get_tree().physics_frame
		if (car.global_position - (c.at as Vector3)).dot(d) > 9.0:
			break

func _ready() -> void:
	State.save_path = "user://police.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await steps(4)
	main._on_new_game("coupe", Humanoid.random_look())
	main.world.weather.running = false
	main.world.weather.set_hour(14.0)
	main.traffic.process_mode = Node.PROCESS_MODE_DISABLED
	await steps(4)
	var police: Police = main.police
	State.money = 1000
	State.points = 12
	var town: Dictionary = police._checks[0]
	await run(town, 53.0)
	check("50 respecté : rien", State.money == 1000 and State.points == 12, "%d €" % State.money)
	await run(town, 76.0, -1.0)
	check("sens non contrôlé : rien", State.money == 1000)
	await run(town, 68.0)
	check("68 au lieu de 50 : 90 € et 1 point", State.money == 910 and State.points == 11, "%d € %d pts" % [State.money, State.points])
	await run(town, 92.0)
	check("92 au lieu de 50 : 135 € et 3 points", State.money == 775 and State.points == 8, "%d € %d pts" % [State.money, State.points])
	main.events.busy = true
	await run(town, 92.0)
	check("route fermée pendant une épreuve", State.money == 775)
	main.events.busy = false

	police._place_patrol(0)
	var spot: Dictionary = police._checks[-1]
	for i in Police.SPOTS.size():
		police._place_patrol(i)
		var tilt: float = rad_to_deg(police._car.global_basis.y.angle_to(Vector3.UP))
		var edge: float = main.world.region.road_distance(police._car.global_position.x, police._car.global_position.z)
		check("patrouille %d bien garée" % i, tilt < 9.0 and edge > 1.0, "pente %.1f° bord de route %.1f m" % [tilt, edge])
	police._place_patrol(0)
	await steps(4)
	await run(spot, 88.0)
	check("90 respecté : pas de contrôle", police._call.is_empty() and State.money == 775)
	await run(spot, 118.0)
	check("contrôle demandé", not police._call.is_empty())
	for i in 200:
		main.car.linear_velocity = Vector3.ZERO
		await get_tree().physics_frame
		if main.modal != null:
			break
	check("arrêté : on discute", main.modal != null)
	if main.modal != null:
		main.modal._focus_first()
		var pay: Button = main.modal.content.find_children("*", "Button", true, false)[0]
		print("       ", pay.text)
		pay.pressed.emit()
	await steps(3)
	check("amende payée, on repart", main.modal == null and police._call.is_empty() and State.money == 640 and State.points == 6, "%d € %d pts" % [State.money, State.points])

	for round in 2:
		State.money = 1000
		State.points = 12 if round == 0 else 3
		await run(spot, 150.0)
		police._call.time = 0.2
		for i in 60:
			main.car.linear_velocity = (spot.dir as Vector3) * 40.0
			await get_tree().physics_frame
		if round == 0:
			check("fuite : amende doublée", State.money == 400 and State.points == 4 and police._call.is_empty(), "%d € %d pts" % [State.money, State.points])
		else:
			check("plus de points : stage payé", State.money == 200 and State.points == 6, "%d € %d pts" % [State.money, State.points])

	State.points = 5
	State.save_game()
	State.points = 12
	State.load_game()
	check("points relus", State.points == 5)
	main.world.weather.set_hour(22.5)
	await steps(4)
	main.car.set_lights(false)
	State.money = 300
	await run(spot, 60.0)
	check("nuit sans phares : contrôle", not police._call.is_empty() and police._call.reason == "phares")
	print("--- %d échec(s) ---" % bad)
	get_tree().quit(bad)
