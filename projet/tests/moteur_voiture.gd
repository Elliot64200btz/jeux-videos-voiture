extends Node3D
## Le moteur construit, de l'établi à la route : échange, puissance, turbo, usure, casse, partie enregistrée, amis.
## godot --headless --fixed-fps 60 --path . res://tests/moteur_voiture.tscn [-- vite]      vite : les règles seules, sans le monde
const Fit := preload("res://scripts/motor/motor_fit.gd")
const Build := preload("res://scripts/motor/motor_build.gd")
const Specs := preload("res://scripts/motor/motor_specs.gd")
const Yard := preload("res://scripts/motor/motor_yard.gd")
const Online := preload("res://scripts/net/online.gd")

var bad := 0


func check(name_: String, ok: bool, note := "") -> void:
	print("%s  %s%s" % ["OK   " if ok else "ÉCHEC", name_, "  (%s)" % note if note != "" else ""])
	bad += int(not ok)


func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func _ready() -> void:
	seed(4)
	State.save_path = "user://essai_moteur.json"
	State.motor = {}
	_rules()
	_records()
	if not "vite" in OS.get_cmdline_user_args():
		await _race()
		await _in_game()
	print("%d échec(s)" % bad)
	get_tree().quit(mini(bad, 1))


func _rules() -> void:
	for id: String in Specs.OF_CAR:
		var slots := State.stock_slots(id, 0.95)
		var before := float(Data.CARS[id]["power"])
		Fit.put_in(slots, {}, Fit.take_out(id, slots, {}))
		var now: float = Fit.sheet(slots)["ch"]
		if absf(now / before - 1.0) > 0.08:
			check("%s : même puissance après démontage" % id, false, "%d puis %d ch" % [before, now])
	check("les 14 voitures gardent leur puissance quand leur moteur passe par l'établi", true)
	var slots := State.wreck_slots("citadine")
	var b := Fit.take_out("citadine", slots, {})
	check("sorti : plus de moteur, de bougies ni d'échappement dans la voiture", slots["engine"] == null and slots["spark_plugs"] == null and slots["exhaust"] == null and slots["battery"] != null)
	check("usé comme il l'était", absf(float(b["parts"]["pistons"]["cond"]) - 0.55) < 0.12, "%.2f" % b["parts"]["pistons"]["cond"])
	check("trop long : refusé", Fit.why_not("citadine", Build.fresh("2jz")).begins_with("Trop long"), Fit.why_not("citadine", Build.fresh("2jz")))
	check("incomplet : refusé", Fit.why_not("citadine", Build.bare("sr20det")) != "")
	Fit.put_in(slots, {}, Build.fresh("sr20det"))
	var strong: float = Fit.sheet(slots)["ch"]
	check("un SR20DET dans la citadine", absf(strong / float(Specs.spec("sr20det")["ch"][0]) - 1.0) < 0.06, "%d ch" % strong)
	slots["spark_plugs"]["cond"] = 0.05
	slots["engine"]["cond"] = float(slots["engine"]["cond"]) - 0.4
	var tired: float = Fit.sheet(slots)["ch"]
	check("bougies mortes et choc : il perd de la force", tired < strong * 0.97, "%d ch" % tired)
	check("le choc a usé ses pièces", float(Fit.built(slots)["parts"]["pistons"]["cond"]) < 0.65)
	var seen := Fit.sheet(slots)
	check("rien n'a changé : rien n'est recalculé", is_same(Fit.sheet(slots), seen))
	var entry := State.used_car("citadine", 0.8)
	var plain := State.car_value(entry)
	entry["slots"]["engine"] = slots["engine"]
	check("une voiture avec un moteur construit vaut plus cher", State.car_value(entry) > plain + 100.0, "%d puis %d €" % [plain, State.car_value(entry)])
	# acheter un moteur neuf de série, le démonter et le revendre ne doit rien rapporter
	for id: String in Specs.OF_CAR:
		var s := State.stock_slots(id, 1.0)
		var out := Fit.take_out(id, s, {})
		var parts := 0
		for p: String in out["parts"]:
			var d: Dictionary = out["parts"][p].duplicate()
			d.merge({"id": p, "code": out["code"], "plain": true})
			parts += Yard.shelf_value(d)
		if maxi(Yard.worth(out), parts) > int(Data.PARTS["engine"]["price"]):
			check("%s : pas de combine à la revente" % id, false, "%d €" % maxi(Yard.worth(out), parts))
	check("aucune combine à la revente des moteurs d'origine", true)
	var sent: Dictionary = Online._plain(slots)
	check("en ligne, la fiche du moteur reste chez soi", not sent["engine"].has("build") and slots["engine"].has("build") and var_to_bytes(sent).size() < 6000, "%d octets" % var_to_bytes(sent).size())


func _records() -> void:
	Yard.book()["best"] = {"tous": {"ch": 210.0, "nm": 250.0, "rpm": 6000.0, "code": "sr20det", "air": ""}}
	check("record d'un ami retenu", Yard.hear("Karim", {"tous": {"ch": 305.0, "code": "rb26"}}) == 305.0)
	check("le même record ne s'annonce pas deux fois", Yard.hear("Karim", {"tous": {"ch": 305.0, "code": "rb26"}}) == 0.0)
	check("message farfelu ignoré", Yard.hear("Pirate", {"tous": {"ch": "beaucoup", "code": "rien"}, "x": 3}) == 0.0 and not Yard.book()["friends"].has("Pirate"))
	var rows := Yard.ranking("tous")
	check("classement : l'ami devant, toi ensuite", rows.size() == 2 and rows[0][0] == "Karim" and rows[1][0] == "")
	State.motor = {}


