extends Node3D
## Tourne les cascades de la cinématique avec la vraie physique, sans image, et les enregistre dans assets/cine/.
## Arguments : course | col | drift | survie | taxi | accident [essai …]     (accident : plusieurs numéros d'essai, bilan imprimé)
const HERO := {"paint": Color(0.80, 0.20, 0.008), "second": Color(0.03, 0.03, 0.032), "stripes": 0, "finish": "metal", "rim": Color(0.62, 0.62, 0.60),
	"seat": Color(0.06, 0.06, 0.065), "tint": 0.25, "rust": 0.0, "dirt": 0.10, "age": 0.05, "alignment": 0.0, "plate": "0407 RG 90"}

const Cascade := preload("res://tests/_cascade.gd")

var world: World
var traffic: Traffic
var take: CineTake
var cars: Array = []
var clock := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var t0 := Time.get_ticks_msec()
	world = World.new()
	add_child(world)
	world.build()
	traffic = Traffic.new()
	add_child(traffic)
	traffic.world = world
	traffic._network()
	traffic.set_physics_process(false)
	traffic.set_process(false)
	print("monde prêt en %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	match args[0]:
		"course":
			await _village(int(args[1]) if args.size() > 1 else 3)
		"col":
			await _pass(int(args[1]) if args.size() > 1 else 5)
		"survie":
			await _survival(int(args[1]) if args.size() > 1 else 4)
		"drift":
			await _drift()
		"taxi":
			await _taxi()
		"ville":
			await _city()
		"accident":
			for n in args.slice(1):
				await _accident(int(n), args.size() == 2)
	OS.kill(OS.get_process_id())


static func hero_look() -> Dictionary:
	var out := HERO.duplicate(true)
	out["rim_style"] = Data.CARS["coupe"]["rim"]
	out["stickers"] = Livery.preset("course", 7)
	return out


func _start(hz: float) -> void:
	take = CineTake.new()
	take.hz = hz
	for c in cars:
		c.queue_free()
	cars.clear()
	clock = 0.0


func _car(id: String, look: Dictionary, person: Dictionary, where: Transform3D, wear := 1.0, wounds := []) -> StuntCar:
	var slots := State.stock_slots(id, wear, 0.0)
	var car := StuntCar.new()
	car.configure(id, slots, look)
	take.cars.append({"id": id, "slots": slots.duplicate(true), "look": look.duplicate(true), "person": person, "wounds": wounds})
	take.rows.append(PackedFloat32Array())
	add_child(car)
	CineTake.wound(car, wounds)
	car.notes.clear()
	car.teleport(where)
	car.park()
	car.engine_running = true
	cars.append(car)
	return car


func _pilot(car: GameCar, path: PackedVector3Array, start: int, closed: bool, road: float, skill: float) -> AIDriver:
	var ai := AIDriver.new()
	car.add_child(ai)
	var grip := car.grip_value() * 9.81 * (1.0 - 0.30 * GameWheel.wet)
	ai.setup(car, path, start, closed, road)
	ai.a_lat = grip * skill
	ai.a_brake = grip * skill * 0.80
	ai.others = cars
	return ai


func _place(path: PackedVector3Array, i: int, side: float) -> Transform3D:
	var n := path.size()
	var here := path[posmod(i, n)]
	var forward := (path[posmod(i + 1, n)] - path[posmod(i - 1, n)]).normalized()
	return Transform3D(Basis.looking_at(forward, Vector3.UP), here + forward.cross(Vector3.UP).normalized() * side + Vector3.UP * 0.15)


## Fait tourner la physique et note chaque voiture. "act" est appelé avant chaque pas avec le temps écoulé.
func _roll(seconds: float, act := Callable()) -> void:
	var every := int(roundf(120.0 / take.hz))
	for tick in int(seconds * 120.0) + 1:
		if act.is_valid():
			act.call(clock)
		if tick % every == 0:
			for k in cars.size():
				var row := PackedFloat32Array()
				CineTake.write(cars[k], row)
				take.rows[k].append_array(row)
		for c: StuntCar in cars:
			c.clock = clock
		await get_tree().physics_frame
		clock += 1.0 / 120.0


func _keep(title: String, folder := "res://assets/cine/") -> void:
	for k in cars.size():
		for note: Array in (cars[k] as StuntCar).notes:
			take.events.append([note[0], k] + note.slice(1))
	take.events.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var error := ResourceSaver.save(take, folder + title + ".res", ResourceSaver.FLAG_COMPRESS)
	print("%s : %.1f s, %d voitures, %d événements, erreur %d" % [title, take.length(), cars.size(), take.events.size(), error])
	_dump(title)


## Pour choisir les moments à filmer : dix positions par seconde, lisibles par outils/dev/prises.py.
func _dump(title: String) -> void:
	var list: Array = []
	for r: PackedFloat32Array in take.rows:
		var points: Array = []
		for i in range(0, r.size() / CineTake.ROW, int(take.hz / 10.0)):
			var o := i * CineTake.ROW
			var b := Basis(Quaternion(r[o + 3], r[o + 4], r[o + 5], r[o + 6]).normalized())
			points.append([snappedf(r[o], 0.01), snappedf(r[o + 1], 0.01), snappedf(r[o + 2], 0.01), snappedf(-b.z.x, 0.001), snappedf(-b.z.z, 0.001),
				snappedf(b.y.y, 0.01), snappedf(Vector3(r[o + 7], r[o + 8], r[o + 9]).length() * 3.6, 0.1), snappedf(maxf(r[o + 25], r[o + 26]), 0.01)])
		list.append(points)
	var folder := OS.get_environment("PRISES")
	if folder != "":
		FileAccess.open(folder + "/" + title + ".json", FileAccess.WRITE).store_string(JSON.stringify({"cars": list, "ids": take.cars.map(func(c: Dictionary) -> String: return c["id"]),
			"events": take.events.filter(func(e: Array) -> bool: return e[2] != "frotte").map(func(e: Array) -> Array: return [e[0], e[1], e[2], e[5] if e[2] == "choc" else 0.0])}))


func _who(gender: int, dice: int) -> Dictionary:
	seed(dice)
	var p := Humanoid.random_look()
	p["gender"] = gender
	return p


## Départ de course au village, tour complet.
func _village(dice: int) -> void:
	_start(60.0)
	GameWheel.wet = 0.0
	var path := world.race_path
	var s := world.start_index
	var hero := _car("coupe", hero_look(), Humanoid.known("Kévin"), _place(path, s - 3, 2.1))
	var list := [["kompakt", Color(0.03, 0.10, 0.36), ["course", 12], -2.1, 0], ["levant", Color(0.82, 0.82, 0.80), ["course", 86], 2.1, 1],
		["rallye", Color(0.01, 0.07, 0.36), ["rallye", 5], -2.1, 1]]
	seed(dice)
	for k in 3:
		var r: Array = list[k]
		_car(r[0], Events.look(r[0], r[1], 0.3, r[2]), _who(k % 2, 40 + k), _place(path, s - 3 - (k + 1) / 2 * 3, r[3]))
	seed(dice)
	var ais: Array = []
	for k in 4:
		cars[k].power_scale = [1.18, 1.35, 1.32, 0.92][k]
		ais.append(_pilot(cars[k], path, posmod(s - 3 - (k + 1) / 2 * 3, path.size()), true, 9.0, [0.96, 0.95, 0.94, 0.95][k]))
	await _roll(52.0, func(t: float) -> void:
		for k in 4:
			var ai: AIDriver = ais[k]
			if t < 3.0:
				# sur la ligne : les moteurs montent dans les tours
				cars[k].park()
				cars[k].brake_input = 1.0
				cars[k].motor_rpm = lerpf(1000.0, cars[k].max_rpm * 0.62, clampf(sin(t * (5.0 + k) + k) * 0.5 + 0.2 + t * 0.12, 0.0, 1.0))
			ai.active = t >= 3.0)
	for k in 4:
		print("  voiture %d : %d bornes, %d chocs" % [k, ais[k].progress, cars[k].notes.size()])
	_keep("course")


## La Nuit de Grandval : deux tours entre les tours, réglés au dixième. Seulement pour les vidéos : la prise reste dans tests/, hors du jeu.
func _city() -> void:
	_start(60.0)
	var run := Cascade.new()
	var loop: Array[Vector3] = []
	for p: Vector2 in [Vector2(372, 202), Vector2(620, 202), Vector2(620, 132), Vector2(430, 132), Vector2(430, 202), Vector2(620, 202), Vector2(620, 132), Vector2(430, 132), Vector2(430, 202), Vector2(690, 202)]:
		loop.append(Vector3(p.x, 0, p.y))
	run.plan(loop, 13.0, 12.5, 36.0)
	var list := [["coupe", hero_look(), Humanoid.known("Kévin"), [[0, -0.62], [8, -0.55], [13, -0.30], [16, 0.12], [20, 0.55], [60, 0.60]], [[0, 0.9], [7, -0.6], [11, -1.8], [17, -1.6], [21, 0.0], [60, 0.2]], 34.0],
		["raiju", Events.look("raiju", Color(0.02, 0.10, 0.45), 0.3, ["course", 23]), _who(1, 42), [[0, 0.0], [60, 0.0]], [[0, -0.9], [8, 0.6], [12, 1.2], [18, 1.1], [24, -0.4], [60, 0.4]], 22.0],
		["tempesta", Events.look("tempesta", Color(0.62, 0.01, 0.015), 0.3), _who(0, 40), [[0, -1.15], [14, -0.95], [22, -0.52], [60, -0.55]], [[0, -1.0], [9, 1.0], [15, -0.8], [22, 1.3], [60, 1.1]], 25.0],
		["levant2", Events.look("levant2", Color(0.82, 0.82, 0.80), 0.3, ["course", 86]), _who(1, 41), [[0, -1.65], [60, -1.15]], [[0, 0.8], [12, -1.0], [24, -1.2], [60, -0.6]], 30.0]]
	var riders: Array = []
	for k in 4:
		var car := _car(list[k][0], list[k][1], list[k][2], Transform3D(Basis.IDENTITY, Vector3(400 + k * 6, 4, 202)))
		car.set_lights(true)
		car.set_physics_process(false)
		car.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		car.freeze = true
		var rider := Cascade.Rider.new(car)
		rider.lead = list[k][3]
		rider.side = list[k][4]
		rider.slip = list[k][5]
		rider.phase = k * 1.7
		riders.append(rider)
	await get_tree().physics_frame
	var length: float = run.when[-1] - 2.0
	var close := INF
	for tick in int(length * 60.0):
		var t := 1.8 + tick / 60.0
		for k in 4:
			(riders[k] as Cascade.Rider).step(run, t, 1.0 / 60.0, world)
			var row := PackedFloat32Array()
			CineTake.write(cars[k], row)
			take.rows[k].append_array(row)
			for j in k:
				close = minf(close, cars[k].global_position.distance_to(cars[j].global_position))
	print("  au plus près : %.1f m d'une voiture à l'autre" % close)
	_keep("_pub_ville", "res://tests/")


## Quatre voitures dans les épingles du col, en montant.
func _pass(dice: int) -> void:
	_start(60.0)
	GameWheel.wet = 0.0
	var path: PackedVector3Array = PackedVector3Array(world.region.roads["col"].points)
	var from := 205
	var list := [["coupe", hero_look(), 1.0, 1.30, Humanoid.known("Kévin")], ["rallye", Events.look("rallye", Color(0.01, 0.07, 0.36), 0.3, ["rallye", 5]), 1.0, 1.0, _who(1, 42)],
		["kompakt", Events.look("kompakt", Color(0.03, 0.10, 0.36), 0.3, ["course", 12]), 1.0, 1.4, _who(0, 40)],
		["levant", Events.look("levant", Color(0.82, 0.82, 0.80), 0.3, ["course", 86]), 1.0, 1.4, _who(1, 41)]]
	seed(dice)
	var ais: Array = []
	for k in 4:
		_car(list[k][0], list[k][1], list[k][4], _place(path, from - k * 3, 0.8 if k % 2 == 0 else -0.8))
	for k in 4:
		cars[k].power_scale = list[k][3]
		var ai := _pilot(cars[k], path, from - k * 3, false, 6.4, 0.97)
		ai.active = true
		ais.append(ai)
	await _roll(34.0)
	for k in 4:
		print("  voiture %d : %d bornes, %d chocs" % [k, ais[k].progress, cars[k].notes.size()])
	_keep("col")


## Les quatre rescapées de l'épreuve de survie : la même distribution sert à l'accident.
func _survivors(path: PackedVector3Array, from: int, road: float, gap: int) -> void:
	var dirty := {"dirt": 0.62, "rust": 0.10, "age": 0.35}
	var hero := hero_look()
	hero.merge(dirty, true)
	var cast := [
		["coupe", hero, Humanoid.known("Kévin"), [[Vector3(-0.42, 0.52, -2.2), Vector3(0.15, 0, 0.99), 6.8, 0.25, 11], [Vector3(0.84, 0.62, 0.5), Vector3(-1, 0, 0), 5.0, 0.5, 12],
			[Vector3(0.5, 0.6, 2.2), Vector3(-0.2, 0, -0.98), 5.5, 0.3, 13]]],
		["rallye", Events.look("rallye", Color(0.01, 0.07, 0.36), 0.3, ["rallye", 5]), _who(1, 42), [[Vector3(0.5, 0.52, -2.1), Vector3(-0.2, 0, 0.98), 7.5, 0.3, 21],
			[Vector3(-0.84, 0.62, -0.3), Vector3(1, 0, 0), 5.5, 0.5, 22]]],
		["kompakt", Events.look("kompakt", Color(0.03, 0.10, 0.36), 0.3, ["course", 12]), _who(0, 40), [[Vector3(0.0, 0.52, -1.95), Vector3(0, 0, 1), 8.5, 0.6, 31],
			[Vector3(0.82, 0.62, 0.9), Vector3(-1, 0, 0), 6.0, 0.4, 32]]],
		["levant", Events.look("levant", Color(0.82, 0.82, 0.80), 0.3, ["course", 86]), _who(1, 41), [[Vector3(-0.5, 0.52, -2.0), Vector3(0.1, 0, 0.99), 6.0, 0.2, 41],
			[Vector3(-0.8, 0.6, 0.4), Vector3(1, 0, 0), 6.5, 0.6, 42]]]]
	for k in 4:
		var look: Dictionary = cast[k][1]
		look.merge(dirty, true)
		_car(cast[k][0], look, cast[k][2], _place(path, from - k * gap, road * (0.16 if k % 2 == 0 else -0.16)), 0.8, cast[k][3])
		cars[k].set_lights(true)


## Descente du col de nuit, sous l'orage.
func _survival(dice: int) -> void:
	_start(60.0)
	GameWheel.wet = 1.0
	var path := PackedVector3Array(world.region.roads["col"].points)
	seed(dice)
	_survivors(path, 505, 6.4, 4)
	var ais: Array = []
	for k in 4:
		cars[k].power_scale = [1.15, 0.95, 1.4, 1.35][k]
		var way := path[506 - k * 4] - path[505 - k * 4]
		cars[k].linear_velocity = way.normalized() * 19.0
		var ai := _pilot(cars[k], path, 505 - k * 4, false, 6.4, 0.97)
		ai.active = true
		ais.append(ai)
	# la bleue remonte à la hauteur de la vedette et vient s'y frotter, tôle contre tôle, puis part en travers
	ais[0].others = []
	ais[1].others = []
	await _roll(30.0, func(t: float) -> void:
		var hero: StuntCar = cars[0]
		var blue: StuntCar = cars[1]
		var seen := hero.global_transform.affine_inverse() * blue.global_position
		if t < 13.0:
			ais[0].lane = 1.25 if t > 3.0 else 0.0
			ais[1].lane = -1.75
			var want := hero.speed + clampf(seen.z - 0.5, -6.0, 6.0) * 1.1
			blue.apply_central_force(-blue.global_basis.z * clampf((want - blue.speed) * blue.mass * 2.2, -blue.mass * 9.0, blue.mass * 7.0))
			if t > 6.0 and absf(seen.z) < 2.2:
				var press := sin(t * 2.1) * 0.5 + 0.5
				blue.apply_central_force(hero.global_basis.x * blue.mass * (1.0 + 5.5 * press))
				hero.apply_central_force(-hero.global_basis.x * hero.mass * 2.6)
		elif t < 13.6:
			blue.apply_torque(Vector3.UP * blue.mass * 6.0)
		if t > 9.0 and t < 9.02:
			blue._leaking = 40.0
		if int(t * 120.0) % 120 == 0 and t < 16.0:
			print("   %.0f s : la bleue est à %.1f m sur le côté, %.1f m derrière" % [t, seen.x, seen.z]))
	for k in 4:
		print("  voiture %d : %d bornes, %d chocs" % [k, ais[k].progress, cars[k].notes.size()])
	_keep("survie")


## Ligne droite de la nationale, lancés à fond sous la pluie : un pneu éclate au moment de doubler, et tout part de travers.
func _accident(dice: int, keep: bool) -> void:
	_start(120.0)
	GameWheel.wet = 1.0
	var path := PackedVector3Array(world.region.roads["nationale"].points)
	path.reverse()
	var from := 0
	for i in path.size():
		if absf(path[i].z - 400.0) < 12.0 and absf(path[i].x - 35.0) < absf(path[from].x - 35.0):
			from = i
	seed(1)
	_survivors(path, from, 8.0, 3)
	seed(dice)
	var ais: Array = []
	var pace := randf_range(37.0, 43.0)
	for k in 4:
		cars[k].power_scale = 1.3
		cars[k].linear_velocity = Vector3(pace + [2.5, 0.0, 1.5, 0.5][k], 0, 0)
		cars[k].current_gear = 4
		var ai := _pilot(cars[k], path, from - k * 3, false, 8.0, 1.0)
		ai.active = true
		ais.append(ai)
	# la voiture vedette double par la gauche ; celle de devant garde sa file
	cars[0].teleport(_place(path, from - 2, -2.0))
	cars[1].teleport(_place(path, from, 1.9))
	cars[2].teleport(_place(path, from - 8, 1.6))
	cars[3].teleport(_place(path, from - 13, -1.4))
	for k in 4:
		cars[k].linear_velocity = Vector3(pace + [3.0, 0.0, 0.5, 0.0][k], 0, 0)
		cars[k].engine_running = true
		cars[k].current_gear = 4
		ais[k].lane = [-2.0, 1.9, 1.6, -1.4][k]
		ais[k].others = []
	var burst := 2.2
	var hero: StuntCar = cars[0]
	var rival: StuntCar = cars[1]
	var steel := PhysicsMaterial.new()
	steel.friction = randf_range(0.50, 0.85)
	steel.bounce = randf_range(0.0, 0.12)
	hero.physics_material_override = steel
	var rolling := randf_range(6.4, 9.0)
	var jump := randf_range(3.0, 5.0)
	var spare := randf_range(1.6, 3.2)                 # secondes pendant lesquelles l'élan est entretenu
	var log_ := {"phase": 0, "touche": 0.0, "bascule": 0.0, "tours": 0.0, "haut": 0.0, "axe": Vector3.ZERO}
	await _roll(12.0, func(t: float) -> void:
		var way := Vector3(hero.linear_velocity.x, 0, hero.linear_velocity.z).normalized()
		var step: int = log_["phase"]
		if step == 0 and t >= burst:
			log_["phase"] = 1
			hero.blow_tire(1)
			ais[0].active = false
			ais[0].set_physics_process(false)
		elif step == 1:
			# le pneu avant droit a éclaté : la voiture plonge à droite, vers celle qu'elle doublait
			hero.throttle_input = 0.0
			hero.brake_input = 0.0
			hero.steering_input = -0.7
			hero.apply_central_force(Vector3(0, 0, hero.mass * 11.0))
			if hero._contact_age < 0.03 or t > burst + 1.1:
				log_["phase"] = 2
				log_["touche"] = t
				rival.apply_torque_impulse(Vector3.UP * -rival.mass * randf_range(1.6, 2.6))
				rival.apply_central_impulse(Vector3(0, 0, rival.mass * 2.5))
				ais[1].active = false
				ais[1].set_physics_process(false)
				rival.handbrake_input = 1.0
				rival.throttle_input = 0.0
		elif step == 2:
			# elle se met en travers…
			hero.steering_input = 1.0
			hero.handbrake_input = 1.0
			hero.angular_velocity.y = move_toward(hero.angular_velocity.y, 4.2, 0.12)
			if absf((-hero.global_basis.z).dot(way)) < 0.30 or t > float(log_["touche"]) + 1.2:
				# … les jantes mordent le bitume, et la vitesse de travers se change en tonneaux
				log_["phase"] = 3
				log_["bascule"] = t
				log_["axe"] = Vector3.UP.cross(way).normalized()
				hero.linear_velocity.y = jump
				hero.angular_velocity = log_["axe"] * rolling + Vector3.UP * randf_range(-0.5, 0.9)
		elif step == 3 and t < float(log_["bascule"]) + spare:
			var along: float = hero.angular_velocity.dot(log_["axe"])
			if along < rolling * 0.75:
				hero.angular_velocity += (log_["axe"] as Vector3) * (rolling * 0.75 - along) * 0.10
			hero.linear_velocity.y = minf(hero.linear_velocity.y, 5.4)
		if step >= 1:
			for k in [2, 3]:
				ais[k].max_speed = maxf(0.0, 40.0 - (t - burst - 0.5) * 9.5)
				if t > burst + 2.6:
					ais[k].active = false
					cars[k].park()
		if step == 3:
			log_["tours"] += hero.angular_velocity.dot(log_["axe"]) / 120.0 / TAU
			log_["haut"] = maxf(log_["haut"], (hero.global_transform * Vector3(0, 0.55, 0)).y - 0.55))
	print("essai %d : %.0f km/h, touche %.2f, bascule %.2f ; %.1f tours, monte à %.1f m ; %d chocs, il reste %d pièces ; fin (%.0f, %.0f) debout %.2f, %.0f km/h ; rivale (%.0f, %.0f) ; frott. %.2f rebond %.2f élan %.1f saut %.1f" % [dice,
		pace * 3.6, log_["touche"], log_["bascule"], log_["tours"], log_["haut"], hero.notes.filter(func(e: Array) -> bool: return e[1] == "choc").size(),
		hero.slots.values().filter(func(p: Variant) -> bool: return p != null).size(), hero.global_position.x, hero.global_position.z, hero.global_basis.y.y, hero.speed * 3.6,
		rival.global_position.x, rival.global_position.z, steel.friction, steel.bounce, rolling, jump])
	if keep:
		_keep("accident" if OS.get_environment("TITRE") == "" else OS.get_environment("TITRE"))


## Grand parking des Quatre-Vents : une glisse calculée (trajectoire, angle de dérive, contre-braquage, roulis), plus propre qu'un vrai pilote.
func _drift() -> void:
	_start(120.0)
	seed(8)
	var ground := world.places.drift_center.y - 0.03 if absf(world.places.drift_center.y - 14.03) < 0.01 else world.places.drift_center.y
	var car := _car("coupe", hero_look(), Humanoid.known("Kévin"), Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(660, ground + 0.1, -448)))
	car.set_lights(true)
	await get_tree().physics_frame
	# [secondes, courbure (1/m, + à gauche), dérive (degrés, nez vers l'intérieur), vitesse (m/s), gaz, frein à main]
	var keys := [
		[0.0, 0.0, 0.0, 13.0, 1.0, 0.0], [1.6, 0.0, 0.0, 18.2, 1.0, 0.0], [2.0, -0.010, -3.0, 18.4, 0.2, 0.0], [2.35, 0.006, 6.0, 17.8, 0.0, 1.0],
		[3.0, 0.030, 34.0, 16.4, 0.9, 0.3], [4.2, 0.0385, 42.0, 15.2, 1.0, 0.0], [6.0, 0.0375, 38.0, 15.3, 0.85, 0.0], [7.8, 0.0370, 43.0, 15.2, 1.0, 0.0],
		[8.9, 0.026, 31.0, 15.4, 0.5, 0.0], [9.6, 0.0, 2.0, 15.4, 0.1, 0.0], [10.3, -0.034, -30.0, 14.4, 1.0, 0.0], [11.2, -0.062, -44.0, 12.0, 1.0, 0.0],
		[13.0, -0.078, -49.0, 10.6, 0.95, 0.0], [16.0, -0.081, -46.0, 10.4, 1.0, 0.0], [19.0, -0.079, -50.0, 10.5, 0.9, 0.0], [22.0, -0.080, -47.0, 10.5, 1.0, 0.0]]
	var spot := Vector3(660, 0, -448)
	var way := 0.0                                  # cap de la trajectoire : 0 vers +X, + à gauche (vers −Z)
	var roll := 0.0
	var pitch := 0.0
	var roll_v := 0.0
	var pitch_v := 0.0
	var steer := 0.0
	var nose_before := 0.0
	var speed_before := 13.0
	var places: Array = car.wheel_array.map(func(w: GameWheel) -> Vector3: return w.position)
	var base := -INF
	for tick in int(22.0 * 120.0) + 1:
		var t := tick / 120.0
		var k := 0
		while k < keys.size() - 2 and t >= keys[k + 1][0]:
			k += 1
		var f := smoothstep(0.0, 1.0, clampf((t - keys[k][0]) / (keys[k + 1][0] - keys[k][0]), 0.0, 1.0))
		var at: Array = []
		for c in 6:
			at.append(lerpf(keys[k][c], keys[k + 1][c], f))
		var hand := 1.0 if at[5] > 0.35 else 0.0
		var beta := deg_to_rad(at[2] + sin(t * 2.3) * 1.4 * minf(1.0, absf(at[2]) / 20.0) + sin(t * 5.1 + 1.0) * 0.5)
		var v: float = at[3]
		way += at[1] * v / 120.0
		var going := Vector3(cos(way), 0, -sin(way))
		spot += going * v / 120.0
		var nose := way + beta
		var turning := (nose - nose_before) * 120.0 if tick > 0 else 0.0
		nose_before = nose
		# caisse : elle penche vers l'extérieur du virage et s'assoit à l'accélération, avec un peu de ballant
		var side: float = at[1] * v * v                                   # accélération vers la gauche
		var push := (v - speed_before) * 120.0
		speed_before = v
		var lat := side * cos(beta) - push * sin(beta)
		var lon := side * sin(beta) + push * cos(beta)
		roll_v += ((-lat * 0.0085 - roll) * 95.0 - roll_v * 9.0) / 120.0
		roll += roll_v / 120.0
		pitch_v += ((lon * 0.0032 + (0.010 if at[4] > 0.7 else -0.006) - pitch) * 110.0 - pitch_v * 10.0) / 120.0
		pitch += pitch_v / 120.0
		var basis := Basis(Vector3.UP, nose - PI / 2) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, -roll)
		var shake := (sin(t * 61.0) + sin(t * 43.0 + 2.0)) * 0.0016 * minf(1.0, absf(at[2]) / 25.0)
		if base == -INF:
			base = ground + GameCar.SPRING * 0.0 + 0.012
		car.global_transform = Transform3D(basis, Vector3(spot.x, base + shake, spot.z))
		# contre-braquage : les roues avant regardent où va la voiture, à quelques degrés près
		var axle: Vector3 = car.global_transform * ((places[0] + places[1]) * 0.5) - car.global_position
		var front := (going * v + Vector3.UP.cross(axle) * turning)
		var seen := basis.inverse() * front
		var want := atan2(-seen.x, -seen.z) + signf(at[1]) * deg_to_rad(5.0) * minf(1.0, absf(at[1]) / 0.03)
		steer = lerpf(steer, clampf(want / car.max_steering_angle, -1.0, 1.0), 0.16)
		car.true_steering_amount = steer
		car.linear_velocity = going * v
		car.angular_velocity = Vector3.UP * turning
		car.throttle_amount = clampf(at[4] + sin(t * 9.0) * 0.08, 0.0, 1.0)
		car.brake_input = 0.0
		car.handbrake_input = hand
		car.current_gear = 2
		var slide := clampf(absf(at[2]) / 24.0, 0.0, 1.0)
		var ahead := v * cos(beta)
		var over := lerpf(1.0, 1.62 + sin(t * 3.1) * 0.12, slide) if hand == 0.0 else 0.12
		car.motor_rpm = clampf(ahead * over * 385.0 + sin(t * 17.0) * 90.0, 1500.0, 7100.0) if hand == 0.0 else lerpf(car.motor_rpm, 3600.0, 0.05)
		for i in 4:
			var w: GameWheel = car.wheel_array[i]
			var mount: Vector3 = car.global_transform * places[i]
			w.spring_current_length = clampf((mount.y - ground) / basis.y.y - w.tire_radius, 0.0, w.spring_length)
			w.spin = (ahead * (over if i > 1 else 1.0)) / w.tire_radius
			w.sliding = (1.0 if hand > 0.0 else slide) if i > 1 else slide * 0.42
			w.surface_type = "Road"
		car._contact_age = 1.0
		car.engine_running = true
		var row := PackedFloat32Array()
		CineTake.write(car, row)
		take.rows[0].append_array(row)
	print("  roues : ressorts %s, braquage %.2f, sol %.2f" % [str(car.wheel_array.map(func(w: GameWheel) -> float: return snappedf(w.spring_current_length, 0.001))), steer, ground])
	_keep("drift")


