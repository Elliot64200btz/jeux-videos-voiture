class_name JobBook
extends RefCounted
## Carnet des petits boulots : réputation chez chaque patron, travail du jour et depuis le début.
## Tout tient dans State.jobs, enregistré avec la partie ; un champ absent ou abîmé reprend sa valeur de départ.

## Les patrons. place : où les trouver ; open, close : horaires ; cut : remise la plus forte sur leurs pièces.
const BOSSES := {
	"marcel": {"name": "Marcel", "place": "au garage", "open": 8.0, "close": 19.0, "cut": 0.10},
	"gerard": {"name": "Gérard", "place": "à la casse", "open": 7.5, "close": 19.5, "cut": 0.12},
	"paulette": {"name": "Paulette", "place": "à la boulangerie", "open": 6.5, "close": 19.0, "cut": 0.0},
	"josiane": {"name": "Josiane", "place": "colis à la boulangerie", "open": 13.0, "close": 19.0, "cut": 0.08},
	"solange": {"name": "Solange", "place": "devant la mairie", "open": 8.0, "close": 18.0, "cut": 0.0},
	"lucien": {"name": "Lucien", "place": "devant le café", "open": 7.0, "close": 22.5, "cut": 0.0},
	"bernard": {"name": "Bernard", "place": "au chantier, au nord du carrefour", "open": 7.0, "close": 18.5, "cut": 0.0},
	"momo": {"name": "Momo", "place": "au Relais 107", "open": 7.0, "close": 21.5, "cut": 0.0},
	"yanis": {"name": "Yanis", "place": "à Grandval, au pied de la tour Horizon", "open": 7.0, "close": 20.0, "cut": 0.0},
	"nadia": {"name": "Nadia", "place": "par téléphone", "open": 6.0, "close": 23.5, "cut": 0.0},
}
## Les boulots. patron, places par jour, gain habituel (pour le tableau), métier appris ; car : il faut sa voiture.
const JOBS := {
	"garage": {"title": "Coup de main au garage", "boss": "marcel", "day": 3, "gain": "50 à 120 €",
		"about": "La voiture d'un client est au garage : une roue, des plaquettes, une vidange ou une batterie, avec les vrais gestes."},
	"scrap": {"title": "Tri des métaux", "boss": "gerard", "day": 2, "gain": "50 à 130 €",
		"about": "Retrouver l'alu, le cuivre et l'acier dans la casse et les jeter dans la bonne benne. Payé au poids, au cours du jour."},
	"bread": {"title": "Tournée du pain et des journaux", "boss": "paulette", "day": 1, "gain": "40 à 90 €",
		"about": "Le pain chaud et le journal aux bonnes portes du village, avant l'heure du café."},
	"parcels": {"title": "Colis de Josiane", "boss": "josiane", "day": 1, "gain": "45 à 100 €",
		"about": "Les pièces commandées à la zone arrivent à la boulangerie. À toi de les porter chez les gens."},
	"flowers": {"title": "Arroser les jardinières", "boss": "solange", "day": 1, "gain": "35 à 60 €",
		"about": "Huit jardinières ont soif sur la place. L'eau est à la fontaine."},
	"posters": {"title": "Coller les affiches", "boss": "solange", "day": 1, "gain": "30 à 60 €",
		"about": "Sept affiches pour la fête mécanique, bien droites si possible."},
	"litter": {"title": "Ramasser les déchets", "boss": "solange", "day": 1, "gain": "35 à 65 €",
		"about": "Le vent a semé des papiers dans tout le village."},
	"mow": {"title": "Tondre la pelouse", "boss": "solange", "day": 1, "gain": "30 à 55 €",
		"about": "L'herbe de la mairie arrive aux genoux. La tondeuse t'attend."},
	"bins": {"title": "Sortir les poubelles", "boss": "solange", "day": 1, "gain": "30 à 50 €",
		"about": "Six bacs à rouler au bord de la rue avant le passage du camion."},
	"windows": {"title": "Laver les vitrines", "boss": "lucien", "day": 1, "gain": "50 à 85 €",
		"about": "Le café et la boulangerie : une raclette, un seau, de l'huile de coude."},
	"market": {"title": "Monter le marché", "boss": "lucien", "day": 1, "gain": "50 à 80 €",
		"about": "Neuf caisses de fruits et légumes à porter sur le bon étal."},
	"pizza": {"title": "Livrer les pizzas", "boss": "lucien", "day": 2, "gain": "40 à 90 €", "car": true,
		"about": "Quatre adresses, et tout doit arriver chaud. Avec ta voiture."},
	"moving": {"title": "Déménagement", "boss": "bernard", "day": 1, "gain": "50 à 85 €",
		"about": "Du canapé à la vaisselle de mamie, tout doit entrer dans la maison sans casse."},
	"wood": {"title": "Ranger le bois", "boss": "bernard", "day": 1, "gain": "50 à 80 €",
		"about": "Neuf brassées de bûches à empiler contre un mur, au sec."},
	"site": {"title": "Maçonnerie au chantier", "boss": "bernard", "day": 2, "gain": "65 à 100 €",
		"about": "Des parpaings et du ciment. Le mur que tu montes reste là et grandit de jour en jour."},
	"pump": {"title": "Pompiste au Relais", "boss": "momo", "day": 2, "gain": "40 à 80 €",
		"about": "Servir le bon carburant, au bon montant, et soigner les pare-brise."},
	"wash": {"title": "Laver une voiture", "boss": "momo", "day": 2, "gain": "55 à 85 €",
		"about": "Jet, éponge, peau de chamois : de la boue au brillant."},
	"fix": {"title": "Dépannage au bord de la route", "boss": "momo", "day": 2, "gain": "60 à 85 €", "car": true,
		"about": "Deux automobilistes en panne. Écoute-les, et sors le bon matériel. Avec ta voiture."},
	"tower": {"title": "Vitres de la tour Horizon", "boss": "yanis", "day": 1, "gain": "75 à 115 €",
		"about": "Douze vitres sales, à 170 mètres du sol, dans une nacelle. Déconseillé à ceux qui ont le vertige."},
	"taxi": {"title": "Taxi", "boss": "nadia", "day": 3, "gain": "60 à 160 €", "car": true,
		"about": "Trois clients à conduire en douceur, payés au kilomètre. Avec ta voiture."},
	"express": {"title": "Colis urgents", "boss": "nadia", "day": 2, "gain": "70 à 110 €", "car": true,
		"about": "Trois colis fragiles à porter dans tout le pays, à l'heure. Avec ta voiture."},
}
const ORDER := ["garage", "scrap", "bread", "parcels", "flowers", "posters", "litter", "mow", "bins", "windows", "market", "pizza",
	"moving", "wood", "site", "pump", "wash", "fix", "tower", "taxi", "express"]
