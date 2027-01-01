class_name Events
extends Node3D
## Les organisateurs d'épreuves : invitation, adversaires, grille, prix et pièces mises en jeu.

const CAST := {
	"course": {"name": "Kévin", "mood": "amuse", "at": Vector3(-36, 0, 97.5), "turn": 0.0, "car": "kompakt", "car_at": Vector3(-41, 0, 100), "car_turn": -1.571,
		"paint": Color(0.85, 0.66, 0.02), "deco": ["flammes", 0],
		"map": "Course", "lines": ["Avec cette poubelle ? Je te laisse même partir devant… ou pas.", "OK, coup de chance. Cette fois j'y vais à fond.",
			"T'as changé quoi, là ? Peu importe, on remet ça.", "Bon… tu commences à vraiment savoir conduire."],
		"win": "J'ai raté un virage, ça compte pas !", "lose": "Reviens quand ta caisse aura des chevaux."},
	"montee": {"name": "Inès", "mood": "amuse", "at": Vector3(-88, 0, -112), "turn": -1.571, "car": "tsubame", "car_at": Vector3(-92, 0, -107.5), "car_turn": -1.2,
		"paint": Color(0.02, 0.16, 0.50), "deco": ["course", 27],
		"map": "Montée", "lines": ["Le col, c'est mon terrain de jeu. Tu crois que ta voiture arrivera en haut ?", "Pas mal ! Mais tu freines encore trop tard.",
			"Tu connais les épingles, maintenant. Je sors le grand jeu."],
		"win": "Chapeau. La vue est belle, là-haut, non ?", "lose": "Dans les épingles, entre large et sors large. Tu verras."},
	"drift": {"name": "Sofia", "mood": "content", "at": Vector3(760, 0, -438), "turn": 0.2, "car": "levant", "car_at": Vector3(766, 0, -436.5), "car_turn": 0.9,
		"paint": Color(0.80, 0.80, 0.78), "deco": ["drift", 0],
		"map": "Drift", "lines": ["Ici on ne gagne pas en allant vite, on gagne en allant de travers.", "Ça glisse joliment. Essaie d'enchaîner les courbes.",
			"Tu as le coup de volant. On monte la barre ?"],
		"win": "Superbe ! J'ai encore de la fumée dans les yeux.", "lose": "Plus de vitesse à l'entrée, et tiens l'angle à l'accélérateur."},
	"endurance": {"name": "Bernard", "mood": "content", "at": Vector3(338, 0, 438), "turn": 0.5, "car": "berline", "car_at": Vector3(343.4, 0, 451.5), "car_turn": 0.0,
		"paint": Color(0.05, 0.12, 0.35), "deco": ["", 0],
		"map": "Endurance", "lines": ["Rouler vite, tout le monde sait. Rouler longtemps, c'est un métier.", "Bon train ! Mais ta consommation, mon ami…",
			"Tu sais ménager ta monture. Voyons si tu tiens encore."],
		"win": "Belle gestion. Du travail de professionnel.", "lose": "La course se gagne aussi à la pompe. Ménage tes pneus."},
	"survie": {"name": "Karim", "mood": "serieux", "at": Vector3(149, 0, 20.5), "turn": 0.0, "car": "rallye", "car_at": Vector3(154, 0, 22.5), "car_turn": 0.5,
		"paint": Color(0.01, 0.07, 0.36), "deco": ["rallye", 5],
		"map": "Survie", "lines": ["À chaque borne, le dernier rentre à pied. Et ta voiture va te trahir, c'est promis.", "Tu as survécu ? Alors on recommence, en pire.",
			"Les pannes ne te font plus peur. Les autres non plus, on dirait."],
		"win": "Dernier debout. Respect.", "lose": "Fallait garder un kit pour la fin…"},
	"arene": {"name": "Momo", "mood": "amuse", "at": Vector3(-292, 0, 308), "turn": 1.2, "car": "fourgon", "car_at": Vector3(-287, 0, 303), "car_turn": 0.6,
		"paint": Color(0.45, 0.10, 0.02), "deco": ["derby", 13],
		"map": "Casse-tôle", "lines": ["Ta voiture te plaît ? Dis-lui au revoir. Hé hé.", "Encore toi ? J'ai plus de voitures à casser, moi !",
			"Bon, les gars veulent leur revanche."],
		"win": "Quel massacre ! J'adore.", "lose": "Allez, un coup de marteau et ça repart."},
	"grandval": {"name": "Naïma", "mood": "serieux", "at": Vector3(470, 0, 210.6), "turn": 0.0, "car": "sechs", "car_at": Vector3(476.5, 0, 211.4), "car_turn": 1.25,
		"paint": Color(0.10, 0.02, 0.22), "deco": ["course", 7],
		"map": "Course de nuit", "lines": ["La nuit, cette ville est à nous. Tu connais la route, ou tu suis mes feux arrière ?", "Joli. Mais les feux sont repassés au vert, et moi aussi.",
			"Tu connais chaque trottoir, maintenant. Alors je ne lève plus le pied."],
		"win": "Les tours s'en souviendront. Moi aussi.", "lose": "Tu as vu mes feux arrière ? Rouge, c'est ma couleur."},
}
const PILOTS := [["Théo", 0], ["Nadia", 1], ["Samir", 0], ["Lucie", 1], ["Bruno", 0], ["Chloé", 1], ["Hugo", 0], ["Fatou", 1], ["Marek", 0], ["Jeanne", 1]]
const PAINTS := [Color(0.55, 0.03, 0.02), Color(0.02, 0.18, 0.62), Color(0.80, 0.24, 0.01), Color(0.80, 0.80, 0.78), Color(0.02, 0.02, 0.022),
	Color(0.01, 0.20, 0.10), Color(0.25, 0.27, 0.29), Color(0.62, 0.52, 0.10), Color(0.18, 0.03, 0.30), Color(0.38, 0.56, 0.62)]
