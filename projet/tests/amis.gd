extends Node
## Deux copies du jeu jouent ensemble, en temps réel : se voir, rouler, se rentrer dedans, repeindre, marcher, partir.
## godot --headless --path . res://tests/amis.tscn -- hote|invite [port]      (voir outils/dev : amis.sh)

var main: Node
var failures := 0
var role := "hote"
var port := 24600
var heard := {}                          # messages d'essai reçus
var trace: FileAccess
var other: RemotePlayer
var kept := 100                          # part des positions que la liaison accepte d'envoyer, au plus bas (%)


func check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		failures += 1
	print("%s  %s  %s" % ["OK  " if ok else "ECHEC", label, detail])


func wait(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().physics_frame


func until(test: Callable, patience: float) -> bool:
	var end := Time.get_ticks_msec() + int(patience * 1000.0)
	while Time.get_ticks_msec() < end:
		if test.call():
			return true
		await get_tree().physics_frame
	return false


func say(what: String, data: Variant = true) -> void:
	main.online.link.send("essai", [what, data])


func hear(what: String, patience := 20.0) -> Variant:
	var ok: bool = await until(func() -> bool: return heard.has(what), patience)
	if not ok:
		check("message « %s » reçu" % what, false)
		return null
	return heard[what]


## Freine jusqu'à l'arrêt puis garde le frein à main, comme un joueur ; à relâcher ensuite.
func stop(mine: GameCar) -> void:
	Input.action_press("brake")
	await until(func() -> bool: return mine.speed < 1.5, 6.0)
	Input.action_release("brake")
	Input.action_press("handbrake")
	await wait(1.2)


func key(code: int, letter := "") -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code as Key
		e.physical_keycode = code as Key
		e.unicode = letter.unicode_at(0) if letter != "" else 0
		e.pressed = down
		Input.parse_input_event(e)
	Input.flush_buffered_events()
	await get_tree().process_frame


func _physics_process(_delta: float) -> void:
	for line: ENetPacketPeer in main.online.link._peers.values() if main != null and main.online != null else []:
		if line.get_state() == ENetPacketPeer.STATE_CONNECTED:
			kept = mini(kept, roundi(line.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE) / float(ENetPacketPeer.PACKET_THROTTLE_SCALE) * 100.0))
	if trace != null and main.online.active():
		var a: Vector3 = main.car.global_position
		var row := "%.1f;%.3f;%.3f;%.3f;%.4f" % [main.online.clock, a.x, a.y, a.z, main.car.global_rotation.y]
		if other != null and is_instance_valid(other) and other.here():
			var b := other.car.global_position
			row += ";%.3f;%.3f;%.3f;%.4f" % [b.x, b.y, b.z, other.car.global_rotation.y]
		trace.store_line(row)


func straight() -> Transform3D:
	var pts: PackedVector3Array = main.world.region.roads["nationale"].points
	var best := 0
	var score := INF
	var n := 0
	while pts[0].distance_to(pts[n]) < 260.0:
		n += 1
	for i in range(0, pts.size() - n):
		var whole := pts[i].distance_to(pts[i + n])
		var bend := 0.0
		for k in range(0, n, 4):
			bend = maxf(bend, (pts[i + k] - pts[i]).slide((pts[i + n] - pts[i]) / whole).length())
		if bend < score:
			score = bend
			best = i
	var dir := (pts[best + n] - pts[best]).normalized()
	print("ligne droite à ", pts[best].snappedf(1.0), " écart ", snappedf(score, 0.01))
	return Transform3D(Basis.looking_at(dir, Vector3.UP), pts[best] + Vector3.UP * 0.2)


