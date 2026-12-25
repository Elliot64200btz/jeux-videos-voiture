extends Node
## Essai des parties à la maison : « hote » ou « invite », sur le même réseau.

func _ready() -> void:
	Engine.max_fps = 60
	var link := NetLink.new()
	add_child(link)
	var scout := LanScout.new()
	add_child(scout)
	if "hote" in OS.get_cmdline_user_args():
		link.host({"nom": "Hôte"})
		link.key = "maison"
		scout.answer(func() -> Dictionary: return {"name": "Zoé", "players": link.cards.size(), "version": link.version, "port": link.port, "key": link.key})
		await link.player_in
		print("ok    un ami est entré")
		await get_tree().create_timer(7.0).timeout
	else:
		scout.changed.connect(func() -> void:
			print("      parties vues : ", scout.rooms)
			if link.mode == "off" and not scout.rooms.is_empty():
				link.join([scout.rooms[0].address], scout.rooms[0].key, {"nom": "Ami"}))
		scout.search()
		link.opened.connect(func(): print("ok    entré par le réseau de la maison"))
		link.closed.connect(func(why: String): print("ECHEC ", why))
		await get_tree().create_timer(5.0).timeout
		print("ok    " if link.mode == "guest" and int(scout.rooms[0].players) == 2 else "ECHEC ", "nombre de joueurs affiché : ", scout.rooms)
	link.leave()
	get_tree().quit()
