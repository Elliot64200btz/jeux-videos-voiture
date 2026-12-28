extends RefCounted
## Voitures vendues entre particuliers : annonces, vices cachés, vérifications, négociation, et vendre la sienne.
## Tout est gardé dans State.phone (« autos » : annonces, « autos_vente » : les miennes).

const PhoneBook := preload("res://scripts/phone/phone_book.gd")

## Où la voiture attend : [x, z, cap, vendeur (0 homme, 1 femme), prénom, adresse].
const SPOTS := [
	[36.0, 43.5, 0.0, 1, "Mireille", "Place du village"], [686.7, 317.8, PI, 0, "Yanis", "Grandval, parking Gambetta"],
	[292.0, 447.0, 1.2, 0, "Régis", "Relais 107, au fond du parking"], [-628.0, 47.0, -1.0, 1, "Odile", "Les Granges, cour de la ferme"],
	[684.0, -430.0, 0.4, 0, "Thierry", "Zone industrielle, grand parking"],
]
const ADS := 4
const DAYS := 3                          # une annonce non conclue disparaît au bout de ce temps
## Vérifications : [bouton, geste, durée, son].
const CHECKS := {
	"papiers": ["Lire les papiers et le carnet", "", 1.6, "ui_clic"], "tour": ["Faire le tour de la carrosserie", "accroupi", 2.6, "porte_ouvre"],
	"roues": ["Regarder les pneus et les freins", "accroupi", 2.6, "cliquet"], "capot": ["Ouvrir le capot", "penche", 2.8, "capot_ouvre"],
	"cle": ["Démarrer à froid", "penche", 2.4, "demarreur"],
}
## Vices : où on les trouve, l'indice, ce qu'on peut faire baisser (part du prix du modèle), ce que dit le vendeur.
const FAULTS := {
	"compteur": ["papiers", "Le contrôle technique d'il y a deux ans annonce %s km. Le compteur a été trafiqué !", 0.16, "« Ah ça… c'était déjà comme ça quand je l'ai eue. »"],
	"choc": ["tour", "La portière et l'aile n'ont pas tout à fait la même teinte : elle a été accidentée et repeinte.", 0.15, "« Un petit accrochage de parking, trois fois rien. »"],
	"rouille": ["tour", "Sous les tapis, le plancher est piqué de rouille.", 0.10, "« Elle a dormi dehors un hiver. Ou deux. »"],
	"pneus": ["roues", "Les pneus sont lisses comme des savonnettes.", 0.05, "« Ils tiennent encore bien la route, par temps sec. »"],
	"freins": ["roues", "Les disques sont creusés, les plaquettes au bout du bout.", 0.05, "« Elle freine, elle freine. Faut anticiper. »"],
	"joint": ["capot", "Sous le bouchon d'huile, une mousse beige : de l'eau dans l'huile. Le joint de culasse est mort.", 0.20, "« C'est la condensation, ça. Enfin, je crois. »"],
	"radiateur": ["capot", "Des traces vertes séchées autour du radiateur : il fuit.", 0.05, "« J'ai juste renversé un peu de liquide. »"],
	"batterie": ["cle", "Le démarreur peine : la batterie et l'alternateur sont fatigués.", 0.05, "« Elle n'a pas roulé depuis un moment. »"],
	"fumee": ["cle", "Un nuage bleu à l'échappement : le moteur boit de l'huile.", 0.16, "« Le matin, elle se réveille doucement. Comme moi. »"],
}
const PITCH := ["Première main, jamais fumé dedans.", "Je la vends à contrecœur, la famille s'agrandit.", "Entretenue, toujours au garage, rien à prévoir.", "Je pars à l'étranger, elle doit partir vite.",
	"Elle n'a servi qu'à aller au marché.", "Un amateur saura l'apprécier.", "Contrôle technique vierge. Enfin, presque.", "C'était la voiture de mon oncle."]


static func _list(key: String) -> Array:
	var b := PhoneBook.book()
	if not b.get(key) is Array:
		b[key] = []
	return b[key]


## Annonces en cours ; les places vides se remplissent, une fois par jour.
static func ads() -> Array:
	var list := _list("autos")
	var today := JobBook.day()
	for ad: Dictionary in list.duplicate():
		if today >= int(ad["until"]) or today < int(ad["until"]) - DAYS or not Data.CARS.has(ad["entry"]["car_id"]):
			list.erase(ad)
	if int(State.phone.get("autos_jour", -1)) != today:
		State.phone["autos_jour"] = today
		while list.size() < ADS:
			var spots: Array = range(SPOTS.size()).filter(func(i: int) -> bool: return not list.any(func(a: Dictionary) -> bool: return int(a["spot"]) == i))
			list.append(make(spots.pick_random(), list.map(func(a: Dictionary) -> String: return a["entry"]["car_id"])))
	return list


