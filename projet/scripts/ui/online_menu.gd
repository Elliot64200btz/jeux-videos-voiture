class_name OnlineMenu
extends Modal
## Écran « Jouer avec des amis » : ouvrir une partie, en rejoindre une avec un code, voir qui est là.

var online: Online
var game: Node

var _typed := ""
var _shown := ""                         # état dessiné, pour ne redessiner que quand il change
var _rooms: VBoxContainer
var _status: Label
var _infos := {}                         # joueur -> étiquette de sa ligne
var _wait := 0.0


func _init(what: Online, owner_game: Node) -> void:
	online = what
	game = owner_game
	super("Jouer avec des amis", "", 640.0, 450.0)
	online.changed.connect(_draw_page)
	online.scout.changed.connect(_draw_rooms)
	_draw_page()


func _exit_tree() -> void:
	online.changed.disconnect(_draw_page)
	online.scout.changed.disconnect(_draw_rooms)
	if online.state == "seul":
		online.scout.stop()


func _draw_page() -> void:
	Plateforme.write(way_out, "Retour au jeu  (Échap)" if online.active() else "Fermer  (Échap)")
	_rooms = null
	_status = null
	_infos = {}
	clear()
	match online.state:
		"seul":
			if _shown != "seul":
				online.scout.search()
			_alone()
		"ouvre", "appelle":
			_waiting()
		_:
			_together()
	_shown = online.state


func _field(text: String, hint: String, most: int) -> LineEdit:
	var line := LineEdit.new()
	line.text = text
	line.placeholder_text = hint
	line.max_length = most
	line.add_theme_font_size_override("font_size", 20)
	line.add_theme_stylebox_override("normal", UIKit.style(Color(0.11, 0.13, 0.17, 1.0), 8, 9))
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return line


# --- Seul : ouvrir ou rejoindre ------------------------------------------------------------------

func _alone() -> void:
	set_subtitle("De 2 à 8 joueurs, gratuitement. L'un de vous ouvre la partie, les autres entrent avec son code. Chacun joue avec sa voiture et son argent.")
	if online.trouble != "":
		add_text(online.trouble, UIKit.ORANGE)
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 12)
	content.add_child(who)
	who.add_child(UIKit.label("Ton nom", 18))
	var name_line := _field(online.pseudo, "celui que tes amis verront", NetTidy.MAX_NAME)
	who.add_child(name_line)
	var keep := func() -> void:
		game.set_player_name(name_line.text)
	name_line.focus_exited.connect(keep)
	content.add_child(HSeparator.new())
	content.add_child(UIKit.button("Ouvrir une partie", func() -> void:
		keep.call()
		online.open(), true, 21))
	content.add_child(HSeparator.new())
	content.add_child(UIKit.label("Rejoindre un ami", 21))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	content.add_child(row)
	var code_line := _field(_typed, "son code, par exemple ABCD-EFGH", 12)
	code_line.text_changed.connect(func(t: String) -> void: _typed = t)
	row.add_child(code_line)
	var go := func(_t := "") -> void:
		keep.call()
		online.call_code(_typed)
	code_line.text_submitted.connect(go)
	row.add_child(UIKit.button("   Rejoindre   ", go, true, 18))
	_rooms = VBoxContainer.new()
	_rooms.add_theme_constant_override("separation", 6)
	content.add_child(_rooms)
	_draw_rooms()


## Parties ouvertes sur le même réseau : un clic suffit, sans code.
func _draw_rooms() -> void:
	if _rooms == null:
		return
	for c in _rooms.get_children():
		_rooms.remove_child(c)
		c.queue_free()
	var rooms: Array = online.scout.rooms
	if rooms.is_empty():
		_rooms.add_child(UIKit.wrapped("Les parties ouvertes chez toi, sur le même Wi-Fi, apparaissent ici toutes seules.", 15))
		return
	_rooms.add_child(UIKit.label("Chez toi, sur le même Wi-Fi", 17, UIKit.MUTED))
	for room: Dictionary in rooms:
		var same: bool = room["version"] == online.link.version
		var count: int = room["players"]
		_rooms.add_child(UIKit.button("Partie de %s (%d joueur%s)%s" % [NetTidy.player_name(room["name"]), count, "s" if count > 1 else "",
			"" if same else " : version %s du jeu, pas la tienne" % room["version"]], func() -> void: online.call_room(room), same))