const FULL := 100.0                      # réputation la plus haute : cinq étoiles


static func book() -> Dictionary:
	var b: Dictionary = State.jobs
	for key in ["rep", "done", "today", "best"]:
		if not b.get(key) is Dictionary:
			b[key] = {}
	for key in ["day", "earned"]:
		if not (b.get(key) is float or b.get(key) is int):
			b[key] = 0
	return b


static func _number(group: String, id: String) -> float:
	var v: Variant = (book()[group] as Dictionary).get(id, 0.0)
	return float(v) if v is float or v is int else 0.0


# --- Réputation ------------------------------------------------------------------------------------

static func rep(boss: String) -> float:
	return clampf(_number("rep", boss), 0.0, FULL)


static func add_rep(boss: String, amount: float) -> void:
	book()["rep"][boss] = clampf(rep(boss) + amount, 0.0, FULL)


## De 0 à 5 étoiles.
static func stars(boss: String) -> int:
	return clampi(int(rep(boss) / 20.0 + 0.001), 0, 5)


static func stars_text(boss: String) -> String:
	var n := stars(boss)
	return "★".repeat(n) + "☆".repeat(5 - n)


## Un patron content paie mieux : jusqu'à un quart de plus.
static func raise(boss: String) -> float:
	return 1.0 + 0.05 * stars(boss)


## Remise sur les pièces achetées à ce patron, de 0 à une dizaine de pour cent.
static func discount(boss: String) -> float:
	return snappedf(float(BOSSES[boss]["cut"]) * stars(boss) / 5.0, 0.01)


static func price(boss: String, full: int) -> int:
	return maxi(1, int(round(full * (1.0 - discount(boss)))))


## Ce travail se fait-il avec sa voiture ?
static func by_car(job: String) -> bool:
	return JOBS[job].get("car", false)


# --- Travail fait ------------------------------------------------------------------------------------

static func done(job: String) -> int:
	return int(_number("done", job))


static func today(job: String) -> int:
	return int(_number("today", job))


static func left(job: String) -> int:
	return maxi(0, int(JOBS[job]["day"]) - today(job))


## Une place prise pour la journée, qu'on finisse ou non : on ne recommence pas le même client sans fin.
static func take(job: String) -> void:
	book()["today"][job] = today(job) + 1


static func note_done(job: String, quality: float, pay: int) -> void:
	var b := book()
	b["done"][job] = done(job) + 1
	b["best"][job] = maxf(_number("best", job), quality)
	b["earned"] = int(b["earned"]) + pay


## Aide donnée : 2 la première fois (tout est expliqué), 1 les deux suivantes (rappels), 0 ensuite.
static func help(job: String) -> int:
	return 2 if done(job) == 0 else (1 if done(job) < 3 else 0)


# --- Jours et hasard ------------------------------------------------------------------------------------

static func day() -> int:
	return int(book()["day"])


static func next_day() -> void:
	var b := book()
	b["day"] = int(b["day"]) + 1
	b["today"] = {}


## Le boulot qui paie moitié plus aujourd'hui.
static func rush() -> String:
	var r := RandomNumberGenerator.new()
	r.seed = hash([State.plate, day(), "coup de feu"])
	return ORDER[r.randi() % ORDER.size()]


static func is_open(boss: String, hour: float) -> bool:
	return hour >= float(BOSSES[boss]["open"]) and hour < float(BOSSES[boss]["close"])


static func hours_text(boss: String) -> String:
	return "%s à %s" % [clock(BOSSES[boss]["open"]), clock(BOSSES[boss]["close"])]


static func clock(hour: float) -> String:
	var m := int(round(fmod(hour, 1.0) * 60.0))
	return "%d h" % int(hour) if m == 0 else "%d h %02d" % [int(hour), m]


## Le hasard du jour : même journée, même client. On ne retire pas la carte en ressortant.
static func dice(job: String, more := 0) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash([State.plate, day(), job, today(job), more])
	return r


static func euros(v: float) -> String:
	return ("%.2f €" % v).replace(".", ",")