const PRIZES := ["air_filter", "exhaust", "brakes", "spark_plugs", "tires", "radiator", "suspension", "battery", "engine"]

var main: Node
var race: Race
var hosts := {}                          # épreuve -> {npc, car}
var current := ""
var busy := false
var stake := {}
var prize := {}

var watching := false                    # épreuve finie pour moi : je regarde les autres
var _watched: GameCar
var _rivals: Array = []
var _veil: ColorRect
var _last_count := 0


func setup(game: Node) -> void:
	main = game
	race = Race.new()
	race.world = main.world
	race.traffic = main.traffic
	race.finished.connect(_on_finished)
	race.news.connect(func(text: String): main.hud.toast(text))
	add_child(race)
	for id in CAST:
		var c: Dictionary = CAST[id]
		var npc := NPC.new()
		npc.position = _on_ground(c.at)
		npc.rotation.y = c.turn
		add_child(npc)
		npc.setup(Humanoid.known(c.name), c.name)
		npc.player = main.avatar
		var car := ParkedCar.new()
		add_child(car)
		car.setup(c.car, State.stock_slots(c.car, 1.0), look(c.car, c.paint, 0.4, c.deco), [], 0.18)
		var at := _on_ground(c.car_at)
		car.global_transform = Transform3D(_slope(at) * Basis(Vector3.UP, c.car_turn), at)
		hosts[id] = {"npc": npc, "car": car}
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	_veil = ColorRect.new()
	_veil.color = Color(0, 0, 0, 0)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_veil)


func _on_ground(p: Vector3) -> Vector3:
	return Vector3(p.x, main.world.ground_at(p.x, p.z) + 0.02, p.z)


func _slope(p: Vector3) -> Basis:
	var w: World = main.world
	var n := Vector3(w.ground_at(p.x - 1.2, p.z) - w.ground_at(p.x + 1.2, p.z), 2.4, w.ground_at(p.x, p.z - 1.2) - w.ground_at(p.x, p.z + 1.2)).normalized()
	return Basis(Quaternion(Vector3.UP, n))


## Apparence d'une voiture entretenue.
static func look(id: String, paint: Color, tint := 0.4, deco := ["", 0]) -> Dictionary:
	return {"paint": paint, "second": Color(0.85, 0.85, 0.83), "stripes": 0, "finish": "metal", "rim": Color(0.55, 0.56, 0.58),
		"rim_style": Data.CARS[id]["rim"], "seat": Color(0.06, 0.06, 0.065), "tint": tint, "rust": 0.02, "dirt": 0.12, "age": 0.15,
		"alignment": 0.0, "stickers": Livery.preset(deco[0], deco[1]), "plate": CarModel.random_plate()}


func active() -> bool:
	return busy or watching or race.state in ["countdown", "running"]


