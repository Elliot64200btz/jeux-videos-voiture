extends "res://tests/amis.gd"
## Un ami propose une épreuve pendant que l'autre fait tout autre chose : atelier, magasin, carte, à pied, sur le toit…
## Variable LOT : fenetres, dehors ou refus.

const EVENTS := ["course", "montee", "arene", "drift", "survie"]


func play() -> void:
	State.money = 1000
	for slot in Data.car_slots(main.car.car_id):
		if not slot in ["turbo", "spoiler"]:
			main.car.slots[slot] = State.make_part(slot, "std", 0.9)
	main.car.refresh_parts()
	main.car.retune()
	match OS.get_environment("LOT"):
		"dehors":
			await accepted(["casse", "monte", "descend", "toit", "vite"])
		"refus":
			await refusals()
			await dismantled()
			await gathering()
		_:
			await accepted(["atelier", "magasin", "carte", "pause", "message"])


# --- Ce que fait l'invité quand l'invitation arrive ----------------------------------------------------------

func place(what: String) -> void:
	var car: GameCar = main.car
	match what:
		"atelier":
			main._open_workshop()
		"magasin":
			main._open_garage()
		"carte":
			main._open_map()
		"pause":
			main._open_pause()
		"message":
			main.chat.open()
		"casse":
			main.avatar.global_position = main.gerard.global_position + Vector3(1.5, 0.1, 0)
			main.world.region.track(main.avatar.global_position)
			await wait(0.5)
			main._open_junk_dealer()
		"monte":
			main.avatar.global_position = main._door_side() + Vector3(0, 0.1, 0)
		"descend":
			main._set_driving(true)
			await put(straight())
		"toit":
			main._set_driving(true)
			var t := straight()
			await put(Transform3D(t.basis * Basis(Vector3.BACK, PI), t.origin + Vector3.UP * 1.6))
			await wait(1.0)
			check("sur le toit", car.global_basis.y.y < -0.5, "%.2f" % car.global_basis.y.y)
		"vite":
			main._set_driving(true)
			await put(straight())
			car.linear_velocity = -car.global_basis.z * 32.0
			Input.action_press("throttle")
	await wait(0.4)


func accepted(list: Array) -> void:
	var contest: Contest = main.online.contest
	var race: Race = main.race
	for i in list.size():
		var what: String = list[i]
		var event: String = EVENTS[i]
		print("--- %s, %s" % [what, event])
		if role == "hote":
			await hear("etat%d" % i, 30.0)
			contest.propose(event, 0, true, true)
			check("invitation partie", contest.phase == "propose")
		else:
			await place(what)
			say("etat%d" % i)
			check("invitation reçue", await until(func() -> bool: return not contest.offers.is_empty(), 10.0))
			await wait(0.3)
			check("invitation affichée", contest._panel.visible, contest._what.text)
			if what == "message":
				await key(KEY_O, "o")
				check("la touche O écrit, elle n'accepte pas", contest.phase == "rien" and main.chat._line.text == "o", "%s « %s »" % [contest.phase, main.chat._line.text])
				main.chat.close()
				await wait(0.1)
			await key(KEY_O, "o")
			await wait(0.02)
			check("accepté par la touche", contest.phase in ["accepte", "epreuve"], contest.phase)
			if what in ["monte", "descend"]:
				await key(KEY_F, "f")
				check("la portière s'ouvre", main._boarding or main.events.active())
		check("l'épreuve se prépare", await until(func() -> bool: return race.state == "countdown", 20.0), "%s %s" % [contest.phase, race.state])
		await wait(1.6)
		Input.action_release("throttle")
		var mine: Race.Racer = race.player
		var slot: Transform3D = race._place(mine.k, race.racers.size())
		var car: GameCar = main.car
		check("plus de fenêtre, au volant, bonne caméra", main.modal == null and main.driving and main.camera.mode == "car" and main.hud.visible and not main.chat.writing, "%s %s %s" % [main.modal, main.driving, main.camera.mode])
		check("sur ma place, sur mes roues", car.global_position.distance_to(slot.origin) < 1.2 and car.global_basis.y.y > 0.9 and car.linear_velocity.length() < 0.8,
			"%.2f m, %.2f, %.2f m/s" % [car.global_position.distance_to(slot.origin), car.global_basis.y.y, car.linear_velocity.length()])
		check("caméra près de la voiture", main.camera.cam.global_position.distance_to(car.global_position) < 14.0, "%.1f m" % main.camera.cam.global_position.distance_to(car.global_position))
		check("personne à pied sur la route", not main.avatar.body.is_visible_in_tree())
		check("départ", await until(func() -> bool: return race.state == "running", 12.0))
		var from := car.global_position
		Input.action_press("throttle")
		await wait(1.6)
		Input.action_release("throttle")
		check("la voiture m'obéit", car.controlled and car.global_position.distance_to(from) > 1.5, "%.1f m" % car.global_position.distance_to(from))
		say("vu%d" % i)
		await hear("vu%d" % i)
		main.events.abandon()
		check("retour sur la carte", await until(func() -> bool: return race.state == "idle" and main.events.current == "" and not main.events.busy, 8.0))
		await wait(0.5)
		check("je peux repartir", main.driving and car.controlled and main.modal == null and car.collision_layer == 18 and contest.phase == "rien", "%s %s %d %s" % [main.driving, car.controlled, car.collision_layer, contest.phase])
		if role == "invite":
			main._set_driving(false)
			await wait(0.3)


