extends Node3D
## Essai du feu et de l'usure du moteur : ce qui met le feu, ce qui l'arrête, ce qu'il laisse, ce que voient les autres.
## godot --headless --fixed-fps 60 --path . res://tests/feu.tscn [-- vite]        vite : les règles seules, sans le monde

const STEP := 0.1

var failures := 0
var now := 0.0
var said := {}                           # alerte -> moment où elle est arrivée
var fires: Array = []


func check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		failures += 1
	print("%s  %s  %s" % ["OK  " if ok else "ECHEC", label, detail])


func check_one(label: String, ok: bool) -> bool:
	check(label, ok)
	return ok


func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func _ready() -> void:
	seed(20)
	State.save_path = "user://essai_feu.json"
	_normal_driving()
	_overheating()
	_tuning()
	_crashes()
	_whole_fire()
	_extinguisher()
	_wreck_kept()
	_friends()
	if not "vite" in OS.get_cmdline_user_args():
		await _in_game()
	print("--- %d échec(s) ---" % failures)
	get_tree().quit(1 if failures > 0 else 0)


## Une voiture conduite par le joueur, posée là : les mêmes calculs que sur la route, sans attendre.
func _car(id: String, slots: Dictionary, look: Dictionary) -> GameCar:
	var c := GameCar.new()
	c.configure(id, slots, look, [])
	c.is_player = true
	c.use_fuel = true
	add_child(c)
	c.set_physics_process(false)
	c.freeze = true
	c.fuel = 30.0
	c.engine_running = true
	now = 0.0
	said.clear()
	fires.clear()
	c.wear.warned.connect(func(what: String, _text: String) -> void: said[what] = said.get(what, now))
	c.blaze.started.connect(func(why: String) -> void: fires.append(why))
	return c


func _healthy(id: String, cond := 0.85) -> GameCar:
	var entry := State.used_car(id, cond)
	entry["slots"] = State.stock_slots(id, cond, 0.0)
	return _car(id, entry["slots"], State.entry_look(entry))


## Ville et route : accélérations franches, vitesse stable, freinages, arrêts. hard : pied au plancher sans relâche.
func _drive(c: GameCar, seconds: float, hard := false) -> void:
	var t := 0.0
	while t < seconds and not c.blaze.alight:
		t += STEP
		now += STEP
		var k := fmod(t, 40.0)
		if hard:
			c.throttle_amount = 1.0
			c.motor_rpm = c.max_rpm * 0.90
			c.speed = 30.0
		elif k < 8.0:
			c.throttle_amount = 1.0
			c.motor_rpm = c.max_rpm * lerpf(0.30, 0.85, k / 8.0)
			c.speed = 2.8 * k
		else:
			c.throttle_amount = 0.35 if k < 30.0 else 0.0
			c.motor_rpm = c.max_rpm * (0.48 if k < 30.0 else 0.16)
			c.speed = 22.0 if k < 30.0 else maxf(0.0, 22.0 - (k - 30.0) * 5.0)
		c.fuel = 30.0
		c._update_temperature(STEP)
		c.wear.step(c, STEP)


func _normal_driving() -> void:
	var rides: Array = []
	for id: String in ["citadine", "berline", "coupe"]:
		rides.append(["épave %s" % id, id, State.wreck_slots(id), State.wreck_look(id)])
	for id: String in Data.CARS:
		var entry := State.used_car(id, 0.5)
		rides.append(["occasion %s" % id, id, entry["slots"], State.entry_look(entry)])
	for ride: Array in rides:
		var slots: Dictionary = ride[2]
		if slots.get("engine") == null:
			continue
		var c := _car(ride[1], slots, ride[3])
		var engine := c.cond("engine")
		_drive(c, 600.0)
		check("10 min de conduite normale, %s" % ride[0], not c.blaze.alight and not said.has("brule") and engine - c.cond("engine") < 0.03,
			"%.0f °C, moteur %.2f -> %.3f, alertes %s" % [c.temperature, engine, c.cond("engine"), said.keys()])
		c.queue_free()


func _overheating() -> void:
	var c := _healthy("berline")
	c.slots["radiator"] = null
	_drive(c, 900.0, true)
	check("surchauffe : le feu finit par prendre", c.blaze.alight and fires.size() == 1, "au bout de %.0f s, « %s »" % [now, c.blaze.why])
	check("surchauffe : trois alertes avant, dans l'ordre", said.has("chaud") and said.has("brule") and said.has("noir")
		and said["chaud"] < said["brule"] and said["brule"] + 12.0 < said["noir"] and said["noir"] + 12.0 < now, "%s, feu à %.0f s" % [said, now])
	c.queue_free()
	c = _healthy("berline")
	c.slots["radiator"] = null
	while c.wear.smoulder < 0.66 and now < 900.0:
		_drive(c, 1.0, true)
	c.engine_running = false
	for i in 600:
		c.wear.step(c, STEP)
	check("contact coupé à la fumée noire : pas de feu", not c.blaze.alight and c.wear.smoulder < 0.01)
	c.blaze.ignite(c, "essai")
	for i in 400:
		c.blaze.step(c, STEP)
	check("feu naissant, contact coupé : il s'étouffe", not c.blaze.alight and float(c.look.get("burnt", 0.0)) < 0.3)
	c.queue_free()


