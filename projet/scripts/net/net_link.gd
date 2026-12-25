class_name NetLink
extends Node
## Liaison entre amis : l'un héberge, les autres se connectent à lui (ENet, en UDP) et il relaie.
## Voie 0 : messages sûrs et dans l'ordre. Voie 1 : positions, une position perdue est simplement oubliée.
## Voie 2 : horloge commune et temps de réponse.
## Rien de ce qui arrive n'est exécuté : ce ne sont que des nombres, des textes et des listes, vérifiés ensuite.

signal opened                                    # partie ouverte (hôte) ou rejointe (invité)
signal closed(reason: String)                    # liaison terminée ; "" quand on l'a voulu
signal player_in(id: int)
signal player_out(id: int, reason: String)
signal message(from: int, kind: String, data: Variant)
signal state(from: int, bytes: PackedByteArray)

const PROTOCOL := 2
const PORT := 24545
const MAX_PLAYERS := 8
const ALL := 0
const HOST := 1
const WAIT := 8.0                                # secondes laissées à une connexion pour aboutir
const SILENCE := "Personne n'a répondu."
const BIGGEST := 262144

const LEFT := 1
const REFUSED := 2
const KICKED := 3
const SHUT := 4

var mode := "off"                                # off, host, calling (invité qui appelle), guest
var me := 0
var key := ""                                    # laissez-passer de la partie
var cards := {}                                  # joueur -> sa fiche (nom, personnage, voiture)
var pings := {}                                  # joueur -> aller-retour en millièmes de seconde
var port := 0
var version := GameVersion.ONLINE

var _enet: ENetConnection
var _peers := {}                                 # joueur -> ENetPacketPeer (chez un invité : l'hôte seulement)
var _ids := {}                                   # numéro interne d'un ENetPacketPeer -> joueur
var _strangers := {}                             # connectés qui ne se sont pas encore présentés -> âge
var _heard := {}                                 # joueur -> dernier signe de vie
var _lines: Array = []                           # chez l'invité qui appelle : une prise réseau par adresse essayée
var _waiting := 0.0
var _card := {}
var _banned := {}
var _refusal := ""
var _offset := 0.0                               # horloge de l'hôte moins la mienne
var _synced := false
var _samples: Array = []
var _next_ping := 0.0
var _pinged := 0
var _late: Array = []                            # essais seulement : paquets retenus pour simuler un mauvais réseau
var _lag := PackedFloat64Array()                 # retard, variation (ms), part perdue


func _init() -> void:
	process_priority = -100
	process_mode = Node.PROCESS_MODE_ALWAYS
	var fake := OS.get_environment("RG_RETARD")
	if fake != "":
		_lag = fake.split_floats(",")


func online() -> bool:
	return mode == "host" or mode == "guest"


func hosting() -> bool:
	return mode == "host"


## Tous les joueurs présents sauf moi.
func others() -> Array:
	return cards.keys().filter(func(id: int) -> bool: return id != me)


func ping_of(id: int) -> int:
	return int(pings.get(id, 0))


## Horloge commune à tous les joueurs, en millièmes de seconde.
func now() -> float:
	return Time.get_ticks_usec() * 0.001 + _offset


# --- Ouvrir, appeler, quitter --------------------------------------------------------------

## Ouvre une partie. "wanted" : port déjà connu de la box, à reprendre tel quel.
func host(card: Dictionary, wanted := PORT) -> Error:
	leave()
	_enet = _plug(free_port(wanted), MAX_PLAYERS + 24)
	if _enet == null:
		return ERR_CANT_CREATE
	port = _enet.get_local_port()
	mode = "host"
	me = HOST
	_offset = 0.0
	_synced = true
	cards = {HOST: card}
	opened.emit()
	return OK


## Première prise libre à partir de ce numéro ; 0 si aucune.
static func free_port(wanted: int, tries := 12) -> int:
	for k in tries:
		var trial := PacketPeerUDP.new()
		if trial.bind(wanted + k, "*") == OK:
			trial.close()
			return wanted + k
	return 0


func _plug(local_port: int, peers: int) -> ENetConnection:
	var e := ENetConnection.new()
	if e.create_host_bound("*", local_port, peers, 3) != OK:
		return null
	e.compress(ENetConnection.COMPRESS_RANGE_CODER)
	return e


