extends Node
## Progression du joueur : argent, pièces, état de la voiture. Sauvegardée dans user://save.json.

signal changed

const PhoneBook := preload("res://scripts/phone/phone_book.gd")

var save_path := "user://save.json"

var car_id := "citadine"
var money := 300
## slot -> {"type", "tier", "cond"} ou null
var slots := {}
var inventory: Array = []
var tools: Array = []
var paint := Color(0.55, 0.03, 0.02)
var rim := Color(0.62, 0.63, 0.66)
var seat := Color(0.10, 0.09, 0.09)
var tint := 0.28
var rust := 0.75
var dirt := 0.8
var alignment := 0.45
var wins := 0
var records := {}
var clock := 10.0
var races := 0
var tips_seen: Array = []
var plate := ""
var character := {"gender": 0, "skin": 1, "eyes": 0, "hair": 1, "hair_style": 0, "outfit": 0, "top": 0, "bottom": 0}
var car_transform: Array = []
var home := -1                           # ma maison dans l'impasse des Tilleuls, de 0 à 7
var story := {}                          # début de l'histoire : {"step"} (voir Story) ; vide quand il n'y en a pas
var second := Color(0.85, 0.85, 0.83)
var stripes := 0
var stickers: Array = []                 # autocollants (voir livery.gd)
var finish := "metal"
var rim_style := ""
var age := 0.8
var impacts: Array = []
var odometer := 0.0
var fuel := 20.0
## Autres voitures du joueur, rangées au garage (mêmes champs que la voiture courante).
var garage: Array = []
## Voitures d'occasion en vente à la zone, et voiture bâchée des Granges (0 : à découvrir, 1 : achetée).
var market: Array = []
var market_stamp := -1
var barn := 0
var motor := {}                          # moteurs du joueur, étagère, records du banc (voir motor/motor_yard.gd)
var jobs := {}                           # petits boulots : réputation, travail du jour (voir jobs/job_book.gd)
var phone := {}                          # téléphone : messages reçus, comptes, annonces (voir phone/phone_book.gd)
var finds := {}                          # voitures oubliées : lieux connus et avancement (scripts/dealer/finds.gd)
var trial := {}                          # essai en cours : {"index": ma voiture dans garage, "at": où elle attend}
var points := 12                         # permis de conduire
var growth := 0.0                        # herbe, mousse et lierre des voitures abandonnées (1 : envahie)
var leaves := 1.0                        # feuilles mortes encore posées dessus
var torn := 0.0                          # sièges déchirés
var windows: Array = []                  # vitres brisées, par numéro (voir CarModel.WINDOWS)
var stars: Array = []                    # impacts du pare-brise : [x, y, z, rayon]
var lost_caps: Array = []                # roues sans enjoliveur, ou remplacées par une roue en tôle
var bent: Array = []                     # roues voilées ou de travers, de 0 à 1
var burst: Array = []                    # pneus éclatés (0 avant gauche, 1 avant droit, 2 et 3 derrière)
var burnt := 0.0                         # caisse brûlée : 1, il ne reste que la tôle nue
var tune := {}                           # réglages du moteur (voir EngineWear.RANGE)
var box := {}                            # embrayage et boîte de vitesses (scripts/car/gearbox.gd)
var extinguisher := 0.0                  # ce qui reste dans l'extincteur de bord (0 : aucun, ou vide)

const CAR_FIELDS := ["car_id", "slots", "paint", "second", "stripes", "stickers", "finish", "rim", "rim_style", "seat", "tint",
	"rust", "dirt", "age", "alignment", "plate", "impacts", "odometer", "fuel",
	"growth", "leaves", "torn", "windows", "stars", "lost_caps", "bent", "burst", "burnt", "tune", "extinguisher", "box"]
const LOOK_FIELDS := ["paint", "second", "stripes", "stickers", "finish", "rim", "rim_style", "seat", "tint", "rust", "dirt", "age",
	"alignment", "plate", "growth", "leaves", "torn", "windows", "stars", "lost_caps", "bent", "burst", "burnt", "tune", "extinguisher", "box"]
## Valeurs des voitures enregistrées avant l'arrivée de ces réglages.
const LOOK_DEFAULTS := {"stickers": [], "growth": 0.0, "leaves": 1.0, "torn": 0.0, "windows": [], "stars": [], "lost_caps": [], "bent": [], "burst": [], "burnt": 0.0, "tune": {}, "extinguisher": 0.0, "box": {}}

