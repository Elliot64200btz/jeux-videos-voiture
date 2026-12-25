extends Node
## Sur un vrai ordinateur : une partie ouverte ici sera-t-elle joignable par Internet ?
## Un hôte et un invité, dans la même machine, se retrouvent avec un code par les vrais services publics.
## N'affiche aucune adresse.

var _at := Time.get_ticks_msec()


func _say(text: String) -> void:
	print("%5.1f s  %s" % [(Time.get_ticks_msec() - _at) / 1000.0, text])


func _until(test: Callable, seconds: float) -> bool:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < end:
		if test.call():
			return true
		await get_tree().process_frame
	return test.call()


func _make(title: String) -> Array:
	var link := NetLink.new()
	link.name = "Ligne" + title
	add_child(link)
	var rdv := Rendezvous.new()
	rdv.name = "Code" + title
	rdv.link = link
	add_child(rdv)
	rdv.failed.connect(func(reason: String) -> void: _say("%s : ECHEC %s" % [title, reason]))
	link.closed.connect(func(reason: String) -> void: _say("%s : fermé %s" % [title, reason]))
	return [link, rdv]


func _ready() -> void:
	Engine.max_fps = 60
	var h := _make("Hote")
	var g := _make("Invite")
	var host: NetLink = h[0]
	var home: Rendezvous = h[1]
	var guest: NetLink = g[0]
	var caller: Rendezvous = g[1]
	var got := {"code": false}
	home.probed.connect(func(port: int) -> void:
		_say("port du jeu ouvert : %s" % error_string(host.host({"nom": "Hote", "carte": "h"}, port)))
		host.key = home.pass_key())
	home.published.connect(func() -> void: got.code = true)
	home.open_room(NetLink.PORT)
	var ok: bool = await _until(func() -> bool: return got.code, 30.0)
	_say("le code marche : %s" % ("oui" if ok else "NON"))
	await _until(func() -> bool: return home._box_done, 10.0)
	_say("adresse Internet vue par les services : %s" % ("oui" if not home.mine.v4.is_empty() else "NON"))
	_say("IPv6 : %s" % ("oui" if not home.mine.v6.is_empty() else "non"))
	_say("la box ouvre un port (UPnP) : %s" % ("oui" if not home.mine.box.is_empty() else "non"))
	_say("tout le monde peut entrer directement : %s" % ("oui" if home.direct else "non"))
	_say("box difficile (change de port à chaque appel) : %s" % ("OUI" if home.strict else "non"))
	if ok:
		caller.host_found.connect(func(calls: Array) -> void:
			_say("l'invité a trouvé l'hôte avec le code : %d adresses à essayer" % calls.size())
			guest.join(calls, caller.pass_key(), {"nom": "Invite", "carte": "i"}))
		caller.call_room(home.code)
		var inside: bool = await _until(func() -> bool: return guest.mode == "guest", 40.0)
		_say("l'invité est entré : %s" % ("oui" if inside else "NON"))
	guest.leave()
	caller.close()
	host.leave()
	home.close()
	await get_tree().create_timer(1.5).timeout
	_say("fini")
	get_tree().quit()
