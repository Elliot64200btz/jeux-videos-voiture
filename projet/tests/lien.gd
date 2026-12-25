extends Node
## Essai de la liaison entre joueurs, sans le jeu : un hôte et plusieurs invités dans la même machine.

var _fails := 0
var _log := {}


func _check(ok: bool, what: String) -> void:
	if not ok:
		_fails += 1
	print(("ok    " if ok else "ECHEC ") + what)


func _make(title: String) -> NetLink:
	var l := NetLink.new()
	l.name = title
	add_child(l)
	_log[title] = {"in": [], "out": [], "msg": [], "state": [], "closed": [], "opened": 0}
	var d: Dictionary = _log[title]
	l.opened.connect(func(): d.opened += 1)
	l.closed.connect(func(r: String): d.closed.append(r))
	l.player_in.connect(func(id: int): d["in"].append(id))
	l.player_out.connect(func(id: int, r: String): d.out.append([id, r]))
	l.message.connect(func(from: int, kind: String, data: Variant): d.msg.append([from, kind, data]))
	l.state.connect(func(from: int, bytes: PackedByteArray): d.state.append([from, bytes]))
	return l


func _until(test: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < end:
		if test.call():
			return true
		await get_tree().process_frame
	return test.call()


func _ready() -> void:
	Engine.max_fps = 120
	if "departs" in OS.get_cmdline_user_args():
		await _leavings()
	else:
		await _basics()
	print("--- %d échec(s) ---" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)


func _basics() -> void:
	var host := _make("hote")
	_check(host.host({"nom": "Hôte", "carte": "h"}) == OK, "partie ouverte sur le port %d" % host.port)
	host.key = "sesame"
	var here := "127.0.0.1:%d" % host.port

	# deux invités, dont un qui essaie aussi des adresses mortes
	var a := _make("a")
	a.join(["10.255.255.1:24545", "192.0.2.7:40000", "[::1]:%d" % host.port, here], "sesame", {"nom": "Ana", "carte": "a"})
	_check(await _until(func(): return a.mode == "guest", 5.0), "Ana entre, même avec des adresses mortes dans la liste")
	_check(a.me == 2 and host.cards.get(2, {}).get("nom") == "Ana" and a.cards.get(1, {}).get("nom") == "Hôte", "les fiches sont échangées")
	var b := _make("b")
	b.join([here], "sesame", {"nom": "Bob", "carte": "b"})
	_check(await _until(func(): return b.mode == "guest" and 3 in _log.a["in"], 5.0), "Bob entre et Ana est prévenue")
	_check(b.cards.size() == 3 and a.cards.get(3, {}).get("nom") == "Bob", "tout le monde connaît tout le monde")

	# messages
	for d in _log.values():
		d.msg.clear()
	a.send("bonjour", {"x": 1.5, "v": Vector3(1, 2, 3)})
	a.send("secret", [1, 2], 3)
	host.send("avis", "salut Bob", 3)
	host.send("tous", 7)
	await _until(func(): return _log.b.msg.size() >= 4 and _log.hote.msg.size() >= 1 and _log.a.msg.size() >= 1, 3.0)
	await get_tree().create_timer(0.3).timeout
	_check(_log.hote.msg == [[2, "bonjour", {"x": 1.5, "v": Vector3(1, 2, 3)}]], "l'hôte reçoit le message public, pas le privé")
	_check(_log.b.msg.any(func(m): return m[0] == 2 and m[1] == "secret") and _log.b.msg.any(func(m): return m[0] == 1 and m[1] == "avis"), "Bob reçoit le privé et l'avis de l'hôte")
	_check(_log.b.msg.any(func(m): return m[0] == 2 and m[1] == "bonjour"), "Bob reçoit le message public d'Ana, relayé")
	_check(_log.a.msg == [[1, "tous", 7]], "Ana ne reçoit que ce qui la concerne")

	# gros message compressé
	var big := {}
	for i in 900:
		big["ligne %d" % i] = "autocollant numéro %d, couleur %d" % [i, i * 7]
	for d in _log.values():
		d.msg.clear()
	b.send("gros", big)
	_check(await _until(func(): return not _log.a.msg.is_empty(), 4.0) and _log.a.msg[0][2] == big, "un message de %d Ko arrive intact" % (var_to_bytes(big).size() / 1024))

	# positions
	for i in 60:
		a.stream(PackedByteArray([i, 1, 2, 3]))
		await get_tree().process_frame
	await get_tree().create_timer(0.5).timeout
	_check(_log.b.state.size() >= 40 and _log.hote.state.size() >= 40 and _log.a.state.is_empty(), "positions relayées : %d chez l'hôte, %d chez Bob" % [_log.hote.state.size(), _log.b.state.size()])
	_check(_log.b.state.all(func(s): return s[0] == 2 and s[1].size() == 4), "elles portent le bon expéditeur")

	# horloge commune
	await get_tree().create_timer(3.0).timeout
	var gap_a := absf(a.now() - host.now())
	var gap_b := absf(b.now() - host.now())
	_check(gap_a < 25.0 and gap_b < 25.0, "horloge commune : écart de %.1f et %.1f ms" % [gap_a, gap_b])
	_check(await _until(func(): return b.pings.has(2) and host.pings.has(3), 4.0), "temps de réponse connus : %s" % [host.pings])

	# refus
	var bad := _make("bad")
	bad.version = "9.9.9"
	bad.join([here], "sesame", {"nom": "Vieux", "carte": "v"})
	await _until(func(): return not _log.bad.closed.is_empty(), 6.0)
	_check(not _log.bad.closed.is_empty() and _log.bad.closed[0].contains("version"), "autre version : « %s »" % str(_log.bad.closed))
	var liar := _make("liar")
	liar.join([here], "faux", {"nom": "Curieux", "carte": "c"})
	await _until(func(): return not _log.liar.closed.is_empty(), 6.0)
	_check(not _log.liar.closed.is_empty() and _log.liar.closed[0].contains("code"), "mauvais code : « %s »" % str(_log.liar.closed))
	_check(host.cards.size() == 3, "les refusés ne sont pas entrés")

	# paquets hostiles : l'hôte les ignore et la partie continue
	var evil := ENetConnection.new()
	evil.create_host(1, 3)
	evil.compress(ENetConnection.COMPRESS_RANGE_CODER)
	var ep := evil.connect_to_host("127.0.0.1", host.port, 3)
	for i in 60:
		evil.service()
		await get_tree().process_frame
	var fakes: Array = [PackedByteArray([]), PackedByteArray([0]), PackedByteArray([1, 1, 1, 255, 255, 255, 127, 9, 9, 9]), PackedByteArray([1, 1, 0]), PackedByteArray([1, 1, 7, 1, 2, 3])]
	fakes.append(PackedByteArray([1, 1, 0]) + var_to_bytes([1, 2, 3]))
	fakes.append(PackedByteArray([1, 1, 0]) + var_to_bytes(["salut", 5]))
	fakes.append(PackedByteArray([1, 1, 0]) + var_to_bytes(["salut", {"fiche": 3}]))
	fakes.append(PackedByteArray([1, 1, 0]) + var_to_bytes_with_objects(["salut", Resource.new()]))
	for i in 40:
		fakes.append(Crypto.new().generate_random_bytes(1 + i * 7))
	for f: PackedByteArray in fakes:
		if ep.is_active() and not f.is_empty():
			ep.send(randi() % 3, f, ENetPacketPeer.FLAG_RELIABLE)
		evil.service()
		await get_tree().process_frame
	for i in 90:
		evil.service()
		await get_tree().process_frame
	_check(host.cards.size() == 3 and host.hosting() and a.mode == "guest", "paquets hostiles ignorés")
	evil.destroy()

	# un vrai joueur qui envoie n'importe quoi
	for d in _log.values():
		d.msg.clear()
	var direct: ENetPacketPeer = b._peers[1]
	for f: PackedByteArray in fakes:
		if f.size() > 0:
			direct.send(0, f, ENetPacketPeer.FLAG_RELIABLE)
			direct.send(1, f, 0)
			direct.send(2, f, 0)
	await get_tree().create_timer(0.7).timeout
	_check(host.cards.size() == 3 and a.mode == "guest" and b.mode == "guest", "messages absurdes d'un joueur : personne ne tombe")
	_check(_log.a.msg.all(func(m): return m[0] == 3), "et il ne peut pas se faire passer pour un autre")


## Partie complète, départs, exclusions, coupures.
func _leavings() -> void:
	var host := _make("hote")
	host.host({"nom": "Hôte", "carte": "h"}, 24645)
	host.key = "sesame"
	var here := "127.0.0.1:%d" % host.port
	var a := _make("a")
	a.join([here], "sesame", {"nom": "Ana", "carte": "a"})
	var b := _make("b")
	b.join([here], "sesame", {"nom": "Bob", "carte": "b"})
	await _until(func(): return host.cards.size() == 3, 5.0)
	# partie complète
	var crowd: Array = []
	for i in 5:
		var g := _make("g%d" % i)
		g.join([here], "sesame", {"nom": "G%d" % i, "carte": "g%d" % i})
		crowd.append(g)
	await _until(func(): return host.cards.size() == 8 and crowd.all(func(g): return g.mode == "guest"), 6.0)
	_check(host.cards.size() == 8 and crowd.all(func(g): return g.mode == "guest"), "huit joueurs réunis")
	var late := _make("late")
	late.join([here], "sesame", {"nom": "Tard", "carte": "t"})
	await _until(func(): return not _log.late.closed.is_empty(), 6.0)
	_check(not _log.late.closed.is_empty() and _log.late.closed[0].contains("complète"), "le neuvième est refusé : « %s »" % str(_log.late.closed))

	# départs
	crowd[0].leave()
	_check(await _until(func(): return _log.a.out.any(func(o): return o[1] == "a quitté la partie"), 3.0), "un départ est annoncé à tous")
	host.kick(crowd[1].me)
	_check(await _until(func(): return not _log.g1.closed.is_empty(), 3.0) and _log.g1.closed[0].contains("retiré"), "un joueur écarté le sait : « %s »" % str(_log.g1.closed))
	crowd[1].join([here], "sesame", {"nom": "G1", "carte": "g1"})
	await _until(func(): return _log.g1.closed.size() > 1, 5.0)
	_check(_log.g1.closed.size() > 1 and _log.g1.closed[1].contains("retiré"), "et il ne peut pas revenir")
	# coupure brutale : plus aucun paquet, sans prévenir
	var cut: int = crowd[2].me
	crowd[2].set_process(false)
	var t0 := Time.get_ticks_msec()
	_check(await _until(func(): return _log.a.out.any(func(o): return o[0] == cut), 25.0), "coupure brutale vue en %.0f s : %s" % [(Time.get_ticks_msec() - t0) / 1000.0, str(_log.a.out)])
	# fermeture
	host.leave()
	_check(await _until(func(): return not _log.a.closed.is_empty() and not _log.b.closed.is_empty(), 4.0) and _log.a.closed[0].contains("fermé"), "fin de partie annoncée : « %s »" % str(_log.a.closed))
	_check(host.mode == "off" and a.mode == "off" and a.cards.is_empty(), "tout est remis à zéro")
	# personne au bout du fil
	a.join(["127.0.0.1:24699"], "sesame", {"nom": "Ana"})
	a._waiting = 2.0
	_check(await _until(func(): return _log.a.closed.size() > 1, 5.0) and _log.a.closed[1].contains("répondu"), "personne ne répond : « %s »" % str(_log.a.closed[-1]))