static func make(spot: int, taken := []) -> Dictionary:
	var ids: Array = Data.CARS.keys().filter(func(id: String) -> bool: return not id in taken)
	var id: String = ids.pick_random()
	var e := State.used_car(id, randf_range(0.62, 0.92))
	for slot: String in e["slots"]:                    # elle roule : rien ne manque, et ce qui est usé se voit
		if e["slots"][slot] == null and not slot in ["turbo", "spoiler"]:
			e["slots"][slot] = State.make_part(slot, "std", 0.6)
	e["impacts"] = []
	e["rust"] = minf(float(e["rust"]), 0.25)
	var clean := State.car_value(e)                    # ce qu'elle vaudrait si tout était vrai
	var price := int(clean * [0.70, 0.92, 1.0, 1.08, 1.18].pick_random() / 50.0) * 50
	var faults: Array = []
	var pool: Array = FAULTS.keys()
	if Data.CARS[id].get("new", false):
		pool = ["compteur", "choc", "pneus", "freins", "batterie"]
	pool.shuffle()
	for k: int in [0, 1, 1, 2, 2, 3].pick_random():
		faults.append(pool[k])
	var ad := {"spot": spot, "entry": e, "price": maxi(150, price), "asked": maxi(150, price), "faults": faults, "seen": [], "done": [], "tries": 0, "talk": randi() % PITCH.size(),
		"until": JobBook.day() + randi_range(2, DAYS), "km": int(e["odometer"])}
	for f: String in faults:
		_hurt(ad, f)
	return ad


## Le vice est réel : la voiture roule, freine ou chauffe en conséquence.
static func _hurt(ad: Dictionary, fault: String) -> void:
	var e: Dictionary = ad["entry"]
	var s: Dictionary = e["slots"]
	match fault:
		"compteur":
			ad["km"] = int(float(e["odometer"]) + randf_range(70000.0, 140000.0))
		"choc":
			e["alignment"] = [-0.45, 0.45].pick_random()
			var odd := Color.html(e["paint"]).lightened(0.10).to_html(false)
			for slot: String in ["door_r", "fender_r"]:
				s[slot].merge({"paint": odd, "cond": 0.45}, true)
		"rouille":
			e["rust"] = 0.42
		"pneus":
			s["tires"]["cond"] = 0.14
		"freins":
			s["brakes"]["cond"] = 0.14
		"joint":
			s["engine"]["cond"] = 0.22
			s["radiator"]["cond"] = 0.30
		"radiateur":
			s["radiator"]["cond"] = 0.15
		"batterie":
			s["battery"]["cond"] = 0.14
			s["alternator"]["cond"] = 0.22
		"fumee":
			s["engine"]["cond"] = 0.32
			s["spark_plugs"]["cond"] = 0.2


## Une vérification faite : les vices trouvés, sous forme de phrases.
static func look(ad: Dictionary, check: String) -> Array:
	if not check in ad["done"]:
		ad["done"].append(check)
	var out: Array = []
	for f: String in ad["faults"]:
		if FAULTS[f][0] == check:
			out.append(clue(ad, f))
			if not f in ad["seen"]:
				ad["seen"].append(f)
	return out


static func clue(ad: Dictionary, fault: String) -> String:
	var text: String = FAULTS[fault][1]
	return text % Shops.spaced(int(ad["km"])) if fault == "compteur" else text


## Ce qu'on peut raisonnablement faire baisser, à cause des vices trouvés.
static func fair(ad: Dictionary) -> int:
	var off := 0.03
	for f: String in ad["seen"]:
		off += float(FAULTS[f][2])
	return maxi(100, int(float(ad["asked"]) * (1.0 - minf(0.62, off * 1.25)) / 10.0) * 10)


## Une offre. Renvoie [acceptée, prix demandé ensuite].
static func haggle(ad: Dictionary, offer: int) -> Array:
	var least := fair(ad) * 0.97
	ad["tries"] = int(ad["tries"]) + 1
	if offer >= least:
		ad["price"] = mini(offer, int(ad["price"]))
		return [true, int(ad["price"])]
	if int(ad["tries"]) < 3 and offer > least * 0.70:         # il fait un pas, tant qu'on ne se moque pas de lui
		ad["price"] = int(lerpf(float(ad["price"]), least, 0.5) / 10.0) * 10
	return [false, int(ad["price"])]


## La voiture achetée, avec son vrai kilométrage si on l'a découvert ; sinon, mauvaise surprise au premier contrôle.
static func bought(ad: Dictionary) -> Dictionary:
	var e: Dictionary = ad["entry"]
	e["odometer"] = float(ad["km"])
	_list("autos").erase(ad)
	return e


# --- Vendre la mienne --------------------------------------------------------------------------------------------

## [nom, part de la cote, heures d'attente au moins, au plus, chances].
const PRICES := [["Prix d'ami", 0.70, 1.0, 5.0, 1.0], ["Prix juste", 0.86, 5.0, 20.0, 0.92], ["Prix fort", 1.04, 14.0, 48.0, 0.55]]


static func sales() -> Array:
	return _list("autos_vente")


static func ask(entry: Dictionary, level: int) -> int:
	return maxi(80, int(State.car_value(entry) * float(PRICES[level][1]) / 10.0) * 10)


static func sell(index: int, level: int) -> void:
	var e: Dictionary = State.garage[index]
	var row: Array = PRICES[level]
	State.garage.remove_at(index)
	sales().append({"entry": e, "price": ask(e, level), "at": PhoneBook.hour() + randf_range(row[2], row[3]), "sold": randf() < float(row[4])})


static func take_back(sale: Dictionary) -> void:
	sales().erase(sale)
	State.garage.append(sale["entry"])


## Ventes arrivées à terme.
static func settle() -> Array:
	var out: Array = []
	for s: Dictionary in sales().duplicate():
		if PhoneBook.hour() < float(s["at"]):
			continue
		if s["sold"]:
			sales().erase(s)
			State.add_money(int(s["price"]), "Vente : %s" % Data.CARS[s["entry"]["car_id"]]["name"])
		else:
			take_back(s)
		out.append(s)
	return out