func put(t: Transform3D) -> void:
	main.world.region.track(t.origin)
	main.car.teleport(t)
	for i in 30:
		await get_tree().physics_frame


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg in ["hote", "invite"]:
			role = arg
		elif arg.is_valid_int():
			port = arg.to_int()
	State.save_path = "user://test_save.json"
	DirAccess.remove_absolute(State.save_path)
	var t0 := Time.get_ticks_msec()
	main = load("res://main.tscn").instantiate()
	add_child(main)
	main._on_new_game("citadine" if role == "hote" else "coupe", {"gender": 0 if role == "hote" else 1, "skin": 2, "hair": 3, "hair_style": 1, "top": 1, "bottom": 2})
	State.home = 2                           # tous les deux habitent la même maison chacun chez soi
	main._settle_home()
	main.traffic.set_open(false)
	await wait(0.5)
	print("jeu prêt en %.1f s" % ((Time.get_ticks_msec() - t0) * 0.001))
	main.online.link.message.connect(func(_from: int, kind: String, data: Variant) -> void:
		if kind == "essai":
			heard[data[0]] = data[1])
	main.set_player_name("Lucas" if role == "hote" else "Nina")
	if role == "hote":
		main.online.state = "ouvre"
		main.online._on_probed(port)
		check("partie ouverte", main.online.hosting() and main.online.active())
	else:
		for k in 20:
			main.online.call_room({"address": "127.0.0.1:%d" % port, "key": ""})
			if await until(func() -> bool: return main.online.active(), 7.0):
				break
		check("partie rejointe", main.online.guest())
	check("l'ami est là", await until(func() -> bool:
		return main.online.players.size() == 1 and main.online.players.values()[0].here(), 60.0))
	if main.online.players.is_empty():
		over()
		return
	other = main.online.players.values()[0]
	trace = FileAccess.open("user://trace.csv", FileAccess.WRITE)
	await play()
	over()


func over() -> void:
	check("aucune position jetée quand le délai varie", kept == 100, "au pire %d %% envoyées" % kept)
	if trace != null:
		trace.close()
	print("--- %d échec(s) ---" % failures)
	OS.kill(OS.get_process_id())


