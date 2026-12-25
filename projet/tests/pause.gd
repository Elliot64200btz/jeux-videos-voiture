extends Node
## Mettre le jeu en pause puis reprendre ne doit rien changer : la voiture reste posée sur ses roues.

var main: Node
var bad := 0


func wait(seconds: float) -> void:
	for i in int(seconds * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func check(what: String, good: bool, detail := "") -> void:
	print("  %s %s%s" % ["OK   " if good else "ECHEC", what, "" if detail == "" else "  (" + detail + ")"])
	if not good:
		bad += 1


## Ouvre, attend quelques images, ferme, puis regarde si la voiture a sursauté.
func bounce(what: String, begin: Callable, finish: Callable, images := 24) -> void:
	var car: GameCar = main.car
	var before := car.global_position.y
	begin.call()
	for i in images:
		await get_tree().process_frame
	var stopped := get_tree().paused
	finish.call()
	var up := 0.0
	var fast := 0.0
	for i in Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		up = maxf(up, car.global_position.y - before)
		fast = maxf(fast, car.linear_velocity.y)
	check(what, up < 0.04 and fast < 0.45, "%.1f cm, %.2f m/s%s" % [up * 100.0, fast, "" if stopped else ", pas de pause"])


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	State.save_path = "user://essai_pause.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	if main.process_mode == Node.PROCESS_MODE_INHERIT:
		main.process_mode = Node.PROCESS_MODE_PAUSABLE      # comme dans le vrai jeu, où rien n'est au-dessus de lui
	add_child(main)
	await wait(0.2)
	main._on_new_game("citadine", Humanoid.known("Kévin"))
	await wait(2.5)
	print("--- à pied, voiture garée")
	await bounce("sans rien faire", func() -> void: pass, func() -> void: pass)
	await bounce("pause simple", func() -> void: get_tree().paused = true, func() -> void: get_tree().paused = false)
	await bounce("menu Échap", main._open_pause, func() -> void: main.modal.close())
	await bounce("carte", main._open_map, func() -> void: main.modal.close())
	print("--- au volant, à l'arrêt")
	main._set_driving(true)
	await wait(1.5)
	await bounce("sans rien faire", func() -> void: pass, func() -> void: pass)
	await bounce("menu Échap", main._open_pause, func() -> void: main.modal.close())
	await bounce("longue pause", main._open_pause, func() -> void: main.modal.close(), 200)
	await bounce("carte", main._open_map, func() -> void: main.modal.close())
	print("--- %d échec(s) ---" % bad)
	get_tree().quit(1 if bad > 0 else 0)
