class_name Online
extends Node3D
## La partie entre amis : ouvrir ou rejoindre, dire ce que je fais, montrer ce que font les autres.
## Chacun garde sa sauvegarde, son argent et ses pièces ; le monde, l'heure et le temps qu'il fait sont partagés.
## Chaque ordinateur calcule sa propre voiture ; celles des amis suivent (voir CarFollower).

const Yard := preload("res://scripts/motor/motor_yard.gd")
signal changed                           # joueurs, code ou état : l'écran se redessine
signal joined(player: RemotePlayer)
signal left(player: RemotePlayer)
signal said(title: String, color: Color, text: String)

const TROUBLE_DOOR := "Personne n'a répondu : vos deux box ne se laissent pas joindre. Essayez dans l'autre sens : ouvre toi-même une partie, et donne ton code à ton ami."

var game: Node                           # le chef d'orchestre (main.gd)
var link := NetLink.new()
var rdv := Rendezvous.new()
var scout := LanScout.new()
var share := TrafficShare.new()
var contest := Contest.new()
var players := {}                        # numéro -> RemotePlayer
var clock := 0.0                         # horloge commune, lissée : avance d'un pas à chaque pas de physique
var state := "seul"                      # seul, ouvre, appelle, ensemble
var status := ""                         # à dire pendant l'attente
var trouble := ""                        # ce qui n'a pas marché
var pseudo := ""
var badge := ""                          # numéro tiré au hasard à la première partie, pour qu'un joueur écarté ne revienne pas

var home := -1                           # ma maison pendant la partie (voir _share_homes), ou -1
var _tick := 0
var _sent_act := 0
var _marks := {}
var _doing := ""
var _pose := ""                          # geste de travail montré aux amis
var _chatter := {}                       # joueur -> heures de ses derniers messages
var _opened := {}
var _check := 0.0
var _sky_time := 0.0
var _sky_kind := ""
var _sent_jumps := -1
var _last_call := {}                     # dernière adresse appelée, pour rappeler après une coupure
var _retries := 0
var _first_sky := true
var _opened_at := 0.0


func _init() -> void:
	name = "EnLigne"
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_physics_priority = -100


func setup(owner: Node) -> void:
	game = owner
	for n: Node in [link, rdv, scout, share, contest]:
		add_child(n)
	share.setup(self, game.traffic, game.street)
	contest.setup(self)
	rdv.link = link
	rdv.probed.connect(_on_probed)
	rdv.published.connect(func() -> void: changed.emit())
	rdv.host_found.connect(func(calls: Array) -> void:
		if state == "appelle":
			link.join(calls, rdv.pass_key(), _card())
			changed.emit())
	rdv.failed.connect(_on_failed)
	link.opened.connect(_on_opened)
	link.closed.connect(_on_closed)
	link.player_in.connect(_on_player_in)
	link.player_out.connect(_on_player_out)
	link.message.connect(_on_message)
	link.state.connect(_on_state)


# --- Où en est-on ? ------------------------------------------------------------------------------

func active() -> bool:
	return state == "ensemble"


func hosting() -> bool:
	return link.hosting()


func guest() -> bool:
	return state == "ensemble" and not link.hosting()


func code() -> String:
	return Rendezvous.pretty(rdv.code) if rdv.role == "hote" and rdv.reachable else ""


func name_of(id: int) -> String:
	if id == link.me:
		return pseudo
	return players[id].title if players.has(id) else "Joueur"


static func color_of(id: int) -> Color:
	return RemotePlayer.COLORS[(maxi(id, 1) - 1) % RemotePlayer.COLORS.size()]


func _card() -> Dictionary:
	return {"nom": NetTidy.player_name(pseudo), "carte": badge, "maison": State.home}


# --- Maisons --------------------------------------------------------------------------------------------