func _tuning() -> void:
	var c := _healthy("berline", 0.9)
	check("réglage d'usine : ni gain ni risque", absf(EngineWear.power(c.look, false) - 1.0) < 0.001 and EngineWear.forecast(c.info, c.slots, c.look)["risk"] < 0.02)
	var stock := c.max_torque
	c.look["tune"] = {"mix": 4.0, "spark": 3.0}
	c.retune()
	var f := EngineWear.forecast(c.info, c.slots, c.look)
	check("bon réglage : quelques pour cent de mieux", c.max_torque > stock * 1.03 and c.max_torque < stock * 1.08 and f["risk"] < 0.06, "%+.1f %%, risque %.2f" % [f["power"], f["risk"]])
	_drive(c, 600.0)
	check("bon réglage : rien à craindre", not c.blaze.alight and said.is_empty(), str(said))
	c.queue_free()
	c = _healthy("berline", 0.7)
	c.look["tune"] = {"mix": -9.0, "spark": 9.0}
	c.retune()
	f = EngineWear.forecast(c.info, c.slots, c.look)
	check("mauvais réglage : Marcel prévient à l'atelier", f["risk"] > 0.55 and EngineWear.opinion(c.info, c.slots, c.look).begins_with("Arrête tout"), "%s" % f)
	var engine := c.cond("engine")
	_drive(c, 1200.0)
	check("mauvais réglage, conduite calme : il cliquette et s'use vite", said.has("cliquetis") and engine - c.cond("engine") > 0.1, "moteur %.2f -> %.2f en 20 min" % [engine, c.cond("engine")])
	now = 0.0
	said.clear()
	c.wear.rest()
	c.temperature = 80.0
	_drive(c, 900.0, true)
	check("mauvais réglage, pied au plancher : le feu, après les alertes", c.blaze.alight and said.has("brule") and said.has("noir") and said["noir"] + 12.0 < now and now > 45.0,
		"%s, feu à %.0f s" % [said, now])
	c.queue_free()
	c = _healthy("berline", 0.35)
	c.slots["turbo"] = State.make_part("turbo", "std", 0.8)
	c.look["tune"] = {"boost": 0.6}
	c.retune()
	_drive(c, 1200.0, true)
	check("turbo poussé sur un moteur fatigué : ça finit mal, mais on a été prévenu", c.blaze.alight and said.has("brule") and said.has("noir"), "%s, feu à %.0f s" % [said, now])
	c.queue_free()
	c = _healthy("berline", 0.9)
	c.look["tune"] = {"limit": -500.0}
	c.retune()
	check("limiteur : le régime maximal suit le réglage", is_equal_approx(c.max_rpm, float(c.info["max_rpm"]) - 500.0), "%.0f tr/min" % c.max_rpm)
	c.look["tune"] = {"mix": "n'importe quoi", "boost": 99.0}
	check("réglage illisible ou démesuré : ramené dans les bornes", EngineWear.tune(c.look, "boost") <= 0.6 and EngineWear.tune(c.look, "mix") == 0.0)
	c.queue_free()


## Part des chocs qui mettent le feu.
func _share(c: GameCar, kind: String, strength: float) -> float:
	var lit := [0]
	for i in 800:
		var w := EngineWear.new()
		w.caught.connect(func(_why: String) -> void: lit[0] += 1)
		w.hit(c, kind, strength)
	return lit[0] / 800.0


func _crashes() -> void:
	var c := _healthy("berline", 0.5)
	c.look["rust"] = 0.4
	var fast := _share(c, "front", 33.3)
	check("choc à 120 km/h : le feu une fois sur trois environ", fast > 0.24 and fast < 0.42, "%.0f %%" % (fast * 100.0))
	var town := _share(c, "front", 14.0)
	check("choc à 50 km/h : presque jamais", town < 0.03, "%.1f %%" % (town * 100.0))
	check("accrochage à 40 km/h : jamais", _share(c, "front", 11.0) == 0.0 and _share(c, "left", 11.0) == 0.0)
	var roll := _share(c, "roof", 9.0)
	check("tonneau : un risque à chaque tour", roll > 0.01 and roll < 0.12, "%.1f %%" % (roll * 100.0))
	c.fuel = 0.0
	check("réservoir vide : bien moins de risques", _share(c, "front", 33.3) < fast * 0.45)
	c.fuel = 30.0
	c.queue_free()
	c = _healthy("citadine", 0.5)
	c.is_player = false
	for i in 10:
		c.hit_at(Vector3(0.2, 0.5, -float(c.info["half_length"])), Vector3(0, 0, 1), 36.0)
	check("circulation : jamais d'incendie", not c.blaze.alight)
	c.burns = true
	for i in 30:
		if not c.blaze.alight:
			c.hit_at(Vector3(0.2, 0.5, -float(c.info["half_length"])), Vector3(0, 0, 1), 36.0)
	check("rival de survie ou d'arène : un choc terrible peut l'enflammer", c.blaze.alight)
	c.queue_free()


