extends "res://scripts/phone/phone_page.gd"
## Annonces : des pièces d'occasion chez les gens du village, et vendre les siennes.

const Private := preload("res://scripts/dealer/private.gd")
const WHY := ["Je vide mon garage.", "Ma voiture est partie à la casse, pas cette pièce.", "Achetée en double, mon mari l'avait déjà.", "Jamais montée chez moi, elle vient d'un voisin.",
	"Elle prend la poussière depuis deux ans.", "Je passe au vélo.", "Prix ferme, je ne suis pas marchand de tapis.", "Cause déménagement."]


func build(page: VBoxContainer, topic: Variant) -> void:
	if topic is Dictionary and topic.has("entry"):
		_car(page, topic)
	elif topic is Dictionary:
		_ad(page, topic)
	elif topic is Vector2i:
		_car_price(page, topic.x)
	elif topic is String and topic == "autos":
		_cars(page)
	elif topic is String and topic == "autos_vendre":
		_my_cars(page)
	elif topic is String:
		_mine(page)
	elif topic is int:
		_price(page, topic)
	else:
		_list(page)


func _list(page: VBoxContainer) -> void:
	page.add_child(Kit.row("Voitures", "Des particuliers vendent la leur", "%d" % Private.ads().size(), phone.go.bind("annonces", "autos"), true, Kit.GREEN))
	page.add_child(Kit.action("Vendre une de mes pièces", phone.go.bind("annonces", "vendre"), true, Kit.GREEN))
	var b := PhoneBook.book()
	if not (b["deals"] as Array).is_empty():
		page.add_child(Kit.title("On m'attend"))
		for d: Dictionary in b["deals"]:
			page.add_child(Kit.row(Data.part_label(d["part"]), _where(d), "%d €" % int(d["price"]), phone.go.bind("annonces", d), true, Kit.GREEN))
	page.add_child(Kit.title("Aujourd'hui dans le village"))
	var list := PhoneBook.ads()
	for ad: Dictionary in list:
		page.add_child(Kit.row(Data.part_label(ad["part"]), "%s, neuve à %d €" % [_worn(ad["part"]), int(ad["new"])], "%d €" % int(ad["price"]), phone.go.bind("annonces", ad), true, Kit.GREEN))
	if list.is_empty():
		page.add_child(Kit.text("Plus rien aujourd'hui. De nouvelles annonces arrivent chaque matin.", 15, Kit.SOFT))


func _worn(part: Dictionary) -> String:
	return "état : %s" % Data.condition_word(float(part["cond"]))


func _where(ad: Dictionary) -> String:
	var door: Dictionary = game.deals.door_of(ad)
	return "%s, %s" % [door["who"][0], game.deals.address(ad)]


func _ad(page: VBoxContainer, ad: Dictionary) -> void:
	phone.heading("%d €" % int(ad["price"]))
	var c := Kit.card()
	c.add_child(Kit.text(Data.part_label(ad["part"]), 19))
	c.add_child(Kit.text("%s. Neuve, elle vaut %d €." % [JobProps.title(_worn(ad["part"])), int(ad["new"])], 15, Kit.SOFT))
	c.add_child(Kit.text("« %s »" % WHY[int(ad["why"]) % WHY.size()], 16))
	c.add_child(Kit.text(_where(ad), 15, Kit.SOFT))
	page.add_child(c.get_parent())
	var at: Vector3 = game.deals.door_of(ad)["at"]
	if ad["id"] in PhoneBook.book()["taken"] or (PhoneBook.book()["deals"] as Array).has(ad):
		page.add_child(Kit.text("On t'attend. Sonne à la porte et paie sur place.", 16))
		page.add_child(Kit.action("M'y emmener (%s)" % far(Vector2(at.x, at.z)), guide_to.bind("Annonce", Vector2(at.x, at.z))))
		page.add_child(Kit.action("Annuler", func() -> void:
			(PhoneBook.book()["deals"] as Array).erase(ad)
			phone.go("annonces"), true, Kit.RED))
	else:
		page.add_child(Kit.action("Je passe la chercher", func() -> void:
			PhoneBook.take_ad(ad)
			guide_to("Annonce", Vector2(at.x, at.z)), true, Kit.GREEN))


func _mine(page: VBoxContainer) -> void:
	phone.heading("Vendre")
	for s: Dictionary in PhoneBook.book()["sales"]:
		page.add_child(Kit.row(Data.part_label(s["part"]), "En vente à %d €, on attend un acheteur" % int(s["price"]), "Retirer", func() -> void:
			PhoneBook.take_back(s)
			phone.redraw(), true, Kit.RED))
	page.add_child(Kit.title("Dans mon coffre"))
	if State.inventory.is_empty():
		page.add_child(Kit.text("Ton coffre est vide. Fouille les tas de la casse, il y a toujours quelque chose à revendre.", 15, Kit.SOFT))
	for i in State.inventory.size():
		var p: Dictionary = State.inventory[i]
		page.add_child(Kit.row(Data.part_label(p), _worn(p), "≈ %d €" % PhoneBook.worth(p), phone.go.bind("annonces", i)))


