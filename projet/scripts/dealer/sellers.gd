extends Node3D
## Les vendeurs des annonces de voitures : ils attendent à côté de leur auto. On vérifie, on essaie, on discute, on achète.

const Private := preload("res://scripts/dealer/private.gd")
const NEAR := 190.0                      # au-delà, la voiture et son vendeur n'existent pas

var game: Node
var _stands := {}                        # numéro de place -> [annonce, voiture, vendeur]
var _wait := 1.0
var _busy := 0.0
var _then := Callable()


func setup(owner_: Node) -> void:
	game = owner_


static func place(spot: int) -> Vector3:
	return Vector3(Private.SPOTS[spot][0], 0, Private.SPOTS[spot][1])


func _process(delta: float) -> void:
	if _busy > 0.0:
		_busy -= delta
		if _busy <= 0.0:
			game.avatar.enabled = game.modal == null
			_then.call()
	_wait -= delta
	if _wait > 0.0 or not game.playing:
		return
	_wait = 1.0
	for s: Dictionary in Private.settle():
		var title: String = Data.CARS[s["entry"]["car_id"]]["name"]
		game.text_from("Annonces", "Vendue ! Ta %s est partie à %s €." % [title, Shops.spaced(int(s["price"]))] if s["sold"] else
			"Personne n'a voulu de ta %s à %s €. Elle est revenue dans ton garage, essaie moins cher." % [title, Shops.spaced(int(s["price"]))])
	_refresh()


## Pose les voitures proches, retire celles qui sont vendues, parties ou lointaines.
func _refresh() -> void:
	var here: Vector3 = game._player_position()
	var ads := Private.ads()
	for spot: int in _stands.keys():
		var stand: Array = _stands[spot]
		if not ads.has(stand[0]) or Vector2(here.x, here.z).distance_to(Vector2(place(spot).x, place(spot).z)) > NEAR + 40.0:
			(stand[1] as Node).queue_free()
			(stand[2] as Node).queue_free()
			_stands.erase(spot)
	for ad: Dictionary in ads:
		var spot := int(ad["spot"])
		if not _stands.has(spot) and Vector2(here.x, here.z).distance_to(Vector2(place(spot).x, place(spot).z)) < NEAR:
			_stands[spot] = _put(ad)
			return                                    # une seule à la fois


func _put(ad: Dictionary) -> Array:
	var row: Array = Private.SPOTS[int(ad["spot"])]
	var e: Dictionary = ad["entry"]
	var car := ParkedCar.new()
	add_child(car)
	car.setup(e["car_id"], e["slots"], State.entry_look(e), e["impacts"])
	car.global_transform = _spot_of(int(ad["spot"]))
	var tag := JobProps.text(car, "À VENDRE", Vector3(0, float(car.info["height"]) + 0.36, 0), 0.0, 0.17, Color(1.0, 0.86, 0.35), 34.0, "large")
	tag.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	tag.outline_size = 16
	var who := NPC.new()
	var side := car.global_transform * Vector3(-float(car.info["width"]) * 0.5 - 0.95, 0, -0.9)
	who.position = Vector3(side.x, game.world.ground_at(side.x, side.z) + 0.02, side.z)
	who.rotation.y = float(row[2]) + PI / 2
	add_child(who)
	seed(hash(row[4]))
	var face := Humanoid.random_look()
	face["gender"] = row[3]
	face["beard"] = 0 if int(row[3]) == 1 else int(face["beard"])
	randomize()
	who.setup(face, row[4])
	who.player = game.avatar
	return [ad, car, who]


func _spot_of(spot: int) -> Transform3D:
	var p := place(spot)
	return Transform3D(Basis(Vector3.UP, float(Private.SPOTS[spot][2])), Vector3(p.x, game.world.ground_at(p.x, p.z) + 0.01, p.z))


func offer(at: Vector3) -> Array:
	if _busy > 0.0:
		return ["…", Callable()]
	for spot: int in _stands:
		var car: ParkedCar = _stands[spot][1]
		var local := car.global_transform.affine_inverse() * at
		if (absf(local.x) < 2.3 and absf(local.z) < float(car.info["half_length"]) + 1.3 or at.distance_to((_stands[spot][2] as Node3D).global_position) < 2.4) and absf(local.y) < 3.0:
			return ["Voir la voiture de %s : %s, %s €" % [Private.SPOTS[spot][4], Data.CARS[car.car_id]["name"], Shops.spaced(int(_stands[spot][0]["price"]))], open.bind(_stands[spot][0])]
	return []