# --- En attente --------------------------------------------------------------------------------------

func _waiting() -> void:
	set_subtitle("")
	_status = UIKit.wrapped(online.status, 21, UIKit.TEXT)
	content.add_child(_status)
	add_text("Si ton ordinateur demande si le jeu peut utiliser le réseau, réponds « Autoriser ».")
	add_button("Annuler", online.quit)


# --- Ensemble -----------------------------------------------------------------------------------------

func _together() -> void:
	var count := online.players.size() + 1
	set_subtitle("%d joueur%s dans la partie. Le monde continue pendant que cet écran est ouvert." % [count, "s" if count > 1 else ""])
	if online.hosting():
		_show_code()
		content.add_child(HSeparator.new())
	_line(online.link.me, "%s (toi)" % NetTidy.player_name(online.pseudo), false)
	for id in online.players:
		_line(id, online.players[id].title, true)
	content.add_child(HSeparator.new())
	if count > 1:
		add_button("Proposer une épreuve à tes amis", game.open_contest, not game.events.active())
	add_button("Arrêter la partie pour tout le monde" if online.hosting() and count > 1 else "Quitter la partie entre amis", online.quit)
	_refresh_lines()


func _show_code() -> void:
	var code := online.code()
	if code != "":
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		content.add_child(row)
		row.add_child(UIKit.label(code, 44, UIKit.ORANGE))
		var copy := UIKit.button("   Copier le code   ", Callable(), true, 18)
		copy.pressed.connect(func() -> void:
			DisplayServer.clipboard_set(code)
			copy.text = "   Copié !   ")
		copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(copy)
		add_text("Envoie ce code à tes amis : ils choisissent « Jouer avec des amis » et le tapent. Il vaut jusqu'à ce que tu fermes la partie.", UIKit.TEXT)
		if online.rdv.strict and not online.rdv.direct:
			add_text("Ta box filtre beaucoup : si un ami n'arrive pas à entrer, c'est à lui d'ouvrir la partie.", UIKit.ORANGE)
		return
	if online.trouble != "":
		add_text(online.trouble, UIKit.ORANGE)
	else:
		_status = UIKit.wrapped("Je prépare le code pour tes amis…", 20, UIKit.TEXT)
		content.add_child(_status)
	add_text("Ceux qui sont chez toi, sur le même Wi-Fi, te voient déjà dans « Jouer avec des amis ».")


func _line(id: int, title: String, friend: bool) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	content.add_child(row)
	var name_label := UIKit.label(title, 20, Online.color_of(id))
	row.add_child(name_label)
	var info := UIKit.label("", 15, UIKit.MUTED)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	_infos[id] = info
	if not friend:
		return
	row.add_child(UIKit.button("  Le rejoindre  ", game.go_to_friend.bind(id), not game.events.active(), 15))
	if online.hosting():
		row.add_child(UIKit.button("  Retirer  ", online.link.kick.bind(id), true, 15))


func _process(delta: float) -> void:
	if _status != null and online.state in ["ouvre", "appelle"]:
		_status.text = online.status
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.5
		_refresh_lines()


func _refresh_lines() -> void:
	for id: int in _infos:
		var words: Array = []
		if id == NetLink.HOST:
			words.append("a ouvert la partie")
		if online.players.has(id):
			var p: RemotePlayer = online.players[id]
			if p.car != null:
				words.append(Data.CARS[p.car.car_id]["name"])
			if RemotePlayer.DOINGS.has(p.doing):
				words.append(RemotePlayer.DOINGS[p.doing])
		var ping := online.link.ping_of(id)
		if ping > 0:
			words.append("%d ms" % ping)
		(_infos[id] as Label).text = " · ".join(words)
