class_name Contest
extends CanvasLayer
## Une épreuve entre amis : l'un la propose, les autres acceptent, et tout le monde part au même instant.
## Chacun calcule sa voiture et annonce ce qui lui arrive (arrivée, points, état). Les pilotes sans joueur et les
## éliminations reviennent à l'arbitre : le plus petit numéro encore dans l'épreuve. S'il s'en va, le suivant prend sa place.

signal changed

const KIND := 5
const WAIT := 30.0                       # secondes pour répondre à une invitation
const SETTLE := 1.2                      # temps laissé aux nouvelles des autres avant de figer une place
const STAKES := [0, 50, 100, 200, 500]
const EXCUSES := {                       # ce que les autres lisent -> ce que je lis
	"est déjà en pleine épreuve": "tu es déjà en pleine épreuve",
	"a une voiture qui ne démarre pas": "ta voiture ne démarre pas : il lui manque des pièces",
	"n'a pas de quoi miser": "tu n'as pas de quoi miser",
	"est en train de se changer": "tu es en train de te changer",
	"s'explique avec les gendarmes": "les gendarmes t'attendent",
}

var online: Online
var game: Node
var phase := "rien"                      # rien, propose, refus (personne ne vient), accepte, epreuve
var deal := {}                           # l'épreuve : numéro, nom, mise, réglages, grille, pilotes
var answers := {}                        # joueur -> "attend", "oui", ou la raison de son refus
var offers: Array = []                   # invitations reçues ; on répond à la première
var party: Array = []                    # joueurs encore dans l'épreuve, moi compris
var go_at := INF                         # heure commune du départ
var again := {}                          # revanche demandée

var _me := 1
var _arrived := {}
var _since := 0.0
var _left := 0.0
var _tick := 0
var _clock := 0.0
var _told := {}
var _asked := {}
var _verdict := 0.0
var _outs := {}                          # éliminés pendant que ma grille s'installait
var _panel: PanelContainer
var _who: Label
var _what: Label
var _terms: Label
var _keys: Label


func setup(owner: Online) -> void:
	online = owner
	game = owner.game
	name = "EpreuveEntreAmis"
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_panel()


# --- Proposer ----------------------------------------------------------------------------------------

func propose(id: String, stake: int, even: bool, fill: bool) -> void:
	drop()
	if not online.active() or online.players.is_empty():
		return
	var no := _cannot({"mise": stake})
	if no != "":
		game.hud.toast("Impossible : %s." % EXCUSES.get(no, no))
		return
	deal = {"n": randi() & 0xffffff, "id": id, "mise": stake, "egal": even, "comble": fill, "niveau": game.events.level(id), "chef": online.link.me}
	answers = {}
	for p: int in online.players:
		answers[p] = "attend"
	phase = "propose"
	_left = WAIT
	online.link.send("defi", deal)
	changed.emit()


## Renonce à ce qui était en attente ; une épreuve commencée, elle, continue.
func drop() -> void:
	if phase == "propose":
		online.link.send("annule", deal["n"])
	elif phase == "accepte":
		online.link.send("reponse", [deal["n"], "ne vient plus"], deal["chef"])
	if phase != "epreuve":
		phase = "rien"
		deal = {}
		changed.emit()


func seconds_left() -> int:
	return maxi(0, ceili(_left))


func coming() -> Array:
	return answers.keys().filter(func(p: int) -> bool: return answers[p] == "oui" and online.players.has(p))


