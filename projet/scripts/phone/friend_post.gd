extends Node
## Le carnet d'amis du téléphone et leur courrier, sans serveur à nous. Chacun a un numéro de huit lettres, tiré au hasard
## la première fois qu'il ouvre la page Amis : avant, rien n'est envoyé nulle part.
##  1. Une demande d'ami part, chiffrée, dans la boîte de ce numéro. L'autre doit l'accepter.
##  2. En acceptant, il tire un secret pour eux deux et le renvoie chiffré avec la clé de celui qui demande :
##     connaître un numéro ne permet donc pas de lire les messages.
##  3. Chaque joueur annonce à ses seuls amis s'il joue, et le code de sa partie s'il en a ouvert une.
## Le service gratuit oublie tout au bout de douze heures : ce qui n'a pas été lu est renvoyé.

signal changed                                   # une page ouverte se redessine
signal news(title: String, text: String)         # à montrer en jouant : message, demande, ami arrivé

const SealedBox := preload("res://scripts/phone/sealed_box.gd")
const FILE := "user://amis.json"
const MOST_FRIENDS := 20
const MOST_ASKS := 10
const KEPT := 60                                 # messages gardés par ami
const LONGEST := 240
const HERE := 1200.0                             # sans nouvelles depuis 20 min : il ne joue plus
const BEAT := 540.0                              # je redis que je suis là
const RESEND := 9.0 * 3600.0
const GIVE_UP := 14.0 * 86400.0

var pseudo := ""                                 # tenu à jour par le jeu
var room := ""                                   # code de ma partie, si j'en ai ouvert une
var crowd := 1                                   # joueurs dans ma partie
var watched := false                             # le téléphone est ouvert : on relève plus souvent
var online := true                               # le service répond

var number := ""
var friends: Array = []                          # {number, name, key, card, shown: ce qu'il annonce}
var asks: Array = []                             # demandes reçues : {number, name, pub}
var sent: Array = []                             # demandes envoyées : {number, at, last}
var threads := {}                                # numéro -> [{mine, text, at, id, got}]
var unread := {}                                 # numéro -> messages pas encore lus

var file := FILE                                 # les essais donnent un carnet à chaque joueur
var _blocked: Array = []
var _key: CryptoKey
var _card := PackedByteArray()                   # secret de mes annonces, connu de mes amis
var _crypto := Crypto.new()
var _boxes := {}                                 # numéro -> boîte de cet ami ; "moi" : la mienne ; "+numéro" : ses annonces
var _seen := {}                                  # lettres déjà lues
var _since := 0                                  # heure du service à la dernière relève
var _rewind := 0                                  # à relire depuis cette heure : une boîte vient de s'ajouter
var _shift := 0.0                                # son horloge moins la mienne
var _poll := 0.0
var _beat := 0.0
var _calm := 0.0                                 # attente après un refus du service
var _told := ""
var _asking := false
var _thread: Thread


func _init() -> void:
	name = "Courrier"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_load()


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()


# --- Mon numéro ---------------------------------------------------------------------------------------

func awake() -> bool:
	return number != "" and _thread == null


## Première ouverture de la page Amis : numéro et clés, calculés à côté pour ne pas figer l'image.
func wake() -> void:
	if number != "" or _thread != null:
		return
	_thread = Thread.new()
	_thread.start(func() -> Array:
		var mine := Rendezvous.new_code()
		return [mine, Crypto.new().generate_rsa(2048), SealedBox.from_word(mine, "courrier")])


func _woken(what: Array) -> void:
	number = what[0]
	_key = what[1]
	_boxes["moi"] = what[2]
	_card = _crypto.generate_random_bytes(32)
	_since = int(now()) - 60
	_save()
	changed.emit()


func now() -> float:
	return Time.get_unix_time_from_system() + _shift


func friend(of: String) -> Dictionary:
	for f: Dictionary in friends:
		if f.number == of:
			return f
	return {}


func waiting() -> int:
	var n := asks.size()
	for k: String in unread:
		n += int(unread[k])
	return n


## Ce que mon ami annonce en ce moment ; vide s'il ne joue pas.
func shown(f: Dictionary) -> Dictionary:
	var s: Dictionary = f.get("shown", {})
	return s if not s.is_empty() and s.on and now() - float(s.at) < HERE else {}


# --- Demandes ---------------------------------------------------------------------------------------------

