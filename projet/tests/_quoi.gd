extends "res://tests/boulots.gd"
## La circulation autour d'un endroit : toujours sur une route ? Arguments : x,z

const Plan := preload("res://scripts/world/city_plan.gd")


func _ready() -> void:
	var a := OS.get_cmdline_user_args()[0].split_floats(",")
	await begin("user://test_quoi_%d.json" % int(a[0]))
	await go(Vector3(a[0], main.world.ground_at(a[0], a[1]) + 0.1, a[1]), 0.5)
	var town := 0
	var seen := 0
	var worst := 0.0
	for step in 1500:
		await wait(0.2)
		for t: TrafficCar in main.traffic.cars:
			if t.mode == "off":
				continue
			var p := t.global_position
			seen += 1
			if Plan.street_at(p.x, p.z) != "" and main.world.region.road_distance(p.x, p.z) > 0.5:
				town += 1
			elif not main.world.region.inside_village(p.x, p.z) and p.distance_to(Vector3(760, 14, -440)) > 130.0 and main.world.region.road_distance(p.x, p.z) > 0.5:
				worst = maxf(worst, main.world.region.road_distance(p.x, p.z))
				failures += 1
				if failures < 6:
					print("ECHEC ", p, " ", main.world.region.road_distance(p.x, p.z), " ", t.mode)
	print("ok  %d relevés, %d dans les rues de Grandval, %d hors route (%.1f m au pire)" % [seen, town, failures, worst])
	print("--- %d échec(s) ---" % failures)
	OS.kill(OS.get_process_id())