## Tout le monde a répondu, ou le chef n'attend plus : la grille est tirée au sort et envoyée.
func start() -> void:
	if phase != "propose":
		return
	var going := coming()
	for p: int in answers:
		if answers[p] == "attend":
			online.link.send("annule", deal["n"], p)
	if going.is_empty():
		phase = "refus"
		for p: int in answers:
			if answers[p] == "attend":
				answers[p] = "n'a pas répondu"
		changed.emit()
		return
	var humans: Array = [online.link.me] + going
	humans.shuffle()
	var pilots := maxi(0, 4 - humans.size()) if deal["comble"] and deal["id"] != "drift" else 0
	var force := 0.0
	var aim := 0.0
	for id: int in humans:
		var car: GameCar = game.car if id == online.link.me else online.players[id].car
		force += Events.punch(car.car_id) * car.engine_factor() / humans.size()
		aim += game.events.target_of(car, deal["niveau"]) / humans.size()
	var d := deal.duplicate()
	d["grille"] = range(pilots).map(func(_k: int) -> int: return 0) + humans
	d["pilotes"] = game.events.cast_pilots(deal["id"], pilots, force if deal["egal"] else aim, deal["niveau"])
	d["force"] = force if deal["egal"] else 0.0
	for id: int in going:
		online.link.send("depart", d, id)
	_begin(d)


# --- Répondre ------------------------------------------------------------------------------------------

## Ce qui m'empêche de venir ; vide si tout va bien.
func _cannot(d: Dictionary) -> String:
	# arrivé et plongé dans les résultats, on peut déjà accepter la suite
	if phase == "accepte" or game.events.active() or not game.race.state in ["idle", "done"]:
		return "est déjà en pleine épreuve"
	return _unfit(d)


func _unfit(d: Dictionary) -> String:
	if not game.police.calm():
		return "s'explique avec les gendarmes"
	var car: GameCar = game.car
	if not car.has_part("spark_plugs") or not car.has_part("battery") or not car.has_part("engine"):
		return "a une voiture qui ne démarre pas"
	if State.money < int(d["mise"]):
		return "n'a pas de quoi miser"
	if game._editing:
		return "est en train de se changer"
	return ""


func _invited(from: int, data: Variant) -> void:
	if not data is Dictionary or not data.get("id") is String or not Race.EVENTS.has(data["id"]) or not data.get("n") is int:
		return
	var d := {"n": data["n"], "id": data["id"], "mise": NetTidy.whole(data.get("mise"), 0, STAKES[-1]), "egal": NetTidy.yes(data.get("egal")),
		"comble": NetTidy.yes(data.get("comble")), "niveau": NetTidy.whole(data.get("niveau"), 0, 6), "chef": from}
	d["reste"] = WAIT - 2.0
	if phase == "propose" and deal["id"] == d["id"] and from < online.link.me:
		var same: bool = d["mise"] <= deal["mise"]
		drop()                                     # la même idée au même moment : je viens à la sienne
		if same:
			offers.push_front(d)
			accept()
			return
	var no := "propose déjà autre chose" if phase == "propose" else _cannot(d)
	var title: String = Race.EVENTS[d["id"]]["title"]
	if no != "":
		online.link.send("reponse", [d["n"], no], from)
		if EXCUSES.has(no) and phase != "epreuve":
			game.hud.toast("%s propose « %s », mais %s." % [online.name_of(from), title, EXCUSES[no]])
		return
	offers.append(d)
	Son.play("bip", -8.0, 1.3, "Interface")
	changed.emit()


func accept() -> void:
	if offers.is_empty():
		return
	var d: Dictionary = offers.pop_front()
	var no := _cannot(d)
	if no != "":
		online.link.send("reponse", [d["n"], no], d["chef"])
		game.hud.toast("Impossible : %s." % EXCUSES.get(no, no))
		changed.emit()
		return
	drop()
	if game.race.state == "done" and game.modal != null:
		again = {}
		game.modal.close()                         # range l'épreuve précédente
	while not offers.is_empty():
		online.link.send("reponse", [offers[0]["n"], "a choisi une autre épreuve"], offers.pop_front()["chef"])
	deal = d
	phase = "accepte"
	_left = WAIT + 20.0
	online.link.send("reponse", [d["n"], "oui"], d["chef"])
	game.hud.toast("C'est noté ! Départ dès que tout le monde a répondu.")
	Son.play("ui_clic", -6.0, 1.0, "Interface")
	changed.emit()