## L'histoire de chaque épave de départ. gone : pièces disparues ; odd : panneaux venus d'une autre voiture (teinte, rouille) ;
## low : pièces presque mortes ; caps : roues nues ; broken : vitres brisées ; star : impact du pare-brise (x, hauteur, rayon).
const WRECKS := {
	"citadine": {"gone": ["headlight_r", "bumper_f"], "odd": {"fender_r": ["54575a", 0.35]}, "low": {"taillight_l": 0.16, "bumper_r": 0.12, "door_l": 0.24},
		"caps": [0, 3], "broken": [3], "star": [0.30, 0.30, 0.40], "rust": 0.93, "dirt": 0.85, "age": 0.95},
	"berline": {"gone": ["headlight_r", "hood", "bumper_r"], "odd": {"door_rl": ["b3a88c", 0.45]}, "low": {"bumper_f": 0.16, "taillight_r": 0.14, "door_r": 0.28},
		"caps": [1, 2], "broken": [4], "star": [0.12, 0.42, 0.34], "rust": 0.88, "dirt": 0.9, "age": 1.0},
	"coupe": {"gone": ["headlight_r", "bumper_f", "fender_r"], "odd": {"door_l": ["1b1d20", 0.4]}, "low": {"bumper_r": 0.14, "hood": 0.22, "taillight_l": 0.14},
		"caps": [2], "broken": [2], "star": [0.34, 0.24, 0.30], "rust": 0.95, "dirt": 0.85, "age": 0.95},
	"fourgon": {"gone": ["headlight_r", "bumper_f"], "odd": {"door_l": ["31557a", 0.4]}, "low": {"bumper_r": 0.14, "hood": 0.24, "taillight_l": 0.16},
		"caps": [0, 1], "broken": [], "star": [0.22, 0.34, 0.34], "rust": 0.90, "dirt": 0.9, "age": 1.0},
	"moineau": {"gone": ["headlight_r", "bumper_r"], "odd": {"hood": ["6f7376", 0.4]}, "low": {"bumper_f": 0.14, "taillight_r": 0.14, "door_r": 0.26},
		"caps": [1, 3], "broken": [3], "star": [0.10, 0.36, 0.32], "rust": 0.92, "dirt": 0.85, "age": 0.95},
	"kompakt": {"gone": ["headlight_r", "bumper_f"], "odd": {"door_r": ["7a1d18", 0.4]}, "low": {"bumper_r": 0.14, "taillight_l": 0.14, "hood": 0.26},
		"caps": [0], "broken": [4], "star": [0.28, 0.34, 0.34], "rust": 0.90, "dirt": 0.88, "age": 0.95},
	"griffe": {"gone": ["headlight_r", "bumper_r"], "odd": {"fender_l": ["2b2d30", 0.4]}, "low": {"bumper_f": 0.14, "taillight_r": 0.14, "door_l": 0.26},
		"caps": [2, 3], "broken": [2], "star": [0.16, 0.30, 0.32], "rust": 0.92, "dirt": 0.85, "age": 0.95},
	"levant": {"gone": ["headlight_r", "hood"], "odd": {"door_l": ["8d8f90", 0.4]}, "low": {"bumper_r": 0.14, "bumper_f": 0.18, "taillight_l": 0.14},
		"caps": [1], "broken": [3], "star": [0.30, 0.36, 0.30], "rust": 0.94, "dirt": 0.9, "age": 0.95},
	"sechs": {"gone": ["headlight_r", "bumper_f"], "odd": {"trunk": ["24303c", 0.4]}, "low": {"bumper_r": 0.14, "door_r": 0.24, "taillight_r": 0.14},
		"caps": [0, 2], "broken": [4], "star": [0.14, 0.38, 0.34], "rust": 0.88, "dirt": 0.9, "age": 0.95},
}


func make_part(type: String, tier: String, cond: float) -> Dictionary:
	return {"type": type, "tier": tier, "cond": clampf(cond, 0.0, 1.0)}


## Pièces d'une voiture entière, état moyen "cond".
func stock_slots(id: String, cond: float, spread := 0.0) -> Dictionary:
	var out := {}
	for slot in Data.car_slots(id):
		out[slot] = make_part(slot, "std", clampf(cond + randf_range(-spread, spread), 0.08, 1.0))
	if not Data.CARS[id].get("factory_turbo", false):
		out["turbo"] = null
	if not Data.CARS[id].get("spoiler", false):
		out["spoiler"] = null
	return out