## Chacun la sienne. Tout le monde a les mêmes fiches et fait le même calcul : dans l'ordre d'arrivée, chacun garde sa maison ;
## si elle est déjà prise, il reçoit la première libre, le temps de la partie.
func _share_homes() -> void:
	home = -1
	if link.online():
		var ids: Array = link.cards.keys()
		ids.sort()
		var wishes: Array = ids.map(func(id: int) -> int: return home_of(link.cards[id]))
		var given := {}
		for k in ids.size():
			var h: int = wishes[k]
			if h < 0:
				continue
			if h in given.values():
				var free: Array = range(8).filter(func(i: int) -> bool: return not i in given.values())
				var calm: Array = free.filter(func(i: int) -> bool: return not i in wishes)
				h = calm[0] if not calm.is_empty() else free[0]
			given[ids[k]] = h
		home = given.get(link.me, -1)
		for id: int in players:
			players[id].home = given.get(id, -1)
	game._settle_home()


static func home_of(card: Dictionary) -> int:
	var h: Variant = card.get("maison", -1)
	return clampi(int(h), -1, 7) if h is int or h is float else -1


## Maisons des amis : numéro -> nom.
func neighbours() -> Dictionary:
	var out := {}
	for p: RemotePlayer in players.values():
		if p.home >= 0:
			out[p.home] = p.title
	return out


# --- Ouvrir, rejoindre, quitter ----------------------------------------------------------------------

func open() -> void:
	_reset()
	state = "ouvre"
	status = "J'ouvre la partie…"
	rdv.open_room(NetLink.PORT)
	changed.emit()


func _on_probed(port: int) -> void:
	if state != "ouvre":
		return
	if link.host(_card(), port) != OK:
		_give_up("Impossible d'ouvrir une partie : le réseau de cet ordinateur est occupé ou refusé.")
		return
	link.key = rdv.pass_key()
	scout.answer(func() -> Dictionary:
		return {"name": pseudo, "players": link.cards.size(), "version": link.version, "port": link.port, "key": link.key})


func call_code(typed: String) -> void:
	var clean := Rendezvous.tidy(typed)
	_reset()
	if clean == "":
		trouble = "Un code de partie fait %d lettres, par exemple ABCD-EFGH." % Rendezvous.LENGTH
		changed.emit()
		return
	state = "appelle"
	_last_call = {"code": clean}
	rdv.call_room(clean)
	changed.emit()


## Partie trouvée à la maison, sur le même réseau.
func call_room(room: Dictionary) -> void:
	_reset()
	state = "appelle"
	_last_call = {"room": room}
	status = "Je me connecte…"
	if link.join([room["address"]], room["key"], _card(), 6.0) != OK:
		_give_up("Cette partie a disparu.")
		return
	changed.emit()


func quit() -> void:
	var was := active()
	link.leave()
	_reset()
	if was:
		game.on_online(false, "")
	changed.emit()


## Remet tout à zéro, sans rien annoncer.
func _reset() -> void:
	share.end()
	contest.cut()
	link.leave()
	rdv.close()
	scout.stop()
	for id in players.keys():
		_remove(id)
	if home >= 0:
		_share_homes()
	state = "seul"
	status = ""
	trouble = ""
	_retries = 0


func _give_up(reason: String) -> void:
	_reset()
	trouble = reason
	changed.emit()


func _on_failed(reason: String) -> void:
	if state == "appelle":
		if _retries > 0:
			_alone("La connexion est perdue. Tu continues en solo.")
		else:
			_give_up(reason)
		return
	trouble = reason                         # hôte : la partie reste ouverte pour ceux de la maison
	changed.emit()


func _on_opened() -> void:
	state = "ensemble"
	status = ""
	trouble = ""
	clock = link.now()
	_opened_at = Time.get_ticks_usec() * 0.001
	_marks = {}
	_doing = ""
	_opened = {}
	_first_sky = true
	_sky_time = 0.0
	_retries = 0
	share.begin()
	game.on_online(true, "")
	changed.emit()


func _on_closed(reason: String) -> void:
	if state == "appelle":
		if reason == NetLink.SILENCE and rdv.role == "invite" and rdv.second_try():
			changed.emit()
			return
		if _retries > 0:
			_call_again()
			return
		_give_up(TROUBLE_DOOR if reason == NetLink.SILENCE and rdv.role == "invite" else reason)
		return
	if state != "ensemble":
		return
	# coupure : on rappelle tout seul, sans interrompre la partie du joueur
	share.end()
	contest.cut()
	for id in players.keys():
		_remove(id)
	if reason.contains("perdue") and not _last_call.is_empty():
		_retries = 1
		state = "appelle"
		status = "Connexion perdue, je rappelle…"
		game.on_online(false, "Connexion perdue. Je rappelle tes amis…")
		_dial_last()
		changed.emit()
		return
	_alone(reason + " Tu continues en solo.")


