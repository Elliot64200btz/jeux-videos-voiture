class_name Shops
extends Node3D
## Commerces hors du village : occasions et pièces sport à la zone, essence au Relais, voiture bâchée des Granges.

const SPOTS := [Vector3(724.7, 0, -384.4), Vector3(729.9, 0, -384.4), Vector3(735.1, 0, -384.4), Vector3(740.3, 0, -384.4), Vector3(745.5, 0, -384.4)]
const SELLER := Vector3(719.6, 0, -379.5)
const FARMER := Vector3(-651.2, 0, 66.5)
const COVERED := Vector3(-655, 0, 71)
const PUMPS := [Vector3(314, 0, 425), Vector3(326, 0, 425)]
const LITER := 1.85
const THIRST := 8.0                      # la région est petite : l'essence descend huit fois plus vite qu'en vrai
const BARN_PRICE := 1200
const GROUPS := {
	"Moteur": ["engine", "turbo", "air_filter", "exhaust", "spark_plugs", "radiator"],
	"Châssis et pneus": ["tires", "brakes", "suspension"],
	"Électricité et feux": ["battery", "alternator", "headlight_l", "headlight_r", "taillight_l", "taillight_r"],
	"Carrosserie": ["hood", "bumper_f", "bumper_r", "fender_l", "fender_r", "door_l", "door_r", "door_rl", "door_rr", "trunk", "spoiler"],
}

var main: Node
var seller: NPC
var farmer: NPC
var _lot: Array = []                     # [fiche, voiture, étiquette]
var _filling := false
var _owed := 0.0
var _pump: AudioStreamPlayer


func setup(game: Node) -> void:
	main = game
	seller = _person("Josiane", Humanoid.known("Josiane"), SELLER, 2.6)
	farmer = _person("Firmin", Humanoid.known("Firmin"), FARMER, 1.2)
	refresh_market()


func _person(title: String, look: Dictionary, at: Vector3, turn: float) -> NPC:
	var n := NPC.new()
	n.position = Vector3(at.x, main.world.ground_at(at.x, at.z) + 0.02, at.z)
	n.rotation.y = turn
	add_child(n)
	n.setup(look, title)
	n.player = main.avatar
	return n


# --- Voitures d'occasion --------------------------------------------------------------------------

## Le parc change toutes les quatre épreuves, ou quand une place se libère.
func refresh_market() -> void:
	var stamp := State.races / 4
	if State.market.is_empty() or State.market_stamp != stamp:
		State.market_stamp = stamp
		State.market = []
		var ids: Array = Data.CARS.keys().filter(func(id): return not Data.CARS[id].get("start", false) and not Data.CARS[id].get("new", false))
		ids.shuffle()
		ids = ids.slice(0, SPOTS.size() - 1)
		ids.append(["citadine", "berline", "coupe"].pick_random())
		ids.shuffle()
		for id in ids:
			State.market.append(State.used_car(id, randf_range(0.35, 0.85)))
	for row in _lot:
		row[1].queue_free()
	_lot.clear()
	for k in mini(SPOTS.size(), State.market.size()):
		var entry: Dictionary = State.market[k]
		if entry.is_empty():
			continue
		var car := ParkedCar.new()
		add_child(car)
		car.setup(entry.car_id, entry.slots, State.entry_look(entry), entry.impacts)
		var at: Vector3 = SPOTS[k]
		car.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3(at.x, main.world.ground_at(at.x, at.z) + 0.01, at.z))
		var tag := Label3D.new()
		tag.text = "%s\n%s km\n%s €" % [Data.CARS[entry.car_id].name, spaced(int(entry.odometer)), spaced(int(entry.price))]
		tag.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		tag.font_size = 56
		tag.pixel_size = 0.0042
		tag.outline_size = 16
		tag.modulate = Color(1.0, 0.92, 0.6)
		tag.position.y = float(car.info["height"]) + 0.42
		tag.visibility_range_end = 32.0
		car.add_child(tag)
		_lot.append([entry, car, tag])