## Demande quelqu'un en ami. Renvoie ce qui ne va pas, ou "".
func ask(typed: String) -> String:
	var to := Rendezvous.tidy(typed)
	if to == "":
		return "Un numéro a huit lettres, par exemple ABCD-EFGH."
	if to == number:
		return "C'est ton propre numéro !"
	if not friend(to).is_empty():
		return "Vous êtes déjà amis."
	for a: Dictionary in asks:
		if a.number == to:
			accept(to)
			return ""
	if sent.any(func(s: Dictionary) -> bool: return s.number == to):
		return "Demande déjà envoyée : il faut qu'il l'accepte."
	if friends.size() + sent.size() >= MOST_FRIENDS:
		return "Ton carnet est plein : %d amis au plus." % MOST_FRIENDS
	_blocked.erase(to)
	sent.append({"number": to, "at": now(), "last": 0.0})
	_save()
	changed.emit()
	return ""


func accept(from: String) -> void:
	for a: Dictionary in asks:
		if a.number != from:
			continue
		if friends.size() >= MOST_FRIENDS:
			news.emit("Amis", "Ton carnet est plein : %d amis au plus." % MOST_FRIENDS)
			return
		var pub := CryptoKey.new()
		if pub.load_from_string(a.pub, true) != OK:
			refuse(from)
			return
		var secret := _crypto.generate_random_bytes(32)
		asks.erase(a)
		sent = sent.filter(func(s: Dictionary) -> bool: return s.number != from)
		_befriend(from, a.name, secret)
		friend(from)["answer"] = {"k": Marshalls.raw_to_base64(_crypto.encrypt(pub, secret)), "last": 0.0, "at": now()}
		_save()
		changed.emit()
		return


func refuse(from: String, for_good := false) -> void:
	asks = asks.filter(func(a: Dictionary) -> bool: return a.number != from)
	if for_good and not _blocked.has(from):
		_blocked.append(from)
	_save()
	changed.emit()


func cancel(to: String) -> void:
	sent = sent.filter(func(s: Dictionary) -> bool: return s.number != to)
	_save()
	changed.emit()


func _befriend(of: String, title: String, secret: PackedByteArray) -> void:
	friends = friends.filter(func(f: Dictionary) -> bool: return f.number != of)
	friends.append({"number": of, "name": title, "key": secret, "card": PackedByteArray(), "shown": {}, "hello": 0.0})
	_boxes[of] = SealedBox.from_key(secret)
	_boxes.erase("+" + of)
	if not threads.has(of):
		threads[of] = []
	_rewind = int(now() - 12.0 * 3600.0)
	_told = ""                                       # il apprend tout de suite que je suis là


## Retirer un ami : il ne peut plus m'écrire, et mes annonces changent de secret.
func remove(of: String, for_good := false) -> void:
	if friend(of).is_empty():
		return
	_post(_boxes[of], {"r": "x", "f": number})
	_forget(of)
	if for_good and not _blocked.has(of):
		_blocked.append(of)
	_card = _crypto.generate_random_bytes(32)
	_boxes.erase("moi+")
	for f: Dictionary in friends:
		f.hello = 0.0
	_told = ""
	_save()
	changed.emit()


func _forget(of: String) -> void:
	friends = friends.filter(func(f: Dictionary) -> bool: return f.number != of)
	threads.erase(of)
	unread.erase(of)
	_boxes.erase(of)
	_boxes.erase("+" + of)


# --- Messages ---------------------------------------------------------------------------------------------

func write(to: String, text: String) -> void:
	var clean := NetTidy.text(text, LONGEST)
	if clean == "" or friend(to).is_empty():
		return
	_keep(to, {"mine": true, "text": clean, "at": now(), "id": _crypto.generate_random_bytes(6).hex_encode(), "got": false, "last": 0.0})
	_save()
	changed.emit()


func read(from: String) -> void:
	if int(unread.get(from, 0)) > 0:
		unread.erase(from)
		_save()
		changed.emit()


func _keep(of: String, line: Dictionary) -> void:
	var list: Array = threads.get_or_add(of, [])
	list.append(line)
	while list.size() > KEPT:
		list.pop_front()


