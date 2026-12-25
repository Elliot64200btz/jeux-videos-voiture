extends Node
## Reprend une vraie sauvegarde de la version 0.1.
func steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _ready() -> void:
	State.save_path = "user://save.json"
	print("ancienne sauvegarde : ", FileAccess.file_exists(State.save_path))
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await steps(20)
	main._on_resume()
	await steps(60)
	print("voiture ", main.car.car_id, "  argent ", State.money, "  courses ", State.races, "  points ", State.points, "  état ", main.playing)
	print("pièces ", main.car.slots.keys().size(), "  position ", main.car.global_position, "  peinture ", State.paint, " rouille ", State.rust)
	print("personnage ", State.character)
	main._set_driving(true)
	print("démarrage : ", main.car.start_engine())
	await steps(120)
	Input.action_press("throttle")
	await steps(360)
	Input.action_release("throttle")
	print("vitesse %.0f km/h" % (main.car.linear_velocity.length() * 3.6))
	State.save_game()
	State.load_game()
	print("relue ", State.car_id, "  FIN")
	get_tree().quit()
