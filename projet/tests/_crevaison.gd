extends Node3D
## Pneu éclaté dans un choc : la voiture traîne et tire de ce côté, puis la roue de secours remet tout droit.
var fails := 0


func check(ok: bool, what: String) -> void:
	print(("ok      " if ok else "ÉCHEC   ") + what)
	fails += 0 if ok else 1


func _wait(s: float) -> void:
	for i in int(s * 120.0):
		await get_tree().physics_frame


## Trois secondes sans toucher au volant à 72 km/h : écart de côté (gauche < 0), vitesse restante.
func _coast(car: GameCar) -> Vector2:
	car.teleport(Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0)))
	await _wait(0.6)
	car.linear_velocity = Vector3(0, 0, -20)
	for w in car.wheel_array:
		w.spin = 20.0 / w.tire_radius
	for i in 360:
		car.throttle_input = 0.0
		car.brake_input = 0.0
		car.handbrake_input = 0.0
		car.clutch_input = 1.0
		car.steering_input = 0.0
		await get_tree().physics_frame
	return Vector2(car.global_position.x, car.linear_velocity.length() * 3.6)


func _ready() -> void:
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600, 1, 600)
	cs.shape = box
	cs.position.y = -0.5
	ground.add_child(cs)
	ground.add_to_group("Road")
	add_child(ground)
	for id in ["citadine", "coupe"]:
		var slots := State.wreck_slots(id)
		for slot in slots:
			if slots[slot] != null or not (slot in ["turbo", "spoiler"]):
				slots[slot] = State.make_part(slot, "std", 1.0)
		var look := State.wreck_look(id)
		look.merge({"rust": 0.0, "growth": 0.0, "alignment": 0.0, "lost_caps": [], "windows": []}, true)
		var car := GameCar.new()
		car.configure(id, slots, look, [])
		add_child(car)
		await _wait(0.5)
		var straight: Vector2 = await _coast(car)
		var w: float = float(car.info["width"]) * 0.5
		var axle: float = car.model.wheel_positions()[0].z
		for i in 25:
			car.hit_at(Vector3(-w, 0.4, axle), Vector3.RIGHT, 13.0)
		check((car.look.get("burst", []) as Array).is_empty(), id + " : une voiture d'IA ne crève jamais")
		car.is_player = true
		car.use_fuel = true
		var told: Array = []
		car.tire_burst.connect(func(i: int) -> void: told.append(i))
		var soft := 0
		for i in 40:
			car.hit_at(Vector3(-w, 0.4, axle), Vector3.RIGHT, 4.5)
			soft += 1 if car.burst(0) else 0
		check(soft == 0, id + " : un petit choc ne crève pas")
		var tries := 0
		while not car.burst(0) and tries < 60:
			car.hit_at(Vector3(-w, 0.4, axle), Vector3.RIGHT, 12.0)
			tries += 1
		check(car.burst(0) and told == [0], "%s : pneu avant gauche éclaté après %d choc(s), signal %s" % [id, tries, told])
		check(not car.burst(1) and not car.burst(2), id + " : les autres pneus tiennent")
		car.clear_impacts()
		car.look["alignment"] = 0.0
		for slot in car.slots:
			if car.slots[slot] != null:
				car.slots[slot]["cond"] = 1.0
		car.refresh_parts()
		car.retune()
		check(car.burst(0), id + " : redresser la tôle ne répare pas le pneu")
		check(car.front_left_wheel.tire_radius < car.front_right_wheel.tire_radius - 0.04, id + " : la roue est descendue")
		var limp: Vector2 = await _coast(car)
		car.fix_tires()
		var fixed: Vector2 = await _coast(car)
		print("         écart de côté : intact %.2f m, crevé %.2f m, réparé %.2f m ; vitesse %.0f / %.0f / %.0f km/h" % [straight.x, limp.x, fixed.x, straight.y, limp.y, fixed.y])
		check(limp.x < straight.x - 1.0, id + " : elle tire du côté crevé")
		check(limp.y < straight.y - 2.0, id + " : elle traîne")
		check(absf(fixed.x - straight.x) < 0.5 and absf(fixed.y - straight.y) < 2.0, id + " : la roue changée, tout redevient normal")
		car.queue_free()
		await _wait(0.1)
	print("%d échec(s)" % fails)
	get_tree().quit(1 if fails > 0 else 0)