# --- La poste -----------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _thread != null:
		if not _thread.is_alive():
			var what: Array = _thread.wait_to_finish()
			_thread = null
			_woken(what)
		return
	if number == "":
		return
	_calm = maxf(0.0, _calm - delta)
	_poll -= delta
	_beat -= delta
	if _calm > 0.0:
		return
	if _poll <= 0.0 and not _asking:
		_poll = 15.0 if watched else 45.0
		_collect()
	_send_due()


## Une lettre à la fois, dans l'ordre : ce qui n'a pas eu de réponse repart avant que le service ne l'oublie.
func _send_due() -> void:
	if _asking:
		return
	var t := now()
	for s: Dictionary in sent.duplicate():
		if t - float(s.at) > GIVE_UP:
			sent.erase(s)
		elif t - float(s.last) > RESEND:
			_send(_mailbox(s.number), {"r": "d", "f": number, "n": _name(), "k": _key.save_to_string(true)}, s)
			return
	for f: Dictionary in friends:
		if f.has("answer") and t - float(f.answer.last) > RESEND:
			_send(_mailbox(f.number), {"r": "o", "f": number, "n": _name(), "k": f.answer.k}, f.answer)
			return
		if f.hello == 0.0:
			var mark := {"last": 0.0}
			_send(_boxes[f.number], {"r": "h", "f": number, "n": _name(), "k": Marshalls.raw_to_base64(_card)}, mark, func() -> void: f.hello = now())
			return
		for line: Dictionary in threads.get(f.number, []):
			if line.mine and not line.got and t - float(line.last) > RESEND and t - float(line.at) < GIVE_UP:
				_send(_boxes[f.number], {"r": "m", "f": number, "i": line.id, "t": line.text, "q": int(line.at)}, line)
				return
		var owed: Array = f.get("owed", [])
		if not owed.is_empty():
			var batch := owed.slice(0, 40)
			_send(_boxes[f.number], {"r": "v", "f": number, "l": batch}, {}, func() -> void:
				f["owed"] = (f.owed as Array).filter(func(i: String) -> bool: return not batch.has(i)))
			return
	if friends.is_empty():
		return
	var say := "%s|%s|%d|%s" % [_name(), room, crowd, GameVersion.ONLINE]
	if say != _told or _beat <= 0.0:
		_send(_my_board(), _announce(true), {}, func() -> void:
			_told = say
			_beat = BEAT)


func _announce(on: bool) -> Dictionary:
	return {"r": "p", "e": on, "n": _name(), "c": room, "j": crowd, "v": GameVersion.ONLINE}


## Je quitte le jeu : mes amis le voient tout de suite. Renvoie vrai si une lettre part.
func goodbye() -> bool:
	if number == "" or friends.is_empty() or _told == "" or _calm > 0.0:
		return false
	_post(_my_board(), _announce(false))
	_calm = 60.0                                     # et je ne redis plus que je suis là
	return true


func _name() -> String:
	return NetTidy.player_name(pseudo)


func _my_board() -> SealedBox:
	if not _boxes.has("moi+"):
		_boxes["moi+"] = SealedBox.from_key(_card)
	return _boxes["moi+"]


## La boîte où déposer une demande ou une réponse pour ce numéro.
func _mailbox(of: String) -> SealedBox:
	if not _boxes.has("=" + of):
		_boxes["=" + of] = SealedBox.from_word(of, "courrier")
	return _boxes["=" + of]


func _send(to: SealedBox, d: Dictionary, mark: Dictionary, then := Callable()) -> void:
	_asking = true
	_post(to, d, func(ok: bool) -> void:
		_asking = false
		if ok:
			mark["last"] = now()
			if then.is_valid():
				then.call()
			_save())


func _post(to: SealedBox, d: Dictionary, done := Callable()) -> void:
	var r := HTTPRequest.new()
	r.timeout = 10.0
	add_child(r)
	r.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		r.queue_free()
		var ok := _answered(result, code)
		if ok:
			var row: Variant = JSON.parse_string(body.get_string_from_utf8())
			if row is Dictionary and row.get("time") is float:
				_shift = float(row.time) - Time.get_unix_time_from_system()
				_seen[str(row.get("id", ""))] = true         # ma propre lettre : inutile de la relire
		if done.is_valid():
			done.call(ok))
	if r.request("%s/%s" % [Rendezvous.service(), to.topic], ["Firebase: no", "Priority: min"], HTTPClient.METHOD_POST, to.seal(d)) != OK:
		r.queue_free()
		_calm = 20.0
		if done.is_valid():
			done.call.call_deferred(false)


