extends "res://tests/amis.gd"
## Deux joueurs dans la même circulation : mêmes voitures au même endroit, accident vu des deux côtés, coupure, départ.


func active_cars() -> Array:
	return main.traffic.cars.filter(func(c: TrafficCar) -> bool: return c.mode != "off" and c.global_position.distance_to(main.car.global_position) < 330.0)


## Ce que je vois passer : [numéro, modèle, place, qui conduit].
func seen() -> Array:
	return active_cars().map(func(c: TrafficCar) -> Array: return [c.tag, c.cast, c.global_position, c.keeper if c.keeper != 0 else main.online.link.me, c.mode, c.car_id, c.v])


func play() -> void:
	var mine: GameCar = main.car
	main.traffic.set_open(true)
	await wait(0.5)
	# côte à côte, au bord de la rue principale du village
	var side := 1.0 if role == "hote" else -1.0
	await put(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-30.0 + side * 9.0, 0.2, 17.2)))
	say("place")
	await hear("place")
	await wait(9.0)
	for turn in 4:
		say("vu%d" % turn, [main.online.clock, seen()])
		var theirs: Variant = await hear("vu%d" % turn)
		if theirs == null:
			return
		var ours := seen()
		var both := 0
		var gaps: Array = []
		var alone: Array = []
		for a: Array in theirs[1]:
			var match_: Array = ours.filter(func(b: Array) -> bool: return b[0] == a[0])
			if match_.is_empty():
				if (a[2] as Vector3).distance_to(mine.global_position) < 280.0:
					alone.append([a[0], a[5], a[3], snappedf((a[2] as Vector3).distance_to(mine.global_position), 1.0)])
				continue
			both += 1
			var late: float = (main.online.clock - float(theirs[0])) * 0.001
			gaps.append(snappedf(maxf(0.0, (match_[0][2] as Vector3).distance_to(a[2]) - float(a[6]) * late), 0.01))
			if match_[0][1] != a[1] or match_[0][5] != a[5]:
				check("même modèle", false, "%s %s" % [a, match_[0]])
		var tags := {}
		for b: Array in ours:
			tags[b[0]] = true
		gaps.sort()
		check("mêmes voitures (%d)" % turn, alone.size() <= 1 and both >= 4, "%d en commun, %d chez moi, %d chez lui ; pas chez moi : %s" % [both, ours.size(), theirs[1].size(), alone])
		check("mêmes places (%d)" % turn, gaps.is_empty() or float(gaps[gaps.size() / 2]) < 0.6, str(gaps))
		check("pas de doublon, pas de foule", tags.size() == ours.size() and ours.size() <= 14, "%d voitures, %d numéros" % [ours.size(), tags.size()])
		await wait(1.5)
	print("voitures préparées : %d" % main.traffic.cars.size())
	# l'invité percute une voiture conduite par l'hôte
	if role == "invite":
		say("cible")
		var target: TrafficCar = null
		for c: TrafficCar in active_cars():
			if c.keeper != 0 and c.mode == "remote" and (target == null or c.global_position.distance_to(mine.global_position) < target.global_position.distance_to(mine.global_position)):
				target = c
		check("une voiture de l'autre est près de moi", target != null)
		if target == null:
			return
		var tag := target.tag
		main._set_driving(true)
		main.world.region.track(target.global_position)
		var back := target.global_basis.z
		mine.teleport(Transform3D(target.global_basis.orthonormalized(), target.global_position + back * 7.5 + Vector3.UP * 0.2))
		mine.linear_velocity = -back * (target.v + 9.0)
		await until(func() -> bool: return target.keeper == 0, 4.0)
		check("je la prends en main au contact", target.keeper == 0 and target.mode in ["free", "crashed"], target.mode)
		await wait(2.0)
		check("elle est cabossée", not target.model.impacts.is_empty(), "%d, mode %s" % [target.model.impacts.size(), target.mode])
		Input.action_press("handbrake")
		await wait(1.0)
		say("accident", [tag, target.global_position, target.model.impacts.size()])
		await hear("vu_accident")
		Input.action_release("handbrake")
	else:
		await hear("cible")
		var facts: Variant = await hear("accident", 25.0)
		if facts == null:
			return
		var found: Array = main.traffic.cars.filter(func(c: TrafficCar) -> bool: return c.tag == facts[0] and c.mode != "off")
		check("je vois la voiture accidentée", found.size() == 1 and found[0].keeper == 2, "%d" % found.size())
		if found.size() == 1:
			check("au même endroit", found[0].global_position.distance_to(facts[1]) < 0.4, "%.2f m" % found[0].global_position.distance_to(facts[1]))
			check("cabossée chez moi aussi", found[0].model.impacts.size() == int(facts[2]), "%d" % found[0].model.impacts.size())
			check("feux de détresse", found[0].model.blinker == 2)
		say("vu_accident")
	# une voiture garée bousculée par l'hôte
	if role == "hote":
		var parked: StreetCars.StreetCar = main.street.cars[0]
		main._set_driving(true)
		mine.teleport(Transform3D(parked.global_basis, parked.global_position + parked.global_basis.z * 7.0 + Vector3.UP * 0.15))
		mine.linear_velocity = -parked.global_basis.z * 8.0
		await wait(3.5)
		check("voiture garée poussée", parked.strayed() and parked.freeze, "%.1f m" % parked.global_position.distance_to(parked._home))
		say("garee", [parked.global_position, parked.model.impacts.size(), parked.model.look["paint"], parked.model.plate_text])
	else:
		var facts: Variant = await hear("garee")
		if facts != null:
			var parked: StreetCars.StreetCar = main.street.cars[0]
			check("même voiture garée, même plaque", parked.model.look["paint"] == facts[2] and parked.model.plate_text == facts[3], "%s %s" % [parked.model.plate_text, facts[3]])
			check("poussée chez moi aussi", parked.global_position.distance_to(facts[0]) < 0.1 and parked.model.impacts.size() == int(facts[1]), "%.2f m" % parked.global_position.distance_to(facts[0]))
	# coupure chez l'invité : il rappelle tout seul
	if role == "invite":
		main.online.link._drop("La connexion avec l'hôte est perdue.")
		check("coupure", not main.together() and main.online.state == "appelle", main.online.status)
		check("reconnecté tout seul", await until(func() -> bool: return main.together() and main.online.players.size() == 1, 15.0), main.online.trouble)
		await wait(2.0)
		check("je revois mon ami", main.online.players.values()[0].here())
		say("revenu")
		await wait(0.5)
		var before := active_cars().size()
		main.online.quit()
		await wait(1.0)
		var left_ := active_cars()
		check("la circulation continue sans lui", left_.size() >= mini(before, 4) and left_.all(func(c: TrafficCar) -> bool: return c.keeper == 0), "%d avant, %d après" % [before, left_.size()])
	else:
		await hear("revenu", 25.0)
		check("il est revenu, une seule fois", main.online.players.size() == 1, "%d" % main.online.players.size())
		check("invité parti", await until(func() -> bool: return main.online.players.is_empty(), 8.0))
		await wait(1.5)
		var stay := active_cars()
		check("ses voitures sont à moi", stay.all(func(c: TrafficCar) -> bool: return c.keeper == 0) and stay.size() >= 4, "%d" % stay.size())