func markers() -> Array:
	return Private.ads().map(func(ad: Dictionary) -> Array:
		var p := place(int(ad["spot"]))
		return [Vector2(p.x, p.z), Color(0.95, 0.62, 0.72), "À vendre : %s" % Data.CARS[ad["entry"]["car_id"]]["name"], "V"])


# --- Face au vendeur --------------------------------------------------------------------------------------------

func open(ad: Dictionary, said := "", mood := "content") -> void:
	var row: Array = Private.SPOTS[int(ad["spot"])]
	var e: Dictionary = ad["entry"]
	var m := Modal.new(Data.CARS[e["car_id"]]["name"], "", 660.0, 450.0)
	game._open_modal(m)
	if _stands.has(int(ad["spot"])):
		(_stands[int(ad["spot"])][2] as NPC).converse(4.0, mood)
	m.set_subtitle("%s en demande %s €.      Tu as %s €." % [row[4], Shops.spaced(int(ad["price"])), Shops.spaced(State.money)])
	m.add_text(said if said != "" else "« %s »" % Private.PITCH[int(ad["talk"])], UIKit.TEXT)
	m.add_text("%d ch      %s km au compteur      cote : environ %s €" % [int(Data.CARS[e["car_id"]]["power"]), Shops.spaced(int(e["odometer"])), Shops.spaced(int(_quoted(e)))], UIKit.TEXT)
	for f: String in ad["seen"]:
		m.add_text("⚠ " + Private.clue(ad, f), UIKit.ORANGE)
	for c: String in Private.CHECKS:
		if c in ad["done"]:
			if not (ad["faults"] as Array).any(func(f: String) -> bool: return Private.FAULTS[f][0] == c):
				m.add_text("✓ %s : rien à signaler." % Private.CHECKS[c][0])
		else:
			m.add_button(Private.CHECKS[c][0], _check.bind(m, ad, c))
	m.add_button("L'essayer sur la route", _try_out.bind(m, ad))
	if int(ad["tries"]) < 3:
		m.add_button("Négocier", _haggle_page.bind(m, ad))
	m.add_button("L'acheter : %s €" % Shops.spaced(int(ad["price"])), _buy.bind(m, ad), State.money >= int(ad["price"]))


## La cote d'une voiture comme celle-là, si tout ce qui est annoncé était vrai.
static func _quoted(e: Dictionary) -> float:
	var honest := e.duplicate(true)
	for slot: String in honest["slots"]:
		if honest["slots"][slot] != null:
			honest["slots"][slot]["cond"] = maxf(0.72, float(honest["slots"][slot]["cond"]))
	honest["rust"] = minf(0.15, float(honest["rust"]))
	return roundf(State.car_value(honest) / 100.0) * 100.0


func _check(m: Modal, ad: Dictionary, what: String) -> void:
	m.close()
	var row: Array = Private.CHECKS[what]
	var car: ParkedCar = _stands[int(ad["spot"])][1] if _stands.has(int(ad["spot"])) else null
	var avatar: PlayerAvatar = game.avatar
	if car != null:
		var half: float = car.info["half_length"]
		var goal: Vector3 = {"capot": Vector3(0, 0, -half), "roues": Vector3(signf((car.global_transform.affine_inverse() * avatar.global_position).x), 0, -half * 0.6)}.get(what, Vector3.ZERO)
		var to := car.global_transform * goal - avatar.global_position
		avatar.body.rotation.y = atan2(-to.x, -to.z)
		if what == "capot":
			car.model.opening["hood"] = 1.0
	avatar.enabled = false
	if row[1] != "":
		avatar.body.gesture(row[1], row[2])
	var weak: bool = what == "cle" and "batterie" in ad["faults"]
	Son.play("demarreur_faible" if weak else row[3], -5.0)
	_busy = row[2]
	_then = _found.bind(ad, what, car)


func _found(ad: Dictionary, what: String, car: ParkedCar) -> void:
	var clues := Private.look(ad, what)
	if car != null and is_instance_valid(car):
		car.model.opening["hood"] = 0.0
	var said := "Rien d'anormal de ce côté-là."
	for f: String in ad["faults"]:
		if Private.FAULTS[f][0] == what:
			said = str(Private.FAULTS[f][3])
	if not clues.is_empty():
		Son.play("ui_succes", -10.0, 1.0, "Interface")
	game._save()
	open(ad, said)