## Appelle un hôte à toutes ses adresses connues à la fois : la première qui répond gagne.
## Une adresse est un texte, ou [texte, port local à employer, secondes à attendre avant d'appeler].
func join(addresses: Array, pass_key: String, card: Dictionary, patience := WAIT) -> Error:
	leave()
	mode = "calling"
	key = pass_key
	_card = card
	_waiting = patience
	for a in addresses:
		var spot := split_address(a[0] if a is Array else a)
		if spot.is_empty() or _lines.size() >= 10 or _lines.any(func(l: Dictionary) -> bool: return l.spot == spot):
			continue
		_lines.append({"spot": spot, "port": int(a[1]) if a is Array else 0, "enet": null, "peer": null, "wait": float(a[2]) if a is Array else 0.0})
	if _lines.is_empty():
		_forget()
		return ERR_INVALID_PARAMETER
	return OK


## Rappelle sans se lasser : le passage ne s'ouvre parfois qu'au deuxième ou au troisième essai.
func _dial(delta: float) -> void:
	for line in _lines:
		line.wait -= delta
		if line.wait > 0.0:
			continue
		line.wait = 3.0
		if line.enet != null:
			line.enet.destroy()
		line.enet = _plug(line.port, 4)
		if line.enet == null and line.port != 0:
			line.port = 0
			line.enet = _plug(0, 4)
		if line.enet != null:
			line.peer = line.enet.connect_to_host(line.spot[0], line.spot[1], 3)
			line.enet.flush()


func _hear_lines() -> void:
	for line in _lines:
		if line.enet == null:
			continue
		for turn in 8:
			var event: Array = line.enet.service()
			if event[0] == ENetConnection.EVENT_CONNECT and event[1] == line.peer:
				_enet = line.enet
				port = _enet.get_local_port()
				for other in _lines:
					if other != line and other.enet != null:
						other.enet.destroy()
				_lines = []
				_connected(event[1])
				return
			if event[0] == ENetConnection.EVENT_NONE or event[0] == ENetConnection.EVENT_ERROR:
				break


## Petit paquet vide envoyé depuis le port du jeu : il ouvre le passage dans la box pour celui qui va répondre.
func knock(address: String) -> void:
	var spot := split_address(address)
	if _enet != null and not spot.is_empty():
		_enet.socket_send(spot[0], spot[1], PackedByteArray([0]))


func send_from_port(ip: String, to_port: int, bytes: PackedByteArray) -> void:
	if _enet != null:
		_enet.socket_send(ip, to_port, bytes)


static func split_address(address: String) -> Array:
	var cut := address.rfind(":")
	if cut < 0:
		return []
	var ip := address.left(cut).trim_prefix("[").trim_suffix("]")
	var number := address.substr(cut + 1).to_int()
	if not ip.is_valid_ip_address() or number < 1024 or number > 65535:
		return []
	return [ip, number]


func leave() -> void:
	if _enet != null:
		for p: ENetPacketPeer in _peers.values():
			if p.is_active():
				p.peer_disconnect_now(SHUT if mode == "host" else LEFT)
	_forget()


func _forget() -> void:
	if _enet != null:
		_enet.destroy()
	_enet = null
	for line in _lines:
		if line.enet != null:
			line.enet.destroy()
	_lines = []
	mode = "off"
	me = 0
	key = ""
	port = 0
	cards = {}
	pings = {}
	_peers = {}
	_ids = {}
	_strangers = {}
	_heard = {}
	_banned = {}
	_refusal = ""
	_offset = 0.0
	_synced = false
	_samples = []
	_next_ping = 0.0
	_pinged = 0
	_late = []


## Tout s'arrête sans qu'on l'ait demandé.
func _drop(reason: String) -> void:
	_forget()
	closed.emit(reason)


## L'hôte écarte un joueur ; il ne pourra pas revenir dans cette partie.
func kick(id: int) -> void:
	if mode != "host" or not _peers.has(id):
		return
	_banned[str(cards[id].get("carte", ""))] = true
	(_peers[id] as ENetPacketPeer).peer_disconnect_later(KICKED)
	_gone(id, "a été écarté de la partie")


func _exit_tree() -> void:
	leave()


# --- Envois --------------------------------------------------------------------------------------

static func pack(to: int, from: int, kind: String, data: Variant) -> PackedByteArray:
	var body := var_to_bytes([kind, data])
	var head := PackedByteArray([to, from, 0])
	if body.size() > 700:
		var small := body.compress(FileAccess.COMPRESSION_ZSTD)
		if small.size() < body.size():
			head[2] = 1
			head.resize(7)
			head.encode_u32(3, body.size())
			body = small
	head.append_array(body)
	return head