func play() -> void:
	var mine: GameCar = main.car
	var theirs: GameCar = other.car
	check("son nom", other.title == ("Nina" if role == "hote" else "Lucas"), other.title)
	check("la même maison : le premier arrivé la garde, l'autre a la voisine", main.home() == (2 if role == "hote" else 0) and other.home == (0 if role == "hote" else 2), "%d et %d" % [main.home(), other.home])
	check("son nom est sur sa boîte aux lettres", main.world.homes._neighbours.size() == 1 and main.world.homes._neighbours[0].text == other.title)
	check("sa voiture", theirs.car_id == ("coupe" if role == "hote" else "citadine"), theirs.car_id)
	var model := State.wreck_slots(theirs.car_id)
	var gone := model.keys().filter(func(s: String) -> bool: return model[s] == null)
	check("ses pièces manquantes", gone.all(func(s: String) -> bool: return not theirs.has_part(s)) and not gone.is_empty(), str(gone))
	check("sa rouille", float(theirs.look["rust"]) > 0.3 and float(theirs.look["growth"]) > 0.1, "%s %s" % [theirs.look["rust"], theirs.look["growth"]])
	await wait(1.5)
	check("à pied, on le voit", other.body != null and other.body.visible and other.body.global_position.distance_to(theirs.global_position) < 4.0)
	say("place", [mine.global_position, mine.impacts.size()])
	var place: Variant = await hear("place")
	if place != null:
		check("sa voiture est au bon endroit", theirs.global_position.distance_to(place[0]) < 0.12, "%.3f m" % theirs.global_position.distance_to(place[0]))
		check("ses bosses", theirs.impacts.size() == int(place[1]), "%d" % theirs.impacts.size())
	check("voitures côte à côte", mine.global_position.distance_to(theirs.global_position) > 2.4, "%.2f m" % mine.global_position.distance_to(theirs.global_position))
	check("voiture à l'arrêt", mine.linear_velocity.length() < 0.3, "%.2f m/s" % mine.linear_velocity.length())
	await wait(0.8)                          # chacun a fini de regarder l'autre avant que l'hôte ne reparte
	print("ping %d ms, horloge %.0f" % [main.online.link.ping_of(1 if role == "invite" else 2), main.online.clock])

	# Rouler : l'hôte fait une ligne droite en zigzag, l'invité regarde ; puis il percute la voiture de l'invité.
	var start := straight()
	if role == "hote":
		main._set_driving(true)
		await put(start)
		say("depart")
		await hear("pret")
		Input.action_press("throttle")
		await wait(3.0)
		Input.action_press("left")
		await wait(0.25)
		Input.action_release("left")
		await wait(0.2)
		Input.action_press("right")
		await wait(0.5)
		Input.action_release("right")
		await wait(0.2)
		Input.action_press("left")
		await wait(0.25)
		Input.action_release("left")
		await wait(1.0)
		Input.action_release("throttle")
		print("lancé à %.0f km/h, %.0f m parcourus" % [mine.speed * 3.6, mine.global_position.distance_to(start.origin)])
		main.chat.open()
		await wait(0.4)
		check("en écrivant, je roule sur mon élan", mine.speed > 6.0 and not mine.controlled, "%.0f km/h" % (mine.speed * 3.6))
		main.chat.close()
		check("puis je reprends le volant", mine.controlled)
		await stop(mine)
		say("roule", mine.global_position)
		await wait(1.2)
		Input.action_release("handbrake")
		# le choc
		await put(start)
		await hear("garee")
		check("voiture de l'ami devant moi", absf(theirs.global_position.distance_to(start.origin) - 45.0) < 1.5, "%.1f m" % theirs.global_position.distance_to(start.origin))
		var dents := mine.impacts.duplicate(true)
		var his := theirs.global_position
		Input.action_press("throttle")
		await until(func() -> bool: return mine.global_position.distance_to(theirs.global_position) < 4.6, 9.0)
		print("choc à %.0f km/h" % (mine.speed * 3.6))
		await wait(0.4)
		Input.action_release("throttle")
		await stop(mine)
		await wait(1.0)
		say("choc", [mine.global_position, mine.impacts.size()])
		check("ma voiture est abîmée", str(mine.impacts) != str(dents), "%d bosses, avant %d" % [mine.impacts.size(), dents.size()])
		check("la sienne a été poussée", theirs.global_position.distance_to(his) > 0.5, "%.1f m" % theirs.global_position.distance_to(his))
		var after: Variant = await hear("bilan")
		if after != null:
			check("sa voiture est au même endroit chez lui et chez moi", theirs.global_position.distance_to(after[0]) < 0.35, "%.2f m" % theirs.global_position.distance_to(after[0]))
			check("ses nouvelles bosses sont arrivées", theirs.impacts.size() == int(after[1]) and str(theirs.impacts.map(func(h): return snappedf(h[7], 0.01))) == str(after[2]), "%d" % theirs.impacts.size())
	else:
		await hear("depart")
		say("pret")
		await wait(3.0)
		check("je l'entends et je le vois rouler", theirs.speed > 4.0 and theirs.engine_running and theirs.motor_rpm > 1200.0, "%.0f km/h, %.0f tr/min" % [theirs.speed * 3.6, theirs.motor_rpm])
		check("il est au volant", other.aboard and other._driver.visible and not other.body.visible)
		check("ses roues tournent", theirs.wheel_array[2].spin > 8.0, "%.1f rad/s" % theirs.wheel_array[2].spin)
		check("il roule sur la route", theirs.wheel_array[0].is_colliding() and theirs.wheel_array[0].surface_type == "Road", str(theirs.wheel_array[0].surface_type))
		var end: Variant = await hear("roule")
		await wait(0.3)
		if end != null:
			check("il s'est arrêté au même endroit", theirs.global_position.distance_to(end) < 0.15, "%.2f m" % theirs.global_position.distance_to(end))
		var spot := start.translated_local(Vector3(0, 0, -45.0))
		var turned := Transform3D(spot.basis.rotated(Vector3.UP, 0.35), spot.origin)
		await put(turned)
		await wait(1.0)
		var dents := mine.impacts.size()
		var before := mine.global_position
		say("garee")
		var his: Variant = await hear("choc", 25.0)
		await wait(0.5)
		check("j'ai été percuté", mine.global_position.distance_to(before) > 0.5, "%.1f m" % mine.global_position.distance_to(before))
		check("ma voiture est abîmée", str(mine.impacts) != "[]" and mine.impacts.size() >= dents, "%d bosses, avant %d" % [mine.impacts.size(), dents])
		say("bilan", [mine.global_position, mine.impacts.size(), str(mine.impacts.map(func(h): return snappedf(h[7], 0.01)))])
		if his != null:
			check("sa voiture est au même endroit chez lui et chez moi", theirs.global_position.distance_to(his[0]) < 0.35, "%.2f m" % theirs.global_position.distance_to(his[0]))
			check("ses bosses sont arrivées", theirs.impacts.size() == int(his[1]), "%d" % theirs.impacts.size())

	# Peinture, pièce, menu, marche, heure
	if role == "hote":
		await hear("repeinte")
		await wait(0.8)
		check("je vois sa nouvelle peinture", (theirs.look["paint"] as Color).is_equal_approx(Color(0.1, 0.8, 0.3)) or (theirs.look["paint"] as Color).g > 0.75, str(theirs.look["paint"]))
		check("je vois sa pièce démontée", not theirs.has_part("trunk"))
		check("je lis qu'il est dans un menu", other.doing == "menu", other.doing)
		Input.action_release("handbrake")
		await hear("ecrit")
		await wait(0.2)
		check("je lis son message", main.chat._log.get_child_count() == 1 and main.chat._log.get_child(0).get_parsed_text() == "Nina  eh, voilà !", main.chat._log.get_child(0).get_parsed_text() if main.chat._log.get_child_count() > 0 else "rien")
		check("au-dessus d'elle aussi", other.note() == "« eh, voilà ! »", other.note())
		await hear("deluge")
		await wait(0.2)
		check("jamais plus de six messages d'un coup", main.chat._log.get_children().map(func(l: Node) -> String: return l.get_parsed_text()).has("Nina  tac 4") and not main.chat._log.get_children().map(func(l: Node) -> String: return l.get_parsed_text()).has("Nina  tac 5"), str(main.chat._log.get_child_count()))
		main.world.weather.set_hour(22.5)
		main.world.weather.choose("pluie")
		await hear("marche")
		await wait(0.3)
		var foot: Variant = heard["marche"]
		check("je le vois marcher", other.body.visible and other.body.global_position.distance_to(foot) < 0.5, "%.2f m" % other.body.global_position.distance_to(foot))
		await hear("heure")
		main.online.quit()
		await wait(0.5)
		check("je continue seul", not main.together() and main.online.players.is_empty() and main.cars.size() == 1)
		check("je suis toujours chez moi", main.home() == 2 and main.world.homes._neighbours.is_empty())
	else:
		mine.look["paint"] = Color(0.1, 0.8, 0.3)
		mine.slots["trunk"] = null
		mine.refresh_look()
		mine.refresh_parts()
		main._open_pause()
		check("le jeu continue pendant le menu", not get_tree().paused and main.modal != null)
		await wait(0.6)
		say("repeinte")
		await wait(1.6)
		main.modal.close()
		await wait(0.2)
		await key(KEY_ENTER)
		await wait(0.1)
		check("la ligne s'ouvre", main.chat.writing and not main.avatar.enabled)
		for letter in "eh, voilà !":
			await key(OS.find_keycode_from_string(letter.to_upper()) if letter.is_valid_identifier() and letter != "à" else KEY_0, letter)
		check("ce que je tape s'écrit", main.chat._line.text == "eh, voilà !", main.chat._line.text)
		await key(KEY_ENTER)
		await wait(0.1)
		check("envoyé, je reprends le jeu", not main.chat.writing and main.avatar.enabled and not main.driving and main.modal == null)
		say("ecrit")
		await wait(0.6)
		for i in 12:
			main.online.say("tac %d" % i)
		say("deluge")
		await wait(0.4)
		main.avatar.global_position = mine.global_position + Vector3(6, 0.4, 0)
		await wait(0.4)
		var from: Vector3 = main.avatar.global_position
		Input.action_press("move_forward")
		await wait(1.5)
		Input.action_release("move_forward")
		await wait(0.6)
		check("je marche", main.avatar.global_position.distance_to(from) > 1.5)
		say("marche", main.avatar.global_position)
		check("même heure que lui", await until(func() -> bool: return absf(main.world.weather.hour - 22.5) < 0.3, 8.0), "%.2f" % main.world.weather.hour)
		check("même temps que lui", main.world.weather.kind == "pluie", main.world.weather.kind)
		say("heure")
		check("il est parti, je continue seul", await until(func() -> bool: return not main.together() and main.online.players.is_empty(), 6.0), main.online.trouble)
		check("je retrouve ma maison", main.home() == 2 and main.world.homes._neighbours.is_empty())