func refuse(why := "ne vient pas") -> void:
	if offers.is_empty():
		return
	var d: Dictionary = offers.pop_front()
	online.link.send("reponse", [d["n"], why], d["chef"])
	changed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if offers.is_empty():
		return
	if event.is_action_pressed("accept"):
		get_viewport().set_input_as_handled()
		accept()
	elif event.is_action_pressed("decline") or (event is InputEventJoypadButton and event.is_action_pressed("reset")):
		get_viewport().set_input_as_handled()
		refuse()


# --- Départ ------------------------------------------------------------------------------------------------

func _begin(d: Dictionary) -> void:
	phase = "epreuve"
	deal = d
	_me = online.link.me
	party = (d["grille"] as Array).filter(func(id: int) -> bool: return id == _me or online.players.has(id))
	party.sort()
	go_at = INF
	_arrived = {}
	_since = 0.0
	_told = {}
	_asked = {}
	_verdict = 0.0
	_outs = {}
	_clock = online.clock
	changed.emit()
	game.events.launch_together(self)


func _depart(from: int, data: Variant) -> void:
	if phase != "accepte" or not data is Dictionary or str(data.get("n")) != str(deal["n"]) or from != deal["chef"]:
		return
	var d := deal.duplicate()
	var grid: Array = []
	if data.get("grille") is Array:
		for id: Variant in (data["grille"] as Array).slice(0, NetLink.MAX_PLAYERS):
			grid.append(NetTidy.whole(id, 0, NetLink.MAX_PLAYERS))
	if not online.link.me in grid:
		phase = "rien"
		return
	d["grille"] = grid
	d["force"] = NetTidy.number(data.get("force"), 0.0, 1.0)
	d["pilotes"] = []
	if data.get("pilotes") is Array:
		for p: Variant in (data["pilotes"] as Array).slice(0, 3):
			if not p is Dictionary:
				p = {}
			var model := NetTidy.car_id(p.get("id"))
			d["pilotes"].append({"title": NetTidy.player_name(p.get("title")), "person": NetTidy.person(p.get("person")), "id": model,
				"slots": NetTidy.slots(model, p.get("slots")), "look": NetTidy.look(model, p.get("look")), "power": NetTidy.number(p.get("power"), 0.3, 2.5, 1.0)})
	phase = "rien"
	var no := _unfit(d)                            # entre-temps, j'ai pu démonter ma batterie
	if no != "":
		for id: int in grid:
			if id > 0 and id != online.link.me:
				online.link.send("sorti", [d["n"], null], id)
		game.hud.toast("L'épreuve part sans toi : %s." % EXCUSES.get(no, no))
		changed.emit()
		return
	_begin(d)


## Ma grille est installée : pendant ce temps, quelqu'un a pu partir ou être éliminé.
func sweep() -> void:
	for r: Race.Racer in _racers():
		if r.who > 0 and not party.has(r.who):
			if not online.players.has(r.who):
				r.car = null
			if referee():
				declare(r)
		if _outs.has(r.k) and not r.out:
			game.race.knock(r, _outs[r.k])


## Ma voiture est sur la grille.
func arrived() -> void:
	_arrived[_me] = true
	_send("pret")


func now() -> float:
	return online.clock if online.active() else _clock


func time_to_go() -> float:
	return 99.0 if go_at == INF else (go_at - now()) * 0.001


func race_time() -> float:
	return maxf(0.0, (now() - go_at) * 0.001)


func waiting_for() -> String:
	var late := party.filter(func(id: int) -> bool: return not _arrived.has(id) and id != _me)
	return "" if late.is_empty() else online.name_of(late[0])


## Ma puissance dans cette épreuve : celle de ma voiture, ou la même pour tous.
func my_power(car: GameCar) -> float:
	var force: float = deal["force"]
	return 1.0 if force <= 0.0 else clampf(force / maxf(Events.punch(car.car_id) * car.engine_factor(), 0.001), 0.35, 3.0)


