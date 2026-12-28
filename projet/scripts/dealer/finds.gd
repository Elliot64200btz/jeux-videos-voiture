extends Node3D
## Les voitures oubliées dans les lieux abandonnés : une rumeur, une ruine sous les ronces, une carte grise dans la boîte à gants,
## un propriétaire à appeler ; puis on la remet en route sur place avec ses propres pièces, ou on fait venir la dépanneuse.
## L'avancement est dans State.finds : lieux connus (« lieux ») et, par voiture, son étape (« 0 » à « 5 »).

const PhoneBook := preload("res://scripts/phone/phone_book.gd")

enum { HIDDEN, CLEARED, SEEN, AGREED, TAKEN }

## Lieux : nom, centre, qui en parle, la rumeur.
const SITES := {
	"ancienne": ["Ancienne concession Mizora", Vector2(-864, 162), "Marcel",
		"Tu connais l'ancien garage Mizora, au bord de la nationale, à l'ouest ? Fermé depuis vingt ans, et personne n'a jamais vidé la vitrine. Je dis ça…"],
	"autodrome": ["Autodrome des Genêts", Vector2(-170, 500), "Bernard",
		"Mon père m'emmenait à l'autodrome des Genêts, au sud de la nationale. Quand ils ont fermé, ils ont laissé des voitures dans les stands. Elles y sont peut-être encore !"],
	"chateau": ["Château de Montrevel", Vector2(-262, -392), "Gérard",
		"Au château de Montrevel, sur la route du col, le vieux comte collectionnait les autos. Le toit est tombé, mais les écuries tiennent debout. Moi, j'irais voir."],
}
## Voitures : lieu, modèle, position, cap, propriétaire, prix demandé, état général, ce qui manque, ce qu'on lit sur la carte grise, sa réponse au téléphone.
const CARS := [
	["ancienne", "tsubame", Vector3(-874.5, 13.23, 156.5), 1.15, "M. Tessier", 1300, 0.46, ["battery", "tires"], "« Garage de la Nationale, voiture d'exposition. »",
		"« La Tsubame de la vitrine ? Je n'ai jamais pu la vendre, ni remettre les pieds là-bas. Prenez-la, et faites-la rouler pour moi. »"],
	["ancienne", "levant", Vector3(-877.0, 13.05, 144.2), -PI / 2, "M. Tessier", 750, 0.32, ["battery", "tires", "spark_plugs"], "« Garage de la Nationale, véhicule d'atelier. »",
		"« Celle de l'atelier ? C'était la mienne, je dérapais sur le parking avec, le soir. Ne le dites pas à ma femme. »"],
	["autodrome", "zenith", Vector3(-147.0, 4.44, 463.6), PI, "Mme Aubry", 1500, 0.36, ["battery", "tires"], "« Écurie Aubry, engagée au Grand Prix des Genêts. »",
		"« La Zenith de mon mari… Elle a gagné ici, vous savez. Il aurait aimé qu'on la répare plutôt qu'on la pleure. »"],
	["autodrome", "rallye", Vector3(-207.8, 4.44, 468.3), PI, "M. Costa", 1200, 0.34, ["battery", "tires", "radiator"], "« Paulo Costa, pilote amateur. »",
		"« Sous la tribune ? Elle y est encore ? J'avais tout cassé la veille de la course, et j'étais trop vexé pour revenir ! »"],
	["chateau", "tempesta", Vector3(-227.4, 28.53, -390.0), PI / 2, "Mlle de Montrevel", 1700, 0.40, ["battery", "tires"], "« Comte Armand de Montrevel. »",
		"« L'italienne de mon grand-père ! Il descendait chercher le pain avec, à une vitesse… Je préfère la savoir sur la route que sous les tuiles. »"],
	["chateau", "sechs", Vector3(-255.6, 28.56, -415.4), 0.7, "Mlle de Montrevel", 800, 0.28, ["battery", "tires", "alternator"], "« Comte Armand de Montrevel, voiture de ville. »",
		"« Dans la salle de bal ? Oui, c'est tout lui. Il l'avait garée là un soir d'orage, et le plafond est tombé avant qu'il la ressorte. »"],
]
const NAMES := {"battery": "une batterie", "tires": "quatre pneus", "spark_plugs": "des bougies", "radiator": "un radiateur", "alternator": "un alternateur"}
const NEAR := 210.0
const TOW := 140                         # la dépanneuse de Marcel

