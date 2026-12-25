extends Node
## Mesure du calcul (sans image) : trente secondes de conduite en ville, puis une course à quatre.
## Le même parcours pour comparer deux moteurs ou deux versions du jeu.

var main: Node


func steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	seed(4242)
	State.save_path = "user://vitesse.json"
	DirAccess.remove_absolute(State.save_path)
	var t0 := Time.get_ticks_msec()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await steps(10)
	main._on_new_game("citadine", {"gender": 0, "skin": 2, "hair": 3, "hair_style": 1, "top": 1, "bottom": 2})
	main.world.weather.running = false
	main.world.weather.set_hour(14.0)
	await steps(240)
	print("VITESSE chargement %.1f s" % ((Time.get_ticks_msec() - t0) * 0.001))
	main._set_driving(true)
	main.car.teleport(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-30.0, 0.3, 17.2)))
	await steps(120)
	var t := Time.get_ticks_usec()
	await steps(3600)
	print("VITESSE ville %.2f ms par pas (%d voitures)" % [(Time.get_ticks_usec() - t) / 3600.0 / 1000.0, main.traffic.cars.filter(func(c: TrafficCar) -> bool: return c.mode != "off").size()])
	main.events.launch("course")
	while main.race.state != "running":
		await get_tree().physics_frame
	t = Time.get_ticks_usec()
	await steps(3600)
	print("VITESSE course %.2f ms par pas (%d pilotes)" % [(Time.get_ticks_usec() - t) / 3600.0 / 1000.0, main.race.racers.size()])
	print("VITESSE mémoire %.0f Mo, version publiée : %s" % [OS.get_static_memory_usage() / 1048576.0, not OS.is_debug_build()])
	get_tree().quit()