# --- Arbitre --------------------------------------------------------------------------------------------------

func keeper() -> int:
	return party.min() if not party.is_empty() else _me


func referee() -> bool:
	return keeper() == _me


func _racers() -> Array:
	return game.race.racers if game.race.shared == self else []


func _at(k: Variant) -> Race.Racer:
	for r: Race.Racer in _racers():
		if k is int and r.k == k:
			return r
	return null


func _of(id: int) -> Race.Racer:
	for r: Race.Racer in _racers():
		if r.who == id:
			return r
	return null


## Un coureur ne peut plus continuer : l'arbitre fixe sa place, la même chez tout le monde.
func ask_out(r: Race.Racer) -> void:
	if r.out:
		return
	if referee():
		declare(r)
	elif now() - float(_asked.get(r.k, -10000.0)) > 1200.0:
		_asked[r.k] = now()
		online.link.send("hors", [deal["n"], r.k], keeper())


func declare(r: Race.Racer) -> void:
	var rank: int = game.race.alive()
	if r.out or (rank <= 1 and deal["id"] in ["survie", "arene"]):      # le dernier debout a gagné
		return
	_send("dehors", [r.k, rank])
	game.race.knock(r, rank)


## Borne franchie par tous sauf un : on laisse arriver les nouvelles, puis le dernier passé est éliminé.
func judge_gate(gate: int, delta: float) -> void:
	var on := _racers().filter(func(r: Race.Racer) -> bool: return not r.out)
	var late := on.filter(func(r: Race.Racer) -> bool: return r.passed.size() <= gate)
	if on.size() < 2 or late.size() > 1:
		_verdict = 0.0
		return
	_verdict += delta
	if _verdict < 0.7:
		return
	_verdict = 0.0
	if late.is_empty():
		on.sort_custom(func(a: Race.Racer, b: Race.Racer) -> bool: return a.passed[gate] > b.passed[gate])
		late = on
	declare(late[0])


# --- Nouvelles ---------------------------------------------------------------------------------------------------

func _send(kind: String, data: Variant = null) -> void:
	if not online.active():
		return
	for id: int in party:
		if id != _me:
			online.link.send(kind, [deal["n"], data], id)


func tell(r: Race.Racer, facts: Dictionary) -> void:
	_send("coureur", [r.k, facts])


func tell_pilot_hit(r: Race.Racer, at: Vector3, push: Vector3, strength: float, lost: Array) -> void:
	_send("chocpilote", [r.k, at, push, strength, lost])


func hear(from: int, kind: String, data: Variant) -> void:
	match kind:
		"defi":
			_invited(from, data)
		"reponse":
			if phase == "propose" and data is Array and data.size() == 2 and str(data[0]) == str(deal["n"]) and answers.has(from):
				answers[from] = NetTidy.text(data[1], 40, "ne vient pas")
				changed.emit()
				if not answers.values().has("attend"):
					start()
		"annule":
			var before := offers.size()
			offers = offers.filter(func(o: Dictionary) -> bool: return o["chef"] != from or str(o["n"]) != str(data))
			if phase == "accepte" and from == deal["chef"] and str(data) == str(deal["n"]):
				phase = "rien"
				before += 1
			if offers.size() < before:
				game.hud.toast("%s a annulé l'épreuve." % online.name_of(from))
				changed.emit()
		"depart":
			_depart(from, data)
		_:
			if phase == "epreuve" and party.has(from) and data is Array and data.size() == 2 and str(data[0]) == str(deal["n"]):
				_news(from, kind, data[1])