func level(id: String) -> int:
	return mini(int(State.records.get(id, {}).get("wins", 0)), 6)


# --- Invitation --------------------------------------------------------------------------------

## Ce que propose l'organisateur le plus proche : [texte, action] ou [].
func offer(at: Vector3, reach: float) -> Array:
	for id in hosts:
		var npc: NPC = hosts[id].npc
		if npc.visible and at.distance_to(npc.global_position) < reach:
			return ["%s : %s" % [CAST[id].name, Race.EVENTS[id].title], invite.bind(id)]
	return []


func _blocker(id: String) -> String:
	var car: GameCar = main.car
	if not car.has_part("spark_plugs") or not car.has_part("battery") or not car.has_part("engine"):
		return "Ta voiture ne démarre pas : il lui manque des pièces."
	if car.global_position.distance_to(hosts[id].npc.global_position) > 45.0:
		return "Amène d'abord ta voiture jusqu'ici."
	return ""


## Pièce sport que l'organisateur met en jeu ; elle change à chaque victoire.
func _prize(id: String) -> Dictionary:
	var n := level(id) + CAST.keys().find(id) * 2
	return State.make_part(PRIZES[n % PRIZES.size()], "sport", 1.0)


func invite(id: String) -> void:
	var c: Dictionary = CAST[id]
	var spec: Dictionary = Race.EVENTS[id]
	hosts[id].npc.converse(3.5, c.mood)
	var m := Modal.new(spec.title, spec.rules, 680.0, 330.0)
	m.add_text("%s : « %s »" % [c.name, c.lines[mini(level(id), c.lines.size() - 1)]], UIKit.TEXT)
	m.add_text("Prix : %s €" % " € · ".join(spec.prizes.map(func(p): return str(p))))
	var record: Dictionary = State.records.get(id, {})
	if record.has("best"):
		var text := "Ton meilleur classement : %s" % ordinal(int(record.best))
		if record.has("score"):
			text += "      Record : %d points" % int(record.score)
		elif record.has("time"):
			text += "      Meilleur temps : %s" % Race.clock(float(record.time))
		m.add_text(text)
	var blocker := _blocker(id)
	if blocker != "":
		m.add_text(blocker, UIKit.ORANGE)
	m.add_button("C'est parti !", _accept.bind(m, id, {}), blocker == "")
	if main.together() and not main.online.players.is_empty():
		m.add_button("Défier mes amis", func() -> void: main.open_contest(id))
	var reward := _prize(id)
	var value := Data.part_price(reward.type, reward.tier, reward.cond)
	var fits: Array = State.inventory.filter(func(p): return Data.part_price(p.type, p.tier, p.cond) >= value * 0.3)
	fits.sort_custom(func(a, b): return Data.part_price(a.type, a.tier, a.cond) < Data.part_price(b.type, b.tier, b.cond))
	if fits.is_empty():
		m.add_text("Pour jouer une pièce : amène dans ton coffre une pièce d'au moins %d €. En jeu ici : %s (%d €)." % [int(value * 0.3), Data.part_label(reward).to_lower(), value])
	else:
		m.add_text("En jeu si tu mises une pièce : %s (%d €). Seule la première place la remporte." % [Data.part_label(reward).to_lower(), value])
		for part in fits.slice(0, 4):
			m.add_button("Miser : %s, %s" % [Data.part_label(part).to_lower(), Data.condition_word(part.cond)], _accept.bind(m, id, part), blocker == "")
	main._open_modal(m)


static func ordinal(n: int) -> String:
	return "1er" if n == 1 else "%de" % n


func _accept(m: Modal, id: String, part: Dictionary) -> void:
	m.close()
	stake = part
	launch(id)


# --- Départ --------------------------------------------------------------------------------------

func _curtain(to: float, seconds := 0.3) -> void:
	var t := create_tween()
	t.tween_property(_veil, "color:a", to, seconds)
	await t.finished


## Chevaux par kilo.
static func punch(id: String) -> float:
	return float(Data.CARS[id]["power"]) / float(Data.CARS[id]["mass"])


## Niveau visé par les pilotes : entre la voiture telle qu'elle est et le niveau de l'épreuve.
static func target_of(car: GameCar, difficulty: int) -> float:
	return punch(car.car_id) * (0.55 * car.engine_factor() + 0.45 * (0.72 + 0.09 * difficulty))