var game: Node
var _cars := {}                          # numéro -> ParkedCar
var _brush := {}                         # numéro -> ronces à couper
var _wait := 2.0
var _busy := 0.0
var _then := Callable()


func setup(owner_: Node) -> void:
	game = owner_


static func step_of(i: int) -> int:
	return clampi(int(State.finds.get(str(i), HIDDEN)), HIDDEN, TAKEN)


static func known() -> Array:
	if not State.finds.get("lieux") is Array:
		State.finds["lieux"] = []
	return State.finds["lieux"]


func _process(delta: float) -> void:
	if _busy > 0.0:
		_busy -= delta
		if _busy <= 0.0:
			game.avatar.enabled = game.modal == null
			_then.call()
	_wait -= delta
	if _wait > 0.0 or not game.playing:
		return
	_wait = 0.8
	var here: Vector3 = game._player_position()
	var flat := Vector2(here.x, here.z)
	for id: String in SITES:
		if not id in known() and flat.distance_to(SITES[id][1]) < 75.0:
			known().append(id)
			game.hud.toast("Lieu découvert : %s. Fouille-le à pied." % SITES[id][0])
			game._save()
	_rumour()
	for i in CARS.size():
		var gap := flat.distance_to(Vector2(CARS[i][2].x, CARS[i][2].z))
		if _cars.has(i) and (gap > NEAR + 50.0 or step_of(i) == TAKEN):
			_remove(i)
		elif not _cars.has(i) and gap < NEAR and step_of(i) != TAKEN:
			_put(i)
			return                                    # une seule à la fois


## Une rumeur par jour à partir du deuxième, tant qu'il reste des lieux inconnus.
func _rumour() -> void:
	if JobBook.day() < 1 or int(State.finds.get("jour", 0)) >= JobBook.day() or game.jobs.current != null or game.events.active():
		return
	State.finds["jour"] = JobBook.day()
	for id: String in SITES:
		if not id in known():
			known().append(id)
			game.text_from(SITES[id][2], SITES[id][3])
			return


## L'épave telle qu'on la trouve ; toujours la même pour une partie donnée.
static func entry(i: int) -> Dictionary:
	var row: Array = CARS[i]
	seed(hash([State.plate if not State.finds.has("graine") else State.finds["graine"], i]))
	var e := State.used_car(row[1], row[6])
	for slot: String in e["slots"]:
		if e["slots"][slot] != null and slot in Data.PANELS:
			e["slots"][slot].merge({"growth": randf_range(0.4, 0.9)}, true)
	for slot: String in row[7]:
		e["slots"][slot] = State.make_part("tires", "std", 0.02) if slot == "tires" else null
	if e["slots"].get("engine") != null:
		e["slots"]["engine"]["cond"] = maxf(0.3, float(e["slots"]["engine"]["cond"]))
	e.merge({"rust": 0.72, "dirt": 1.0, "age": 0.9, "growth": 0.9, "leaves": 1.0, "torn": 0.8, "stickers": [], "lost_caps": [i % 4], "fuel": 0.0, "burst": [0, 1, 2, 3],
		"impacts": State.wreck_impacts(row[1]), "paint": (Color(0.03, 0.15, 0.08) if row[1] == "zenith" else Data.CARS[row[1]]["paint"] as Color).lerp(Color(0.5, 0.5, 0.48), 0.25).to_html()}, true)
	randomize()
	return e


func _put(i: int) -> void:
	if not State.finds.has("graine"):
		State.finds["graine"] = State.plate
	var row: Array = CARS[i]
	var e := entry(i)
	var car := ParkedCar.new()
	add_child(car)
	car.setup(e["car_id"], e["slots"], State.entry_look(e), e["impacts"])
	car.global_transform = Transform3D(Basis(Vector3.UP, row[3]), row[2])
	_cars[i] = car
	if step_of(i) == HIDDEN:
		_brush[i] = _brambles(car, float(car.info["half_length"]))