func _news(from: int, kind: String, data: Variant) -> void:
	match kind:
		"pret":
			_arrived[from] = true
		"top":
			if from == keeper() and go_at == INF and (data is float or data is int) and is_finite(float(data)):
				go_at = clampf(float(data), now() - 20000.0, now() + 10000.0)
		"coureur":
			if data is Array and data.size() == 2 and data[1] is Dictionary:
				var r := _at(data[0])
				if r != null and r.remote and _owns(from, r):
					game.race.learn(r, data[1])
		"hors":
			var r := _at(data)
			if r != null and referee() and _owns(from, r):
				declare(r)
		"dehors":
			if data is Array and data.size() == 2 and from == keeper():
				var r := _at(data[0])
				var rank := NetTidy.whole(data[1], 1, NetLink.MAX_PLAYERS, 1)
				if r == null:
					_outs[NetTidy.whole(data[0], 0, NetLink.MAX_PLAYERS)] = rank
				elif not r.out:
					game.race.knock(r, rank)
		"chocpilote":
			if data is Array and data.size() == 5 and from == keeper():
				var r := _at(data[0])
				if r != null and r.who == 0 and r.remote and is_instance_valid(r.car):
					var lost: Array = (data[4] as Array).slice(0, 6).filter(func(s: Variant) -> bool: return s is String) if data[4] is Array else []
					r.car.show_hit(NetTidy.point(data[1], 4.0), NetTidy.point(data[2], 1.0), NetTidy.number(data[3], 0.0, 40.0), lost)
		"sorti":
			_went(from)


func _owns(id: int, r: Race.Racer) -> bool:
	return r.who == id or r.who == 0 and id == keeper()


## Quelqu'un retourne sur la carte, ou quitte la partie : ses pilotes et l'arbitrage passent au suivant.
func _went(id: int) -> void:
	if not party.has(id):
		return
	var was := keeper()
	party.erase(id)
	var r := _of(id)
	if r != null and referee() and not r.out and r.done == 0.0:
		declare(r)
	if was == id and referee():
		game.events.take_pilots()


## Un joueur a quitté la partie entre amis.
func gone(id: int) -> void:
	offers = offers.filter(func(o: Dictionary) -> bool: return o["chef"] != id)
	if phase == "propose" and answers.has(id):
		answers.erase(id)
		changed.emit()
		if not answers.is_empty() and not answers.values().has("attend"):
			start()
		elif answers.is_empty():
			drop()
	elif phase == "accepte" and deal["chef"] == id:
		phase = "rien"
		changed.emit()
	elif phase == "epreuve":
		_went(id)
		var r := _of(id)
		if r != null:
			r.car = null


## La connexion est coupée : je finis l'épreuve seul, et ma mise me revient.
func cut() -> void:
	offers = []
	if phase != "epreuve":
		phase = "rien"
		changed.emit()
		return
	_clock = online.clock
	if int(deal["mise"]) > 0 and game.race.state != "done":
		State.add_money(int(deal["mise"]), "Mise rendue")
		game.hud.toast("Ta mise de %d € t'est rendue." % deal["mise"])
	deal["mise"] = 0
	var mine := referee()
	for r: Race.Racer in _racers():
		if r.who > 0 and r.who != _me:
			if not r.out and r.done == 0.0:
				game.race.knock(r, game.race.alive())
			r.car = null
	party = [_me]
	if go_at == INF:
		go_at = now() + 4000.0
	if not mine:
		game.events.take_pilots()


## Je retourne sur la carte : les autres continuent sans moi.
func leave() -> void:
	if phase == "epreuve":
		_send("sorti")
		phase = "rien"
		party = []
		changed.emit()


# --- Contacts ------------------------------------------------------------------------------------------------------

## Ma voiture et la sienne peuvent-elles se toucher ? Pas si l'un est en épreuve et l'autre non, ni pendant un drift.
func touches(id: int) -> bool:
	if not online.players.has(id):
		return false                                   # il vient de partir
	var there: bool = online.players[id].doing == "epreuve"
	if phase != "epreuve":
		return not there and not game.events.active()
	if not party.has(id) or game.race.state == "done" or deal["id"] == "drift":
		return false
	var r := _of(id)
	return r == null or not r.out and r.done == 0.0