## L'épave de départ : pièces disparues, panneaux dépareillés, tout le reste fatigué et envahi par les herbes.
func wreck_slots(id := "citadine") -> Dictionary:
	var story: Dictionary = WRECKS.get(id, {"gone": ["headlight_r"], "odd": {}, "low": {}})
	var start := {
		"engine": 0.55, "air_filter": 0.2, "exhaust": 0.2, "spark_plugs": 0.35, "battery": 0.45,
		"alternator": 0.6, "radiator": 0.45, "tires": 0.2, "brakes": 0.3, "suspension": 0.3,
		"headlight_l": 0.42, "headlight_r": 0.4, "hood": 0.5, "bumper_f": 0.2, "bumper_r": 0.45, "fender_l": 0.45, "fender_r": 0.6,
		"door_l": 0.55, "door_r": 0.35, "door_rl": 0.6, "door_rr": 0.6, "trunk": 0.55, "taillight_l": 0.5, "taillight_r": 0.7,
	}
	start.merge(story["low"], true)
	var out := {}
	var k := 0
	for slot in Data.car_slots(id):
		k += 1
		out[slot] = null
		if start.has(slot) and not slot in story["gone"]:
			out[slot] = make_part(slot, "std", start[slot])
			if slot in CarModel.PAINTED:
				# chaque panneau a rouillé et verdi à sa façon
				out[slot]["rust"] = clampf(float(story.get("rust", 0.75)) + 0.10 * sin(k * 2.7), 0.0, 1.0)
				out[slot]["growth"] = 1.0
	for slot in story["odd"]:
		if out.get(slot) != null:
			out[slot].merge({"paint": story["odd"][slot][0], "rust": story["odd"][slot][1], "growth": 0.45}, true)
	if Data.CARS[id].get("factory_turbo", false):
		out["turbo"] = make_part("turbo", "std", 0.4)
	if Data.CARS[id].get("spoiler", false):
		out["spoiler"] = make_part("spoiler", "std", 0.4)
	return out


func wreck_look(id: String) -> Dictionary:
	var story: Dictionary = WRECKS.get(id, {})
	var out := {"paint": Data.CARS[id]["paint"], "second": Color(0.85, 0.85, 0.83), "stripes": 0, "stickers": [], "finish": "verni",
		"rim": Color(0.45, 0.40, 0.36), "rim_style": Data.CARS[id]["rim"], "seat": Color(0.10, 0.09, 0.09),
		"tint": 0.28, "rust": story.get("rust", 0.75), "dirt": story.get("dirt", 0.8), "age": story.get("age", 0.9), "alignment": 0.45, "plate": "",
		"growth": 1.0, "leaves": 1.0, "torn": 0.85, "windows": [], "stars": [], "lost_caps": (story.get("caps", []) as Array).duplicate(), "bent": [], "burst": []}
	if story.has("broken"):
		var broken := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
		for i in story["broken"]:
			broken[i] = 1.0
		out["windows"] = broken
		var st: Array = story["star"]
		out["stars"] = [[st[0], float(Data.CARS[id]["cowl"][0]) + float(st[1]) * 0.55, float(Data.CARS[id]["cowl"][1]) + float(st[1]) * 0.83, st[2]]]
	return out


## Coups déjà reçus par l'épave (repère de la voiture : x à droite, z vers l'arrière) : coin avant, flancs, arrière,
## et le toit enfoncé par une branche.
func wreck_impacts(id: String) -> Array:
	var c: Dictionary = Data.CARS[id]
	var w: float = float(c["width"]) * 0.5
	var h: float = c["half_length"]
	return [[w * 0.62, 0.55, -h + 0.05, 0.55, -0.32, 0.0, 0.95, 0.125], [w, 0.62, 0.35, 0.44, -1.0, 0.0, 0.1, 0.062],
		[-w * 0.75, 0.66, h - 0.05, 0.46, 0.35, 0.05, -0.93, 0.085], [-w, 0.55, -0.15, 0.36, 1.0, 0.0, 0.0, 0.045],
		[w * 0.15, float(c["height"]), float(c["cowl"][1]) + 1.15, 0.44, 0.1, -1.0, 0.0, 0.060]]


func look() -> Dictionary:
	var out := {}
	for key in LOOK_FIELDS:
		out[key] = get(key)
	return out


func set_look(values: Dictionary) -> void:
	for key in LOOK_FIELDS:
		if values.has(key):
			set(key, values[key])


