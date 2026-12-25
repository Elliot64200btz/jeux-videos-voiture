class_name Rendezvous
extends Node
## Fait se rencontrer deux box Internet grâce au code de la partie. Le jeu, lui, circule ensuite en direct entre joueurs.
##  1. Chacun demande à un service public (STUN) sous quelle adresse Internet sa box le montre.
##  2. L'hôte demande aussi à sa box d'ouvrir un port le temps de la partie (UPnP), si elle l'accepte.
##  3. Les adresses, chiffrées avec le code, sont déposées sur un service de messages gratuit (ntfy.sh) :
##     sans le code, elles sont illisibles, et il les oublie au bout de quelques heures.
##  4. Les deux côtés s'appellent en même temps : chaque box croit alors que c'est elle qui a téléphoné.

signal probed(port: int)                         # adresses connues : ce port est libre, le jeu peut l'ouvrir
signal published                                 # le code fonctionne
signal host_found(calls: Array)                  # chez l'invité : [adresse de l'hôte, port local, secondes à attendre]
signal failed(reason: String)

const SERVICE := "https://ntfy.sh"
const STUNS := ["stun.cloudflare.com:3478", "stun.l.google.com:19302"]
const LETTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ"       # ni I ni O : on les confond avec 1 et 0
const LENGTH := 8

var link: NetLink
var code := ""
var role := ""                                   # hote, invite
var status := ""                                 # ce que l'écran peut dire pendant l'attente
var mine := {"box": [], "v4": [], "v6": [], "lan": []}   # mes adresses, par genre
var direct := false                              # la box a ouvert un port : tout le monde peut entrer
var strict := false                              # box qui change de port à chaque appel : les amis auront du mal à entrer
var reachable := false                           # le service de messages a bien reçu nos adresses

var _service := OS.get_environment("RG_RENDEZVOUS") if OS.get_environment("RG_RENDEZVOUS") != "" else SERVICE
var _stun_names: Array = Array(OS.get_environment("RG_STUN").split(",")) if OS.get_environment("RG_STUN") != "" else STUNS
var _topic := ""
var _secret := PackedByteArray()
var _seal := PackedByteArray()
var _crypto := Crypto.new()
var _session := ""
var _port := 0
var _port6 := 0

# STUN
var _udp: PacketPeerUDP                          # chez l'hôte : le futur port du jeu, pour tout
var _udp6: PacketPeerUDP                         # chez l'invité : une prise à part pour l'IPv6
var _lookups: Array = []                         # recherches de noms en cours
var _stuns: Array = []                           # [adresse, port, demande envoyée]
var _seen := {}                                  # service -> adresse sous laquelle il nous voit
var _probe_time := 0.0
var _ask_time := 0.0
var _keep_time := 0.0

# box (UPnP)
var _thread: Thread
var _box: UPNP
var _box_port := 0
var _box_done := false
var _renew := 0.0

# messages
var _http: HTTPClient
var _asked := false
var _text := PackedByteArray()
var _since := ""
var _retry := 0.0
var _tries := 0
var _publish_time := 0.0
var _knocks: Array = []                          # [adresse, secondes restantes]
var _knock_time := 0.0
var _seen_guests := {}
var _step := ""                                  # sonde, attente_box, depot, ecoute, cherche, appel
var _round := 0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


static func new_code() -> String:
	var out := ""
	for b in Crypto.new().generate_random_bytes(LENGTH):
		out += LETTERS[b % LETTERS.length()]
	return out


## Ce que le joueur a tapé, mis au propre ; "" si ça ne peut pas être un code.
static func tidy(text: String) -> String:
	var out := ""
	for c in text.to_upper():
		if LETTERS.contains(c):
			out += c
	return out if out.length() == LENGTH else ""


static func pretty(text: String) -> String:
	return text.left(4) + "-" + text.substr(4)


static func _sha(bytes: PackedByteArray) -> PackedByteArray:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish()


