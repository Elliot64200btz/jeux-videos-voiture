extends "res://scripts/phone/phone_page.gd"
## Amis : mon numéro, les demandes, qui joue en ce moment, et rejoindre d'un geste.

var _wrong := ""


func build(page: VBoxContainer, topic: Variant) -> void:
	var post: Node = phone.post
	if game._name == "":
		page.add_child(Kit.text("D'abord, choisis le nom que verront tes amis. Un surnom suffit.", 16))
		phone.writing(page, "nom", "Ton surnom", 18, "OK", func(t: String) -> void:
			game.set_player_name(t)
			phone.redraw())
		return
	if not post.awake():
		if post.number == "" and post._thread != null:
			page.add_child(Kit.text("Ton numéro se prépare…"))
			return
		page.add_child(Kit.text("Avec un numéro à toi, tes amis te retrouvent d'une partie à l'autre : vous voyez qui joue, vous vous écrivez et vous vous rejoignez d'un geste.", 16))
		page.add_child(Kit.text("Tant que tu ne crées pas de numéro, rien ne sort de ton ordinateur. Ensuite, les messages voyagent chiffrés : seul ton ami peut les lire.", 14, Kit.SOFT))
		page.add_child(Kit.action("Créer mon numéro", func() -> void:
			post.wake()
			phone.redraw()))
		return
	if topic != null and not post.friend(str(topic)).is_empty():
		_one(page, post.friend(str(topic)))
		return
	_mine(page)
	if not post.online:
		page.add_child(Kit.text("Pas de réseau pour l'instant : tes messages partiront dès que ça revient.", 14, Kit.RED))
	for a: Dictionary in post.asks:
		var c := Kit.card(Color(1.0, 0.96, 0.86))
		c.add_child(Kit.text("%s veut devenir ton ami" % a.name, 17))
		var line := HBoxContainer.new()
		line.add_child(Kit.action("Accepter", post.accept.bind(a.number), true, Kit.GREEN))
		line.add_child(Kit.action("Refuser", post.refuse.bind(a.number), true, Kit.SOFT))
		line.add_child(Kit.action("Bloquer", post.refuse.bind(a.number, true), true, Kit.RED))
		for b: Button in line.get_children():
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.autowrap_mode = TextServer.AUTOWRAP_OFF
		c.add_child(line)
		page.add_child(c.get_parent())
	page.add_child(Kit.title("Ajouter un ami"))
	phone.writing(page, "numero", "Son numéro", 12, "Ajouter", func(t: String) -> void:
		_wrong = post.ask(t)
		if _wrong != "":
			phone.drafts["numero"] = t
		phone.redraw())
	if _wrong != "":
		page.add_child(Kit.text(_wrong, 15, Kit.RED))
	for s: Dictionary in post.sent:
		page.add_child(Kit.row("Demande envoyée", Rendezvous.pretty(s.number) + ", en attente de sa réponse", "Annuler", post.cancel.bind(s.number), true, Kit.RED))
	page.add_child(Kit.title("Mes amis"))
	if post.friends.is_empty():
		page.add_child(Kit.text("Personne encore. Donne ton numéro à un ami, ou tape le sien ci-dessus.", 15, Kit.SOFT))
	var list: Array = post.friends.duplicate()
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return not post.shown(a).is_empty() and post.shown(b).is_empty())
	for f: Dictionary in list:
		var on: bool = not post.shown(f).is_empty()
		page.add_child(Kit.row(f.name, _state(f), "●" if on else "", phone.go.bind("amis", f.number), true, Kit.GREEN))
	page.add_child(Kit.action("Ma partie entre amis" if game.together() else "Ouvrir ma partie aux amis", game._open_online))


func _mine(page: VBoxContainer) -> void:
	var c := Kit.card()
	c.add_child(Kit.text("Mon numéro, à donner à tes amis", 14, Kit.SOFT))
	var line := HBoxContainer.new()
	var big := UIKit.label(Rendezvous.pretty(phone.post.number), 27, Kit.INK)
	big.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(big)
	var copy := Kit.action("Copier", func() -> void:
		DisplayServer.clipboard_set(Rendezvous.pretty(phone.post.number))
		game.hud.toast("Ton numéro est copié : colle-le dans un message à ton ami."))
	copy.autowrap_mode = TextServer.AUTOWRAP_OFF
	line.add_child(copy)
	c.add_child(line)
	page.add_child(c.get_parent())


func _state(f: Dictionary) -> String:
	var s: Dictionary = phone.post.shown(f)
	if s.is_empty():
		return "Ne joue pas"
	if str(s.get("code", "")) == "":
		return "Joue en ce moment"
	var others := int(s.get("crowd", 1)) - 1
	return "Sa partie est ouverte" + (", il y a %d ami%s" % [others, "s" if others > 1 else ""] if others > 0 else "")


func _one(page: VBoxContainer, f: Dictionary) -> void:
	var s: Dictionary = phone.post.shown(f)
	phone.heading(f.name)
	page.add_child(Kit.text(_state(f), 17, Kit.GREEN if not s.is_empty() else Kit.SOFT))
	var code := str(s.get("code", ""))
	if code != "" and not game.together():
		var same: bool = str(s.get("version", "")) == GameVersion.ONLINE
		page.add_child(Kit.action("Rejoindre sa partie", _join.bind(code), same, Kit.GREEN))
		if not same:
			page.add_child(Kit.text("Vous n'avez pas la même version du jeu : mettez-la à jour tous les deux.", 14, Kit.RED))
	elif not s.is_empty() and not game.together():
		page.add_child(Kit.text("Sa partie n'est pas ouverte. Écris-lui, ou ouvre la tienne : il verra le bouton pour te rejoindre.", 15, Kit.SOFT))
		page.add_child(Kit.action("Ouvrir ma partie", game._open_online))
	page.add_child(Kit.action("Lui écrire", phone.go.bind("messages", f.number)))
	page.add_child(Kit.text("Son numéro : " + Rendezvous.pretty(f.number), 14, Kit.SOFT))
	page.add_child(Kit.action("Retirer de mes amis", _drop.bind(f.number, false), true, Kit.SOFT))
	page.add_child(Kit.action("Bloquer", _drop.bind(f.number, true), true, Kit.RED))


func _drop(number: String, for_good: bool) -> void:
	phone.post.remove(number, for_good)
	phone.go("amis")


func _join(code: String) -> void:
	if game.jobs.current != null:
		game.jobs.stop("choix")
	game._open_online()
	game.online.call_code(code)