# --- Il ne peut pas venir ----------------------------------------------------------------------------------------

func refusals() -> void:
	var contest: Contest = main.online.contest
	var car: GameCar = main.car
	var list := ["habille", "epreuve", "batterie", "argent", "occupe"]
	var words := ["est en train de se changer", "est déjà en pleine épreuve", "a une voiture qui ne démarre pas", "n'a pas de quoi miser", "ne vient pas"]
	for i in list.size():
		var what: String = list[i]
		if role == "hote":
			await hear("refus%d" % i, 30.0)
			contest.propose("course", 100 if what == "argent" else 0, true, true)
			main.open_contest("course")
			check("refus : %s" % what, await until(func() -> bool: return contest.phase == "refus", 8.0) and contest.answers.values() == [words[i]], "%s %s" % [contest.phase, contest.answers])
			contest.drop()
			if main.modal != null:
				main.modal.close()
			say("suite%d" % i)
			continue
		var battery: Variant = car.slots["battery"]
		match what:
			"habille":
				main._edit_person()
			"epreuve":
				main._set_driving(true)
				main.events.launch("drift")
				await until(func() -> bool: return main.race.state == "countdown", 10.0)
			"batterie":
				car.slots["battery"] = null
				car.refresh_parts()
			"argent":
				State.money = 60
		await wait(0.3)
		say("refus%d" % i)
		if what == "occupe":
			await until(func() -> bool: return not contest.offers.is_empty(), 10.0)
			await wait(0.2)
			await key(KEY_I, "i")
			check("décliné par la touche", contest.offers.is_empty() and contest.phase == "rien")
		await hear("suite%d" % i, 20.0)
		check("rien ne se lance chez moi", contest.phase == "rien" and contest.offers.is_empty() and contest.deal.is_empty() or contest.phase == "rien", contest.phase)
		match what:
			"habille":
				for child in main._modal_layer.get_children():
					if child is CharacterEditor:
						child._finish()
				check("éditeur refermé", not main._editing)
			"epreuve":
				main.events.abandon()
				await until(func() -> bool: return main.events.current == "" and not main.events.busy, 8.0)
			"batterie":
				car.slots["battery"] = battery
				car.refresh_parts()
			"argent":
				State.money = 1000
		await wait(0.3)


## Accepté, puis la batterie est démontée avant le départ : l'épreuve part sans lui.
func dismantled() -> void:
	var contest: Contest = main.online.contest
	var car: GameCar = main.car
	if role == "hote":
		await hear("batterie", 20.0)
		contest.propose("course", 0, true, true)
		check("je pars sans lui, avec les pilotes", await until(func() -> bool: return main.race.state == "running", 25.0) and contest.party == [1], str(contest.party))
		check("il est hors course", main.race.racers.filter(func(r: Race.Racer) -> bool: return r.who == 2).all(func(r: Race.Racer) -> bool: return r.out), main.race.board().replace("\n", " | "))
		main.events.abandon()
		await until(func() -> bool: return main.events.current == "" and not main.events.busy, 8.0)
		say("suite")
		return
	say("batterie")
	await until(func() -> bool: return not contest.offers.is_empty(), 10.0)
	contest.accept()
	var battery: Variant = car.slots["battery"]
	car.slots["battery"] = null
	await until(func() -> bool: return contest.phase != "accepte", 5.0)
	check("je reste sur la carte", contest.phase == "rien" and main.race.state == "idle", "%s %s" % [contest.phase, main.race.state])
	car.slots["battery"] = battery
	await hear("suite", 40.0)


# --- Rassemblement du soir ---------------------------------------------------------------------------------------

func gathering() -> void:
	var meet: Meet = main.meet
	if role == "hote":
		main.world.weather.set_hour(19.0)
		main.online.sky_now()
	check("il est 19 h pour tous", await until(func() -> bool: return absf(main.world.weather.hour - 19.0) < 0.3, 10.0), "%.1f" % main.world.weather.hour)
	main._set_driving(true)
	await put(Transform3D(Basis(Vector3.UP, PI), Vector3(346.0 if role == "hote" else 356.0, 0.75, 421.0)))
	check("tout est en place", await until(func() -> bool: return meet._stage != null and not meet._busy and meet._owners.size() == Meet.SPOTS.size(), 10.0))
	await wait(1.5)
	var seen: Array = meet._crew.map(func(c: Array) -> Array: return [c[0].car_id, c[1]["paint"], c[1]["plate"], c[2], c[4], c[5]])
	seen.append(meet._parts)
	seen.append(meet._guests.map(func(g: Array) -> Dictionary: return g[0]))
	say("soiree", seen)
	var theirs: Variant = await hear("soiree")
	check("mêmes voitures, mêmes gens, mêmes pièces", str(theirs) == str(seen), "%s | %s" % [seen[0], theirs[0] if theirs != null else null])
	meet._open_host()
	meet._contest(main.modal)
	var rows: Array = main.modal.content.get_children().filter(func(l: Node) -> bool: return l is Label and l.text.contains(" points")).map(func(l: Label) -> String: return l.text)
	for r: String in rows:
		print("    ", r)
	var marks := rows.map(func(r: String) -> int: return int(r.get_slice("   ", 2)))
	say("notes", marks)
	var his: Variant = await hear("notes")
	check("huit voitures jugées, mêmes notes chez lui", rows.size() == 8 and marks == his, "%s | %s" % [marks, his])
	main.modal.close()
	await wait(1.0)
