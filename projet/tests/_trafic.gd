extends Node3D
## Simulation de la circulation sans affichage : -- [secondes] [x,z du joueur]
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var seconds := float(args[0]) if args.size() > 0 else 60.0
	seed(int(args[2]) if args.size() > 2 else 1)
	var world := World.new()
	add_child(world)
	world.build()
	var car := GameCar.new()
	car.configure("citadine", State.wreck_slots("citadine"), State.wreck_look("citadine"))
	add_child(car)
	var at := Vector3(-75, 0.1, 58)
	if args.size() > 1:
		var q := args[1].split(",")
		at = Vector3(float(q[0]), world.region.height(float(q[0]), float(q[1])) + 0.3, float(q[1]))
	car.teleport(Transform3D(Basis(), at))
	car.park()
	var driver: AIDriver = null
	if args.size() > 3:
		var road: Dictionary = world.region.roads["nationale"]
		driver = AIDriver.new()
		car.add_child(driver)
		driver.setup(car, road.points, 130)
		var wrong := args[3] == "contresens"
		driver.lane = -2.1 if wrong else 2.1
		driver.max_speed = 14.0 if wrong else 10.0
		driver.active = true
		car.engine_running = true
		var d0: Vector3 = (road.points[131] - road.points[130]).normalized()
		car.teleport(Transform3D(Basis.looking_at(d0, Vector3.UP), road.points[130] + d0.cross(Vector3.UP) * driver.lane + Vector3.UP * 0.2))
	var t := Traffic.new()
	add_child(t)
	t.player_car = car
	t.setup(world)
	t.fill()
	var hits := {}
	var story := {}
	t.bumped.connect(func(c, f):
		print("CHOC avec le joueur ", snappedf(f, 0.1), " m/s, ", c.car_id)
		for k in [0, 10, 20, 30, 35, 40]:
			if story[t.cars.find(c)].size() > k:
				print("   HISTC ", story[t.cars.find(c)][k]))
	var time := 0.0
	var tick := 0
	var still := {}
	var longest := 0.0
	var passes := 0
	var was := {}
	var top := 0.0
	var speeds := 0.0
	var samples := 0
	var yields := 0
	var began := Time.get_ticks_msec()
	while time < seconds:
		await get_tree().physics_frame
		time += 1.0 / 120.0
		tick += 1
		if tick % 12 != 0:
			continue
		for i in t.cars.size():
			var o: TrafficCar = t.cars[i]
			if not story.has(i):
				story[i] = []
			story[i].append("%s s=%.0f v=%.1f écart=%.1f→%.1f %s%s acc=%.1f pos=%s" % [o.mode, o.s, o.v, o.side, o.side_goal, "double " if o.passing else "", "abandon" if o.retreat else "", o.acc, o.global_position.round()])
			if story[i].size() > 41:
				story[i].pop_front()
		for i in t.cars.size():
			var a: TrafficCar = t.cars[i]
			if a.mode == "off":
				still.erase(i)
				continue
			speeds += a.v
			samples += 1
			top = maxf(top, a.v)
			if a.v < 0.3:
				still[i] = float(still.get(i, 0.0)) + 0.1
				if still[i] > longest:
					longest = still[i]
				if absf(float(still[i]) - 25.0) < 0.05:
					var m: Dictionary = a.marks[0] if not a.marks.is_empty() else {}
					print("BLOQUÉE ", i, " ", a.car_id, " à ", a.global_position.round(), " carrefour ", m.get("node", "-"), " à ", snappedf(float(m.get("at", 0.0)) - a.s, 0.1), " m ; devant ", t._scan(a, a.side, a.half.y + 0.4, 20.0))
			else:
				if float(still.get(i, 0.0)) > 1.0:
					yields += 1
				still[i] = 0.0
			if a.passing and not was.get(i, false):
				passes += 1
			was[i] = a.passing
			for j in range(i + 1, t.cars.size()):
				var b: TrafficCar = t.cars[j]
				if b.mode == "off":
					continue
				var l: Vector3 = b.global_transform.affine_inverse() * a.global_position
				if absf(l.x) < a.half.x + b.half.x - 0.15 and absf(l.z) < (a.half.y + b.half.y) * 0.9 and absf(l.y) < 2.0:
					var key := "%d-%d" % [i, j]
					if not hits.has(key):
						hits[key] = true
						for k in [0, 10, 20, 30, 40]:
							for who in [i, j]:
								if story[who].size() > k:
									print("   HIST ", who, " ", story[who][k])
						print("CONTACT t=%.1f %s et %s à %s, vitesses %.1f %.1f, carrefours %s %s" % [time, a.car_id, b.car_id, a.global_position.round(), a.v, b.v,
							a.marks[0].node if a.marks else "-", b.marks[0].node if b.marks else "-"])
	print("BILAN %d s : %d contacts, %d dépassements, %d attentes, arrêt le plus long %.0f s, vitesse moyenne %.0f km/h, maxi %.0f km/h, %.1f ms par image simulée" % [
		seconds, hits.size(), passes, yields, longest, speeds / maxf(samples, 1) * 3.6, top * 3.6, (Time.get_ticks_msec() - began) / (seconds * 60.0)])
	get_tree().quit()