func _try_out(m: Modal, ad: Dictionary) -> void:
	m.close()
	var spot := int(ad["spot"])
	if not _stands.has(spot):
		return
	var car: ParkedCar = _stands[spot][1]
	var from := car.global_transform
	var feet: Transform3D = Transform3D(Basis(Vector3.UP, float(Private.SPOTS[spot][2])), from * Vector3(-float(car.info["width"]) * 0.5 - 1.6, 0.05, 0.4))
	car.visible = false                               # c'est elle qu'on conduit
	car.collision_layer = 0
	await game.trial.begin((ad["entry"] as Dictionary).duplicate(true), Data.CARS[ad["entry"]["car_id"]]["name"], from.translated(Vector3(0, 0.06, 0)), feet, _back.bind(ad))


func _back(bill: int, ad: Dictionary) -> void:
	var spot := int(ad["spot"])
	if _stands.has(spot):
		var car: ParkedCar = _stands[spot][1]
		car.visible = true
		car.collision_layer = 2
	var paid := mini(bill, State.money)
	if paid > 0:
		State.add_money(-paid, "Dégâts pendant l'essai")
	var felt := ""
	if "choc" in ad["faults"] and not "choc" in ad["seen"]:
		ad["seen"].append("choc")
		felt = "Elle tirait franchement d'un côté : elle a dû être accidentée."
	elif "freins" in ad["faults"] and not "freins" in ad["seen"]:
		ad["seen"].append("freins")
		felt = "La pédale de frein s'enfonçait sans grand effet."
	elif "joint" in ad["faults"] and not "joint" in ad["seen"]:
		ad["seen"].append("joint")
		felt = "Le moteur manquait de souffle et chauffait."
	open(ad, ("« Il y a %d € de casse, à ta charge ! »  " % paid if paid > 0 else "") + (felt if felt != "" else "Sur la route, rien de surprenant."))


# --- Négocier et payer ------------------------------------------------------------------------------------------

func _haggle_page(m: Modal, ad: Dictionary) -> void:
	m.clear()
	m.set_subtitle("Il en demande %s €." % Shops.spaced(int(ad["price"])) if int(Private.SPOTS[int(ad["spot"])][3]) == 0 else "Elle en demande %s €." % Shops.spaced(int(ad["price"])))
	if (ad["seen"] as Array).is_empty():
		m.add_text("Tu n'as trouvé aucun défaut : difficile de faire baisser le prix. Vérifie-la d'abord.")
	else:
		m.add_text("Tu lui montres ce que tu as trouvé : %d défaut%s." % [ad["seen"].size(), "s" if ad["seen"].size() > 1 else ""], UIKit.TEXT)
	var price := float(ad["price"])
	var done := {}
	for part: float in [0.92, 0.84, 0.74, 0.62, 0.50]:
		var sum := int(price * part / 10.0) * 10
		if not done.has(sum):
			done[sum] = true
			m.add_button("Proposer %s €" % Shops.spaced(sum), _propose.bind(m, ad, sum))
	m.add_button("← Retour", open.bind(ad))


func _propose(m: Modal, ad: Dictionary, sum: int) -> void:
	var before := int(ad["price"])
	var answer := Private.haggle(ad, sum)
	m.close()
	Son.play("ui_succes" if answer[0] else "ui_refus", -8.0, 1.0, "Interface")
	if answer[0]:
		open(ad, "« Bon… d'accord pour %s €. Mais vous l'emmenez aujourd'hui. »" % Shops.spaced(int(answer[1])))
	elif int(answer[1]) < before:
		open(ad, "« Vous plaisantez ? Je peux descendre à %s €. »" % Shops.spaced(int(answer[1])), "etonne")
	else:
		open(ad, "« Non. C'est mon dernier prix. »" if int(ad["tries"]) >= 3 else "« À ce prix-là, je la garde ! »", "serieux")
	game._save()


func _buy(m: Modal, ad: Dictionary) -> void:
	m.close()
	var spot := int(ad["spot"])
	var from := _spot_of(spot)
	if _stands.has(spot):
		(_stands[spot][1] as Node).queue_free()
		(_stands[spot][2] as Node).queue_free()
		_stands.erase(spot)
	var hidden: Array = (ad["faults"] as Array).filter(func(f: String) -> bool: return not f in ad["seen"])
	State.add_money(-int(ad["price"]), "Achat : %s" % Data.CARS[ad["entry"]["car_id"]]["name"])
	State.garage.append(Private.bought(ad))
	Son.play("ui_argent", -4.0)
	game.change_car(State.garage.size() - 1, from.translated(Vector3(0, 0.06, 0)))
	game.hud.toast("Affaire conclue ! Ton ancienne voiture est rangée dans ton garage.")
	if not hidden.is_empty():
		game.text_from("Marcel", "J'ai jeté un œil à ta trouvaille. %s La prochaine fois, regarde bien avant de payer !" % Private.clue(ad, hidden[0]))