const TAXI := {"paint": Color(0.80, 0.80, 0.77), "second": Color(0.03, 0.03, 0.032), "stripes": 0, "finish": "verni", "rim": Color(0.55, 0.56, 0.58), "stickers": [],
	"seat": Color(0.16, 0.13, 0.10), "tint": 0.12, "rust": 0.0, "dirt": 0.14, "age": 0.16, "alignment": 0.0, "plate": "3107 TX 90"}
const DRIVER := {"gender": 0, "skin": 1, "eyes": 0, "hair": 4, "hair_style": 1, "outfit": 1, "top": 2, "bottom": 0, "brows": 1, "beard": 2, "glasses": 1,
	"shapes": {"age": 0.65, "corpulence": 0.45, "ventre": 0.5}}
const DROP := 268.0                        # où il s'arrête sur l'avenue, en face du portail de la casse


## Le taxi du début : la nationale, l'entrée du village, la rue principale, l'avenue de la Gare, l'arrêt devant la casse, puis il repart.
func _taxi() -> void:
	_start(60.0)
	GameWheel.wet = 0.0
	var way := PackedVector3Array()
	for p: Vector3 in world.region.roads["nationale"].points:
		way.append(p)
	while way.size() > 2 and way[-1].x > -131.0:
		way.remove_at(way.size() - 1)
	way = way.slice(maxi(0, way.size() - 260))
	var x := way[-1].x + 3.0
	while x < 46.0:
		way.append(Vector3(x, 0.03, 12.0))
		x += 3.0
	for k in 6:                              # à droite après la boulangerie : rue, puis avenue de la Gare
		var a := (k + 0.5) / 6.0 * PI / 2
		way.append(Vector3(46.0 + sin(a) * 9.0, 0.04, 21.0 - cos(a) * 9.0))
	for z: float in [24.0, 28.0, 32.0, 36.0, 40.0, 44.0, 48.0, 52.0, 56.0, 60.0, 64.0, 68.0, 72.0, 76.0, 80.0, 84.0, 88.0]:
		way.append(Vector3(lerpf(55.0, 58.0, smoothstep(50.0, 88.0, z)), 0.05, z))
	for p: Vector3 in world.region.roads["sud"].points:
		way.append(p)
	var line := PackedVector3Array()
	for i in way.size():
		var ahead := (way[mini(i + 1, way.size() - 1)] - way[maxi(i - 1, 0)]).normalized()
		var side := 2.0 + 0.75 * smoothstep(DROP - 26.0, DROP - 6.0, way[i].z) * (1.0 - smoothstep(DROP + 6.0, DROP + 26.0, way[i].z))
		line.append(way[i] + ahead.cross(Vector3.UP).normalized() * side)
	var total := 0.0
	var from := line.size() - 1
	while from > 1 and total < 930.0:
		total += line[from].distance_to(line[from - 1])
		from -= 1
	var look := TAXI.duplicate(true)
	look["rim_style"] = Data.CARS["berline"]["rim"]
	var car := _car("berline", look, DRIVER, _place(line, from, 0.0), 1.0)
	var ai := _pilot(car, line, from, false, 3.4, 0.34)
	ai.a_brake = 1.9
	ai.active = true
	car.linear_velocity = -car.global_basis.z * 19.0
	var box := [0.0, -1.0, 0]                # [arrêté depuis, reparti à, étape]
	await _roll(76.0, func(t: float) -> void:
		var at := car.global_position
		var village := clampf((-128.0 - at.x) / 40.0, 0.0, 1.0)
		var top := lerpf(12.0 if at.z < 90.0 else 15.0, 20.5, village)
		if box[1] < 0.0:
			var left := DROP - at.z
			top = minf(top, sqrt(maxf(0.0, 2.0 * 1.35 * (left - 0.2))) + 0.25)
			if left < 0.35 or (left < 2.0 and car.linear_velocity.length() < 0.25):
				ai.active = false
				car.throttle_input = 0.0
				car.brake_input = 1.0
				box[0] = float(box[0]) + 1.0 / 120.0
				if box[2] == 0:
					box[2] = 1
					print("  arrêté à %.2f s en %.2f, %.2f" % [t, at.x, at.z])
				if box[0] > 13.0:
					box[1] = t
					ai.active = true
					print("  repart à %.2f s" % t)
		else:
			top = minf(11.0, 1.5 + (t - float(box[1])) * 1.8)
		ai.max_speed = top)
	print("  fin en ", car.global_position, ", chocs ", car.notes.size())
	_keep("taxi")