## Du code naissent l'endroit du rendez-vous, la clé qui chiffre, celle qui signe et le laissez-passer.
func _derive() -> void:
	var h := (code + "|rendez-vous|1").to_utf8_buffer()
	for i in 12000:
		h = _sha(h)
	_topic = _sha(h + "lieu".to_utf8_buffer()).hex_encode().left(32)
	_secret = _sha(h + "cle".to_utf8_buffer())
	_seal = _sha(h + "sceau".to_utf8_buffer())
	_session = _sha(h + "entree".to_utf8_buffer()).hex_encode().left(24)


## Laissez-passer demandé par l'hôte à ceux qui se présentent.
func pass_key() -> String:
	return _session


func seal_letter(d: Dictionary) -> String:
	var body := JSON.stringify(d).to_utf8_buffer()
	var pad := 16 - body.size() % 16
	for i in pad:
		body.append(pad)
	var iv := _crypto.generate_random_bytes(16)
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_ENCRYPT, _secret, iv)
	var out := iv + aes.update(body)
	aes.finish()
	return Marshalls.raw_to_base64(out + _crypto.hmac_digest(HashingContext.HASH_SHA256, _seal, out).slice(0, 16))


func open_letter(text: String) -> Dictionary:
	var raw := Marshalls.base64_to_raw(text)
	if raw.size() < 48 or (raw.size() - 32) % 16 != 0:
		return {}
	var body := raw.slice(0, raw.size() - 16)
	if not _crypto.constant_time_compare(_crypto.hmac_digest(HashingContext.HASH_SHA256, _seal, body).slice(0, 16), raw.slice(raw.size() - 16)):
		return {}
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_DECRYPT, _secret, body.slice(0, 16))
	var plain := aes.update(body.slice(16))
	aes.finish()
	var pad := plain[-1]
	if pad < 1 or pad > 16:
		return {}
	var out: Variant = JSON.parse_string(plain.slice(0, plain.size() - pad).get_string_from_utf8())
	return out if out is Dictionary else {}


# --- Hôte et invité -----------------------------------------------------------------------------------

## Prépare une partie : le port est sondé, puis rendu au jeu (signal probed) ; le code marche au signal published.
func open_room(wanted: int, known_code := "") -> void:
	role = "hote"
	code = known_code if known_code != "" else new_code()
	_derive()
	status = "Je cherche ton adresse Internet…"
	_start_probe(wanted)
	_thread = Thread.new()
	_thread.start(_open_box.bind(_port))


func call_room(room_code: String) -> void:
	role = "invite"
	code = room_code
	_round = 0
	_derive()
	status = "Je cherche la partie…"
	_start_probe(0)


## Personne n'a répondu : nouvelle prise, nouvelle annonce, et cette fois on frappe le premier (voir calls_for).
## Renvoie faux quand tout a été essayé.
func second_try() -> bool:
	if role != "invite" or _round > 0:
		return false
	_round = 1
	status = "Toujours rien, j'essaie autrement…"
	_start_probe(0)
	return true


func _start_probe(wanted: int) -> void:
	_step = "sonde"
	_seen = {}
	_stuns = []
	mine = {"box": [], "v4": [], "v6": [], "lan": []}
	strict = false
	_udp = PacketPeerUDP.new()
	if role == "hote":
		_port = NetLink.free_port(wanted)
		if _udp.bind(_port, "*") != OK:
			_port = 0
	else:
		_port = _udp.get_local_port() if _udp.bind(0, "0.0.0.0") == OK else 0
		_udp6 = PacketPeerUDP.new()
		_port6 = 0
		if _has_ipv6() and _udp6.bind(0, "::") == OK:
			_port6 = _udp6.get_local_port()
	_probe_time = 0.0
	_ask_time = 0.0
	for entry: String in _stun_names:
		var cut := entry.rfind(":")
		var host_name := entry.left(cut)
		var number := entry.substr(cut + 1).to_int()
		if host_name.is_valid_ip_address():
			_stuns.append([host_name, number, PackedByteArray(), entry])
			continue
		for kind in [IP.TYPE_IPV4, IP.TYPE_IPV6]:
			if kind == IP.TYPE_IPV4 or _has_ipv6():
				_lookups.append([IP.resolve_hostname_queue_item(host_name, kind), number, entry + ("" if kind == IP.TYPE_IPV4 else "/6")])