func _answered(result: int, code: int) -> bool:
	var ok := result == HTTPRequest.RESULT_SUCCESS and code == 200
	if not ok:
		_calm = 300.0 if code == 429 else 20.0       # 429 : trop de lettres, le service demande d'attendre
	if ok != online:
		online = ok
		changed.emit()
	return ok


## Relève d'un coup ma boîte, celles de mes amitiés et les annonces.
func _collect() -> void:
	var places := {}
	places[_boxes.moi.topic] = ["moi", _boxes.moi]
	for f: Dictionary in friends:
		places[_boxes[f.number].topic] = [f.number, _boxes[f.number]]
		var card: PackedByteArray = f.card
		if card.size() == 32:
			if not _boxes.has("+" + f.number):
				_boxes["+" + f.number] = SealedBox.from_key(card)
			places[_boxes["+" + f.number].topic] = ["+" + f.number, _boxes["+" + f.number]]
	var r := HTTPRequest.new()
	r.timeout = 12.0
	r.body_size_limit = 4 << 20
	add_child(r)
	_asking = true
	r.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		r.queue_free()
		_asking = false
		if _answered(result, code):
			_open_all(body.get_string_from_utf8(), places))
	if r.request("%s/%s/json?poll=1&since=%d" % [Rendezvous.service(), ",".join(places.keys()), maxi(_since - 5, 1)]) != OK:
		r.queue_free()
		_asking = false
		_calm = 20.0


func _open_all(text: String, places: Dictionary) -> void:
	var touched := false
	for line in text.split("\n", false):
		var row: Variant = JSON.parse_string(line)
		if not row is Dictionary or not NetTidy.same(row.get("event"), "message"):
			continue
		var at := int(NetTidy.number(row.get("time"), 0.0, 4.0e9))
		_since = maxi(_since, at)
		var id := str(row.get("id", ""))
		var place: Array = places.get(str(row.get("topic", "")), [])
		if _seen.has(id) or place.is_empty():
			continue
		_seen[id] = true
		var d: Dictionary = (place[1] as SealedBox).open(str(row.get("message", "")))
		if d.is_empty():
			continue
		var from: String = place[0]
		if from == "moi":
			touched = _on_mail(d) or touched
		elif from.begins_with("+"):
			touched = _on_board(friend(from.substr(1)), d, at) or touched
		elif NetTidy.same(d.get("f"), from):             # l'autre moitié du fil, c'est moi qui l'ai écrite
			touched = _on_letter(friend(from), d) or touched
	if _rewind > 0:
		_since = mini(_since, _rewind)
		_rewind = 0
		_poll = minf(_poll, 1.0)
	if _seen.size() > 4000:
		_seen.clear()
	if touched:
		_save()
		changed.emit()


## Dans ma boîte : une demande, ou la réponse à la mienne.
func _on_mail(d: Dictionary) -> bool:
	var from := Rendezvous.tidy(NetTidy.text(d.get("f"), 8))
	if from == "" or from == number or _blocked.has(from):
		return false
	var title := NetTidy.player_name(d.get("n"))
	match d.get("r"):
		"d":
			var pub: Variant = d.get("k")
			if not pub is String or (pub as String).length() > 900 or asks.any(func(a: Dictionary) -> bool: return a.number == from):
				return false
			var known := friend(from)
			if not known.is_empty() and known.has("answer"):
				return false                                 # il n'a pas encore lu ma réponse
			if asks.size() >= MOST_ASKS:
				return false
			asks.append({"number": from, "name": title, "pub": pub})
			# demandes croisées : un seul des deux répond, toujours le même
			if sent.any(func(s: Dictionary) -> bool: return s.number == from):
				if number < from:
					accept(from)
				else:
					asks.pop_back()
				return true
			news.emit("Amis", "%s veut être ton ami." % title)
			return true
		"o":
			if not sent.any(func(s: Dictionary) -> bool: return s.number == from) or not d.get("k") is String:
				return false
			var secret := _crypto.decrypt(_key, Marshalls.base64_to_raw(d.k))
			if secret.size() != 32:
				return false
			sent = sent.filter(func(s: Dictionary) -> bool: return s.number != from)
			_befriend(from, title, secret)
			news.emit("Amis", "%s a accepté : vous êtes amis !" % title)
			return true
	return false


