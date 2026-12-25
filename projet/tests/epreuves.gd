extends Node
## Joue une épreuve entière avec un pilote automatique à la place du joueur.
## godot --headless --fixed-fps 60 --path . res://tests/epreuves.tscn -- course citadine [etat 0-1] [niveau]

var main: Node
var pilot: AIDriver
var failures := 0
var angle := 0.0


func check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		failures += 1
	print("%s  %s  %s" % ["OK  " if ok else "ECHEC", label, detail])


func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func _physics_process(delta: float) -> void:
	if main == null or main.race == null or main.race.state != "running":
		return
	var race: Race = main.race
	var car: GameCar = main.car
	car.controlled = false
	match race.id:
		"drift":
			_slide(car, race, delta)
		"survie":
			if race.player.trouble != "":
				pilot.hold = 1.0
				if car.linear_velocity.length() < 1.0:
					Input.action_press("interact")
			else:
				Input.action_release("interact")
				pilot.hold = minf(pilot.hold, 0.0)


## Glisse au clavier : des touches enfoncées ou non, avec 0,12 s de temps de réaction.
var _keys := {"left": false, "right": false, "gas": false, "hand": false}
var _decide := 0.0
var _phase := "elan"
var _since := 0.0
var _track: Array = []

func _slide(car: GameCar, race: Race, delta: float) -> void:
	var c: Vector3 = main.world.places.drift_center
	var local := car.global_transform.affine_inverse() * c
	var bearing := rad_to_deg(atan2(-local.x, -local.z))          # centre à gauche : positif
	var far := Vector2(local.x, local.z).length()
	var v := car.linear_velocity.length()
	var beta := rad_to_deg(atan2(car.local_velocity.x, -car.local_velocity.z)) if v > 2.0 else 0.0
	_since += delta
	_decide -= delta
	if _decide <= 0.0:
		_decide = 0.12
		var k := {"left": false, "right": false, "gas": true, "hand": false}
		match _phase:
			"elan":
				k.left = bearing > 12.0
				k.right = bearing < -12.0
				if v > 12.5 and absf(bearing) < 60.0 and far < 34.0 and far > 12.0:
					_phase = "lance"
					_since = 0.0
			"lance":
				k.left = true
				k.hand = _since > 0.15
				k.gas = false
				if _since > 0.75 or beta > 26.0:
					_phase = "tient"
					_since = 0.0
			"tient":
				# glisse à gauche : l'arrière part à droite, la voiture avance vers la droite de son nez
				k.left = beta < 24.0
				k.right = beta > 42.0
				k.gas = beta < 50.0
				if v < 5.0 or (beta < 6.0 and _since > 1.0) or far > 40.0:
					_phase = "elan"
					_since = 0.0
		_keys = k
		_track.append([race.time, v * 3.6, beta, _phase, car.steering_amount])
	car.steering_input = float(_keys.left) - float(_keys.right)
	car.throttle_input = float(_keys.gas)
	car.brake_input = 0.0
	car.handbrake_input = float(_keys.hand)
	car.clutch_input = float(_keys.hand)
	car.enable_stability = false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var id: String = args[0]
	var car_id: String = args[1] if args.size() > 1 else "citadine"
	var cond := float(args[2]) if args.size() > 2 else -1.0
	State.save_path = "user://test_epreuve_%s.json" % id
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(0.4)
	main._on_new_game(car_id, Humanoid.random_look())
	var car: GameCar = main.car
	if cond >= 0.0:
		for slot in Data.car_slots(car_id):
			car.slots[slot] = State.make_part(slot, "std", cond) if State.slots.get(slot) != null else State.slots.get(slot)
		car.refresh_parts()
		car.retune()
	if args.size() > 3:
		State.records[id] = {"wins": int(args[3]), "best": 1}
	State.add_to_inventory(State.make_part("engine", "std", 0.9))
	var host: NPC = main.events.hosts[id].npc
	check("organisateur au sol", absf(host.global_position.y - main.world.ground_at(host.global_position.x, host.global_position.z)) < 0.1)
	var near := host.global_position + Vector3(6, 0, 6)
	near.y = main.world.ground_at(near.x, near.z) + 0.2
	car.teleport(Transform3D(Basis(), near))
	main._set_driving(true)
	await wait(0.8)
	var found: Array = main._find_interaction()
	check("invitation proposée", str(found[0]).contains(Race.EVENTS[id].title), str(found[0]))
	found[1].call()
	check("fenêtre d'invitation", main.modal != null)
	var money: int = State.money
	var parts: int = State.inventory.size()
	main.events._accept(main.modal, id, State.inventory[0])
	for i in 60:
		await wait(0.1)
		if main.race.state == "countdown":
			break
	var race: Race = main.race
	check("grille prête", race.state == "countdown" and race.racers.size() == (1 if id == "drift" else 4))
	for r in race.racers:
		print("    %-8s %-24s %3.0f ch/t   effort %.2f   %s" % [r.title, Data.CARS[r.car.car_id].name,
			1000.0 * Data.CARS[r.car.car_id].power * r.car.engine_factor() * r.car.power_scale / Data.CARS[r.car.car_id].mass, r.car.power_scale, r.car.global_position.snappedf(0.1)])
	if id != "drift":
		pilot = AIDriver.new()
		add_child(pilot)
		pilot.others = race.racers.map(func(r): return r.car)
		if id == "arene":
			pilot.mode = "arene"
			pilot.arena = main.world.places.quarry_center
			pilot.car = car
		else:
			pilot.setup(car, race.path, race.player.index, race.closed, race.road)
			pilot.a_lat = car.grip_value() * 9.81 * 0.86
			pilot.a_brake = car.grip_value() * 9.81 * 0.66
	for i in 80:
		await wait(0.1)
		if race.state == "running":
			break
	check("départ donné", race.state == "running", "%.1f s" % race.countdown)
	if pilot != null:
		pilot.active = true
	var next := 0.0
	var pitted := false
	var tops := {}
	var stuck := {}
	while race.state == "running" and race.time < 700.0:
		await get_tree().physics_frame
		if id == "endurance" and not pitted and race.player.energy < 0.42:
			pitted = true
			pilot.pit_index = race._closest(race.path, Vector3(320, 0.6, 401))
			pilot.pit_side = 12.5
			pilot.pit_time = 12.0
		for r in race.racers:
			var v: float = r.car.linear_velocity.length()
			tops[r.title] = maxf(tops.get(r.title, 0.0), v * 3.6)
			if v < 1.0 and not r.out and (r.ai == null or r.ai.hold <= 0.0):
				stuck[r.title] = stuck.get(r.title, 0.0) + 1.0 / 120.0
		if race.time >= next:
			next += 20.0
			var bits: Array = []
			for r in race.racers:
				bits.append("%s %s%s" % [r.title, ("%d m" % (r.progress * 4)) if not race.path.is_empty() else "%d %%" % r.health, " (out)" if r.out else ""])
			if OS.has_environment("DETAIL"):
				next -= 17.0
				for r in race.racers:
					print("       %-7s %s  haut %.2f  v %.1f  rapport %d  régime %.0f  gaz %.1f frein %.1f  %s  moteur %s  roues au sol %s  coup %s" % [r.title, r.car.global_position.snappedf(0.1), r.car.global_basis.y.y,
						-r.car.local_velocity.z, r.car.current_gear, r.car.motor_rpm, r.car.throttle_input, r.car.brake_input, r.ai._move if r.ai != null else pilot._move, r.car.engine_running,
						r.car.wheel_array.map(func(w): return int(w.is_colliding())), r.car.get_colliding_bodies().map(func(b): return b.name)])
			print("    t=%3.0f  %s   essence %.2f  points %.0f  %s" % [race.time, " | ".join(bits), race.player.energy, race.player.points, race.board().replace("\n", " / ")])
	check("épreuve terminée", race.state == "done", "%.0f s" % race.time)
	if id == "drift":
		for i in range(0, _track.size(), 3):
			var t: Array = _track[i]
			print("GLISSE %5.1f  %3.0f km/h  %4.0f°  %s  volant %.2f" % [t[0], t[1], t[2], t[3], t[4]])
	await wait(0.3)
	print("    vitesses maxi ", tops.keys().map(func(k): return "%s %.0f" % [k, tops[k]]), "  arrêté (s) ", stuck.keys().map(func(k): return "%s %.0f" % [k, stuck[k]]))
	check("résultats affichés", main.modal != null)
	if main.modal != null:
		for l in main.modal.find_children("*", "Label", true, false):
			print("      | ", l.text)
	var placed: int = State.records.get(id, {}).get("best", 0)
	var gained: int = State.money - money
	check("prix versé", gained > 0, "%d €, place %d" % [gained, placed])
	check("mise réglée", State.inventory.size() == (parts + 1 if int(State.records[id].get("wins", 0)) > (int(args[3]) if args.size() > 3 else 0) else parts - 1), "%d -> %d" % [parts, State.inventory.size()])
	main.modal.close()
	await wait(1.5)
	check("tout est rangé", race.state == "idle" and main.events._rivals.is_empty() and main.cars.size() == 1 and main.traffic.open and host.visible)
	check("on peut repartir", car.controlled or main.driving, "moteur %s" % car.engine_running)
	print("--- %d échec(s) ---" % failures)
	DirAccess.remove_absolute(State.save_path)
	OS.kill(OS.get_process_id())