## Tire au sort un pilote et sa voiture, sans rien construire : ces lignes peuvent partir chez un ami.
func _pilot(title: String, person: Dictionary, event: String, n: int, target: float, taken: Array, paint: Variant = null) -> Dictionary:
	var ids: Array = Data.CARS.keys().filter(func(id): return not id in taken and (not Data.CARS[id].get("new", false) if event == "arene" else id != "fourgon"))
	ids.sort_custom(func(a, b): return absf(punch(a) - target) < absf(punch(b) - target))
	var id: String = ids[randi() % 3]
	taken.append(id)
	var slots := State.stock_slots(id, clampf(0.62 + 0.06 * n, 0.0, 1.0), 0.08)
	if event == "arene":
		slots = State.stock_slots(id, 0.45, 0.2)
	var deco: Array = [["course", "rallye", "", ""].pick_random(), 0]
	if paint is Color:
		deco = CAST[event].deco                    # l'organisateur garde sa décoration
	elif event == "arene":
		deco = ["derby", 0]
	var dress := look(id, paint if paint is Color else PAINTS[randi() % PAINTS.size()], randf_range(0.3, 0.8) if not Data.CARS[id].get("new", false) else 0.0, deco)
	if event == "arene":
		dress["rust"] = randf_range(0.35, 0.8)
		dress["dirt"] = 0.7
	var bare := GameCar.new()                      # juste pour connaître la force de son moteur
	bare.configure(id, slots, dress)
	var power := clampf(target * randf_range(0.96, 1.04) / (punch(id) * bare.engine_factor()), 0.45, 1.35)
	bare.free()
	return {"title": title, "person": person, "id": id, "slots": slots, "look": dress, "power": power}


## Les pilotes d'une épreuve ; l'organisateur part le dernier d'entre eux, avec sa propre couleur.
func cast_pilots(event: String, count: int, target: float, n: int) -> Array:
	var out: Array = []
	var taken: Array = [main.car.car_id]
	var friends: Array = main.online.players.values().map(func(p: RemotePlayer) -> String: return p.title) + [main.online.pseudo]
	var pool: Array = PILOTS.filter(func(p: Array) -> bool: return not p[0] in friends)
	pool.shuffle()
	var c: Dictionary = CAST[event]
	for k in count:
		if k == count - 1:
			out.append(_pilot(c.name, Humanoid.racer(Humanoid.known(c.name)), event, n, target * 1.03, taken, c.paint))
		else:
			var person := Humanoid.random_look()
			person["gender"] = pool[k][1]
			out.append(_pilot(pool[k][0], Humanoid.racer(person), event, n, target * (0.98 - 0.04 * k), taken))
	return out


## Construit la voiture d'un pilote. "remote" : un autre ordinateur la conduit.
func _build_pilot(p: Dictionary, where: Transform3D, remote := false) -> Dictionary:
	var car := GameCar.new()
	car.configure(p["id"], p["slots"], p["look"])
	if remote:
		car.follower = CarFollower.new(main.online)
	main.add_child(car)
	car.lighten()
	car.teleport(where)
	car.park()
	car.part_lost.connect(main._on_part_lost)
	main._add_driver(car, p["person"])
	car.engine_running = true
	car.power_scale = p["power"]
	_rivals.append(car)
	if remote:
		return {"title": p["title"], "car": car, "remote": true}
	return {"title": p["title"], "car": car, "ai": _put_ai(car)}


func _put_ai(car: GameCar) -> AIDriver:
	var ai := AIDriver.new()
	car.add_child(ai)
	ai.car = car
	return ai


func launch(id: String) -> void:
	if active():
		return
	if not main.driving:
		main._set_driving(true)
	var car: GameCar = main.car
	var error := car.start_engine()
	if error != "":
		main.hud.toast(error)
		stake = {}
		return
	busy = true
	current = id
	prize = _prize(id)
	car.controlled = false
	car.park()
	await _curtain(1.0)
	main.traffic.set_open(false)
	hosts[id].npc.visible = false
	hosts[id].car.visible = false
	hosts[id].car.collision_layer = 0
	car.engine_running = true
	car.use_fuel = false
	_nightfall(id)
	var count := 1 if id == "drift" else 4
	var places := race.prepare(id, level(id), count)
	var entries: Array = []
	var pilots := cast_pilots(id, count - 1, target_of(car, level(id)), level(id))
	for k in pilots.size():
		entries.append(_build_pilot(pilots[k], places[k]))
		await get_tree().process_frame
	entries.append({"title": "Toi", "car": car})
	car.teleport(places[-1])
	main.world.region.track(car.global_position)
	main.list_cars(_rivals)
	main.camera.snap()
	race.start(entries)
	race.countdown = 3.7
	_last_count = 0
	for i in 20:
		await get_tree().physics_frame
	busy = false
	_curtain(0.0, 0.45)
	_give_tips(id)