func new_game(id: String, person: Dictionary) -> void:
	car_id = id
	character = person.duplicate()
	money = 300
	slots = wreck_slots(id)
	inventory = []
	tools = ["keys", "screwdriver"]
	set_look(wreck_look(id))
	impacts = wreck_impacts(id)
	plate = CarModel.random_plate()
	odometer = 187000.0 + randf() * 60000.0
	burnt = 0.0
	tune = {}
	extinguisher = 0.0
	box = {}
	fuel = 20.0
	garage = []
	market = []
	market_stamp = -1
	barn = 0
	jobs = {}
	phone = {}
	motor = {}
	finds = {}
	trial = {}
	points = 12
	records = {}
	clock = 10.0
	wins = 0
	races = 0
	tips_seen = []
	car_transform = []
	home = randi() % 8
	story = {}
	save_game()
	changed.emit()


## L'épave choisie à la casse devient ma voiture ; le reste de la partie ne bouge pas.
func take_wreck(id: String) -> void:
	car_id = id
	slots = wreck_slots(id)
	set_look(wreck_look(id))
	impacts = wreck_impacts(id)
	plate = CarModel.random_plate()
	odometer = 187000.0 + randf() * 60000.0


## Range la voiture courante sous forme de données simples, et inversement.
func pack_car() -> Dictionary:
	var out := {}
	for key in CAR_FIELDS:
		var v: Variant = get(key)
		out[key] = v.to_html() if v is Color else v
	return out


func unpack_car(d: Dictionary) -> void:
	for key in CAR_FIELDS:
		if not d.has(key):
			if LOOK_DEFAULTS.has(key):
				var plain: Variant = LOOK_DEFAULTS[key]
				set(key, plain.duplicate() if plain is Array or plain is Dictionary else plain)
			continue
		var v: Variant = d[key]
		if key in ["paint", "second", "rim", "seat"]:
			v = Color.html(v)
		elif key == "stripes":
			v = int(v)
		set(key, v)
	for slot in Data.car_slots(car_id):
		if not slots.has(slot):
			slots[slot] = null


## Souvenirs de l'ancien propriétaire, collés à l'arrière.
func _leftovers() -> Array:
	if randf() > 0.35:
		return []
	var old := Livery.make("texte")
	old.merge({"text": ["RADIO GARRIGUE 98.3", "CAMPING LES PINS", "BÉBÉ À BORD", "J'♥ LES GRANGES", "CLUB DE PÉTANQUE", "AUTO-ÉCOLE DU COL"].pick_random(),
		"font": ["enseigne", "large", "bd"].pick_random(), "size": randf_range(0.07, 0.10), "x": randf_range(1.0, 1.25), "y": randf_range(0.66, 0.76),
		"color": ["f4f4f0", "f2c012", "101012"].pick_random()}, true)
	return [old]


## Une voiture d'occasion, sous la même forme que celles du garage, avec son prix.
func used_car(id: String, cond: float) -> Dictionary:
	var c: Dictionary = Data.CARS[id]
	var recent: bool = c.get("new", false)
	if recent:                                # trop jeune pour être en ruine
		cond = maxf(cond, 0.74)
	var parts := stock_slots(id, cond, 0.12 if recent else 0.22)
	if cond < 0.6:
		for slot in ["headlight_l", "bumper_r", "air_filter", "taillight_r"]:
			if randf() < 0.16:
				parts[slot] = null
	var paints: Array = Data.PAINT_COLORS.values()
	paints.append(c["paint"])
	paints.append(c["paint"])
	var out := {"car_id": id, "slots": parts, "paint": (paints.pick_random() as Color).to_html(), "second": Color(0.85, 0.85, 0.83).to_html(),
		"stripes": 0, "stickers": _leftovers(), "finish": ["verni", "metal"].pick_random(), "rim": Color(0.55, 0.56, 0.58).to_html(), "rim_style": c["rim"],
		"seat": Color(0.10, 0.09, 0.09).to_html(), "tint": 0.28, "rust": 0.0 if recent else clampf(0.95 - cond + randf_range(-0.15, 0.05), 0.0, 0.75),
		"dirt": randf_range(0.05, 0.4), "age": clampf(1.0 - cond, 0.0, 0.9), "alignment": randf_range(-0.35, 0.35) * (1.0 - cond),
		"plate": CarModel.random_plate(), "impacts": wreck_impacts(id) if cond < 0.45 else [], "odometer": randf_range(9000.0, 95000.0) if recent else randf_range(80000.0, 260000.0),
		"fuel": randf_range(6.0, 16.0), "growth": 0.0, "leaves": 0.0, "torn": clampf(0.85 - cond, 0.0, 0.7), "windows": [], "stars": [],
		"lost_caps": [randi() % 4] if cond < 0.65 and randf() < 0.5 else [], "bent": [], "burst": [], "burnt": 0.0, "tune": {},
		"extinguisher": 0.5 if id in ["rallye", "tempesta", "fourgon"] else 0.0, "box": {}}
	out["price"] = int(car_value(out) * randf_range(0.92, 1.12) / 10.0) * 10
	return out