## Dans le fil que nous partageons.
func _on_letter(f: Dictionary, d: Dictionary) -> bool:
	if f.is_empty():
		return false
	f.erase("answer")                                    # il a bien reçu notre secret
	match d.get("r"):
		"h":
			var card := Marshalls.base64_to_raw(NetTidy.text(d.get("k"), 60))
			if card.size() == 32:
				f.card = card
				_boxes.erase("+" + str(f.number))
				_rewind = int(now() - HERE)                  # ses annonces récentes n'ont pas encore été lues
			f.name = NetTidy.player_name(d.get("n"))
			return true
		"m":
			var id := NetTidy.text(d.get("i"), 12)
			var text := NetTidy.text(d.get("t"), LONGEST)
			if id == "" or text == "":
				return false
			(f.get_or_add("owed", []) as Array).append(id)
			if (threads.get(f.number, []) as Array).any(func(l: Dictionary) -> bool: return l.id == id):
				return true
			_keep(f.number, {"mine": false, "text": text, "at": NetTidy.number(d.get("q"), 0.0, now(), now()), "id": id, "got": true, "last": 0.0})
			unread[f.number] = int(unread.get(f.number, 0)) + 1
			news.emit(f.name, text)
			return true
		"v":
			var list: Variant = d.get("l")
			if list is Array:
				for line: Dictionary in threads.get(f.number, []):
					if line.mine and (list as Array).has(line.id):
						line.got = true
			return true
		"x":
			var title: String = f.name
			_forget(f.number)
			news.emit("Amis", "%s n'est plus dans ton carnet." % title)
			return true
	return false


## Sur le tableau d'annonces d'un ami.
func _on_board(f: Dictionary, d: Dictionary, at: int) -> bool:
	if f.is_empty() or not NetTidy.same(d.get("r"), "p") or at < int(f.shown.get("at", 0)):
		return false
	var before := shown(f)
	f.name = NetTidy.player_name(d.get("n"))
	f.shown = {"on": NetTidy.yes(d.get("e")), "at": at, "code": Rendezvous.tidy(NetTidy.text(d.get("c"), 9)),
		"crowd": NetTidy.whole(d.get("j"), 1, 8, 1), "version": NetTidy.text(d.get("v"), 12)}
	var after := shown(f)
	if not after.is_empty():
		if after.code != "" and before.get("code", "") != after.code:
			news.emit("Amis", "%s a ouvert une partie : rejoins sa partie depuis ton téléphone." % f.name)
		elif before.is_empty():
			news.emit("Amis", "%s vient de se connecter." % f.name)
	return true


# --- Sur le disque ----------------------------------------------------------------------------------------------

func _save() -> void:
	if number == "":
		return
	var list := friends.map(func(f: Dictionary) -> Dictionary:
		var out := f.duplicate()
		out.key = Marshalls.raw_to_base64(f.key)
		out.card = Marshalls.raw_to_base64(f.card) if f.card.size() > 0 else ""
		return out)
	var book := FileAccess.open(file, FileAccess.WRITE)
	if book != null:
		book.store_string(JSON.stringify({"numero": number, "cle": _key.save_to_string(), "carte": Marshalls.raw_to_base64(_card), "depuis": _since,
			"amis": list, "recues": asks, "envoyees": sent, "fils": threads, "non_lus": unread, "bloques": _blocked}))


func _load() -> void:
	if not FileAccess.file_exists(file):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not d is Dictionary or Rendezvous.tidy(str(d.get("numero", ""))) == "":
		return
	var key := CryptoKey.new()
	if key.load_from_string(str(d.get("cle", ""))) != OK:
		return
	_key = key
	number = d.numero
	_card = Marshalls.base64_to_raw(str(d.get("carte", "")))
	_since = int(d.get("depuis", 0))
	_boxes["moi"] = SealedBox.from_word(number, "courrier")
	for f: Dictionary in d.get("amis", []):
		f.key = Marshalls.base64_to_raw(f.key)
		f.card = Marshalls.base64_to_raw(f.card) if f.card != "" else PackedByteArray()
		friends.append(f)
		_boxes[f.number] = SealedBox.from_key(f.key)
	asks = d.get("recues", [])
	sent = d.get("envoyees", [])
	threads = d.get("fils", {})
	unread = d.get("non_lus", {})
	_blocked = d.get("bloques", [])