static func _has_ipv6() -> bool:
	for ip in IP.get_local_addresses():
		if ip.contains(":") and (ip.begins_with("2") or ip.begins_with("3")):
			return true
	return false


static func _question() -> PackedByteArray:
	var b := PackedByteArray([0, 1, 0, 0, 0x21, 0x12, 0xA4, 0x42])
	b.append_array(Crypto.new().generate_random_bytes(12))
	return b


## Réponse d'un service STUN : l'adresse sous laquelle il nous a vus, ou "".
static func _answer(b: PackedByteArray) -> String:
	if b.size() < 20 or b[0] != 1 or b[1] != 1:
		return ""
	var at := 20
	while at + 4 <= b.size():
		var kind := (b[at] << 8) | b[at + 1]
		var size := (b[at + 2] << 8) | b[at + 3]
		if (kind == 0x0020 or kind == 0x0001) and at + 4 + size <= b.size() and size >= 8:
			var veil := kind == 0x0020
			var number := (b[at + 6] << 8) | b[at + 7]
			if veil:
				number ^= 0x2112
			if b[at + 5] == 1:
				var parts: Array = []
				for i in 4:
					parts.append(str(b[at + 8 + i] ^ (b[4 + i] if veil else 0)))
				return "%s:%d" % [".".join(parts), number]
			if b[at + 5] == 2 and size >= 20:
				var words: Array = []
				for i in range(0, 16, 2):
					words.append("%x" % (((b[at + 8 + i] ^ (b[4 + i] if veil else 0)) << 8) | (b[at + 9 + i] ^ (b[5 + i] if veil else 0))))
				return "[%s]:%d" % [":".join(words), number]
		at += 4 + size + (4 - size % 4) % 4
	return ""


func _probe(delta: float) -> void:
	_probe_time += delta
	_ask_time -= delta
	for row: Array in _lookups.duplicate():
		var state := IP.get_resolve_item_status(row[0])
		if state == IP.RESOLVER_STATUS_WAITING:
			continue
		if state == IP.RESOLVER_STATUS_DONE:
			var ip := IP.get_resolve_item_address(row[0])
			if ip.is_valid_ip_address():
				_stuns.append([ip, row[1], PackedByteArray(), row[2]])
				_ask_time = 0.0
		IP.erase_resolve_item(row[0])
		_lookups.erase(row)
	if _ask_time <= 0.0:
		_ask_time = 0.4
		for s: Array in _stuns:
			var socket := _udp6 if role == "invite" and (s[0] as String).contains(":") else _udp
			if not _seen.has(s[3]) and socket != null and socket.is_bound():
				s[2] = _question()
				socket.set_dest_address(s[0], s[1])
				socket.put_packet(s[2])
	for socket: PacketPeerUDP in [_udp, _udp6]:
		while socket != null and socket.is_bound() and socket.get_available_packet_count() > 0:
			var b := socket.get_packet()
			for s: Array in _stuns:
				if (s[2] as PackedByteArray).size() == 20 and b.slice(8, 20) == (s[2] as PackedByteArray).slice(8, 20):
					var seen := _answer(b)
					if seen != "":
						_seen[s[3]] = seen
	var all := _lookups.is_empty() and not _stuns.is_empty() and _seen.size() == _stuns.size()
	if all or _probe_time > (2.4 if not _seen.is_empty() else 3.6):
		_probe_over()


func _probe_over() -> void:
	_udp.close()
	_udp = null
	if _udp6 != null:
		_udp6.close()
		_udp6 = null
	for row: Array in _lookups:
		IP.erase_resolve_item(row[0])
	_lookups = []
	for a: String in _seen.values():
		var kind := "v6" if a.begins_with("[") else "v4"
		if not a in mine[kind]:
			mine[kind].append(a)
	strict = mine.v4.size() > 1
	for ip in local_addresses():
		mine.lan.append(ip + ":%d" % _port if not ip.contains(":") else "[%s]:%d" % [ip, _port])
	_keep_time = 12.0
	if role == "hote":
		_step = "attente_box"
		status = "Je prépare le code…"
		probed.emit(_port)
	else:
		_step = "cherche"
		_tries = 0
		_look_up()