func _call_again() -> void:
	_retries += 1
	if _retries > 3:
		_alone("Impossible de retrouver tes amis. Tu continues en solo.")
		return
	_dial_last()
	changed.emit()


func _dial_last() -> void:
	rdv.close()
	if _last_call.has("code"):
		rdv.call_room(_last_call["code"])
	elif _last_call.has("room"):
		link.join([_last_call["room"]["address"]], _last_call["room"]["key"], _card(), 6.0)


func _alone(text: String) -> void:
	_reset()
	trouble = text
	game.on_online(false, text)
	changed.emit()


# --- Joueurs ----------------------------------------------------------------------------------------------

func _on_player_in(id: int) -> void:
	if players.has(id):
		_remove(id)
	var p := RemotePlayer.new()
	add_child(p)
	p.setup(self, id, link.cards.get(id, {}))
	players[id] = p
	_introduce(id)
	if Time.get_ticks_usec() * 0.001 - _opened_at > 1500.0:
		game.hud.toast("%s a rejoint la partie." % p.title)
	game._tip_once("amis", "Tu n'es plus seul ! %s pour écrire à tes amis, %s pour voir qui est là, en rejoindre un ou lancer une épreuve ensemble." % [Controls.label("chat"), Controls.label("players")])
	joined.emit(p)
	_share_homes()
	changed.emit()


func _on_player_out(id: int, reason: String) -> void:
	if not players.has(id):
		return
	var p: RemotePlayer = players[id]
	game.hud.toast("%s %s." % [p.title, reason])
	left.emit(p)
	share.left(id)
	contest.gone(id)
	_remove(id)
	_share_homes.call_deferred()
	changed.emit()


func _remove(id: int) -> void:
	var p: RemotePlayer = players[id]
	players.erase(id)
	if p.car != null:
		car_gone(p.car)
	p.queue_free()


## La voiture d'un ami entre dans le monde ou en sort : passants et circulation doivent la voir.
func car_came(car: GameCar) -> void:
	game.cars.append(car)


func car_gone(car: GameCar) -> void:
	game.cars.erase(car)


func friend_cars() -> Array:
	var out: Array = []
	for p: RemotePlayer in players.values():
		if p.car != null and p.car.visible:
			out.append(p.car)
	return out


## Un record au banc de puissance : les amis présents l'apprennent.
func tell_bench() -> void:
	if state == "ensemble":
		link.send("banc", Yard.book()["best"])


func _hear_bench(p: RemotePlayer, data: Variant) -> void:
	if not data is Dictionary:
		return
	var beaten := Yard.hear(p.title, data)
	if beaten > 0.0 and p.has_meta("banc"):              # son premier message ne fait que dire où il en est
		game.hud.toast("%s vient de sortir %d chevaux au banc !" % [p.title, roundi(beaten)])
	p.set_meta("banc", true)


## Tout ce qu'un nouveau venu doit savoir de moi.
func _introduce(id: int) -> void:
	link.send("perso", State.character, id)
	link.send("voiture", _my_car(), id)
	link.send("ouvre", game.car.model.opening, id)
	link.send("banc", Yard.book()["best"], id)
	if _doing != "":
		link.send("fait", _doing, id)
	if link.hosting():
		link.send("ciel", _my_sky(), id)
		share.introduce(id)


## Les pièces d'une voiture sans le détail d'un moteur construit à l'établi : les amis n'en ont pas besoin pour la voir rouler.
static func _plain(slots: Dictionary) -> Dictionary:
	var p: Variant = slots.get("engine")
	if not (p is Dictionary and p.has("build")):
		return slots
	var out := slots.duplicate()
	out["engine"] = {"type": "engine", "tier": p["tier"], "cond": p["cond"]}
	return out


func _my_car() -> Dictionary:
	var c: GameCar = game.car
	return {"id": c.car_id, "slots": _plain(c.slots), "look": c.look, "impacts": c.impacts}


