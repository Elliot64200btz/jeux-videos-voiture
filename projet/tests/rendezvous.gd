extends Node
## Essai du rendez-vous par code : « hote CODE » ou « invite CODE [secondes d'attente] ».

var link := NetLink.new()
var rdv := Rendezvous.new()
var t0 := Time.get_ticks_msec()


func _say(text: String) -> void:
	print("%5.1f s  %s" % [(Time.get_ticks_msec() - t0) / 1000.0, text])


func _ready() -> void:
	Engine.max_fps = 60
	add_child(link)
	add_child(rdv)
	rdv.link = link
	var args := OS.get_cmdline_user_args()
	var code := args[1]
	var stay := float(args[2]) if args.size() > 2 else 25.0
	link.player_in.connect(func(id: int): _say("ENTRE joueur %d : %s" % [id, link.cards[id].get("nom")]))
	link.player_out.connect(func(id: int, why: String): _say("SORT joueur %d : %s" % [id, why]))
	link.closed.connect(func(why: String):
		_say("FIN : " + why)
		if why == NetLink.SILENCE and rdv.second_try():
			_say("deuxième tour")
			return
		_end(1))
	rdv.failed.connect(func(why: String):
		_say("RATE : " + why)
		if args[0] == "invite":
			_end(1))
	if args[0] == "hote":
		rdv.probed.connect(func(port: int):
			_say("adresses : %s, box stricte : %s" % [rdv.mine, rdv.strict])
			var err := link.host({"nom": "Hôte"}, port)
			link.key = rdv.pass_key()
			_say("partie ouverte (%d) sur %d" % [err, link.port]))
		rdv.published.connect(func(): _say("CODE PRET, passage par la box : %s %s" % [rdv.direct, rdv.mine.box]))
		rdv.open_room(NetLink.PORT, code)
	else:
		rdv.host_found.connect(func(calls: Array):
			_say("adresses : %s" % rdv.mine)
			_say("j'appelle %s" % [calls])
			var err := link.join(calls, rdv.pass_key(), {"nom": "Invité"})
			if err != OK:
				_say("RATE : aucune adresse")
				_end(1))
		link.opened.connect(func(): _say("REUSSI par %s" % link._peers[1].get_remote_address()))
		rdv.call_room(code)
	var told := ""
	while (Time.get_ticks_msec() - t0) / 1000.0 < stay:
		var now_text := "étape %s, écoute %d, réseau %s, frappes %s, inconnus %d" % [rdv._step, rdv._http.get_status() if rdv._http != null else -1, link.mode, rdv._knocks.map(func(k): return k[0]), link._strangers.size()]
		if now_text != told:
			told = now_text
			_say("  · " + now_text)
		await get_tree().process_frame
	_say("joueurs présents : %d" % link.cards.size())
	_end(0 if link.cards.size() > 1 else 1)


func _end(code: int) -> void:
	if link.online():
		link.leave()
	rdv.close()
	await get_tree().create_timer(0.7).timeout
	get_tree().quit(code)
