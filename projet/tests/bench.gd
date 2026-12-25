extends Node
## Banc d'essai : mesure une voiture comme un magazine auto. -- <voiture> [état 0..1] [sport]
var car: GameCar

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var id: String = args[0]
	var state := float(args[1]) if args.size() > 1 else 1.0
	var tier := "sport" if args.has("sport") else "std"
	var ground := StaticBody3D.new()
	ground.add_to_group("Road")
	var shape := BoxShape3D.new()
	shape.size = Vector3(9000, 2, 900)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = -1.0
	ground.add_child(cs)
	add_child(ground)
	var slots := {}
	for slot in Data.car_slots(id):
		slots[slot] = null if slot in ["turbo", "spoiler"] else State.make_part(slot, tier, state)
	if Data.CARS[id].get("factory_turbo", false):
		slots["turbo"] = State.make_part("turbo", tier, state)
	var look := State.wreck_look(id)
	look["alignment"] = 0.0
	car = GameCar.new()
	car.configure(id, slots, look)
	add_child(car)
	car.damage_enabled = false
	car.set_process(false)
	car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-4400, 0.1, 0)))
	await _wait(1.5)
	if args.has("clavier"):
		await _novice(id)
		return
	var y := car.global_position.y
	# accélération
	car.engine_running = true
	car.throttle_input = 1.0
	var t := 0.0
	var marks := {"50": -1.0, "100": -1.0, "400m": -1.0, "1000m": -1.0}
	var x0 := car.global_position.x
	var top := 0.0
	while t < 75.0:
		await get_tree().physics_frame
		t += 1.0 / 120.0
		var v := car.linear_velocity.length() * 3.6
		top = maxf(top, v)
		for k in ["50", "100"]:
			if marks[k] < 0.0 and v >= float(k):
				marks[k] = t
		for k in ["400m", "1000m"]:
			if marks[k] < 0.0 and car.global_position.x - x0 >= float(k.trim_suffix("m")):
				marks[k] = t
	var gear := car.current_gear
	# freinage de 100 à 0
	car.throttle_input = 0.0
	while car.linear_velocity.length() * 3.6 > 100.0:
		car.brake_input = 0.3
		await get_tree().physics_frame
	car.brake_input = 1.0
	x0 = car.global_position.x
	var bt := 0.0
	while car.linear_velocity.length() > 0.4 and bt < 10.0:
		await get_tree().physics_frame
		bt += 1.0 / 120.0
	var braking := car.global_position.x - x0
	car.brake_input = 0.0
	# virage : vitesse constante, on braque progressivement
	var side := 0.0
	var spun := false
	var balance := 0.0
	for way in [1.0]:
		car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-1000, 0.1, 0)))
		await _wait(0.6)
		car.throttle_input = 1.0
		while car.linear_velocity.length() < 17.0:
			await get_tree().physics_frame
		var held: Array = []
		for i in 1200:
			var v := car.linear_velocity.length()
			car.throttle_input = clampf((17.5 - v) * 0.5 + 0.25, 0.0, 1.0)
			car.steering_input = way * minf(1.0, i / 700.0)
			await get_tree().physics_frame
			held.append(car.linear_velocity)
			if held.size() > 60:
				var g: float = (held[60] - held[0]).length() / 0.5 / 9.81
				held.pop_front()
				if g > side:
					side = g
					balance = absf(car.front_axle.wheels[0].slip_vector.x) - absf(car.rear_axle.wheels[0].slip_vector.x)
			if absf(car.local_velocity.x) > absf(car.local_velocity.z) and v > 5.0:
				spun = true
	print("%s état %.1f %s | 0-50 %.1f s | 0-100 %.1f s | 400 m %.1f s | 1000 m %.1f s | maxi %.0f km/h (rapport %d) | 100-0 %.0f m | virage %.2f g %s (%.0f°)%s | assise %.3f" % [
		id, state, tier, marks["50"], marks["100"], marks["400m"], marks["1000m"], top, gear, braking, side, "sous-vireur" if balance > 0 else "survireur", rad_to_deg(balance), " TÊTE-À-QUEUE" if spun else "", y])
	get_tree().quit()


func _wait(s: float) -> void:
	for i in int(s * 120.0):
		await get_tree().physics_frame


## Un débutant au clavier : touches à fond, sans finesse. La voiture doit rester rattrapable.
func _novice(id: String) -> void:
	for wet in [0.0, 1.0]:
		GameWheel.wet = wet
		var out: Array = []
		for test in [["carrefour", 0.0, [[1.0, 0.0, 1.0], [1.5, 1.0, 1.0], [2.5, 0.0, 1.0]]],
				["virage 50", 50.0, [[1.2, 1.0, 1.0], [2.0, 0.0, 1.0]]],
				["virage 80 lâché", 80.0, [[1.4, 1.0, 0.0], [2.0, 0.0, 0.0]]],
				["évitement 90", 90.0, [[0.45, 1.0, 0.5], [0.55, -1.0, 0.5], [2.0, 0.0, 0.5]]],
				["évitement 130", 130.0, [[0.45, 1.0, 0.5], [0.55, -1.0, 0.5], [2.5, 0.0, 0.5]]]]:
			car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-1000, 0.1, 0)))
			car.engine_running = true
			car.steering_input = 0.0
			car.brake_input = 0.0
			car.throttle_input = 0.0
			await _wait(0.5)
			if test[1] > 0.0:
				car.linear_velocity = Vector3(test[1] / 3.6, 0, 0)
				for w in car.wheel_array:
					w.spin = -test[1] / 3.6 / w.tire_radius if w.spin < 0.0 else test[1] / 3.6 / w.tire_radius
				car.throttle_input = 0.4
				await _wait(0.8)
			var worst := 0.0
			var yaw0 := car.global_rotation.y
			var turned := 0.0
			var last := yaw0
			for step in test[2]:
				for i in int(step[0] * 120.0):
					car.steering_input = step[1]
					car.throttle_input = step[2]
					await get_tree().physics_frame
					if car.linear_velocity.length() > 3.0:
						worst = maxf(worst, absf(rad_to_deg(atan2(car.local_velocity.x, -car.local_velocity.z))))
					turned += wrapf(car.global_rotation.y - last, -PI, PI)
					last = car.global_rotation.y
			out.append("%s : dérive %.0f°, tourné %.0f°%s" % [test[0], worst, rad_to_deg(turned), " TÊTE-À-QUEUE" if worst > 90.0 else ""])
		print("%s %s | %s" % [id, "mouillé" if wet > 0.0 else "sec", " | ".join(out)])
	get_tree().quit()