static func unpack(bytes: PackedByteArray) -> Array:
	var body := PackedByteArray()
	if bytes[2] == 1 and bytes.size() > 7:
		var size := bytes.decode_u32(3)
		if size > BIGGEST:
			return []
		body = bytes.slice(7).decompress(size, FileAccess.COMPRESSION_ZSTD)
	elif bytes[2] == 0:
		body = bytes.slice(3)
	if body.size() < 8:
		return []
	var out: Variant = bytes_to_var(body)            # sans objets : aucun code ne peut arriver par là
	if out is Array and out.size() == 2 and out[0] is String:
		return out
	return []


## Message sûr. Un invité passe par l'hôte, qui fait suivre.
func send(kind: String, data: Variant = null, to := ALL) -> void:
	if not online() or to == me:
		return
	_post(pack(to, me, kind, data), to, 0, ENetPacketPeer.FLAG_RELIABLE)


## Position ou état qui change sans cesse : le suivant remplacera celui-ci s'il se perd.
func stream(bytes: PackedByteArray, to := ALL) -> void:
	if not online() or to == me:
		return
	var out := PackedByteArray([to, me])
	out.append_array(bytes)
	_post(out, to, 1, 0)


func _post(bytes: PackedByteArray, to: int, channel: int, flags: int) -> void:
	for id in _peers:
		var peer: ENetPacketPeer = _peers[id]
		if mode == "guest" or to == ALL or to == id:
			_give(peer, channel, bytes, flags)


## Une connexion peut se couper entre deux instants : on n'envoie qu'à qui est encore là.
func _give(peer: ENetPacketPeer, channel: int, bytes: PackedByteArray, flags: int) -> void:
	if peer.get_state() == ENetPacketPeer.STATE_CONNECTED:
		peer.send(channel, bytes, flags)


func flush() -> void:
	if _enet != null:
		_enet.flush()


## Ma fiche a changé (nom, personnage) : l'hôte la garde pour ceux qui arriveront plus tard.
func update_card(values: Dictionary) -> void:
	if online():
		(cards[me] as Dictionary).merge(values, true)
		send("fiche", values)


# --- Réception -------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if mode == "calling":
		_waiting -= delta
		if _waiting <= 0.0:
			_drop(SILENCE)
			return
		if _enet == null:
			_dial(delta)
			_hear_lines()
	if _enet == null:
		return
	for turn in 400:
		var event := _enet.service()
		var kind: int = event[0]
		if kind == ENetConnection.EVENT_NONE:
			break
		if kind == ENetConnection.EVENT_ERROR:
			_drop("Le réseau de l'ordinateur ne répond plus.")
			return
		var peer: ENetPacketPeer = event[1]
		match kind:
			ENetConnection.EVENT_CONNECT:
				_connected(peer)
			ENetConnection.EVENT_DISCONNECT:
				if _lag.is_empty():
					_disconnected(peer, event[2])
				else:
					_hold(peer, -1, PackedByteArray([event[2] & 255]))
			ENetConnection.EVENT_RECEIVE:
				var bytes := peer.get_packet()
				if _lag.is_empty():
					_receive(peer, event[3], bytes)
				else:
					_hold(peer, event[3], bytes)
		if _enet == null:
			return
	_release_late()
	if _enet == null:
		return
	for peer: ENetPacketPeer in _strangers.keys():
		_strangers[peer] += delta
		if _strangers[peer] > 6.0:
			_strangers.erase(peer)
			if peer.is_active():
				peer.peer_disconnect(REFUSED)
	_next_ping -= delta
	if _next_ping <= 0.0 and online():
		_beat()


func _connected(peer: ENetPacketPeer) -> void:
	peer.set_timeout(32, 6000, 14000)
	# Quand le délai grimpe d'un coup (Wi-Fi), la liaison jetait jusqu'à la moitié des positions : ici, elle les envoie toutes.
	peer.throttle_configure(5000, ENetPacketPeer.PACKET_THROTTLE_SCALE, 0)
	if mode == "host":
		_strangers[peer] = 0.0
		return
	if mode != "calling" or not _peers.is_empty():
		peer.peer_disconnect(REFUSED)                # personne n'a à appeler un invité
		return
	_waiting = maxf(_waiting, 8.0)
	_peers[HOST] = peer
	_ids[peer.get_instance_id()] = HOST
	peer.send(0, pack(HOST, 0, "salut", {"v": version, "p": PROTOCOL, "cle": key, "fiche": _card}), ENetPacketPeer.FLAG_RELIABLE)