# --- À chaque pas ---------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_clock = online.clock if online.active() else _clock + delta * 1000.0
	if phase != "epreuve":
		return
	_tick += 1
	_since += delta
	if go_at == INF and referee() and _arrived.has(_me) and (party.all(func(id: int) -> bool: return _arrived.has(id)) or _since > 14.0):
		go_at = now() + 4300.0
		_send("top", go_at)
	if not online.active():
		return
	if referee() and _tick % 4 == 0:
		_stream()
	if _tick % 30 == 0 and game.race.state in ["running", "done"]:
		_report()


## Les voitures des pilotes, calculées ici, pour tous les autres.
func _stream() -> void:
	var b := PackedByteArray([KIND, 0])
	for r: Race.Racer in _racers():
		if r.ai != null and is_instance_valid(r.car):
			b[1] += 1
			b.append(r.k)
			b.append_array(CarState.write(r.car, online.clock, true, false))
	if b[1] > 0:
		for id: int in party:
			if id != _me:
				online.link.stream(b, id)


func hear_pilots(from: int, b: PackedByteArray) -> void:
	if phase != "epreuve" or from != keeper() or b.size() != 2 + b[1] * (CarState.SIZE + 1):
		return
	for i in b[1]:
		var o := 2 + i * (CarState.SIZE + 1)
		var r := _at(int(b[o]))
		if r == null or not r.remote or r.who != 0 or not is_instance_valid(r.car):
			continue
		var s := CarState.read(b.slice(o + 1, o + 1 + CarState.SIZE))
		if s != null:
			r.car.follower.receive(s)


## Ce qui change en continu : points et état des voitures dont je m'occupe.
func _report() -> void:
	for r: Race.Racer in _racers():
		if r.remote:
			continue
		var facts := {}
		if deal["id"] == "drift":
			facts["points"] = int(r.points)
		elif deal["id"] == "arene":
			facts["sante"] = snappedf(r.health, 0.5)
			if r.health <= 0.0:
				ask_out(r)
		if not facts.is_empty() and str(facts) != _told.get(r.k, ""):
			_told[r.k] = str(facts)
			tell(r, facts)


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		match phase:
			"propose":
				start()
			"accepte":
				phase = "rien"
				game.hud.toast("L'épreuve n'a pas commencé.")
				changed.emit()
	for o: Dictionary in offers:
		o["reste"] -= delta
	if not offers.is_empty() and offers[0]["reste"] <= 0.0:
		refuse("n'a pas répondu")
	_panel.visible = not offers.is_empty()
	if _panel.visible:
		var o: Dictionary = offers[0]
		_who.text = "%s te propose une épreuve" % online.name_of(o["chef"])
		_who.add_theme_color_override("font_color", Online.color_of(o["chef"]))
		_what.text = Race.EVENTS[o["id"]]["title"]
		_terms.text = terms(o)
		_keys.text = Plateforme.bare("[%s] J'en suis !      [%s] Pas cette fois      %d s" % [Controls.label("accept"), Controls.label("decline"), ceili(o["reste"])])


static func terms(d: Dictionary) -> String:
	return "%s · %s" % ["Mise : %d € chacun" % d["mise"] if int(d["mise"]) > 0 else "Sans mise", "moteurs à égalité" if d["egal"] else "chacun son moteur"]


func _build_panel() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	Retouche.inside(root)
	_panel = UIKit.panel(Color(0.05, 0.07, 0.11, 0.95), 16)
	root.add_child(_panel)
	_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.offset_left = -18.0
	_panel.offset_right = -18.0
	_panel.offset_top = 172.0                      # sous les conseils de Marcel
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 390
	_panel.add_child(box)
	_who = UIKit.label("", 16)
	_what = UIKit.label("", 24, UIKit.ORANGE)
	_terms = UIKit.label("", 15, UIKit.MUTED)
	_keys = UIKit.label("", 17)
	for l: Label in [_who, _what, _terms, _keys]:
		box.add_child(l)
	_panel.visible = false
