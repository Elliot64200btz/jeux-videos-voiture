class_name LanScout
extends Node
## Parties ouvertes à la maison, sur le même réseau : celui qui cherche appelle à la cantonade, les hôtes répondent.
## Aucun code à taper, et rien ne sort de la maison.

signal changed

const PORTS := [24550, 24551, 24552, 24553]
const HELLO := "RG?1"

var rooms: Array = []                            # {name, players, version, address, key}
var info := Callable()                           # chez l'hôte : ce qu'il répond

var _ear: PacketPeerUDP
var _mouth: PacketPeerUDP
var _call_time := 0.0
var _seen := {}                                  # adresse -> [fiche, âge]


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Hôte : répond à ceux qui cherchent.
func answer(card: Callable) -> void:
	stop()
	info = card
	for p in PORTS:
		_ear = PacketPeerUDP.new()
		if _ear.bind(p, "0.0.0.0") == OK:
			return
	_ear = null


## Invité : cherche tant que l'écran est ouvert.
func search() -> void:
	stop()
	_mouth = PacketPeerUDP.new()
	if _mouth.bind(0, "0.0.0.0") != OK:
		_mouth = null
		return
	_mouth.set_broadcast_enabled(true)
	_call_time = 0.0


func stop() -> void:
	if _ear != null:
		_ear.close()
	if _mouth != null:
		_mouth.close()
	_ear = null
	_mouth = null
	_seen = {}
	rooms = []


func _exit_tree() -> void:
	stop()


func _process(delta: float) -> void:
	if _ear != null:
		while _ear.get_available_packet_count() > 0:
			var ask := _ear.get_packet()
			if ask.get_string_from_utf8() != HELLO or not info.is_valid():
				continue
			_ear.set_dest_address(_ear.get_packet_ip(), _ear.get_packet_port())
			_ear.put_packet(var_to_bytes(info.call()))
	if _mouth == null:
		return
	_call_time -= delta
	if _call_time <= 0.0:
		_call_time = 1.0
		var targets := ["255.255.255.255", "127.0.0.1"]
		for ip in IP.get_local_addresses():
			if not ip.contains(":") and not ip.begins_with("127.") and not ip.begins_with("169.254."):
				targets.append(ip.left(ip.rfind(".")) + ".255")
		for t in targets:
			for p in PORTS:
				_mouth.set_dest_address(t, p)
				_mouth.put_packet(HELLO.to_utf8_buffer())
	var before := _seen.size()
	while _mouth.get_available_packet_count() > 0:
		var bytes := _mouth.get_packet()
		if bytes.size() > 1200:
			continue
		var d: Variant = bytes_to_var(bytes)
		if not d is Dictionary or not d.get("port") is int:
			continue
		var who := "%s:%d" % [_mouth.get_packet_ip(), d["port"]]
		_seen[str(d.get("key", who))] = [{"name": str(d.get("name", "?")).left(20), "players": int(d.get("players", 1)), "version": str(d.get("version", "")).left(12),
			"address": who, "key": str(d.get("key", "")).left(40)}, 0.0]
	for k in _seen.keys():
		_seen[k][1] += delta
		if _seen[k][1] > 4.0:
			_seen.erase(k)
	var list := _seen.values().map(func(row: Array) -> Dictionary: return row[0])
	if _seen.size() != before or str(list) != str(rooms):
		rooms = list
		changed.emit()
