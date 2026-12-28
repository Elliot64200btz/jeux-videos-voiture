extends "res://tests/boulots.gd"
## Grandval : feux, circulation, passants, voitures garées, belvédère, remise sur la route. Arguments : leurs noms (rien : tout).

const Plan := preload("res://scripts/world/city_plan.gd")
const Tower := preload("res://scripts/world/city_tower.gd")
const RideJob := preload("res://scripts/jobs/ride_job.gd")


func _ready() -> void:
	var todo := Array(OS.get_cmdline_user_args())
	await begin("user://test_ville_%s.json" % "_".join(todo))
	for part: String in ["plan", "passants", "rue", "tour"]:
		if todo.is_empty() or part in todo:
			await call(part)
	print("--- %d échec(s) ---" % failures)
	OS.kill(OS.get_process_id())


func offered() -> String:
	return str(main._find_interaction()[0]).get_slice("] ", 1)


func plan() -> void:
	var clash := 0
	for i in 5:
		for j in 5:
			for t in range(0, 390):
				if Plan.light(i, j, true, t * 0.1) != 2 and Plan.light(i, j, false, t * 0.1) != 2:
					clash += 1
	check("jamais vert des deux côtés", clash == 0, clash)
	var way: PackedVector2Array = main.guide.way(Vector2(-60, 46), Vector2(476, 202))
	check("le GPS mène en ville", way.size() > 5 and way[-1].distance_to(Vector2(476, 202)) < 30.0, way.size())
	var parked: Array = main.world.city.life.parked
	var close := 0
	var flying := 0
	for i in parked.size():
		if absf(main.world.region.height(parked[i][0].x, parked[i][0].z) - Plan.Y) > 0.6:
			flying += 1
		for k in i:
			var gap: Vector3 = Basis(Vector3.UP, parked[i][1]).inverse() * (parked[k][0] - parked[i][0])
			if absf(gap.x) < 1.8 and absf(gap.z) < 4.3:
				close += 1
				print("       ", parked[i], parked[k])
	check("voitures garées", parked.size() > 60 and close == 0 and flying == 0, "%d, %d trop près, %d mal posées" % [parked.size(), close, flying])
	var places: Array = main.taxi.STOPS.map(func(s: Array) -> Array: return [s[0], s[1]])
	places.append_array(RideJob.STOPS)
	for stop: Array in places:
		var at: Vector3 = stop[1]
		if not Plan.inside(at.x, at.z):
			continue
		at.y = main.world.ground_at(at.x, at.z)
		var q := PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 0.4
		q.shape = ball
		q.transform.origin = at + Vector3(0, 0.9, 0)
		q.collision_mask = 1 | 2
		var k := Plan.crossing(at)
		var road := minf(absf(at.x - Plan.XS[k.x]) - Plan.half(k.x), absf(at.z - Plan.ZS[k.y]) - Plan.half(k.y))
		check("%s : au bord de la rue, place libre" % stop[0], road > 0.3 and road < (17.0 if "concession" in str(stop[0]) else 9.0) and absf(at.y - Plan.Y - Plan.TOP) < 0.1 and main.get_world_3d().direct_space_state.intersect_shape(q).is_empty(), [at, road])
	var car: GameCar = main.car
	car.teleport(Transform3D(Basis(), Vector3(466, 5.2, 219)))
	main._set_driving(true)
	await wait(0.5)
	main._reset_car()
	await wait(0.6)
	check("touche R : dans la rue la plus proche", Plan.street_at(car.global_position.x, car.global_position.z) != "" and absf(car.global_position.y - Plan.Y) < 0.6, car.global_position)
	main._set_driving(false)