## Un fouillis de ronces et de branches posé sur la voiture.
func _brambles(car: ParkedCar, half: float) -> Node3D:
	var root := Node3D.new()
	car.add_child(root)
	var mb := MeshBuilder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for k in 210:
		var side := rng.randf_range(-1.0, 1.0)
		var at := Vector3(side * 1.25, rng.randf_range(0.15, 1.45 - 0.75 * side * side), rng.randf_range(-half - 0.4, half + 0.4))
		var r := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.6), rng.randf_range(-1, 1)).normalized() * rng.randf_range(0.2, 0.42)
		var u := r.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()).normalized() * r.length()
		for turn: float in [1.0, -1.0]:
			mb.quad(game.world._mats["ivy"], at - r * turn - u, at + r * turn - u, at + r * turn + u, at - r * turn + u)
	for k in 12:
		var z := rng.randf_range(-half, half)
		mb.beam(game.world._mats["wood"], Vector3(-1.35, 0.1, z), Vector3(rng.randf_range(-0.3, 0.6), 1.55, z + rng.randf_range(-0.5, 0.5)), 0.022)
	mb.commit(root)
	return root


func _remove(i: int) -> void:
	(_cars[i] as Node).queue_free()
	_cars.erase(i)
	_brush.erase(i)


func offer(at: Vector3) -> Array:
	if _busy > 0.0:
		return ["…", Callable()]
	for i: int in _cars:
		var car: ParkedCar = _cars[i]
		var local := car.global_transform.affine_inverse() * at
		if absf(local.x) > 2.5 or absf(local.z) > float(car.info["half_length"]) + 1.5 or absf(local.y) > 2.5:
			continue
		match step_of(i):
			HIDDEN:
				return ["Couper les ronces", _work.bind(i, "accroupi", 3.4, "tournevis", _cleared.bind(i))]
			CLEARED:
				return ["Examiner la %s" % Data.CARS[CARS[i][1]]["name"], _work.bind(i, "penche", 3.2, "porte_ouvre", _examined.bind(i))]
			_:
				return ["%s : que faire ?" % Data.CARS[CARS[i][1]]["name"], open.bind(i)]
	return []


func markers() -> Array:
	var out: Array = []
	for id: String in known():
		if SITES.has(id):
			var left := range(CARS.size()).filter(func(i: int) -> bool: return CARS[i][0] == id and step_of(i) != TAKEN)
			if not left.is_empty():
				out.append([SITES[id][1], Color(0.62, 0.80, 0.55), str(SITES[id][0]), "?"])
	return out


func _work(i: int, kind: String, seconds: float, sound: String, done: Callable) -> void:
	var avatar: PlayerAvatar = game.avatar
	var to := (_cars[i] as Node3D).global_position - avatar.global_position
	avatar.body.rotation.y = atan2(-to.x, -to.z)
	avatar.enabled = false
	avatar.body.gesture(kind, seconds)
	Son.play(sound, -6.0)
	_busy = seconds
	_then = done


func _cleared(i: int) -> void:
	State.finds[str(i)] = CLEARED
	if _brush.has(i):
		(_brush[i] as Node).queue_free()
		_brush.erase(i)
	Son.play("ui_succes", -6.0)
	game.hud.toast("Sous les ronces : une %s ! Regarde dans quel état elle est." % Data.CARS[CARS[i][1]]["name"])
	game._save()


func _examined(i: int) -> void:
	State.finds[str(i)] = SEEN
	game._save()
	open(i)


# --- Que faire de la trouvaille -----------------------------------------------------------------------------------

static func missing(i: int) -> Array:
	return (CARS[i][7] as Array).filter(func(slot: String) -> bool: return _best(slot) < 0)


## La meilleure pièce du coffre pour cet emplacement, ou -1.
static func _best(slot: String) -> int:
	var found := -1
	for k in State.inventory.size():
		var p: Dictionary = State.inventory[k]
		if p["type"] == slot and float(p["cond"]) > 0.1 and (found < 0 or float(p["cond"]) > float(State.inventory[found]["cond"])):
			found = k
	return found