## Adresses de cet ordinateur sur son réseau, celles d'un réseau privé virtuel comprises.
static func local_addresses() -> Array:
	var out: Array = []
	for ip in IP.get_local_addresses():
		if ip.contains(":"):
			if (ip.begins_with("2") or ip.begins_with("3")) and out.size() < 8:
				out.append(ip)
		elif not ip.begins_with("127.") and not ip.begins_with("169.254.") and not ip.begins_with("0."):
			out.push_front(ip)
	return out.slice(0, 7)


# --- La box de l'hôte (dans un fil à part : elle met deux ou trois secondes à répondre) ----------------------

func _open_box(p: int) -> Dictionary:
	var box := UPNP.new()
	if box.discover(2200, 2, "InternetGatewayDevice") != UPNP.UPNP_RESULT_SUCCESS:
		return {}
	var gate := box.get_gateway()
	if gate == null or not gate.is_valid_gateway():
		return {}
	var ip := box.query_external_address()
	for outside in [p, p + 13, p + 101]:
		for seconds in [7200, 0]:
			if box.add_port_mapping(outside, p, "Jeu entre amis", "UDP", seconds) == UPNP.UPNP_RESULT_SUCCESS:
				return {"box": box, "ip": ip, "port": outside}
	return {}


func _box_answered() -> void:
	var found: Variant = _thread.wait_to_finish()
	_thread = null
	_box_done = true
	if not found is Dictionary or (found as Dictionary).is_empty():
		return
	_box = found["box"]
	_box_port = found["port"]
	_renew = 3000.0
	var ip: String = found["ip"]
	if ip.is_valid_ip_address() and is_public(ip):
		mine.box = ["%s:%d" % [ip, _box_port]]
		direct = mine.v4.is_empty() or mine.v4.any(func(a: String) -> bool: return a.begins_with(ip + ":"))
		_publish_time = 0.0                          # le code était peut-être déjà déposé sans elle


static func is_public(ip: String) -> bool:
	if ip.contains(":"):
		return true
	var p := ip.split(".")
	var a := p[0].to_int()
	var b := p[1].to_int()
	return not (a == 10 or a == 127 or a == 0 or (a == 192 and b == 168) or (a == 172 and b >= 16 and b < 32) or (a == 100 and b >= 64 and b < 128) or (a == 169 and b == 254))


## Referme le port de la box. Appelé à la fin de la partie, et au plus tard quand le jeu se ferme.
func _close_box() -> void:
	if _thread != null:
		var found: Variant = _thread.wait_to_finish()
		_thread = null
		if found is Dictionary and not (found as Dictionary).is_empty():
			_box = found["box"]
			_box_port = found["port"]
	if _box != null:
		_box.delete_port_mapping(_box_port, "UDP")
		_box = null


# --- Service de messages ----------------------------------------------------------------------------------------

