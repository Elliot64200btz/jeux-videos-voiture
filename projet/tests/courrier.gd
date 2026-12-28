extends Node
## Essai du courrier entre amis : trois joueurs, un faux service, des demandes, des messages, des coupures et des tricheurs.

const FriendPost := preload("res://scripts/phone/friend_post.gd")
const SealedBox := preload("res://scripts/phone/sealed_box.gd")
const Fake := preload("res://tests/faux_courrier.gd")

var _bad := 0
var _fake := Fake.new()
var _said := {}


func _check(ok: bool, what: String) -> void:
	print("%s %s" % ["OK   " if ok else "ECHEC", what])
	_bad += 0 if ok else 1


func _player(title: String) -> FriendPost:
	var p := FriendPost.new()
	p.file = "user://essai_%s.json" % title
	p.pseudo = title
	p.news.connect(func(who: String, text: String) -> void: (_said.get_or_add(title, []) as Array).append("%s : %s" % [who, text]))
	add_child(p)
	return p


## Fait tourner la poste jusqu'à ce que la condition soit vraie.
func _until(what: Callable, players: Array, most := 12.0) -> bool:
	var end := Time.get_ticks_msec() + int(most * 1000.0)
	var turn := 0
	while Time.get_ticks_msec() < end:
		if what.call():
			return true
		turn += 1
		if turn % 12 == 0:
			for p: FriendPost in players:
				p._poll = 0.0
		await get_tree().process_frame
	return what.call()