## Valeur d'une voiture : la cote du modèle, selon l'état des pièces et de la tôle.
func car_value(entry: Dictionary) -> float:
	var sum := 0.0
	var n := 0
	for slot in entry["slots"]:
		var p = entry["slots"][slot]
		if p == null:
			n += 0 if slot in ["turbo", "spoiler"] else 1
			continue
		n += 1
		sum += float(p["cond"]) * (1.3 if p["tier"] == "sport" else 1.0)
	var value := float(Data.CARS[entry["car_id"]]["price"]) * (0.22 + 0.78 * sum / maxi(1, n)) * (1.0 - 0.28 * float(entry["rust"]))
	if Data.CARS[entry["car_id"]].get("new", false):         # une voiture récente perd vite sa cote, puis au fil des kilomètres
		var km := float(entry["odometer"])
		value *= 1.0 if km < 60.0 else 0.82 * exp(-km / 190000.0)
	var motor_: Variant = entry["slots"].get("engine")
	if motor_ is Dictionary and motor_.has("build"):         # moteur construit à l'établi : il compte pour ce qu'il vaut
		value += float(load("res://scripts/motor/motor_yard.gd").worth(motor_["build"]))
	return value


## Apparence (avec de vraies couleurs) d'une voiture rangée ou à vendre.
func entry_look(entry: Dictionary) -> Dictionary:
	var out := {}
	for key in LOOK_FIELDS:
		var v: Variant = entry[key] if entry.has(key) else LOOK_DEFAULTS[key]
		if v is Array or v is Dictionary:
			v = v.duplicate(true)
		out[key] = Color.html(v) if key in ["paint", "second", "rim", "seat"] else v
	return out


## Change de voiture : l'actuelle va au garage, l'autre en sort.
func switch_car(index: int) -> void:
	var chosen: Dictionary = garage[index]
	garage[index] = pack_car()
	unpack_car(chosen)
	car_transform = []
	save_game()
	changed.emit()


func has_save() -> bool:
	return Plateforme.service.exists(save_path)


# --- Une deuxième partie, mise de côté ----------------------------------------------------------

func _aside(name_: String) -> String:
	return "%s_%s.json" % [save_path.get_basename(), name_]


## Ce qu'il faut pour reconnaître la partie mise de côté ; vide s'il n'y en a pas.
func other_game() -> Dictionary:
	var path := _aside("autre")
	if not Plateforme.service.exists(path):
		return {}
	var d: Variant = JSON.parse_string(Plateforme.service.read(path))
	if not (d is Dictionary and d.get("car") is Dictionary and Data.CARS.has(d["car"].get("car_id", ""))):
		return {}
	return {"car": Data.CARS[d["car"]["car_id"]]["name"], "money": int(d.get("money", 0))}


## Garde la partie enregistrée de côté avant d'en commencer une autre.
func set_aside() -> void:
	if has_save():
		Plateforme.service.write(_aside("autre"), Plateforme.service.read(save_path))


## Échange la partie en cours et celle mise de côté. Une copie de secours reste au cas où l'ordinateur s'éteindrait au milieu.
func swap_games() -> bool:
	if other_game().is_empty():
		return false
	var now := Plateforme.service.read(save_path)
	var then := Plateforme.service.read(_aside("autre"))
	if not Plateforme.service.write(_aside("secours"), now):
		return false
	Plateforme.service.write(save_path, then)
	Plateforme.service.write(_aside("autre"), now)
	return true