func _price(page: VBoxContainer, index: int) -> void:
	if index >= State.inventory.size():
		phone.topic = "vendre"
		_mine(page)
		return
	var p: Dictionary = State.inventory[index]
	phone.heading("À quel prix ?")
	page.add_child(Kit.text("%s, %s" % [Data.part_label(p), _worn(p)], 17))
	var hints := ["Part dans les deux heures, à coup sûr", "Part presque toujours dans la journée", "Peut attendre longtemps, et ne pas partir"]
	for k in PhoneBook.PRICES.size():
		var price := maxi(3, int(round(PhoneBook.worth(p) * float(PhoneBook.PRICES[k][1]))))
		page.add_child(Kit.row(PhoneBook.PRICES[k][0], hints[k], "%d €" % price, func() -> void:
			PhoneBook.sell(index, k)
			phone.go("annonces", "vendre"), true, Kit.GREEN))


# --- Voitures -------------------------------------------------------------------------------------

func _cars(page: VBoxContainer) -> void:
	phone.heading("Voitures")
	page.add_child(Kit.action("Vendre une de mes voitures", phone.go.bind("annonces", "autos_vendre"), true, Kit.GREEN))
	for ad: Dictionary in Private.ads():
		var e: Dictionary = ad["entry"]
		page.add_child(Kit.row(Data.CARS[e["car_id"]]["name"], "%s km, %s" % [Shops.spaced(int(e["odometer"])), Private.SPOTS[int(ad["spot"])][5]], "%s €" % Shops.spaced(int(ad["price"])),
			phone.go.bind("annonces", ad), true, Kit.GREEN))
	page.add_child(Kit.text("Vérifie toujours la voiture avant de payer : tout le monde ne dit pas la vérité.", 15, Kit.SOFT))


func _car(page: VBoxContainer, ad: Dictionary) -> void:
	var e: Dictionary = ad["entry"]
	var row: Array = Private.SPOTS[int(ad["spot"])]
	phone.heading("%s €" % Shops.spaced(int(ad["price"])))
	var c := Kit.card()
	c.add_child(Kit.text(Data.CARS[e["car_id"]]["name"], 19))
	c.add_child(Kit.text("%d ch, %s km" % [int(Data.CARS[e["car_id"]]["power"]), Shops.spaced(int(e["odometer"]))], 15, Kit.SOFT))
	c.add_child(Kit.text("« %s »" % Private.PITCH[int(ad["talk"])], 16))
	c.add_child(Kit.text("%s, %s" % [row[4], row[5]], 15, Kit.SOFT))
	page.add_child(c.get_parent())
	var at := Vector2(row[0], row[1])
	page.add_child(Kit.action("Aller la voir (%s)" % far(at), guide_to.bind("À vendre", at), true, Kit.GREEN))


func _my_cars(page: VBoxContainer) -> void:
	phone.heading("Vendre une voiture")
	for s: Dictionary in Private.sales():
		page.add_child(Kit.row(Data.CARS[s["entry"]["car_id"]]["name"], "En vente à %s €, on attend un acheteur" % Shops.spaced(int(s["price"])), "Retirer", func() -> void:
			Private.take_back(s)
			phone.redraw(), true, Kit.RED))
	page.add_child(Kit.title("Dans mon garage"))
	if State.garage.is_empty() or not State.trial.is_empty():
		page.add_child(Kit.text("Tu ne peux vendre qu'une voiture rangée au garage, pas celle avec laquelle tu roules.", 15, Kit.SOFT))
		return
	for i in State.garage.size():
		var e: Dictionary = State.garage[i]
		page.add_child(Kit.row(Data.CARS[e["car_id"]]["name"], "%s km" % Shops.spaced(int(e["odometer"])), "≈ %s €" % Shops.spaced(int(State.car_value(e))), phone.go.bind("annonces", Vector2i(i, 0))))


func _car_price(page: VBoxContainer, index: int) -> void:
	if index >= State.garage.size():
		phone.topic = "autos_vendre"
		_my_cars(page)
		return
	var e: Dictionary = State.garage[index]
	phone.heading("À quel prix ?")
	page.add_child(Kit.text("%s, %s km" % [Data.CARS[e["car_id"]]["name"], Shops.spaced(int(e["odometer"]))], 17))
	var hints := ["Part dans la journée, à coup sûr", "Part presque toujours en un jour", "Peut attendre deux jours, et ne pas partir"]
	for k in Private.PRICES.size():
		page.add_child(Kit.row(Private.PRICES[k][0], hints[k], "%s €" % Shops.spaced(Private.ask(e, k)), func() -> void:
			Private.sell(index, k)
			phone.go("annonces", "autos_vendre"), true, Kit.GREEN))
