extends RefCounted
## Commande d'une voiture neuve : options, prix, fiche de la voiture livrée, et reprise d'une ancienne.

const PAINT_EXTRA := 590
const FINISH := {"verni": 0, "metal": 350, "nacre": 890, "satin": 1290, "mat": 1590}
const RIM_STYLE := 790
const RIM_COLOR := 240
const SEAT := 990
const TINT := {0.28: 0, 0.5: 190, 0.72: 290, 0.92: 340}
const STRIPE := 390
## Équipements posés à l'usine : [nom, prix, pièce].
const PACKS := {
	"pneus": ["Pneus sport", 820, "tires"], "freins": ["Freins rainurés", 980, "brakes"], "chassis": ["Amortisseurs sport rabaissés", 1190, "suspension"],
	"ligne": ["Échappement sport", 860, "exhaust"], "admission": ["Filtre à air sport", 180, "air_filter"], "becquet": ["Becquet", 490, "spoiler"],
}
const TRADE := 0.72                      # part de la cote que rend la concession, un peu mieux que Marcel
const SCRAP := 150                       # prime à la casse


static func models() -> Array:
	return Data.CARS.keys().filter(func(id: String) -> bool: return Data.CARS[id].get("new", false))


## La voiture telle qu'elle est au catalogue.
static func plain(id: String) -> Dictionary:
	return {"id": id, "paint": Data.CARS[id]["paint"], "finish": "verni", "rim": Color(0.62, 0.63, 0.66), "rim_style": Data.CARS[id]["rim"],
		"seat": Data.SEAT_COLORS["Gris d'origine"], "tint": 0.28, "stripes": 0, "second": Color(0.80, 0.80, 0.78), "packs": []}


static func packs(id: String) -> Array:
	return PACKS.keys().filter(func(p: String) -> bool: return p != "becquet" or not Data.CARS[id].get("spoiler", false))


## Lignes du bon de commande : [texte, prix].
static func lines(o: Dictionary) -> Array:
	var base := plain(o["id"])
	var out: Array = [[Data.CARS[o["id"]]["name"], int(Data.CARS[o["id"]]["price"])]]
	if o["paint"] != base["paint"]:
		out.append(["Autre teinte", PAINT_EXTRA])
	if int(FINISH[o["finish"]]) > 0:
		out.append(["Peinture %s" % (Data.FINISHES[o["finish"]]["name"] as String).to_lower(), int(FINISH[o["finish"]])])
	if int(o["stripes"]) > 0:
		out.append(["Décor", STRIPE])
	if o["rim_style"] != base["rim_style"]:
		out.append(["Jantes « %s »" % CarModel.RIMS[o["rim_style"]].to_lower(), RIM_STYLE])
	if o["rim"] != base["rim"]:
		out.append(["Couleur des jantes", RIM_COLOR])
	if o["seat"] != base["seat"]:
		out.append(["Sellerie", SEAT])
	if int(TINT[o["tint"]]) > 0:
		out.append(["Vitres teintées", int(TINT[o["tint"]])])
	for p: String in o["packs"]:
		out.append([PACKS[p][0], int(PACKS[p][1])])
	return out


static func price(o: Dictionary) -> int:
	var sum := 0
	for line: Array in lines(o):
		sum += int(line[1])
	return sum


## La voiture livrée, sous la forme que garde le garage.
static func entry(o: Dictionary) -> Dictionary:
	var id: String = o["id"]
	var slots := State.stock_slots(id, 1.0)
	for p: String in o["packs"]:
		slots[PACKS[p][2]] = State.make_part(PACKS[p][2], "std" if p == "becquet" else "sport", 1.0)
	return {"car_id": id, "slots": slots, "paint": (o["paint"] as Color).to_html(), "second": (o["second"] as Color).to_html(), "stripes": int(o["stripes"]),
		"stickers": [], "finish": o["finish"], "rim": (o["rim"] as Color).to_html(), "rim_style": o["rim_style"], "seat": (o["seat"] as Color).to_html(),
		"tint": o["tint"], "rust": 0.0, "dirt": 0.0, "age": 0.0, "alignment": 0.0, "plate": CarModel.random_plate(), "impacts": [],
		"odometer": randf_range(6.0, 14.0), "fuel": 15.0, "growth": 0.0, "leaves": 0.0, "torn": 0.0, "windows": [], "stars": [], "lost_caps": [],
		"bent": [], "burst": [], "burnt": 0.0, "tune": {}, "extinguisher": 0.0, "box": {}}


static func trade_value(old: Dictionary) -> int:
	return maxi(SCRAP, int(State.car_value(old) * TRADE / 10.0) * 10)