func save_game() -> void:
	var data := {"version": 2, "car": pack_car(), "garage": garage, "money": money, "inventory": inventory,
		"tools": tools, "wins": wins, "races": races, "tips_seen": tips_seen, "character": character,
		"car_transform": car_transform, "records": records, "clock": clock, "points": points,
		"market": market, "market_stamp": market_stamp, "barn": barn, "jobs": jobs, "phone": phone, "motor": motor,
		"home": home, "story": story, "trial": trial, "finds": finds}
	Plateforme.service.write(save_path, JSON.stringify(data, "\t"))


func load_game() -> bool:
	if not has_save():
		return false
	var parsed = JSON.parse_string(Plateforme.service.read(save_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = parsed
	if not d.has("car"):
		d = _upgrade_v1(d)
	if not Data.CARS.has(d["car"].get("car_id", "")):
		return false
	unpack_car(d["car"])
	garage = d.get("garage", [])
	money = int(d.get("money", 300))
	inventory = d.get("inventory", [])
	tools = d.get("tools", ["keys", "screwdriver"])
	if plate == "":
		plate = CarModel.random_plate()
	wins = int(d.get("wins", 0))
	races = int(d.get("races", 0))
	tips_seen = d.get("tips_seen", [])
	records = d.get("records", {})
	points = clampi(int(d.get("points", 12)), 1, 12)
	clock = float(d.get("clock", 10.0))
	market = d.get("market", [])
	market_stamp = int(d.get("market_stamp", -1))
	barn = int(d.get("barn", 0))
	jobs = d["jobs"] if d.get("jobs") is Dictionary else {}
	phone = d["phone"] if d.get("phone") is Dictionary else {}
	motor = d["motor"] if d.get("motor") is Dictionary else {}
	home = int(d.get("home", -1))
	if home < 0 or home > 7:                  # partie d'avant les maisons : on en reçoit une
		home = randi() % 8
	story = d["story"] if d.get("story") is Dictionary else {}
	var person: Dictionary = d.get("character", {})
	for key in person:
		if key == "shapes":
			var shapes := {}
			for shape in person[key]:
				shapes[shape] = float(person[key][shape])
			character[key] = shapes
		else:
			character[key] = int(person[key])
	car_transform = d.get("car_transform", [])
	finds = d["finds"] if d.get("finds") is Dictionary else {}
	trial = d["trial"] if d.get("trial") is Dictionary else {}
	give_back()
	changed.emit()
	return true


## Le jeu s'est fermé pendant un essai : la voiture prêtée repart, la mienne revient où elle attendait.
func give_back() -> void:
	if trial.is_empty():
		return
	var index := int(trial.get("index", -1))
	var at: Variant = trial.get("at")
	trial = {}
	if index < 0 or index >= garage.size():
		return
	unpack_car(garage[index])
	garage.remove_at(index)
	car_transform = at if at is Array and at.size() == 4 else []


## Partie de la version 0.1 : une seule voiture, pas de tôlerie détachable.
func _upgrade_v1(d: Dictionary) -> Dictionary:
	var id: String = d.get("car_id", "citadine")
	if not Data.CARS.has(id):
		id = "citadine"
	var old_slots: Dictionary = d.get("slots", {})
	var fresh := wreck_slots(id)
	for slot in fresh:
		if old_slots.has(slot):
			fresh[slot] = old_slots[slot]
		elif fresh[slot] != null or not slot in ["turbo", "spoiler"]:
			fresh[slot] = make_part(slot, "std", 0.6)
	var car := {"car_id": id, "slots": fresh, "impacts": [], "odometer": 200000.0, "fuel": 25.0, "age": 0.3,
		"finish": "metal", "stripes": 0, "second": Color(0.85, 0.85, 0.83).to_html(), "rim_style": Data.CARS[id]["rim"]}
	for key in ["paint", "rim", "seat", "tint", "rust", "dirt", "alignment", "plate"]:
		if d.has(key):
			car[key] = d[key]
	d["car"] = car
	var person: Dictionary = d.get("character", {})
	if not person.is_empty() and not person.has("gender"):
		# les coiffures ont changé de numéro
		person["hair_style"] = [0, 2, 5, 6][clampi(int(person.get("hair_style", 0)), 0, 3)]
	d["car_transform"] = []
	return d


## what : ce que dit le relevé du téléphone.
func add_money(amount: int, what := "Divers") -> void:
	money += amount
	PhoneBook.note_money(amount, what)
	changed.emit()


func take_part(index: int) -> Dictionary:
	var part: Dictionary = inventory[index]
	inventory.remove_at(index)
	return part


func add_to_inventory(part: Dictionary) -> void:
	inventory.append(part)
	changed.emit()