func passants() -> void:
	var life: Node = main.world.city.life
	await go(Vector3(486, 4.1, 212), 0.5)
	await wait(3.0)
	var me: Vector3 = main.avatar.global_position
	check("ils sont autour", life.people.all(func(n: NPC) -> bool: return n.visible and n.global_position.distance_to(me) < 140.0), life.people.map(func(n: NPC) -> int: return int(n.global_position.distance_to(me))))
	check("ceux du village se reposent", life.village.all(func(n: NPC) -> bool: return not n.visible))
	var crossed := 0
	var red := 0
	var astray := 0
	var on_road := {}
	var stuck := {}
	for step in 900:
		await wait(0.1)
		for n: NPC in life.people:
			var p := n.global_position
			if p.y < -100.0:
				continue
			var k := Plan.crossing(p)
			var dx := absf(p.x - Plan.XS[k.x])
			var dz := absf(p.z - Plan.ZS[k.y])
			var out := dx < Plan.half(k.x) - 0.4 or dz < Plan.half(k.y) - 0.4
			if out and not on_road.get(n, false):
				crossed += 1
				if Plan.has_lights(k.x, k.y) and Plan.light(k.x, k.y, dx < Plan.half(k.x) - 0.4, main.world.city.clock) != 2:
					red += 1
					print("       ", p, " ", n.crossing, " fuit ", n._flee, " attend ", n._wait)
			on_road[n] = out
			if out and (n._chat > 0.0 or n._wait > 2.0) and n._flee <= 0.0:
				stuck[n] = true
			if absf(p.y - Plan.Y) > 0.4:
				astray += 1
	check("ils traversent quand les voitures ont le rouge", crossed > 0 and red == 0 and astray == 0 and stuck.is_empty(), "%d traversées, %d au vert des voitures, %d hors du sol, %d arrêtés sur la chaussée" % [crossed, red, astray, stuck.size()])
	await go(Vector3(10, 0.1, 30), 0.5)
	await wait(0.5)
	check("le village se réveille", life.village.all(func(n: NPC) -> bool: return n.visible) and life.people.all(func(n: NPC) -> bool: return not n.visible))


## Les voitures s'arrêtent au feu et repartent.
func rue() -> void:
	await go(Vector3(516, 4.1, 210), 0.5)
	var traffic: Node = main.traffic
	var stopped := {}
	var gone := {}
	var burnt := 0
	var passed := 0
	var was := {}
	for step in 1100:
		await wait(0.1)
		for d in traffic.cars:
			var car: Node3D = d if d is Node3D else d.car
			var p: Vector3 = car.global_position
			if not Plan.inside(p.x, p.z):
				was.erase(d)
				continue
			var k := Plan.crossing(p)
			var v := -car.global_basis.z
			var north := absf(v.z) > absf(v.x)
			var c := Vector2(p.x - Plan.XS[k.x], p.z - Plan.ZS[k.y])
			var before := c.dot(Vector2(v.x, v.z))                 # négatif : pas encore au milieu
			var speed: float = car.linear_velocity.length()
			if Plan.has_lights(k.x, k.y) and before > -20.0 and before < -8.0 and speed < 0.4 and Plan.light(k.x, k.y, north, main.world.city.clock) == 2:
				stopped[d] = true
			elif stopped.get(d, false) and speed > 4.0:
				gone[d] = true
				stopped.erase(d)
			if Plan.has_lights(k.x, k.y) and was.has(d) and was[d] < -7.0 and before >= -7.0 and before < 0.0:
				passed += 1
				var t: float = main.world.city.clock
				if Plan.light(k.x, k.y, north, t) == 2 and Plan.light(k.x, k.y, north, t - 1.5) == 2:
					burnt += 1
			was[d] = before
	check("arrêt au rouge, départ au vert", gone.size() > 0 and burnt == 0, "%d reparties, %d carrefours passés, %d feux grillés" % [gone.size(), passed, burnt])


func tour() -> void:
	var tower: Tower = main.world.city.tower
	State.money = maxi(State.money, 200)
	var money := State.money
	await go(Tower.DOOR + Vector3(0, 0, 0.8), 0.6)
	check("au pied : l'ascenseur", offered().contains("Monter au belvédère"), offered())
	await tap("interact")
	await wait(3.0)
	var a: PlayerAvatar = main.avatar
	check("en haut", absf(a.global_position.y - Tower.TOP.y) < 0.3 and State.money == money - Tower.PRICE and a.enabled, [a.global_position, State.money - money])
	var glass: Vector3 = tower._glasses[0][0]
	await go(glass + Vector3(0, 0, -0.9), 0.5, a.global_position)
	check("longue-vue proposée", offered().contains("longue-vue"), offered())
	await tap("interact")
	await wait(0.4)
	check("elle grossit", main.camera.cam.fov < 14.0 and tower.looking, main.camera.cam.fov)
	await tap("interact")
	await wait(0.3)
	check("on la lâche", main.camera.cam.fov > 60.0 and a.enabled)
	main.camera.yaw = PI
	hold("run", true)
	for n in 4:
		hold("move_forward", true)
		await wait(0.7)
		await tap("jump")
		await wait(0.7)
	release_all()
	await wait(0.6)
	check("impossible de passer par-dessus", absf(a.global_position.y - Tower.TOP.y) < 0.4, a.global_position)
	await go(Tower.TOP, 0.4, a.global_position)
	check("redescendre", offered().contains("Redescendre"), offered())
	await tap("interact")
	await wait(3.0)
	check("en bas", a.global_position.distance_to(Tower.DOOR) < 1.0 and State.money == money - Tower.PRICE, a.global_position)