func _post(d: Dictionary, done: Callable) -> void:
	var r := HTTPRequest.new()
	r.timeout = 9.0
	add_child(r)
	r.request_completed.connect(func(result: int, http_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		r.queue_free()
		var id := ""
		if result == HTTPRequest.RESULT_SUCCESS and http_code == 200:
			var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
			id = str(parsed.get("id", "")) if parsed is Dictionary else ""
		if done.is_valid():
			done.call(id, http_code))
	if r.request("%s/%s" % [_service, _topic], ["Firebase: no", "Priority: min"], HTTPClient.METHOD_POST, seal_letter(d)) != OK:
		r.queue_free()
		if done.is_valid():
			done.call.call_deferred("", 0)


func _publish() -> void:
	_step = "depot"
	_publish_time = 3.0 * 3600.0
	_post({"r": "h", "a": mine, "v": link.version}, func(id: String, _http_code: int) -> void:
		if role != "hote" or _step == "":
			return
		if id == "":
			_tries += 1
			if _tries < 4:
				_step = "depot_rate"
				_retry = 2.0
				return
			if reachable:
				_step = "ecoute"                     # simple rappel manqué : l'annonce précédente vaut encore
				return
			_step = "seul"
			failed.emit("Internet ne répond pas : seuls les amis sur le même réseau que toi peuvent te rejoindre.")
			return
		_step = "ecoute"
		status = ""
		if not reachable:
			reachable = true
			_since = id
			published.emit())


## L'invité lit ce que l'hôte a déposé sous ce code.
func _look_up() -> void:
	var r := HTTPRequest.new()
	r.timeout = 9.0
	add_child(r)
	r.request_completed.connect(func(result: int, http_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		r.queue_free()
		if role != "invite" or _step != "cherche":
			return
		if result != HTTPRequest.RESULT_SUCCESS or http_code != 200:
			_tries += 1
			if _tries < 3:
				_retry = 1.5
				_step = "cherche_encore"
			else:
				failed.emit("Internet ne répond pas. Vérifie ta connexion, puis réessaie.")
			return
		var last := {}
		for line in body.get_string_from_utf8().split("\n", false):
			var d := _letter(line)
			if d.get("r") in ["h", "x"]:
				last = d
		if last.is_empty():
			_tries += 1
			if _tries < 3:
				_retry = 2.5                         # l'hôte est peut-être en train d'ouvrir
				_step = "cherche_encore"
			else:
				failed.emit("Aucune partie ouverte avec ce code. Vérifie les lettres avec ton ami.")
			return
		if last["r"] == "x":
			failed.emit("Cette partie est terminée. Demande un nouveau code à ton ami.")
			return
		_step = "appel"
		status = "Partie trouvée, je me connecte…"
		_post({"r": "i", "a": {"v4": mine.v4, "v6": mine.v6}, "i": randi()}, Callable())
		host_found.emit(calls_for(last.get("a"))))
	if r.request("%s/%s/json?poll=1&since=all" % [_service, _topic]) != OK:
		r.queue_free()
		failed.emit("Internet ne répond pas. Vérifie ta connexion, puis réessaie.")


## Une ligne du service : le message déposé, déchiffré ; vide si elle ne nous concerne pas.
func _letter(line: String) -> Dictionary:
	var row: Variant = JSON.parse_string(line)
	if not row is Dictionary or row.get("event") != "message":
		return {}
	_since = str(row.get("id", _since))
	return open_letter(str(row.get("message", "")))


static func clean_addresses(list: Variant, most := 4) -> Array:
	var out: Array = []
	if list is Array:
		for a in list:
			if a is String and out.size() < most and not NetLink.split_address(a).is_empty():
				out.append(a)
	return out


## Comment joindre l'hôte : à la maison, par sa box, ou par le passage percé avec le bon port local.
## Pour ce passage, l'hôte doit frapper le premier : une box qui reçoit un inconnu avant d'avoir appelé
## elle-même peut changer de port, et celui de l'hôte sert à tout le monde. Au second tour, on inverse.
func calls_for(theirs: Variant) -> Array:
	var out: Array = []
	if not theirs is Dictionary:
		return out
	var wait := 1.3 if _round == 0 else 0.0
	for a in clean_addresses(theirs.get("box"), 1) + clean_addresses(theirs.get("lan"), 6):
		out.append([a, 0, 0.0])
	for a in clean_addresses(theirs.get("v4"), 1):
		out.append([a, _port, wait])
	for a in clean_addresses(theirs.get("v6"), 1):
		out.append([a, _port6, wait])
	return out


## L'hôte garde la ligne ouverte : chaque ami qui arrive y dépose ses adresses.
func _listen() -> void:
	if _http == null:
		if _retry > 0.0:
			return
		_http = HTTPClient.new()
		_asked = false
		_text = PackedByteArray()
		var tail := _service.get_slice("://", 1)
		var number := tail.get_slice(":", 1).to_int() if tail.contains(":") else -1
		if _http.connect_to_host(_service.left(_service.length() - tail.length()) + tail.get_slice(":", 0), number) != OK:
			_http = null
			_retry = 5.0
			return
	_http.poll()
	match _http.get_status():
		HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING, HTTPClient.STATUS_REQUESTING:
			pass
		HTTPClient.STATUS_CONNECTED:
			if _asked:
				_hang_up(1.0)                    # réponse terminée : on rappelle
				return
			_asked = true
			if _http.request(HTTPClient.METHOD_GET, "/%s/json?since=%s" % [_topic, _since], ["Accept: application/x-ndjson"]) != OK:
				_hang_up(5.0)
		HTTPClient.STATUS_BODY:
			if _http.get_response_code() != 200:
				_hang_up(30.0)
				return
			for i in 8:
				var chunk := _http.read_response_body_chunk()
				if chunk.is_empty():
					break
				_text.append_array(chunk)
			var cut := _text.rfind(10)
			if cut < 0:
				if _text.size() > 65536:
					_hang_up(30.0)
				return
			for line in _text.slice(0, cut).get_string_from_utf8().split("\n", false):
				var d := _letter(line)
				if d.get("r") == "i" and not _seen_guests.has(d.get("i")):
					_seen_guests[d.get("i")] = true
					var theirs: Dictionary = d["a"] if d.get("a") is Dictionary else {}
					for a: String in clean_addresses(theirs.get("v4")) + clean_addresses(theirs.get("v6")):
						_knocks.append([a, 14.0])
			_text = _text.slice(cut + 1)
		_:
			_hang_up(4.0)


func _hang_up(wait: float) -> void:
	if _http != null:
		_http.close()
	_http = null
	_retry = wait


# --- Boucle -----------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_retry = maxf(0.0, _retry - delta)
	if _thread != null and not _thread.is_alive():
		_box_answered()
	match _step:
		"sonde":
			_probe(delta)
			return
		"attente_box":
			_probe_time += delta
			if _box_done or _probe_time > 3.0:       # une box qui répond le fait vite ; sinon on la rajoutera
				_tries = 0
				_publish()
		"depot_rate":
			if _retry <= 0.0:
				_publish()
		"cherche_encore":
			if _retry <= 0.0:
				_step = "cherche"
				_look_up()
		"ecoute":
			_listen()
			_publish_time -= delta
			if _publish_time <= 0.0:
				_publish()
	if role != "hote" or not link.hosting():
		return
	# la box oublie un passage inutilisé : on lui rappelle qu'il sert
	_keep_time -= delta
	if _keep_time <= 0.0:
		_keep_time = 15.0
		for s: Array in _stuns:
			link.send_from_port(s[0], s[1], _question())
	_knock_time -= delta
	if _knock_time <= 0.0 and not _knocks.is_empty():
		_knock_time = 0.25
		for k: Array in _knocks:
			k[1] -= 0.25
			link.knock(k[0])
		_knocks = _knocks.filter(func(k: Array) -> bool: return k[1] > 0.0)
	_renew -= delta
	if _box != null and _renew <= 0.0 and _thread == null:
		_renew = 3000.0
		_thread = Thread.new()
		_thread.start(_open_box.bind(_port))


## Fin du rendez-vous : l'hôte prévient que le code ne vaut plus rien et referme sa box.
func close() -> void:
	_step = ""
	_hang_up(0.0)
	for socket: PacketPeerUDP in [_udp, _udp6]:
		if socket != null:
			socket.close()
	_udp = null
	_udp6 = null
	if role == "hote" and reachable and is_inside_tree():
		_post({"r": "x"}, Callable())
	reachable = false
	direct = false
	role = ""
	status = ""
	_knocks = []
	_seen_guests = {}
	_stuns = []
	_box_done = false
	_close_box()


func _exit_tree() -> void:
	_step = ""
	_hang_up(0.0)
	_close_box()