func _disconnected(peer: ENetPacketPeer, code: int) -> void:
	_strangers.erase(peer)
	if mode == "host":
		var id: int = _ids.get(peer.get_instance_id(), 0)
		if id != 0:
			_gone(id, "a quitté la partie" if code == LEFT else "a perdu la connexion")
		return
	if _peers.get(HOST) != peer:
		return
	if _refusal != "":
		_drop(_refusal)
	elif code == KICKED:
		_drop("L'hôte t'a retiré de la partie.")
	elif code == SHUT:
		_drop("L'hôte a fermé la partie.")
	else:
		_drop("La connexion avec l'hôte est perdue.")


func _gone(id: int, reason: String) -> void:
	var peer: ENetPacketPeer = _peers[id]
	_peers.erase(id)
	_ids.erase(peer.get_instance_id())
	pings.erase(id)
	send("sort", [id, reason])
	player_out.emit(id, reason)
	cards.erase(id)


func _receive(peer: ENetPacketPeer, channel: int, bytes: PackedByteArray) -> void:
	if bytes.size() < 3:
		return
	var from: int = _ids.get(peer.get_instance_id(), 0)
	if channel == 2:
		if from != 0:
			_clock(from, bytes)
		return
	if mode == "host":
		if from == 0:
			if channel == 0:
				_welcome(peer, bytes)
			return
		_heard[from] = Time.get_ticks_msec()
		bytes[1] = from                              # l'identité annoncée ne compte pas : c'est la connexion qui parle
		var to := bytes[0]
		if to != HOST:
			for id in _peers:
				if id != from and (to == ALL or to == id):
					_give(_peers[id], channel, bytes, ENetPacketPeer.FLAG_RELIABLE if channel == 0 else 0)
			if to != ALL:
				return
	elif from == 0:
		return
	else:
		from = bytes[1]
	if channel == 1:
		if cards.has(from):
			state.emit(from, bytes.slice(2))
		return
	var content := unpack(bytes)
	if not content.is_empty():
		_told(from, content[0], content[1])


## Un inconnu se présente : même version du jeu, bon laissez-passer, et il reste de la place ?
func _welcome(peer: ENetPacketPeer, bytes: PackedByteArray) -> void:
	var content := unpack(bytes)
	if content.is_empty() or content[0] != "salut" or not content[1] is Dictionary:
		return
	var d: Dictionary = content[1]
	var card: Dictionary = d["fiche"] if d.get("fiche") is Dictionary else {}
	var no := ""
	if str(d.get("p")) != str(PROTOCOL) or str(d.get("v")) != version:
		no = "Vous n'avez pas la même version du jeu : la partie est en %s, toi en %s." % [version, str(d.get("v")).left(12)]
	elif str(d.get("cle")) != key:
		no = "Ce n'est pas le bon code pour cette partie."
	elif _banned.has(str(card.get("carte", ""))):
		no = "L'hôte t'a retiré de cette partie."
	if no == "":
		_forget_ghost(str(card.get("carte", "")))
	if no == "" and cards.size() >= MAX_PLAYERS:
		no = "La partie est complète : %d joueurs." % MAX_PLAYERS
	_strangers.erase(peer)
	if no != "":
		peer.send(0, pack(0, HOST, "refus", no), ENetPacketPeer.FLAG_RELIABLE)
		peer.peer_disconnect_later(REFUSED)
		return
	var id := 2
	while cards.has(id):
		id += 1
	peer.send(0, pack(id, HOST, "bienvenue", {"moi": id, "fiches": cards}), ENetPacketPeer.FLAG_RELIABLE)
	send("entre", [id, card])
	_peers[id] = peer
	_ids[peer.get_instance_id()] = id
	cards[id] = card
	player_in.emit(id)


## Il revient après une coupure que je n'avais pas encore remarquée : son ancienne place se libère.
func _forget_ghost(badge: String) -> void:
	for id: int in _peers.keys():
		if badge != "" and str(cards[id].get("carte", "")) == badge and Time.get_ticks_msec() - int(_heard.get(id, 0)) > 1500:
			var peer: ENetPacketPeer = _peers[id]
			_gone(id, "se reconnecte")
			peer.peer_disconnect(REFUSED)


