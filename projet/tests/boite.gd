extends "res://tests/boulots.gd"
## La boîte de vitesses : à l'aise avec un moteur normal, elle s'use puis casse derrière un moteur trop fort, et se change à l'atelier.

const Gearbox := preload("res://scripts/car/gearbox.gd")
const Fit := preload("res://scripts/motor/motor_fit.gd")


func _ready() -> void:
	await begin("user://test_boite.json")
	await usual()
	await too_strong()
	await panel()
	State.save_game()
	State.load_game()
	check("retenue après rechargement", Gearbox.level(State.look()) == 1 and Gearbox.cond(State.look()) == 1.0, State.box)
	print("--- %d échec(s) ---" % failures)
	OS.kill(OS.get_process_id())


## Aucune voiture en bon état, même préparée avec les pièces du commerce, n'abîme sa boîte d'origine sans gros turbo ajouté.
func usual() -> void:
	for id: String in Data.CARS:
		var e := State.used_car(id, 1.0)
		var car := GameCar.new()
		car.configure(id, e["slots"], State.entry_look(e), [])
		add_child(car)
		await wait(0.1)
		var share := Gearbox.given(car) / Gearbox.holds(car.info, 0)
		check("boîte à l'aise : %s" % id, share < 1.0 and Gearbox.strain(car, 1.0) == "", "%.2f" % share)
		car.queue_free()


func too_strong() -> void:
	main._set_driving(true)
	await wait(1.0)
	var car: GameCar = main.car
	car.look["box"] = {}
	car.current_gear = 3
	car.torque_output = float(car.info["torque"]) * 3.0
	var said: Array = []
	var seconds := 0.0
	while Gearbox.cond(car.look) > 0.0 and seconds < 300.0:
		var event := Gearbox.strain(car, 0.2)
		if event != "":
			said.append(event)
		seconds += 0.2
	check("trois avertissements, dans l'ordre", said == ["boite_force", "boite_craque", "boite_casse"], said)
	check("le temps de réagir : %d s" % seconds, seconds > 12.0 and seconds < 90.0)
	car.lose_gears()
	check("il reste deux rapports", car.gear_ratios.size() == 2 and car.current_gear == 2)
	car.retune()
	check("toujours deux après un réglage", car.gear_ratios.size() == 2)
	hold("throttle", true)
	await wait(5.0)
	release_all()
	check("elle roule encore, doucement", car.speed > 3.0 and car.current_gear <= 2, "%.1f m/s, rapport %d" % [car.speed, car.current_gear])
	car.wear.held = true
	car.look["box"] = {"lvl": 0, "cond": 0.06}
	car.current_gear = 2
	car.torque_output = float(car.info["torque"]) * 4.0
	for k in 200:
		Gearbox.strain(car, 0.2)
	check("en épreuve elle tient jusqu'à l'arrivée", Gearbox.cond(car.look) > 0.0, Gearbox.cond(car.look))
	car.wear.held = false
	car.look["box"] = {"lvl": 0, "cond": 0.0}


func panel() -> void:
	var tune := TunePanel.new()
	add_child(tune)
	tune.setup(main.car, Callable())
	State.money = 5000
	var cost := Gearbox.price(main.car.info, 1)
	tune._change_gearbox(1, cost)
	await wait(0.2)
	check("boîte renforcée montée et payée", Gearbox.level(main.car.look) == 1 and State.money == 5000 - cost and main.car.gear_ratios.size() > 3, State.money)
	check("elle passe plus vite", main.car.shift_time < 0.3)
	State.set_look(main.car.look)
	tune.queue_free()