# --- Ce que j'envoie ------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if state != "ensemble" or game.car == null:
		return
	clock += delta * 1000.0
	var gap := link.now() - clock
	clock = link.now() if absf(gap) > 150.0 else clock + gap * 0.05
	_tick += 1
	if players.is_empty():
		return
	var car: GameCar = game.car
	var alive := car.linear_velocity.length() > 0.05 or car.angular_velocity.length() > 0.05
	var every := (4 if players.size() < 5 else 6) if alive else (12 if game.driving else 60)
	var sent := false
	if _tick % every == 0 or car.jumps != _sent_jumps:
		_sent_jumps = car.jumps
		link.stream(CarState.write(car, clock, game.driving, game.modal != null))
		sent = true
	if not game.driving:
		var a: PlayerAvatar = game.avatar
		var pace := Vector2(a.velocity.x, a.velocity.z).length()
		var act := _act_of(a)
		if _tick % (8 if pace > 0.05 or act > 0 else 40) == 0 or act != _sent_act:
			_sent_act = act
			link.stream(RemotePlayer.write_walk(clock, a.global_position, a.body.rotation.y, pace, act))
			sent = true
	if sent:
		link.flush()


func _process(delta: float) -> void:
	if state == "ouvre" or state == "appelle":
		if rdv.status != "" and rdv.status != status:
			status = rdv.status
			changed.emit()
		return
	if state != "ensemble":
		return
	if link.hosting():
		_share_sky(delta)
	_check -= delta
	if _check > 0.0 or players.is_empty():
		return
	_check = 0.25
	_share_changes()


## Pièces, peinture, bosses : on n'envoie que ce qui a changé, au plus quatre fois par seconde.
func _share_changes() -> void:
	var full := _my_car()
	var news := {}
	for key in full:
		var mark := _mark(full[key])
		if _marks.get(key) != mark:
			_marks[key] = mark
			news[key] = full[key]
	if not news.is_empty():
		if news.has("id"):
			news = full
		news["id"] = full["id"]
		link.send("voiture", news)
	var person := _mark(State.character)
	if _marks.get("perso") != person:
		if _marks.has("perso"):
			link.send("perso", State.character)
		_marks["perso"] = person
	var now_doing: String = game.doing()
	if now_doing != _doing:
		_doing = now_doing
		link.send("fait", _doing)
	var now_pose: String = game.jobs.pose()
	if now_pose != _pose:
		_pose = now_pose
		link.send("geste", _pose)
	var open_now: Dictionary = game.car.model.opening
	if open_now != _opened:
		_opened = open_now.duplicate()
		link.send("ouvre", _opened)


## Empreinte d'une valeur, insensible à l'usure minuscule de chaque seconde.
static func _mark(v: Variant) -> int:
	if v is float:
		return hash(snappedf(v, 0.04))
	if v is Dictionary:
		var sum := 17
		for key in v:
			sum = hash([sum, key, _mark(v[key])])
		return sum
	if v is Array:
		var sum := 31
		for x in v:
			sum = hash([sum, _mark(x)])
		return sum
	return hash(v)


## Choc : les amis le voient et l'entendent tout de suite ; la tôle froissée suit.
func tell_hit(at: Vector3, push: Vector3, strength: float, lost: Array) -> void:
	if active() and not players.is_empty():
		link.send("choc", [at, push, strength, lost])
		_check = 0.0


func greet() -> void:
	if active():
		link.send("salut")


## Une phrase pour tout le monde.
func say(text: String) -> void:
	var clean := NetTidy.text(text, Chat.LONGEST)
	if clean == "" or not active():
		return
	link.send("dit", clean)
	said.emit("Toi", UIKit.ORANGE, clean)


## Ce que je fais à pied, en un octet (voir Moves.replay).
func _act_of(a: PlayerAvatar) -> int:
	if game.entry != null:
		return 30 if game.entry.boarding else 31
	var work := Moves.GESTURES.find(a.body.gesture_kind)
	return a.act if a.act > 0 or work < 0 else 10 + work