func _told(from: int, kind: String, data: Variant) -> void:
	if mode == "calling":
		if kind == "refus":
			_refusal = str(data).left(200)
		elif kind == "bienvenue" and data is Dictionary and data.get("fiches") is Dictionary:
			mode = "guest"
			me = clampi(int(data.get("moi", 2)), 2, MAX_PLAYERS)
			for id in data["fiches"]:
				if id is int and data["fiches"][id] is Dictionary:
					cards[id] = data["fiches"][id]
			cards[me] = _card
			_next_ping = 0.0
			opened.emit()
			for id in others():
				player_in.emit(id)
		return
	if mode == "guest" and from == HOST:
		if kind == "entre" and data is Array and data.size() == 2 and data[0] is int and data[1] is Dictionary:
			cards[data[0]] = data[1]
			player_in.emit(data[0])
			return
		if kind == "sort" and data is Array and data.size() == 2 and cards.has(data[0]):
			var id: int = data[0]
			pings.erase(id)
			player_out.emit(id, str(data[1]).left(60))
			cards.erase(id)
			return
	if not cards.has(from):
		return
	if kind == "fiche":
		if data is Dictionary:
			(cards[from] as Dictionary).merge(data, true)
		message.emit(from, kind, data)
		return
	message.emit(from, kind, data)


# --- Horloge commune ---------------------------------------------------------------------------------

func _beat() -> void:
	if mode == "guest":
		_pinged += 1
		_next_ping = 0.25 if _pinged < 12 else 2.0
		var b := PackedByteArray([HOST, me, 1])
		b.resize(11)
		b.encode_double(3, Time.get_ticks_usec() * 0.001)
		_give(_peers[HOST], 2, b, ENetPacketPeer.FLAG_UNSEQUENCED)
		return
	_next_ping = 2.0
	var out := PackedByteArray([ALL, HOST, 3])
	for id in _peers:
		var peer: ENetPacketPeer = _peers[id]
		pings[id] = int(peer.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
		var at := out.size()
		out.resize(at + 3)
		out[at] = id
		out.encode_u16(at + 1, mini(int(pings[id]), 65535))
	for id in _peers:
		_give(_peers[id], 2, out, ENetPacketPeer.FLAG_UNSEQUENCED)


func _clock(from: int, bytes: PackedByteArray) -> void:
	var here := Time.get_ticks_usec() * 0.001
	match bytes[2]:
		1 when mode == "host" and bytes.size() == 11:
			var b := bytes.duplicate()
			b[0] = from
			b[1] = HOST
			b[2] = 2
			b.resize(19)
			b.encode_double(11, here)
			_give(_peers[from], 2, b, ENetPacketPeer.FLAG_UNSEQUENCED)
		2 when mode == "guest" and bytes.size() == 19:
			var trip := here - bytes.decode_double(3)
			if trip < 0.0 or trip > 3000.0:
				return
			_samples.append([trip, bytes.decode_double(11) + trip * 0.5 - here])
			if _samples.size() > 10:
				_samples.pop_front()
			# l'aller-retour le plus court est le plus fiable : ni file d'attente, ni image en retard
			var best: Array = _samples[0]
			for s: Array in _samples:
				if s[0] < best[0]:
					best = s
			if not _synced or absf(best[1] - _offset) > 120.0:
				_offset = best[1]
				_synced = true
			else:
				_offset += (best[1] - _offset) * (0.5 if _pinged < 12 else 0.15)
		3 when mode == "guest":
			for at in range(3, bytes.size() - 2, 3):
				pings[int(bytes[at])] = bytes.decode_u16(at + 1)


# --- Mauvais réseau simulé, pour les essais ------------------------------------------------------------

func _hold(peer: ENetPacketPeer, channel: int, bytes: PackedByteArray) -> void:
	if channel > 0 and randf() < _lag[2]:
		return
	var due := Time.get_ticks_usec() * 0.001 + _lag[0] + randf() * _lag[1]
	if channel <= 0:
		for row: Array in _late:
			if row[2] <= 0 and row[1] == peer:
				due = maxf(due, row[0])                  # les messages sûrs restent dans l'ordre
	_late.append([due, peer, channel, bytes])


func _release_late() -> void:
	if _late.is_empty():
		return
	var here := Time.get_ticks_usec() * 0.001
	var ready_ones := _late.filter(func(row: Array) -> bool: return row[0] <= here)
	_late = _late.filter(func(row: Array) -> bool: return row[0] > here)
	for row: Array in ready_ones:
		if _enet == null:
			return
		if row[2] < 0:
			_disconnected(row[1], row[3][0])
		else:
			_receive(row[1], row[2], row[3])