static func spaced(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = " " + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## Ce qu'on peut faire ici : [texte, action] ou [].
func offer(at: Vector3, driving: bool) -> Array:
	if driving:
		return _pump_offer()
	for row in _lot:
		var car: ParkedCar = row[1]
		var local := car.global_transform.affine_inverse() * at
		if absf(local.x) < 2.1 and absf(local.z) < float(car.info["half_length"]) + 1.3 and absf(local.y) < 3.0:
			return ["Examiner : %s" % Data.CARS[row[0].car_id].name, _show_car.bind(row[0])]
	if at.distance_to(seller.global_position) < 2.8:
		return ["Parler à Josiane", _open_seller]
	if at.distance_to(farmer.global_position) < 2.8 or (State.barn == 0 and Vector2(at.x - COVERED.x, at.z - COVERED.z).length() < 3.6):
		return ["Parler à Firmin" if State.barn > 0 else "Soulever la bâche", _open_barn]
	return []


static func _mean(slots: Dictionary, names: Array) -> int:
	var sum := 0.0
	var n := 0
	for slot in names:
		if not slots.has(slot) or (slots[slot] == null and slot in ["turbo", "spoiler"]):
			continue
		n += 1
		if slots[slot] != null:
			sum += float(slots[slot]["cond"])
	return int(round(100.0 * sum / maxi(1, n)))


static func describe(m: Modal, entry: Dictionary) -> void:
	var c: Dictionary = Data.CARS[entry.car_id]
	m.add_text(c.desc, UIKit.TEXT)
	m.add_text("%d ch      %d kg      %s km au compteur" % [c.power, int(c.mass), spaced(int(entry.odometer))], UIKit.TEXT)
	var rust := float(entry.rust)
	var rot := "saine" if rust < 0.12 else ("quelques points" if rust < 0.35 else ("bien attaquée" if rust < 0.6 else "très rouillée"))
	m.add_text("Moteur %d %%      Châssis %d %%      Électricité %d %%      Carrosserie %d %%, %s" % [_mean(entry.slots, GROUPS["Moteur"]),
		_mean(entry.slots, GROUPS["Châssis et pneus"]), _mean(entry.slots, GROUPS["Électricité et feux"]), _mean(entry.slots, GROUPS["Carrosserie"]), rot], UIKit.TEXT)
	var missing: Array = []
	for slot in entry.slots:
		if entry.slots[slot] == null and not slot in ["turbo", "spoiler"]:
			missing.append(Data.PARTS[slot]["name"].to_lower())
	if not missing.is_empty():
		m.add_text("Il manque : %s." % ", ".join(missing), UIKit.ORANGE)


func _show_car(entry: Dictionary) -> void:
	var c: Dictionary = Data.CARS[entry.car_id]
	var m := Modal.new(c.name, c.kind, 700.0, 330.0)
	main._open_modal(m)
	_car_sheet(m, entry)


func _car_sheet(m: Modal, entry: Dictionary) -> void:
	m.clear()
	describe(m, entry)
	var price := int(entry.price)
	m.add_text("Prix : %s €      Ton argent : %s €" % [spaced(price), spaced(State.money)], UIKit.ORANGE)
	m.add_button("L'acheter et repartir avec (la tienne rentre au garage)", _buy.bind(m, entry, true), State.money >= price)
	m.add_button("L'acheter et la faire livrer au garage de Marcel", _buy.bind(m, entry, false), State.money >= price)
	if not entry.get("haggled", false):
		m.add_button("Marchander", _haggle.bind(m, entry))


func _haggle(m: Modal, entry: Dictionary) -> void:
	entry["haggled"] = true
	var luck := randf()
	if luck < 0.5:
		entry["price"] = int(float(entry.price) * randf_range(0.85, 0.93) / 10.0) * 10
		main.hud.toast("Josiane : « Bon… %s €, et on n'en parle plus. »" % spaced(int(entry.price)))
	elif luck < 0.85:
		main.hud.toast("Josiane : « Le prix, c'est le prix. »")
	else:
		entry["price"] = int(float(entry.price) * 1.04 / 10.0) * 10
		main.hud.toast("Josiane : « Tu veux jouer à ça ? Elle vient d'augmenter. »")
	Son.play("ui_clic", -6.0)
	for row in _lot:
		if row[0] == entry:
			row[2].text = "%s\n%s km\n%s €" % [Data.CARS[entry.car_id].name, spaced(int(entry.odometer)), spaced(int(entry.price))]
	_car_sheet(m, entry)


func _buy(m: Modal, entry: Dictionary, take: bool) -> void:
	var price := int(entry.price)
	if State.money < price:
		return
	State.add_money(-price, "Achat d'une voiture")
	var k := State.market.find(entry)
	if k >= 0:
		State.market[k] = {}
	var where := Transform3D(Basis(Vector3.UP, PI), Vector3(735.1, 14.15, -372.0))
	State.garage.append(entry)
	Son.play("ui_argent", -4.0)
	m.close()
	refresh_market()
	if take:
		main.change_car(State.garage.size() - 1, where)
		main.hud.toast("Elle est à toi ! Ton autre voiture t'attend chez Marcel.")
	else:
		main.hud.toast("Elle est à toi. Marcel la récupère : elle t'attend au garage.")
	main._save()


# --- Pièces ------------------------------------------------------------------------------------------

func _open_seller() -> void:
	seller.converse(3.5, "content")
	var m := Modal.new("Auto-Pièces 107", "", 660.0, 440.0)
	main._open_modal(m)
	_seller_home(m)


const EXTINGUISHER := 45                 # prix en euros


func _seller_home(m: Modal) -> void:
	m.clear()
	m.set_subtitle("Josiane : « Du sport, du neuf, du qui brille. Et sur le parking, mes occasions. »      Argent : %s €" % spaced(State.money))
	for g in GROUPS:
		m.add_button(g, parts_menu.bind(m, g, ["std", "sport"], _seller_home.bind(m)))
	var charge := float(main.car.look.get("extinguisher", 0.0))
	m.add_button("Extincteur de voiture — %d €%s" % [EXTINGUISHER, "      (le tien : %d %%)" % ceili(charge * 100.0) if charge > 0.0 else ""], _buy_extinguisher.bind(m))
	m.add_button("Vendre des pièces de ton coffre (moitié prix)", main._sell_menu.bind(m, 0.5, _seller_home.bind(m)))


## Il reste dans la voiture : à pied, près des flammes, on maintient la touche d'action.
func _buy_extinguisher(m: Modal) -> void:
	if State.money < EXTINGUISHER:
		main.hud.toast("Il te manque %d €." % (EXTINGUISHER - State.money))
		return
	State.add_money(-EXTINGUISHER, "Extincteur")
	main.car.look["extinguisher"] = 1.0
	Son.play("ui_succes", -6.0)
	main.hud.toast("Un extincteur plein dans le coffre. S'il faut s'en servir : descends, approche-toi et maintiens la touche d'action.")
	_seller_home(m)


## Rayon de pièces neuves ; dit aussi si la tienne est fatiguée.
func parts_menu(m: Modal, group: String, tiers: Array, back: Callable) -> void:
	m.clear()
	m.set_subtitle("%s, neuf      Argent : %s €" % [group, spaced(State.money)])
	m.add_button("← Retour", back)
	var seller := "josiane" if "sport" in tiers else "marcel"
	if JobBook.discount(seller) > 0.0:
		m.add_text("Remise maison pour tes coups de main : %d %%, déjà comptée." % int(round(JobBook.discount(seller) * 100.0)), UIKit.ORANGE)
	for slot in GROUPS[group]:
		if not slot in Data.car_slots(main.car.car_id):
			continue
		for tier in tiers:
			if not Data.PARTS[slot].has(tier):
				continue
			var price := JobBook.price(seller, Data.part_price(slot, tier, 1.0))
			var mine = main.car.slots.get(slot)
			var now := "absente de ta voiture" if mine == null else "la tienne : %s, %d %%" % ["sport" if mine["tier"] == "sport" else "série", int(float(mine["cond"]) * 100.0)]
			m.add_button("%s — %s €      (%s)" % [Data.part_label({"type": slot, "tier": tier}), spaced(price), now],
				_buy_part.bind(m, group, tiers, back, slot, tier, price), State.money >= price)


func _buy_part(m: Modal, group: String, tiers: Array, back: Callable, slot: String, tier: String, price: int) -> void:
	if State.money < price:
		return
	State.add_money(-price, "Pièces neuves")
	State.add_to_inventory(State.make_part(slot, tier, 1.0))
	Son.play("ui_argent", -6.0)
	main.hud.toast("%s : dans ton coffre." % Data.part_label({"type": slot, "tier": tier}))
	main._save()
	parts_menu(m, group, tiers, back)


# --- La voiture de Firmin -----------------------------------------------------------------------------

func _open_barn() -> void:
	farmer.converse(5.0, "amuse" if State.barn > 0 else "inquiet")
	var m := Modal.new("La voiture de Firmin", "", 680.0, 330.0)
	main._open_modal(m)
	if State.barn > 0:
		m.add_text("Firmin : « Alors, elle roule ? Fais-la chanter en passant devant chez moi ! »", UIKit.TEXT)
		return
	var c: Dictionary = Data.CARS["kaze"]
	m.set_subtitle("Sous la bâche : une %s." % c.name)
	m.add_text("Firmin : « Mon fils l'avait achetée neuve. Elle dort là depuis 1999, les souris ont mangé la moitié des fils. »", UIKit.TEXT)
	m.add_text("« Si tu me promets de la remettre sur la route, je te la laisse pour %s €. »" % spaced(BARN_PRICE), UIKit.TEXT)
	m.add_text("%d ch, propulsion, six cylindres. Pneus morts, batterie absente, turbos fatigués, rouille partout. Restaurée, elle en vaut %s." % [c.power, spaced(int(c.price)) + " €"])
	m.add_button("Promis. Je l'achète.", _buy_barn.bind(m), State.money >= BARN_PRICE)
	if State.money < BARN_PRICE:
		m.add_text("Il te manque %s €. Firmin : « Reviens quand tu les auras, elle ne va pas s'envoler. »" % spaced(BARN_PRICE - State.money), UIKit.ORANGE)


func _buy_barn(m: Modal) -> void:
	if State.money < BARN_PRICE or State.barn > 0:
		return
	State.add_money(-BARN_PRICE, "Voiture de Firmin")
	State.barn = 1
	var entry := State.used_car("kaze", 0.30)
	for slot in ["battery", "headlight_l", "air_filter", "bumper_f"]:
		entry.slots[slot] = null
	entry.slots["tires"]["cond"] = 0.05
	entry.slots["turbo"]["cond"] = 0.2
	entry.slots["engine"]["cond"] = 0.4
	entry.merge({"rust": 0.7, "dirt": 0.95, "age": 0.8, "odometer": 61200.0, "paint": Color(0.70, 0.70, 0.68).to_html(), "impacts": State.wreck_impacts("kaze"),
		"torn": 0.9, "windows": [0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0], "lost_caps": [0], "leaves": 0.6}, true)
	State.garage.append(entry)
	Son.play("ui_succes", -4.0)
	m.close()
	main.hud.toast("Marcel vient la chercher au plateau : elle t'attend au garage.")
	main._save()


# --- Essence ----------------------------------------------------------------------------------------------

func _near_pump() -> bool:
	var p: Vector3 = main.car.global_position
	for at in PUMPS:
		if absf(p.x - at.x) < 4.4 and absf(p.z - at.z) < 7.5 and absf(p.y - 0.6) < 2.0:
			return true
	return false


static func tank(car: GameCar) -> float:
	return float(car.info.get("tank", 50.0))


func _pump_offer() -> Array:
	if _filling or not _near_pump() or main.car.linear_velocity.length() > 1.2:
		return []
	var room := tank(main.car) - float(main.car.fuel)
	if room < 1.0:
		return []
	return ["Faire le plein : %d L, %d €" % [int(ceil(room)), int(ceil(room * LITER))], _start_fill]


func _start_fill() -> void:
	if State.money < 2:
		main.hud.toast("Pas assez d'argent pour l'essence.")
		return
	_filling = true
	_owed = 0.0
	main.car.engine_running = false
	if _pump == null:
		_pump = AudioStreamPlayer.new()
		_pump.stream = Son.stream("pompe")
		_pump.volume_db = -8.0
		add_child(_pump)
	_pump.play()


func _process(delta: float) -> void:
	if not _filling:
		return
	var car: GameCar = main.car
	var liters := minf(delta * 7.0, tank(car) - car.fuel)
	car.fuel += liters
	_owed += liters * LITER
	while _owed >= 1.0 and State.money > 0:
		_owed -= 1.0
		State.add_money(-1, "Essence, Relais 107")
	if not _pump.playing:
		_pump.play()
	if car.fuel >= tank(car) - 0.05 or State.money <= 0 or car.linear_velocity.length() > 1.5 or not main.driving:
		_filling = false
		_pump.stop()
		Son.play("ui_argent", -6.0)
		main.hud.toast("Réservoir : %d L." % int(car.fuel))