## Six messages en cinq secondes, pas plus : personne ne noie l'écran des autres.
func _calm(id: int) -> bool:
	var now := Time.get_ticks_msec()
	var recent: Array = _chatter.get(id, []).filter(func(t: int) -> bool: return now - t < 5000)
	if recent.size() < 6:
		recent.append(now)
		_chatter[id] = recent
		return true
	return false


# --- Heure et temps qu'il fait ----------------------------------------------------------------------------------

func _my_sky() -> Dictionary:
	var w: Weather = game.world.weather
	return {"heure": w.hour, "temps": w.kind, "couvert": w.cover, "pluie": w.rain, "mouille": w.wet, "soir": [game.meet.evening, game.meet.level]}


func _share_sky(delta: float) -> void:
	_sky_time -= delta
	var kind: String = game.world.weather.kind
	if (_sky_time <= 0.0 or kind != _sky_kind) and not players.is_empty():
		_sky_time = 6.0
		_sky_kind = kind
		link.send("ciel", _my_sky())


func sky_now() -> void:
	_sky_time = 0.0


func _set_sky(d: Dictionary) -> void:
	var w: Weather = game.world.weather
	var kind: String = d["temps"] if d.get("temps") is String and Weather.KINDS.has(d["temps"]) else w.kind
	var hour := NetTidy.number(d.get("heure"), 0.0, 24.0, w.hour)
	if d.get("soir") is Array and d["soir"].size() == 2:
		game.meet.evening = NetTidy.whole(d["soir"][0], 0, 0x7ffffff)
		game.meet.level = NetTidy.whole(d["soir"][1], 0, 20)
	w.led = true
	if _first_sky:
		_first_sky = false
		w.choose(kind, true)
		w.cover = NetTidy.number(d.get("couvert"), 0.0, 1.0)
		w.rain = NetTidy.number(d.get("pluie"), 0.0, 1.0)
		w.wet = NetTidy.number(d.get("mouille"), 0.0, 1.0)
		w.set_hour(hour)
		return
	if kind != w.kind:
		w.choose(kind)
		w.changed.emit(w.label())
	var gap := wrapf(hour - w.hour, -12.0, 12.0)
	if absf(gap) > 0.25:
		w.set_hour(hour)
	else:
		w.hour = fposmod(w.hour + gap * 0.5, 24.0)


# --- Ce que je reçois ----------------------------------------------------------------------------------------------

func _on_state(from: int, bytes: PackedByteArray) -> void:
	if bytes.is_empty() or not players.has(from):
		return
	var p: RemotePlayer = players[from]
	match bytes[0]:
		CarState.KIND:
			p.hear_car(bytes)
		RemotePlayer.KIND:
			p.hear_walk(bytes)
		TrafficShare.KIND:
			share.hear(from, bytes)
		TrafficShare.STREET:
			share.hear_street(bytes)
		Contest.KIND:
			contest.hear_pilots(from, bytes)


func _on_message(from: int, kind: String, data: Variant) -> void:
	if not players.has(from):
		return
	var p: RemotePlayer = players[from]
	match kind:
		"fiche":
			p.rename(link.cards.get(from, {}))
			_share_homes()
			changed.emit()
		"perso":
			if data is Dictionary:
				p.dress(data)
		"voiture":
			if data is Dictionary:
				p.describe(data)
		"choc":
			p.hit(data)
		"ouvre":
			p.open_doors(data)
		"fait":
			p.doing = NetTidy.text(data, 20)
		"geste":
			Jobs.show_on(p.body, NetTidy.text(data, 40))
		"salut":
			p.wave()
		"dit":
			var text := NetTidy.text(data, Chat.LONGEST)
			if text != "" and _calm(from):
				p.say(text)
				said.emit(p.title, p.color, text)
				Son.play("bip", -14.0, 1.6, "Interface")
				if text == Chat.PHRASES[2]:
					game.hud.toast("Pour rejoindre %s : touche %s." % [p.title, Controls.label("players")])
		"banc":
			_hear_bench(p, data)
		"donne":
			share.given(from, data)
		"cabosse":
			share.dented(from, data)
		"garee":
			share.street_settled(data)
		"ciel":
			if from == NetLink.HOST and data is Dictionary:
				_set_sky(data)
		_:
			contest.hear(from, kind, data)