## La course de Grandval part toujours de nuit. Entre amis, l'heure appartient à celui qui a ouvert la partie.
func _nightfall(id: String) -> void:
	var w: Weather = main.world.weather
	if id == "grandval" and w.hour > 5.5 and w.hour < 21.8:
		w.set_hour(22.2)                    # chez chacun tout de suite, puis l'heure de l'hôte fait foi
		main.online.sky_now()


func _give_tips(id: String) -> void:
	for text in Race.EVENTS[id].tips:
		main._tip_once("event_%s_%d" % [id, Race.EVENTS[id].tips.find(text)], text % Controls.label("interact") if text.contains("%s") else text)


# --- Entre amis ----------------------------------------------------------------------------------

## La même grille chez tout le monde ; chacun amène sa voiture, l'arbitre conduit les pilotes.
func launch_together(contest: Contest) -> void:
	var d := contest.deal
	var id: String = d["id"]
	var car: GameCar = main.car
	while current != "" or busy:
		await get_tree().process_frame              # l'épreuve précédente se range encore
	if contest.phase != "epreuve" or contest.deal != d:
		return
	busy = true
	current = id
	stake = {}
	prize = {}
	main.chat.close()
	if main.modal != null:
		main.modal.close()
	if not main.driving:
		main._set_driving(true)
	State.add_money(-mini(int(d["mise"]), State.money), "Mise d'une épreuve")
	car.controlled = false
	car.park()
	await _curtain(1.0)
	main.traffic.set_open(false)
	car.engine_running = true
	car.use_fuel = false
	_nightfall(id)
	var grid: Array = d["grille"]
	var places := race.prepare(id, int(d["niveau"]), grid.size())
	var entries: Array = []
	var pilots: Array = (d["pilotes"] as Array).duplicate()
	for k in grid.size():
		var who: int = grid[k]
		var entry := {}
		if who == 0:
			if pilots.is_empty():
				continue
			var p: Dictionary = pilots.pop_front()
			if p["title"] == CAST[id].name:
				hosts[id].npc.visible = false
				hosts[id].car.visible = false
				hosts[id].car.collision_layer = 0
			entry = _build_pilot(p, places[k], not contest.referee())
			await get_tree().process_frame
		elif who == contest._me:
			entry = {"title": "Toi", "car": car, "power": contest.my_power(car)}
			car.teleport(places[k])
		elif contest.party.has(who) and main.online.players.has(who) and main.online.players[who].car != null:
			entry = {"title": main.online.players[who].title, "car": main.online.players[who].car, "remote": true}
		else:
			continue
		entry["k"] = k
		entry["who"] = who
		entries.append(entry)
	race.shared = contest
	race.start(entries)
	for r: Race.Racer in race.racers:
		if r.who == 0:
			r.car.struck.connect(_on_pilot_struck.bind(r))
	if contest.referee():
		take_pilots()                              # l'arbitre a pu changer pendant qu'on installait la grille
	contest.sweep()
	main.world.region.track(car.global_position)
	main.list_cars(_rivals)
	main.camera.snap()
	_last_count = 0
	for i in 20:
		await get_tree().physics_frame
	busy = false
	contest.arrived()
	_curtain(0.0, 0.45)
	_give_tips(id)


## Ces pilotes n'ont plus d'arbitre : cet ordinateur les conduit à partir de maintenant.
func take_pilots() -> void:
	for r: Race.Racer in race.racers:
		if r.who == 0 and r.remote and is_instance_valid(r.car):
			r.car.take_over()
			race.hand_over(r, _put_ai(r.car))


func _on_pilot_struck(at: Vector3, push: Vector3, strength: float, lost: Array, r: Race.Racer) -> void:
	if race.shared != null:
		race.shared.tell_pilot_hit(r, at, push, strength, lost)