func _ready() -> void:
	Engine.max_fps = 60
	for title in ["Ana", "Bob", "Cleo"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://essai_%s.json" % title))
	add_child(_fake)
	var ana := _player("Ana")
	var bob := _player("Bob")
	var cleo := _player("Cleo")
	var all := [ana, bob, cleo]
	await get_tree().create_timer(0.6).timeout
	_check(_fake.posts == 0 and _fake.rows.is_empty() and not ana.awake(), "rien ne part avant d'ouvrir la page Amis")
	for p: FriendPost in all:
		p.wake()
	_check(await _until(func() -> bool: return ana.awake() and bob.awake() and cleo.awake(), all, 25.0), "chacun reçoit son numéro (%s)" % Rendezvous.pretty(ana.number))

	_check(ana.ask("ABC") != "" and ana.ask(ana.number) != "", "un numéro incomplet ou le sien sont refusés")
	_check(ana.ask(Rendezvous.pretty(bob.number).to_lower()) == "", "Ana demande Bob")
	_check(await _until(func() -> bool: return bob.asks.size() == 1, all), "Bob reçoit la demande")
	_check(ana.friends.is_empty() and bob.friends.is_empty(), "pas encore amis tant que Bob n'a pas accepté")
	bob.accept(ana.number)
	_check(await _until(func() -> bool: return ana.friends.size() == 1 and bob.friends.size() == 1 and ana.sent.is_empty(), all), "Bob accepte : amis des deux côtés")
	_check(ana.friends[0].key == bob.friends[0].key and ana.friends[0].name == "Bob", "même secret, bon nom")
	_check(await _until(func() -> bool: return not ana.shown(ana.friends[0]).is_empty() and not bob.shown(bob.friends[0]).is_empty(), all), "chacun voit que l'autre joue")

	ana.write(bob.number, "Salut Bob !\nça roule ? é€🙂")
	_check(await _until(func() -> bool: return bob.waiting() == 1 and ana.threads[bob.number][0].got, all), "message reçu, et l'accusé revient")
	_check(bob.threads[ana.number][0].text == "Salut Bob !ça roule ? é€🙂", "texte intact, sur une ligne : « %s »" % bob.threads[ana.number][0].text)
	bob.read(ana.number)
	_check(bob.waiting() == 0, "lu : la pastille s'éteint")

	bob.room = "ABCDEFGH"
	_check(await _until(func() -> bool: return ana.shown(ana.friends[0]).get("code", "") == "ABCDEFGH", all), "Bob ouvre une partie : Ana voit son code")
	_check((_said["Ana"] as Array).any(func(t: String) -> bool: return t.contains("ouvert une partie")), "Ana est prévenue")

	# demandes croisées
	ana.ask(cleo.number)
	cleo.ask(ana.number)
	_check(await _until(func() -> bool: return ana.friends.size() == 2 and cleo.friends.size() == 1, all), "demandes croisées : amis sans rien accepter")
	ana.write(cleo.number, "un")
	cleo.write(ana.number, "deux")
	_check(await _until(func() -> bool: return ana.threads[cleo.number].size() == 2 and cleo.threads[ana.number].size() == 2, all), "ils s'écrivent dans les deux sens")
	_check(bob.friends.size() == 1 and bob.threads.size() == 1, "Bob n'en voit rien")

	# le service refuse, puis revient
	_fake.down = true
	ana.write(bob.number, "pendant la panne")
	await _until(func() -> bool: return not ana.online, all, 4.0)
	_check(not ana.online and ana._calm > 200.0, "service saturé : on attend cinq minutes")
	_fake.down = false
	for p: FriendPost in all:
		p._calm = 0.0
	_check(await _until(func() -> bool: return (bob.threads[ana.number] as Array).size() == 2 and ana.threads[bob.number][-1].got, all), "le message part dès que le service revient")
	_check(ana.online, "et la page ne dit plus que le service est absent")

	# tricheurs : lettres fausses, abîmées, rejouées
	var before := JSON.stringify(ana.threads)
	var spy := SealedBox.from_word(ana.number, "courrier")          # il connaît le numéro d'Ana
	for d: Dictionary in [{"r": "o", "f": "ZZZZZZZZ", "n": "Voleur", "k": "AAAA"}, {"r": "m", "f": bob.number, "i": "x", "t": "faux"}, {"r": "d", "f": "court"},
			{"r": "d", "f": "ZZZZZZZZ", "k": 12}, {"r": 5, "f": []}, {"r": "x", "f": bob.number}]:
		_fake._answer("POST", "/" + spy.topic, spy.seal(d))
	_fake._answer("POST", "/" + spy.topic, "n'importe quoi")
	var real: Dictionary = {}
	for r: Dictionary in _fake.rows:
		if r.topic == ana._boxes[bob.number].topic:
			real = r
	_fake._answer("POST", "/" + str(real.topic), str(real.message))     # une vraie lettre, rejouée
	for i in 20:
		var fresh := SealedBox.from_word(ana.number, "courrier") if i == 0 else spy
		_fake._answer("POST", "/" + spy.topic, fresh.seal({"r": "d", "f": "ZZZZZZZ" + Rendezvous.LETTERS[i], "n": "Robot %d" % i, "k": "pas une clé"}))
	await _until(func() -> bool: return ana.asks.size() >= 10, all)
	_check(JSON.stringify(ana.threads) == before and ana.friends.size() == 2, "fausses lettres et lettres rejouées : sans effet")
	_check(ana.asks.size() == FriendPost.MOST_ASKS, "vingt demandes de robots : %d gardées au plus" % ana.asks.size())
	ana.accept(ana.asks[0].number)
	_check(ana.friends.size() == 2, "une demande sans vraie clé ne peut pas être acceptée")
	var robot: String = ana.asks[0].number
	ana.refuse(robot, true)
	_fake._answer("POST", "/" + spy.topic, spy.seal({"r": "d", "f": robot, "n": "Robot", "k": "encore"}))
	await _until(func() -> bool: return false, all, 1.0)
	_check(not ana.asks.any(func(a: Dictionary) -> bool: return a.number == robot), "bloqué : il ne peut plus demander")

	# fermer puis rouvrir le jeu
	var old_number := bob.number
	bob.goodbye()
	_check(await _until(func() -> bool: return ana.shown(ana.friend(old_number)).is_empty(), [ana]), "Bob quitte : Ana le voit partir")
	bob.queue_free()
	ana.write(old_number, "tu es là ?")
	await _until(func() -> bool: return float(ana.threads[old_number][-1].last) > 0.0, [ana])
	bob = _player("Bob")
	_check(bob.number == old_number and bob.friends.size() == 1 and (bob.threads[ana.number] as Array).size() == 2, "Bob revient : numéro, ami et messages retrouvés")
	_check(await _until(func() -> bool: return (bob.threads[ana.number] as Array).size() == 3, [ana, bob]), "il reçoit le message écrit en son absence")

	# un message jamais lu repart avant que le service ne l'oublie
	var count := _fake.posts
	ana.write(old_number, "encore moi")
	await _until(func() -> bool: return float(ana.threads[old_number][-1].last) > 0.0 , [ana])
	ana.threads[old_number][-1].last = ana.now() - 10.0 * 3600.0
	_fake.rows.clear()
	_check(await _until(func() -> bool: return _fake.posts >= count + 2 and (bob.threads[ana.number] as Array).size() == 4, [ana, bob]), "oublié par le service, le message repart tout seul")

	# retirer un ami
	var card: PackedByteArray = ana._card
	ana.remove(old_number)
	_check(ana.friends.size() == 1 and ana._card != card, "Ana retire Bob : ses annonces changent de secret")
	_check(await _until(func() -> bool: return bob.friends.is_empty(), [ana, bob, cleo]), "Bob le voit")
	_check(await _until(func() -> bool: return cleo.friend(ana.number).card == ana._card, [ana, cleo]), "Cleo reçoit le nouveau secret")
	cleo.write(ana.number, "toujours là")
	_check(await _until(func() -> bool: return ana.threads[cleo.number][-1].text == "toujours là", [ana, cleo]), "et continue d'écrire à Ana")
	print("lettres déposées : %d" % _fake.posts)
	print("--- %d échec(s) ---" % _bad)
	get_tree().quit(1 if _bad > 0 else 0)
