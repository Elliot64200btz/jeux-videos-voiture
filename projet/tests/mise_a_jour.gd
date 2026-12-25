extends Node
## Les mises à jour : proposées ou prises toutes seules, refusées si elles arrivent abîmées, rangées, puis ouvertes au lancement suivant.
## Sans argument : la liste et le téléchargement, avec un petit serveur d'essai.
## « ouvre <version> <nombre> [écartée] » : ce que Depart a ouvert à ce lancement. « ferme » : quitte avant l'accueil, comme une panne.
## « adresse <http…> » : lit la vraie liste publiée.

const NEWS := ["Portières qui grincent quand elles sont rouillées", "Phares plus clairs sous la pluie"]

var bad := 0
var server: Server


class Server extends Node:
	var files := {}
	var cut := false                     # coupe la connexion au milieu d'un paquet
	var port := 0
	var _tcp := TCPServer.new()
	var _open: Array[Array] = []

	func _ready() -> void:
		for p in range(24700, 24760):
			if _tcp.listen(p, "127.0.0.1") == OK:
				port = p
				return

	func _process(_delta: float) -> void:
		while _tcp.is_connection_available():
			_open.append([_tcp.take_connection(), ""])
		for c in _open.duplicate():
			var peer: StreamPeerTCP = c[0]
			peer.poll()
			if peer.get_available_bytes() > 0:
				c[1] = str(c[1]) + peer.get_utf8_string(peer.get_available_bytes())
			if str(c[1]).contains("\r\n\r\n"):
				_open.erase(c)
				_answer(peer, str(c[1]).get_slice(" ", 1).trim_prefix("/"))

	func _answer(peer: StreamPeerTCP, path: String) -> void:
		if files.has(path):
			var body: PackedByteArray = files[path]
			peer.put_data(("HTTP/1.1 200 OK\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % body.size()).to_utf8_buffer())
			peer.put_data(body.slice(0, floori(body.size() * 0.5)) if cut and path.ends_with(".pck") else body)
		else:
			peer.put_data("HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".to_utf8_buffer())
		peer.disconnect_from_host()


func check(what: String, good: bool, detail := "") -> void:
	print("  %s %s%s" % ["OK   " if good else "ECHEC", what, "" if detail == "" else "  (" + detail + ")"])
	if not good:
		bad += 1


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] == "ferme":
		print("fermé avant l'accueil, avec ", Depart.version)
		get_tree().quit()
		return
	if args.size() > 2 and args[0] == "ouvre":
		_opened(args[1], int(args[2]), args[3] if args.size() > 3 else "")
	elif args.size() > 1 and args[0] == "adresse":
		await _published(args[1])
	else:
		await _downloads()
	print("--- %d échec(s) ---" % bad)
	get_tree().quit(1 if bad > 0 else 0)


## Ce que le lancement en cours a ouvert.
func _opened(version: String, count: int, dropped: String) -> void:
	check("version affichée", Depart.version == version, Depart.version)
	check("version dans les scripts", GameVersion.NUMBER == version, GameVersion.NUMBER)
	check("mises à jour ouvertes", Depart.packs.size() == count, str(Depart.packs.size()))
	check("mise à jour écartée", Depart.dropped == dropped, "« %s »" % Depart.dropped)


func _new() -> Updater:
	var u := Updater.new()
	add_child(u)
	return u


func _until(u: Updater, states: Array, seconds := 8.0) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while not states.has(u.state) and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	return states.has(u.state)


## Attend que la liste ait été lue : « rien à installer » ne veut rien dire avant.
func _heard(u: Updater, seconds := 8.0) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while not u.heard and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	return u.heard


## Une vraie liste, sur Internet.
func _published(place: String) -> void:
	OS.set_environment("RG_MAJ", place)
	var u := _new()
	u.check()
	await _until(u, [Updater.OFFER, Updater.TOO_BIG], 15.0)
	print("  état %d, version « %s », %s, %d nouveauté(s)" % [u.state, u.latest, Updater.megabytes(u.weight), u.news.size()])
	if u.state == Updater.OFFER:
		u.install()
		check("téléchargement", await _until(u, [Updater.READY, Updater.FAILED], 120.0) and u.state == Updater.READY, u.trouble)


func _list(rows: Array, base := Depart.base) -> void:
	server.files["maj.json"] = JSON.stringify({"base": base, "paquets": rows}).to_utf8_buffer()


func _downloads() -> void:
	DirAccess.make_dir_recursive_absolute(Depart.UPDATES)
	for file in DirAccess.get_files_at(Depart.UPDATES):
		DirAccess.remove_absolute(Depart.UPDATES + file)
	server = Server.new()
	add_child(server)
	OS.set_environment("RG_MAJ", "http://127.0.0.1:%d/" % server.port)

	print("--- comparer des versions")
	check("0.5.10 après 0.5.9", Depart.newer("0.5.10", "0.5.9") and not Depart.newer("0.5.9", "0.5.10"))
	check("0.6 après 0.5.9", Depart.newer("0.6", "0.5.9"))
	check("0.5.1 n'est pas après 0.5.1", not Depart.newer("0.5.1", "0.5.1"))

	print("--- listes vides ou trafiquées")
	var u := _new()
	u.check()
	check("pas de liste", await _heard(u) and u.state == Updater.NOTHING)
	var good := "a".repeat(64)
	for case: Array in [["vide", []], ["chemin caché dans la version", [{"version": "../../x", "sha256": good}]], ["empreinte trop courte", [{"version": "9.9.9", "sha256": "abc"}]],
			["pas un objet", ["bonjour", 3, null]], ["empreinte qui remonte de dossier", [{"version": "9.9.9", "sha256": "../" + "a".repeat(61)}]]]:
		_list(case[1])
		u = _new()
		u.check()
		check(case[0], await _heard(u) and u.state == Updater.NOTHING)
	server.files["maj.json"] = "{ ceci n'est pas une liste".to_utf8_buffer()
	u = _new()
	u.check()
	check("texte illisible", await _heard(u) and u.state == Updater.NOTHING)

	print("--- un chargement plus long que le délai de réponse")
	_list([{"version": "9.9.9", "sha256": good, "taille": 10}])
	u = _new()
	u.check()
	OS.delay_msec(13000)                 # la première image, celle où le monde se construit
	check("la question part quand même", await _until(u, [Updater.OFFER]) and u.latest == "9.9.9")

	print("--- un autre programme")
	_list([], "9.0.0")
	u = _new()
	u.check()
	check("plus récent : à installer à part", await _until(u, [Updater.TOO_BIG]) and u.latest == "9.0.0")
	_list([{"version": "9.9.9", "sha256": good}], "0.0.1")
	u = _new()
	u.check()
	check("plus ancien : rien", await _heard(u) and u.state == Updater.NOTHING)

	print("--- deux mises à jour à télécharger")
	var one := PackedByteArray()
	one.resize(3000000)
	one.fill(7)
	var two := "petit paquet".repeat(400).to_utf8_buffer()
	var rows := [{"version": "9.1.0", "sha256": _digest(one), "taille": one.size(), "nouveau": NEWS}, {"version": "9.1.1", "sha256": _digest(two), "taille": two.size(), "nouveau": ["Un défaut corrigé"]}]
	_list(rows)
	server.files["maj-9.1.0.pck"] = one
	server.files["maj-9.1.1.pck"] = "abîmé".to_utf8_buffer()
	u = _new()
	u.check()
	check("proposées", await _until(u, [Updater.OFFER]) and u.latest == "9.1.1", u.latest)
	check("nouveautés réunies", u.news.size() == 3, str(u.news.size()))
	check("poids", u.weight == one.size() + two.size(), Updater.megabytes(u.weight))
	u.install()
	check("la seconde arrive abîmée : refusée", await _until(u, [Updater.READY, Updater.FAILED]) and u.state == Updater.FAILED, u.trouble)
	check("rien n'est installé", not FileAccess.file_exists(Depart.LIST))
	check("pas de reste sur le disque", not FileAccess.file_exists(Depart.UPDATES + "en_cours.part"))
	check("la première n'est pas à reprendre", u.weight == two.size(), str(u.weight))
	server.files["maj-9.1.1.pck"] = two
	server.cut = true
	u.install()
	check("connexion coupée au milieu", await _until(u, [Updater.READY, Updater.LOADING]) and await _until(u, [Updater.READY, Updater.FAILED]) and u.state == Updater.FAILED, u.trouble)
	server.cut = false
	u.install()
	check("nouvel essai", await _until(u, [Updater.READY, Updater.LOADING]) and await _until(u, [Updater.READY, Updater.FAILED]) and u.state == Updater.READY, u.trouble)
	var stored := ConfigFile.new()
	stored.load(Depart.LIST)
	var packs := Depart.tidy(stored.get_value("maj", "paquets", []))
	check("liste rangée", packs.size() == 2 and stored.get_value("maj", "base") == Depart.base)
	for i in packs.size():
		check("paquet %d entier" % (i + 1), FileAccess.get_sha256(Depart.UPDATES + Depart.file_of(packs[i])) == rows[i]["sha256"])

	print("--- écartée puis remplacée")
	stored.set_value("maj", "ecartee", rows[1]["sha256"])
	stored.save(Depart.LIST)
	u = _new()
	u.check()
	check("pas proposée de nouveau", await _heard(u) and u.state == Updater.NOTHING)
	rows.append({"version": "9.1.2", "sha256": _digest("corrigé".to_utf8_buffer()), "taille": 8})
	_list(rows)
	u = _new()
	u.check()
	check("la suivante l'est", await _until(u, [Updater.OFFER]) and u.latest == "9.1.2", u.latest)

	print("--- la dernière est retirée par l'éditeur")
	Depart.packs = packs
	_list(rows.slice(0, 1))
	u = _new()
	u.check()
	await _heard(u)
	stored.load(Depart.LIST)
	check("retour en arrière au prochain lancement", u.heard and u.state == Updater.NOTHING and Depart.tidy(stored.get_value("maj", "paquets", [])).size() == 1)
	Depart.packs = []

	print("--- un programme refait, qui contient déjà les deux premières")
	var before := Depart.own
	Depart.own = "9.1.1"
	_list(rows)
	u = _new()
	u.check()
	check("seulement la troisième", await _until(u, [Updater.OFFER]) and u.weight == 8, str(u.weight))
	Depart.own = "9.1.2"
	u = _new()
	u.check()
	check("à jour : rien", await _heard(u) and u.state == Updater.NOTHING)
	Depart.own = before

	print("--- à l'accueil")
	_list(rows)
	u = _new()
	var menu := StartMenu.new()
	menu.updater = u
	add_child(menu)
	u.check()
	await _until(u, [Updater.OFFER])
	await get_tree().process_frame
	server.files["maj-9.1.2.pck"] = "corrigé".to_utf8_buffer()
	var button := _button(menu, "Installer")
	check("bouton pour installer", button != null and button.is_visible_in_tree())
	if button != null:
		var home := _button(menu, "Nouvelle partie")
		check("à la manette, on y va et on en revient", home.get_node_or_null(home.focus_neighbor_right) == button and button.get_node_or_null(button.focus_neighbor_left) is Button)
		button.pressed.emit()
		await _until(u, [Updater.READY, Updater.FAILED])
		await get_tree().process_frame
		check("bouton pour relancer", _button(menu, "Relancer") != null, u.trouble)
	menu.queue_free()
	_empty()

	print("--- toute seule")
	rows[2]["nouveau"] = ["Une nouveauté de plus"]
	_list(rows)
	u = await _alone()
	check("installée sans rien demander", u.state == Updater.READY, u.trouble)
	stored = ConfigFile.new()
	stored.load(Depart.LIST)
	check("les trois sont rangées", Depart.tidy(stored.get_value("maj", "paquets", [])).size() == 3)
	_empty()
	rows[0]["taille"] = Updater.SMALL + 1
	_list(rows)
	u = await _alone()
	check("trop lourde : on demande", u.state == Updater.OFFER and not FileAccess.file_exists(Depart.LIST))
	rows[0]["taille"] = one.size()
	_list(rows)
	server.cut = true
	u = await _alone()
	check("connexion coupée : la partie continue, on peut réessayer", u.state == Updater.FAILED and not FileAccess.file_exists(Depart.LIST), u.trouble)
	server.cut = false
	u.install()
	check("nouvel essai", await _until(u, [Updater.READY, Updater.LOADING]) and await _until(u, [Updater.READY, Updater.FAILED]) and u.state == Updater.READY, u.trouble)

	print("--- ce qui est nouveau, au lancement suivant")
	var kept := [Depart.version, Depart.fresh]
	Depart.version = "9.1.2"
	Depart.fresh = true
	check("nouveautés gardées", Updater.fresh_news().size() == 4, str(Updater.fresh_news().size()))
	check("rappelées à l'accueil", _title_seen("Nouveau dans la 9.1.2"))
	Depart.version = "9.1.1"
	check("pas celles d'une autre version", Updater.fresh_news().is_empty() and not _title_seen("Nouveau dans la"))
	Depart.version = "9.1.2"
	Depart.fresh = false
	check("une seule fois", Updater.fresh_news().is_empty() and not _title_seen("Nouveau dans la"))
	Depart.version = kept[0]
	Depart.fresh = kept[1]
	_empty()


func _empty() -> void:
	for file in DirAccess.get_files_at(Depart.UPDATES):
		DirAccess.remove_absolute(Depart.UPDATES + file)


## Un joueur qui laisse le jeu se mettre à jour : on attend que ce soit fini, raté, ou qu'on lui demande.
func _alone() -> Updater:
	var u := _new()
	u.alone = true
	u.check()
	await _until(u, [Updater.READY, Updater.FAILED, Updater.OFFER])
	return u


## Ce titre est-il sur la carte de l'accueil quand il n'y a rien à télécharger ?
func _title_seen(words: String) -> bool:
	var menu := StartMenu.new()
	menu.updater = _new()
	add_child(menu)
	var seen := false
	for l: Label in menu.find_children("*", "Label", true, false):
		seen = seen or (l.text.begins_with(words) and l.is_visible_in_tree())
	menu.free()
	return seen


func _digest(bytes: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish().hex_encode()


func _button(under: Node, words: String) -> Button:
	for b: Button in under.find_children("*", "Button", true, false):
		if b.text.begins_with(words):
			return b
	return null