func _whole_fire() -> void:
	var c := _healthy("berline")
	var over := []
	c.blaze.ended.connect(func(lost: bool) -> void: over.append(lost))
	c.wear.leak = 0.6
	c.blaze.ignite(c, "essai")
	var full := 0.0
	while over.is_empty() and now < 300.0:
		now += STEP
		c.blaze.step(c, STEP)
		if full == 0.0 and c.blaze.level >= 1.0:
			full = now
	check("le feu met 60 à 90 s à tout prendre, puis s'éteint", full > 60.0 and full < 90.0 and over == [true], "embrasement à %.0f s, éteint à %.0f s" % [full, now])
	check("il reste une carcasse, pas rien", is_instance_valid(c) and c.model.burnt("body") > 0.95 and c.slots["battery"] == null
		and c.slots["engine"] != null and c.cond("engine") < 0.05 and (c.look["burst"] as Array).size() == 4)
	var answer := c.start_engine()
	check("la carcasse ne démarre pas, et on sait quoi faire", not c.engine_running and answer.contains("Marcel"), answer)
	c.queue_free()


## Secondes de poudre pour éteindre un feu de ce niveau ; -1 si l'extincteur se vide avant.
func _powder(level: float, charge: float) -> float:
	var c := _healthy("berline")
	c.wear.leak = 0.6
	c.blaze.ignite(c, "essai", level)
	var t := 0.0
	while c.blaze.alight and t < charge * FireCare.EMPTYING:
		t += STEP
		c.blaze.step(c, STEP)
		c.blaze.douse(c, FireCare.POWER * STEP)
	var out := t if not c.blaze.alight else -1.0
	c.queue_free()
	return out


func _extinguisher() -> void:
	var small := _powder(0.35, 0.5)
	check("extincteur : premières flammes éteintes en quelques secondes", small > 0.5 and small < 6.0, "%.1f s" % small)
	var front := _powder(0.65, 1.0)
	check("extincteur plein : l'avant en feu, de justesse", front > small and front < FireCare.EMPTYING, "%.1f s" % front)
	check("embrasement : l'extincteur ne suffit plus", _powder(0.95, 1.0) < 0.0)