## Je suis arrivé (ou éliminé) : ma place est acquise, la fenêtre suit la fin de l'épreuve.
func _finished_together(result: Dictionary) -> void:
	var contest := race.shared
	State.races += 1
	State.add_money(result.prize, "Gains d'épreuve")
	# la cagnotte va au premier des joueurs, pilotes non compris
	if race.first_player() == contest._me:
		State.add_money(pot_of(contest), "Mises des amis")
	Son.play("ui_succes" if result.place <= 2 else "ui_refus", -4.0)
	main._open_modal(ContestResults.new(contest, race, result))
	main._save()


static func pot_of(contest: Contest) -> int:
	return int(contest.deal["mise"]) * (contest.deal["grille"] as Array).filter(func(who: int) -> bool: return who > 0).size()


## Regarder la fin de l'épreuve depuis la voiture des autres.
func watch() -> void:
	watching = true
	if main.modal != null:
		main.modal.close()
	next_watched()


func next_watched() -> void:
	var on := race.racers.filter(func(r: Race.Racer) -> bool: return r != race.player and not r.out and r.done == 0.0 and is_instance_valid(r.car)).map(func(r: Race.Racer) -> GameCar: return r.car)
	if on.is_empty():
		stop_watching()
		return
	_watched = on[(on.find(_watched) + 1) % on.size()]
	main.camera.car = _watched
	main.camera.snap()


func stop_watching() -> void:
	if not watching:
		return
	watching = false
	_watched = null
	main.camera.car = main.car
	main.camera.snap()
	main._open_modal(ContestResults.new(race.shared, race, {}))


func _process(_delta: float) -> void:
	if not watching:
		return
	var still := race.racers.any(func(r: Race.Racer) -> bool: return is_instance_valid(r.car) and r.car == _watched and not r.out and r.done == 0.0)
	if race.shared == null or not still:
		next_watched()


# --- Pendant l'épreuve ------------------------------------------------------------------------------

func update_hud() -> void:
	var hud: HUD = main.hud
	match race.state:
		"countdown":
			var c := mini(int(ceil(race.countdown)), 3)
			hud.set_center(str(c) if race.countdown <= 3.0 else "")
			if race.shared != null:
				var late := race.shared.waiting_for()
				hud.set_flash("" if race.countdown < 90.0 else ("On attend %s…" % late if late != "" else "Départ dans un instant…"))
			if c != _last_count and race.countdown <= 3.0:
				_last_count = c
				Son.play("bip", -6.0)
			hud.set_race(race.board())
		"running":
			if _last_count != 0:
				_last_count = 0
				Son.play("bip_depart", -4.0)
			hud.set_center("GO !" if race.time < 1.0 else "")
			hud.set_race(race.board())
			if race.id == "drift" and race.combo > 40.0:
				hud.set_flash("%d  ×%s" % [int(race.combo), ("%.1f" % race.multiplier()).replace(".", ",")], Color(1.0, 0.85, 0.35))
			else:
				hud.set_flash("")
		_:
			hud.set_center("")
			hud.set_race("")
			hud.set_flash("")


func rivals_on_map() -> Array:
	return _rivals.filter(func(c): return is_instance_valid(c)).map(func(c): return Vector2(c.global_position.x, c.global_position.z))


# --- Arrivée ---------------------------------------------------------------------------------------------

func _on_finished(result: Dictionary) -> void:
	if race.shared != null:
		_finished_together(result)
		return
	var id: String = result.id
	var c: Dictionary = CAST[id]
	State.races += 1
	var record: Dictionary = State.records.get(id, {})
	record["best"] = mini(int(record.get("best", 99)), result.place)
	record["runs"] = int(record.get("runs", 0)) + 1
	if id == "drift":
		record["score"] = maxi(int(record.get("score", 0)), result.score)
	elif result.place == 1 or not record.has("time"):
		record["time"] = minf(float(record.get("time", 1.0e9)), result.time)
	if result.won:
		record["wins"] = int(record.get("wins", 0)) + 1
		State.wins += 1
	State.records[id] = record
	State.add_money(result.prize, "Gains d'épreuve")
	Son.play("ui_succes" if result.place <= 2 else "ui_refus", -4.0)
	var m := Modal.new("Victoire !" if result.won else "%s place" % ("Deuxième" if result.place == 2 else ("Troisième" if result.place == 3 else "Dernière")),
		"%s      Gain : %d €" % [race.spec.title, result.prize], 620.0, 300.0)
	for row in result.table:
		var line := HBoxContainer.new()
		var who := UIKit.label(row[0], 19, UIKit.ORANGE if row[2] else UIKit.TEXT)
		who.custom_minimum_size.x = 330
		line.add_child(who)
		line.add_child(UIKit.label(row[1], 19, UIKit.ORANGE if row[2] else UIKit.MUTED))
		m.content.add_child(line)
	if not stake.is_empty():
		if result.won:
			State.add_to_inventory(prize)
			m.add_text("Tu remportes la pièce en jeu : %s, neuf." % Data.part_label(prize).to_lower(), UIKit.ORANGE)
		else:
			State.inventory.erase(stake)
			m.add_text("Tu perds ta mise : %s." % Data.part_label(stake).to_lower(), UIKit.ORANGE)
		stake = {}
	m.add_text("%s : « %s »" % [c.name, c.win if result.won else c.lose], UIKit.TEXT)
	main._open_modal(m)
	main._spawn_junk()
	main.shops.refresh_market()
	main._save()


