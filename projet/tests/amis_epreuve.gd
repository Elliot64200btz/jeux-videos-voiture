extends Node
## Plusieurs copies du jeu font une épreuve ensemble, en temps réel, chacune avec un pilote automatique au volant.
## -- <numéro 1..n> <port> <épreuve> <joueurs> [part=<numéro>] [coupe=<numéro>] [but=<points de tracé>]
## part : ce joueur abandonne en route ; coupe : son jeu s'arrête net, sans prévenir ; revanche : on enchaîne une seconde épreuve.

var main: Node
var failures := 0
var number := 1
var port := 24700
var event := "course"
var count := 2
var leaver := 0
var cutter := 0
var rematch := false
var short_goal := 45
var pilot: AIDriver
var heard := {}
var news: Array = []
var slider: Node                         # pilote de drift des essais en solo

const CARS := ["citadine", "coupe", "berline", "tsubame", "kompakt", "levant", "citadine", "coupe"]
const NAMES := ["Lucas", "Nina", "Zoé", "Sarah", "Omar", "Lina", "Paul", "Ines"]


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


func press(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func over() -> void:
	print("--- %d échec(s) ---" % failures)
	OS.kill(OS.get_process_id())


func _physics_process(_delta: float) -> void:
	if main == null or main.race == null or main.race.state != "running" or pilot == null:
		return
	main.car.controlled = false
	if event == "drift":
		slider._slide(main.car, main.race, _delta)
	elif event == "survie":
		var mine: Race.Racer = main.race.player
		if mine.trouble != "":
			pilot.hold = 1.0
			if main.car.linear_velocity.length() < 1.0:
				Input.action_press("interact")
		else:
			Input.action_release("interact")
			pilot.hold = minf(pilot.hold, 0.0)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	number = args[0].to_int()
	port = args[1].to_int()
	event = args[2]
	count = args[3].to_int()
	for a in args.slice(4):
		if a.begins_with("part="):
			leaver = a.trim_prefix("part=").to_int()
		elif a.begins_with("coupe="):
			cutter = a.trim_prefix("coupe=").to_int()
		elif a == "revanche":
			rematch = true
		elif a.begins_with("but="):
			short_goal = a.trim_prefix("but=").to_int()
	seed(number * 77 + port)
	State.save_path = "user://test_save.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	main._on_new_game(CARS[number - 1], {"gender": (number - 1) % 2, "skin": 2, "hair": 3, "hair_style": 1, "top": 1, "bottom": 2})
	State.money = 1000
	for slot in Data.car_slots(CARS[number - 1]):
		main.car.slots[slot] = State.make_part(slot, "std", 0.8) if not slot in ["turbo", "spoiler"] else main.car.slots[slot]
	main.car.refresh_parts()
	main.car.retune()
	await wait(0.4)
	main.online.link.message.connect(func(from: int, kind: String, data: Variant) -> void:
		if kind == "essai":
			heard["%s%d" % [data[0], from]] = data[1])
	main.set_player_name(NAMES[number - 1])
	if number == 1:
		main.online.state = "ouvre"
		main.online._on_probed(port)
	else:
		await wait(0.35 * number)
		for k in 20:
			main.online.call_room({"address": "127.0.0.1:%d" % port, "key": ""})
			if await until(func() -> bool: return main.online.active(), 7.0):
				break
	check("tout le monde est là", await until(func() -> bool:
		return main.online.players.size() == count - 1 and main.online.players.values().all(func(p: RemotePlayer) -> bool: return p.here()), 60.0), "%d" % (main.online.players.size() + 1))
	await play()
	over()


func play() -> void:
	var contest: Contest = main.online.contest
	var race: Race = main.race
	race.news.connect(func(t: String) -> void: news.append(t))
	var me: int = main.online.link.me
	# le dernier arrivé propose ; les autres reçoivent l'invitation
	await wait(1.0)
	if me == count:
		main.open_contest(event)
		var menu: ContestMenu = main.modal
		menu._terms = {"mise": 50, "egal": true, "comble": true}
		contest.propose(event, 50, true, true)
		check("invitation envoyée", contest.phase == "propose" and contest.answers.size() == count - 1)
	else:
		check("invitation reçue", await until(func() -> bool: return not contest.offers.is_empty(), 15.0), str(contest.offers))
		await wait(0.4)
		check("invitation affichée", contest._panel.visible and contest._what.text == Race.EVENTS[event].title, "%s | %s | %s" % [contest._who.text, contest._terms.text, contest._keys.text])
		press("accept")
		await wait(0.1)
		check("accepté", contest.phase == "accepte" or contest.phase == "epreuve", contest.phase)
	check("l'épreuve se lance", await until(func() -> bool: return race.state == "countdown", 20.0), contest.phase)
	var humans := race.racers.filter(func(r: Race.Racer) -> bool: return r.who > 0).size()
	check("grille complète", race.racers.size() == (count if event == "drift" else maxi(4, count)) and humans == count, "%d dont %d joueurs : %s" % [race.racers.size(), humans, ", ".join(race.racers.map(func(r: Race.Racer) -> String: return r.title))])
	check("mise retirée", State.money == 950, "%d €" % State.money)
	await wait(1.0)
	var near := INF
	for a: Race.Racer in race.racers:
		for b: Race.Racer in race.racers:
			if a.k < b.k:
				near = minf(near, a.car.global_position.distance_to(b.car.global_position))
	check("chacun sa place sur la grille", near > 2.4, "%.1f m" % near)
	check("au sol", main.car.global_position.y > main.world.ground_at(main.car.global_position.x, main.car.global_position.z) - 0.3, "%.2f" % (main.car.global_position.y - main.world.ground_at(main.car.global_position.x, main.car.global_position.z)))
	if event in ["course", "montee", "endurance", "grandval"]:
		race.laps = 1
		race.goal = short_goal
	elif event == "survie":
		race.gates = range(race.gates.size()).map(func(i: int) -> int: return 22 + i * (24 if count < 5 else 10))
		race.goal = race.gates[-1]
	if event != "drift":
		pilot = AIDriver.new()
		add_child(pilot)
		pilot.others = race.racers.map(func(r: Race.Racer) -> GameCar: return r.car)
		if event == "arene":
			pilot.mode = "arene"
			pilot.arena = main.world.places.quarry_center
			pilot.car = main.car
		else:
			pilot.setup(main.car, race.path, race.player.index, race.closed, race.road)
			pilot.a_lat = main.car.grip_value() * 9.81 * (0.80 + 0.05 * number)
			pilot.a_brake = main.car.grip_value() * 9.81 * 0.66
	else:
		pilot = AIDriver.new()
		slider = load("res://tests/epreuves.gd").new()
		slider.main = main
	print("arbitre : %d ; puissance %.2f ; pilotes ici %d" % [contest.keeper(), race.player.power, race.racers.filter(func(r: Race.Racer) -> bool: return r.ai != null).size()])
	check("heure du départ fixée", await until(func() -> bool: return contest.go_at < INF, 16.0))
	say("top", contest.go_at)
	if event == "grandval":
		var h: float = main.world.weather.hour
		check("il fait nuit, rues fermées", (h > 21.0 or h < 5.0) and main.world.city.life._closed, "%.1f h" % h)
		check("feux à la même heure partout", absf(main.world.city.clock - main.online.clock * 0.001) < 0.1, "%.1f / %.1f s" % [main.world.city.clock, main.online.clock * 0.001])
	check("départ", await until(func() -> bool: return race.state == "running", 8.0))
	print("parti à %.0f (prévu %.0f)" % [main.online.clock, contest.go_at])
	if event != "drift":
		pilot.active = true
	await wait(0.5)
	for id in range(1, count + 1):
		if id != me:
			check("même heure que %d" % id, is_equal_approx(float(heard.get("top%d" % id, 0.0)), contest.go_at), str(heard.get("top%d" % id)))
	await wait(3.0)
	# les places vues d'ici et de là-bas
	say("place", race.racers.map(func(r: Race.Racer) -> Array: return [r.k, r.car.global_position, r.car.linear_velocity.length(), main.online.clock, r.progress]))
	await wait(0.6)
	for id in range(1, count + 1):
		var theirs: Variant = heard.get("place%d" % id)
		if id == me or theirs == null:
			continue
		var gaps: Array = []
		for row: Array in theirs:
			for r: Race.Racer in race.racers:
				if r.k == row[0]:
					gaps.append(absi(r.progress - int(row[4])) <= 6)
		check("coureurs suivis comme chez %d" % id, not gaps.has(false) and gaps.size() == race.racers.size(), str(gaps))
	# épreuves au temps ou à l'usure : on avance l'horloge, on part déjà cabossé
	if event == "drift":
		await wait(9.0)
		contest.go_at -= 45000.0
	elif event == "arene":
		contest.go_at -= 70000.0
		for r: Race.Racer in race.racers:
			if not r.remote:
				r.health = minf(r.health, 45.0)
	if cutter == me:
		await wait(1.0)
		print("coupure brutale")
		OS.kill(OS.get_process_id())
		return
	if cutter > 0:
		await cut_off(cutter)
		return
	if leaver == me:
		await wait(1.0)
		print("je quitte l'épreuve")
		main.events.abandon()
		await wait(3.0)
		check("retour sur la carte", race.state == "idle" and main.events.current == "" and contest.phase == "rien")
		check("mise perdue", State.money == 950, "%d €" % State.money)
		check("plus de pilotes chez moi", main.events._rivals.is_empty())
		say("parti")
		await until(func() -> bool: return range(1, count + 1).all(func(id: int) -> bool: return id == me or heard.has("fin%d" % id)), 90.0)
		await wait(4.0)                       # l'hôte transmet encore les derniers messages
		return
	check("épreuve terminée pour moi", await until(func() -> bool: return race.state == "done", 100.0), "%s %s" % [race.state, race.board().replace("\n", " | ")])
	check("fenêtre de résultat", main.modal is ContestResults)
	check("tout le monde a fini", await until(func() -> bool: return not race.racing(), 90.0))
	await wait(1.5)
	var table := race.table()
	for row: Array in table:
		print("    %-14s %-14s %s" % [row[0], row[1], "joueur %d" % row[3] if row[3] > 0 else "pilote"])
	if event in ["survie", "arene"]:
		check("un seul dernier debout", table.filter(func(row: Array) -> bool: return row[1] == "dernier debout").size() == 1 and table[0][1] == "dernier debout", str(table[0]))
	var order := table.map(func(row: Array) -> String: return str(row[3]) if row[3] > 0 else str(row[0]).get_slice("  ", 1))
	say("fin", [order, State.money])
	for id in range(1, count + 1):
		if id != me and id != leaver:
			await until(func() -> bool: return heard.has("fin%d" % id), 60.0)
			var theirs: Variant = heard.get("fin%d" % id)
			check("même classement que %d" % id, theirs != null and str(theirs[0]) == str(order), "%s / %s" % [order, theirs])
	var place := table.find_custom(func(row: Array) -> bool: return row[2]) + 1
	var best := table.filter(func(row: Array) -> bool: return row[3] > 0)
	var due: int = 950 + int(Race.EVENTS[event].prizes[mini(place, 4) - 1]) + (50 * count if best[0][3] == me else 0)
	check("gain et cagnotte", State.money == due, "%d € (attendu %d)" % [State.money, due])
	print("nouvelles : ", news)
	await wait(0.5)
	var stopped: Vector3 = main.car.global_position
	var fast: float = main.car.linear_velocity.length()
	if rematch:
		await again(me)
		return
	main.modal.close()
	await wait(2.0)
	check("retour sur la carte", race.state == "idle" and main.events.current == "" and contest.phase == "rien" and main.car.controlled)
	check("ma voiture est de nouveau solide", main.car.collision_layer == 18 and main.car.collision_mask == 3)
	print("rangement : %.1f m/s à la fermeture, déplacé de %.1f m" % [fast, stopped.distance_to(main.car.global_position)])
	await wait(2.0)
	check("personne dans ma voiture", not main.online.players.values().any(func(p: RemotePlayer) -> bool: return p._overlaps(main.car, 0.1)), str(main.online.players.values().map(func(p: RemotePlayer) -> String: return "%d : %.1f m" % [p.id, p.car.global_position.distance_to(main.car.global_position)])) + " moi %d, %.1f m/s" % [main.online.link.me, main.car.linear_velocity.length()])
	for p: RemotePlayer in main.online.players.values():
		if p.car.global_position.distance_to(main.car.global_position) > 7.0:
			check("celle de %s aussi" % p.title, p.car.collision_layer == 2, "%d, %s" % [p.car.collision_layer, p.doing])
	await wait(1.0)


## L'un des joueurs disparaît d'un coup. L'hôte : chacun finit seul et reprend sa mise. Un invité : l'épreuve continue sans lui.
func cut_off(who: int) -> void:
	var contest: Contest = main.online.contest
	var race: Race = main.race
	var host_gone := who == 1
	check("départ remarqué", await until(func() -> bool: return not main.online.active() if host_gone else not contest.party.has(who), 30.0))
	await wait(0.3)
	print("temps %.1f, équipe %s, %s" % [race.time, contest.party, race.board().replace("\n", " | ")])
	check("mise", State.money == (1000 if host_gone else 950), "%d €" % State.money)
	check("l'épreuve continue", race.state in ["running", "done"], race.state)
	check("un seul conduit les pilotes", race.racers.filter(func(r: Race.Racer) -> bool: return r.who == 0).all(func(r: Race.Racer) -> bool: return r.remote != (contest.referee())))
	var ghost: Race.Racer = race.racers.filter(func(r: Race.Racer) -> bool: return r.who == who)[0]
	check("il est sorti du classement", ghost.out or ghost.done > 0.0)
	check("j'arrive au bout", await until(func() -> bool: return race.state == "done", 90.0), race.board().replace("\n", " | "))
	check("tout le monde a fini", await until(func() -> bool: return not race.racing(), 90.0))
	await wait(1.0)
	for row: Array in race.table():
		print("    %-14s %-14s %s" % [row[0], row[1], "joueur %d" % row[3] if row[3] > 0 else "pilote"])
	check("fenêtre de résultat", main.modal is ContestResults)
	main.modal.close()
	await wait(2.0)
	check("retour sur la carte", race.state == "idle" and main.events.current == "" and contest.phase == "rien" and main.car.controlled)
	check("circulation revenue", main.traffic.cars.filter(func(c: TrafficCar) -> bool: return c.mode != "off").size() > 5)


## Revanche : le dernier clique dans sa fenêtre de résultat, les autres acceptent sans avoir fermé la leur.
func again(me: int) -> void:
	var contest: Contest = main.online.contest
	var race: Race = main.race
	var before: int = contest.deal["n"]
	var money := State.money
	if me == count:
		main.modal._again()
	else:
		check("revanche reçue", await until(func() -> bool: return not contest.offers.is_empty(), 10.0) and race.state == "done")
		await wait(0.3)
		press("accept")
	check("deuxième épreuve", await until(func() -> bool: return race.state == "countdown" and int(contest.deal["n"]) != before, 20.0), "%s %s" % [contest.phase, race.state])
	check("grille refaite", race.racers.size() == maxi(4, count) and main.events._rivals.size() == maxi(0, 4 - count), "%d coureurs, %d pilotes" % [race.racers.size(), main.events._rivals.size()])
	check("mise retirée", State.money == money - 50, "%d €" % State.money)
	check("nouveau départ", await until(func() -> bool: return race.state == "running", 25.0))
	check("à l'heure", race.time < 1.0, "%.2f s" % race.time)
	await wait(1.0)
	main.events.abandon()
	await wait(2.5)
	check("retour sur la carte", race.state == "idle" and contest.phase == "rien" and main.car.controlled)
	await wait(1.0)