func _wreck_kept() -> void:
	State.new_game("citadine", {"skin": 2, "hair": 3, "hair_style": 1, "top": 1, "bottom": 2})
	Blaze.char_out(State.slots, State.look())
	var look := State.look()
	Blaze.char_out(State.slots, look)
	look["tune"] = {"mix": 3.0}
	look["extinguisher"] = 0.4
	State.set_look(look)
	State.money = 0
	State.save_game()
	State.set_look({"burnt": 0.0, "tune": {}, "extinguisher": 0.0})
	State.slots["engine"] = null
	check("sauvegarde relue", State.load_game())
	check("la carcasse est bien celle qu'on a laissée", State.burnt == 1.0 and State.slots["engine"] != null and float(State.slots["engine"]["burnt"]) == 1.0
		and State.slots["battery"] == null and EngineWear.tune(State.look(), "mix") == 3.0 and is_equal_approx(State.extinguisher, 0.4))
	look = State.look()
	var helped := Blaze.rebuild(State.slots, look, true)
	var c := _car("citadine", State.slots, look)
	c.engine_running = false
	var answer := c.start_engine()
	check("sans un sou, Marcel la remet en état de rouler", helped and c.model.burnt("body") < 0.05 and not answer.contains("brûl") and c.cond("engine") > 0.3
		and c.cond("tires") > 0.3 and c.has_part("battery"), answer)
	c.queue_free()
	# une sauvegarde d'avant le feu
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(State.save_path))
	for key: String in ["burnt", "tune", "extinguisher"]:
		(data["car"] as Dictionary).erase(key)
	var f := FileAccess.open(State.save_path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	check("une ancienne sauvegarde se charge, sans brûlure ni réglage", State.load_game() and State.burnt == 0.0 and State.tune.is_empty() and State.extinguisher == 0.0)


func _friends() -> void:
	var c := _healthy("berline")
	c.blaze.ignite(c, "essai", 0.8)
	var bytes := CarState.write(c, 1.0, true, false)
	var s := CarState.read(bytes)
	check("amis : le feu voyage avec la voiture", bytes.size() == CarState.SIZE and s != null and absf(s.fire - 0.8) < 0.01)
	var twin := _healthy("berline")
	twin.blaze.mirror(twin, s.fire)
	var seen := twin.blaze.picture(twin)
	check("amis : ils voient les flammes", twin.blaze.alight and absf(seen.level - 0.8) < 0.01 and seen.visible)
	twin.blaze.mirror(twin, 0.0)
	check("amis : ils les voient s'éteindre", not twin.blaze.alight and seen.level == 0.0)
	Blaze.char_out(c.slots, c.look)
	var parts := NetTidy.slots("berline", JSON.parse_string(JSON.stringify(c.slots)))
	check("amis : la carcasse leur arrive entière", float(parts["engine"].get("burnt", 0.0)) == 1.0 and parts["battery"] == null
		and NetTidy.look("berline", {"burnt": 1.0})["burnt"] == 1.0)
	check("réseau : une brûlure impossible est ramenée dans les bornes", NetTidy.look("berline", {"burnt": 50.0})["burnt"] <= 1.0 and NetTidy.look("berline", {"burnt": "x"})["burnt"] == 0.0)
	# ce que coûte un feu à chaque image, hors dessin
	var began := Time.get_ticks_usec()
	for i in 500:
		seen.level = 0.9
		seen._process(0.016)
	var cost := (Time.get_ticks_usec() - began) / 500.0
	check("le feu coûte peu de calcul", cost < 400.0, "%.0f µs par image" % cost)
	c.queue_free()
	twin.queue_free()


func _in_game() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(1.0)
	main._on_new_game("citadine", {"skin": 2, "hair": 3, "hair_style": 1, "top": 1, "bottom": 2})
	await wait(2.0)
	var car: GameCar = main.car
	main._set_driving(true)
	await wait(1.5)
	car.wear.leak = 0.6
	car.wear.caught.emit("essai")
	await wait(0.2)
	check("en jeu : témoin « AU FEU ! » et image du feu", "AU FEU !" in main.care.warnings() and car.blaze.picture(car).visible)
	car.blaze.level = 0.45
	await wait(15.0)
	check("en jeu : la fumée fait sortir le conducteur", not main.driving and main.care._smoked == 0.0)
	car.look["extinguisher"] = 1.0
	car.blaze.level = 0.45
	main.avatar.global_position = car.global_transform * Vector3(0, 0.1, -float(car.info["half_length"]) - 1.5)
	await wait(0.3)
	check("en jeu : on propose l'extincteur", str(main._find_interaction()[0]).contains("extincteur"), str(main._find_interaction()[0]))
	Input.action_press("interact")
	await wait(0.6)
	check("en jeu : la poudre sort", main.care.spraying and main.care._jet.emitting)
	await wait(5.0)
	Input.action_release("interact")
	await wait(0.3)
	check("en jeu : le feu est éteint, l'extincteur entamé", not car.blaze.alight and main.care.charge() < 0.95 and not main.care._jet.emitting, "reste %.0f %%" % (main.care.charge() * 100.0))
	car.blaze.ignite(car, "essai", 0.99)
	car.blaze._left = 0.02
	await wait(4.0)
	car.blaze.level = 0.24
	await wait(12.0)
	check("en jeu : la carcasse est au garage, toujours là", main.car == car and is_instance_valid(car) and car.global_position.distance_to(Vector3(-80, 0.1, 40)) < 4.0
		and car.model.burnt("body") > 0.95, "%s" % car.global_position)
	State.money = 100
	main._save()
	check("en jeu : la carcasse est enregistrée", FileAccess.get_file_as_string(State.save_path).contains("\"burnt\": 1"))
	main._open_workshop()
	await wait(1.0)
	var w := main.modal as Workshop
	w._go("Entretien")
	w._serve("burnt")
	await wait(0.3)
	check("à l'atelier : caisse refaite, même avec 100 €", car.model.burnt("body") < 0.05 and State.money == 0 and car.cond("engine") > 0.3 and car.cond("tires") > 0.3,
		"%d €, moteur %.2f" % [State.money, car.cond("engine")])
	w._go("Réglages moteur")
	await wait(0.3)
	var knobs := w.find_children("*", "HSlider", true, false).filter(func(s: Node) -> bool: return str(s.get_meta("reglage", "")) == "mix")
	if check_one("à l'atelier : l'onglet des réglages s'ouvre", knobs.size() == 1):
		(knobs[0] as HSlider).value = 4.0
		check("à l'atelier : un réglage change bien le moteur", EngineWear.tune(car.look, "mix") == 4.0)