## Range tout : adversaires, barrières, circulation.
func clear() -> void:
	if current == "":
		return
	busy = true
	watching = false
	var contest := race.shared
	if contest != null:
		contest.leave()
	await _curtain(1.0, 0.25)
	var home: Variant = _own_place(contest._me) if contest != null and _crowded(contest) else null
	race.abort()
	for car in _rivals:
		if is_instance_valid(car):
			car.queue_free()
	_rivals.clear()
	main.list_cars()
	var car: GameCar = main.car
	car.controlled = main.driving
	car.use_fuel = true
	car.flat = 0.0
	car.fade = 1.0
	car.power_scale = 1.0
	if current == "arene":
		var out := _on_ground(Vector3(-300, 0, 326))
		if contest != null:
			out = _on_ground(out + Vector3(-5.5 * (contest._me % 4), 0, 7.5 * (contest._me / 4)))
		car.teleport(Transform3D(Basis(Vector3.UP, PI), out + Vector3.UP * 0.15))
	elif home != null:
		car.teleport(home)
	car.set_ghost(false)
	main.camera.car = car
	main.camera.snap()
	if main.driving:
		car.engine_running = true
	var host: Dictionary = hosts[current]
	host.npc.visible = true
	host.car.visible = true
	host.car.collision_layer = 2
	main.traffic.set_open(true)
	current = ""
	stake = {}
	main._update_objective()
	busy = false
	await _curtain(0.0, 0.35)
	if contest != null and not contest.again.is_empty():
		var a := contest.again
		contest.again = {}
		if contest.offers.is_empty():
			main.open_contest(a["id"], a)
			contest.propose(a["id"], a["mise"], a["egal"], a["comble"])
		else:
			contest.accept()                          # un autre a eu la même envie, juste avant moi


## Un ami s'est-il arrêté sur ma voiture ? S'il revient en même temps que moi, le plus petit numéro garde sa place.
func _crowded(contest: Contest) -> bool:
	for p: RemotePlayer in main.online.players.values():
		if p.here() and p._overlaps(main.car, 1.0) and (p.id < contest._me or p.doing != "epreuve"):
			return true
	return false


## Une place libre près d'ici. Le long du tracé, chacun a les siennes, une sur huit : deux amis qui se rangent
## au même instant ne tombent jamais au même endroit.
func _own_place(me: int) -> Variant:
	var path := race.path
	if path.is_empty():
		return race._place(race.player.k, race.racers.size())
	var n := path.size()
	var here := race._closest(path, main.car.global_position)
	for step in n:
		var i := posmod(here - step, n)
		if (i / 2) % NetLink.MAX_PLAYERS != me - 1 or i % 2 == 1 or i > n - 2:
			continue
		var ahead := (path[i + 1] - path[i]).normalized()
		var spot := path[i] + ahead.cross(Vector3.UP).normalized() * 1.7
		if not main._taken(spot):
			return Transform3D(Basis.looking_at(ahead, Vector3.UP), spot + Vector3.UP * 0.2)
	return null


func abandon() -> void:
	if race.shared != null:
		main.hud.toast("Épreuve abandonnée%s." % (" : tu perds ta mise" if int(race.shared.deal["mise"]) > 0 else ""))
	elif not stake.is_empty():
		State.inventory.erase(stake)
		main.hud.toast("Épreuve abandonnée : tu perds ta mise.")
	else:
		main.hud.toast("Épreuve abandonnée.")
	clear()