## Deux fois la même voiture : moteur simple, puis un SR20DET. De 0 à 100 sur une piste.
func _race() -> void:
	var ground := StaticBody3D.new()
	ground.add_to_group("Road")
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(6000, 2, 200)
	cs.shape = shape
	cs.position.y = -401.0
	ground.add_child(cs)
	add_child(ground)
	var times := []
	for code: String in ["", "sr20det"]:
		var slots := State.stock_slots("citadine", 1.0)
		var look := State.wreck_look("citadine")
		look["alignment"] = 0.0
		if code != "":
			Fit.put_in(slots, look, Build.fresh(code))
		var car := GameCar.new()
		car.configure("citadine", slots, look)
		car.is_player = true
		add_child(car)
		car.damage_enabled = false
		car.set_process(false)
		car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-2900, -399.9, 0)))
		await wait(1.0)
		check("%s : il démarre" % ("moteur simple" if code == "" else code), car.start_engine() == "", car.start_engine())
		car.engine_running = true
		car.throttle_input = 1.0
		var t := 0.0
		while t < 25.0 and car.linear_velocity.length() * 3.6 < 100.0:
			await get_tree().physics_frame
			t += 1.0 / 120.0
		times.append(t)
		if code != "":
			check("le turbo s'est lancé", car._spool > 0.8, "%.2f" % car._spool)
			check("limiteur et ralenti du moteur construit", is_equal_approx(car.max_rpm, float(Specs.spec(code)["red"])))
		car.queue_free()
		await wait(0.1)
	check("0 à 100 km/h : bien plus vite", times[1] < times[0] * 0.75, "%.1f s, puis %.1f s" % times)


func _in_game() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(1.0)
	main._on_new_game("citadine", {"skin": 2, "hair": 3, "hair_style": 1, "top": 1, "bottom": 2})
	await wait(2.0)
	var car: GameCar = main.car
	State.money = 20000
	car.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(-80, 0.12, 40)))
	main.avatar.global_position = main.stand.global_position + Vector3(1.6, 0.1, 0)
	await wait(0.5)
	check("en jeu : on propose l'établi", str(main._find_interaction()[0]).contains("moteur"), str(main._find_interaction()[0]))
	main._open_bench()
	await wait(0.6)
	var bench: Node = main.modal
	check("en jeu : l'établi s'ouvre, la voiture est là", bench != null and bench.get("car") == car)
	bench.go("Moteurs")
	await wait(0.2)
	bench.page._show_car()
	await wait(0.2)
	bench.page._fit_in(-1)
	await wait(0.3)
	check("en jeu : moteur sorti, posé sur le banc", car.slots["engine"] == null and Yard.current()["code"] == "e7f" and Yard.own().size() == 2)
	check("en jeu : sans moteur, elle ne démarre pas", car.start_engine() != "")
	Yard.add_engine(Build.fresh("sr20det"))
	bench.page._show_mine(2)
	bench.page._fit_in(2)
	await wait(0.3)
	check("en jeu : SR20DET monté", State.slots["engine"]["build"]["code"] == "sr20det" and Yard.own().size() == 2 and car.engine_factor() > 2.5, "×%.1f" % car.engine_factor())
	bench.close()
	await wait(0.4)
	car.slots["battery"]["cond"] = 1.0
	main._set_driving(true)
	await wait(1.0)
	check("en jeu : il démarre", car.engine_running or car.start_engine() == "")
	await wait(1.5)
	var t := 0.0
	while car.audio._own.is_empty() and t < 8.0:
		await wait(0.2)
		t += 0.2
		OS.delay_msec(20)
	check("en jeu : on entend sa vraie voix", not car.audio._own.is_empty() and car.audio._on[0][1].stream == car.audio._own["steps"][0][1])
	main._save()
	var kept: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(State.save_path))
	State.load_game()
	check("partie rechargée : même moteur, même puissance", State.slots["engine"]["build"]["code"] == "sr20det" and absf(Fit.sheet(State.slots)["ch"] - Fit.sheet(car.slots)["ch"]) < 1.0 and kept.has("motor"),
		"%d et %d ch" % [Fit.sheet(State.slots)["ch"], Fit.sheet(car.slots)["ch"]])
	# trop de turbo dans un moteur d'origine : il prévient, puis il casse
	var b := Fit.built(car.slots)
	b["parts"]["turbo"] = Build.new_part(b, "turbo", "t54")
	b["parts"]["decharge"] = Build.new_part(b, "decharge", "externe")
	b["parts"]["injecteurs"] = Build.new_part(b, "injecteurs", "x4")
	b["parts"]["pompe"] = Build.new_part(b, "pompe", "double")
	b["parts"]["calculateur"] = Build.new_part(b, "calculateur", "libre")
	car.slots["turbo"] = {"type": "turbo", "tier": "sport", "cond": 1.0, "opt": "t54"}
	b["map"] = Build.base_map(b)
	b["map"]["boost"] = (b["map"]["boost"] as Array).map(func(_x: Variant) -> float: return 1.7)
	car.retune()
	var said := {}
	car.wear.warned.connect(func(id: String, text: String) -> void: said[id] = text)
	var hard: float = (car.motor["strain"] as Array).max()
	car.throttle_amount = 1.0
	car.engine_running = true
	t = 0.0
	while car.engine_running and t < 60.0:
		car.motor_rpm = 6200.0
		car.wear._live(car, 0.2)
		t += 0.2
	check("en jeu : poussé trop fort, il prévient puis casse", said.has("force") and said.has("casse") and str(Fit.built(car.slots)["broken"]) != "", "effort %.2f, %.0f s, %s" % [hard, t, said.get("casse", "")])
	check("en jeu : cassé, il ne redémarre pas", car.start_engine().contains("cassé"))
	car.retune()
	check("en jeu : aucune force", car.max_torque < 2.0)