func open(i: int, said := "") -> void:
	var row: Array = CARS[i]
	var info: Dictionary = Data.CARS[row[1]]
	var needs := ", ".join((row[7] as Array).map(func(s: String) -> String: return NAMES[s]))
	var m := Modal.new(info["name"], "%s      Tu as %s €." % [SITES[row[0]][0], Shops.spaced(State.money)], 660.0, 440.0)
	game._open_modal(m)
	if said != "":
		m.add_text(said, UIKit.TEXT)
	m.add_text("Elle dort ici depuis des années. Le moteur tourne à la main : elle est réparable. Il lui faut %s, et de l'essence." % needs, UIKit.TEXT)
	m.add_text("Restaurée, elle vaudrait autour de %s €." % Shops.spaced(int(float(info["price"]))))
	if step_of(i) == SEEN:
		m.add_text("Dans la boîte à gants, la carte grise : %s  Elle appartient toujours à quelqu'un." % row[8], UIKit.ORANGE)
		m.add_button("Appeler %s" % row[4], _call.bind(m, i))
	elif step_of(i) == AGREED:
		var short := missing(i)
		if short.is_empty():
			m.add_button("La remettre en route ici, avec mes pièces", _repair.bind(m, i))
		else:
			m.add_text("Pour la réparer ici, il manque dans ton coffre : %s." % ", ".join(short.map(func(s: String) -> String: return NAMES[s])))
		m.add_button("Appeler la dépanneuse de Marcel : %d €" % TOW, _tow.bind(m, i), State.money >= TOW)


func _call(m: Modal, i: int) -> void:
	m.close()
	Son.play("sonnette", -10.0)
	var row: Array = CARS[i]
	var talk := Modal.new(row[4], "Au téléphone      Tu as %s €." % Shops.spaced(State.money), 640.0, 400.0)
	game._open_modal(talk)
	talk.add_text(row[9], UIKit.TEXT)
	talk.add_text("%s en demande %s €, papiers compris." % [row[4], Shops.spaced(int(row[5]))])
	talk.add_button("D'accord : payer %s €" % Shops.spaced(int(row[5])), _pay.bind(talk, i, int(row[5])), State.money >= int(row[5]))
	if State.finds.get("nego%d" % i) == null:
		talk.add_button("Demander un geste, vu son état", _soften.bind(talk, i))


func _soften(m: Modal, i: int) -> void:
	m.clear()
	State.finds["nego%d" % i] = 1
	var price := int(float(CARS[i][5]) * 0.85 / 10.0) * 10
	m.add_text("« Si vous me promettez de la réparer, et pas de la vendre en pièces… %s €. »" % Shops.spaced(price), UIKit.TEXT)
	m.add_button("Promis : payer %s €" % Shops.spaced(price), _pay.bind(m, i, price), State.money >= price)


func _pay(m: Modal, i: int, price: int) -> void:
	if State.money < price or step_of(i) != SEEN:
		return
	m.close()
	State.add_money(-price, "Achat : %s" % Data.CARS[CARS[i][1]]["name"])
	State.finds[str(i)] = AGREED
	Son.play("ui_argent", -4.0)
	game._save()
	open(i, "L'affaire est faite, elle est à toi. Reste à la sortir d'ici.")


func _repair(m: Modal, i: int) -> void:
	m.close()
	if _cars.has(i):
		(_cars[i] as ParkedCar).model.opening["hood"] = 1.0
		_work(i, "penche", 4.5, "cliquet", _started.bind(i))


## Mes pièces dans l'épave, un fond de jerrican, et elle repart.
func _started(i: int) -> void:
	var e := entry(i)
	for slot: String in CARS[i][7]:
		var at := _best(slot)
		if at < 0:
			open(i)
			return
		e["slots"][slot] = State.take_part(at)
	e["burst"] = []
	e["fuel"] = 10.0
	State.finds[str(i)] = TAKEN
	var from := Transform3D(Basis(Vector3.UP, CARS[i][3]), CARS[i][2] + Vector3(0, 0.08, 0))
	_remove(i)
	State.garage.append(e)
	Son.play("demarreur", -3.0)
	game.change_car(State.garage.size() - 1, from)
	game.hud.toast("Elle tousse, elle crache… elle démarre ! Ton autre voiture est rentrée au garage.")
	game._save()


func _tow(m: Modal, i: int) -> void:
	if State.money < TOW:
		return
	m.close()
	State.add_money(-TOW, "Dépanneuse")
	State.finds[str(i)] = TAKEN
	State.garage.append(entry(i))
	_remove(i)
	Son.play("ui_succes", -4.0)
	game.hud.toast("Marcel est passé avec le plateau : ta trouvaille t'attend dans ton garage.")
	game._save()
