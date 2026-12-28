class_name Succes
extends Node
## Les succès du jeu, comptés ici même : ils marchent sans Internet et sans compte. Quand la machine a les siens (Steam, Game Center,
## consoles), chaque succès gagné lui est transmis avec le même identifiant.

signal won(id: String)

## identifiant -> [titre, ce qu'il faut faire, compteur suivi, but]
const LIST := {
	"elle_roule": ["Elle roule encore", "Faire 1 km au volant de ton épave.", "km", 1],
	"premiere_piece": ["Les mains dans le cambouis", "Monter ta première pièce.", "pieces", 1],
	"mecano": ["Mécano du dimanche", "Monter 25 pièces.", "pieces", 25],
	"deux_phares": ["Elle y voit clair", "Avoir deux phares sur ta voiture.", "phares", 2],
	"jardinage": ["Jardinage", "Arracher l'herbe, la mousse et le lierre.", "herbe", 1],
	"lavage": ["C'était donc cette couleur", "Laver ta voiture.", "propre", 1],
	"sans_rouille": ["Plus de rouille, que de la gomme", "Faire disparaître toute la rouille.", "poncee", 1],
	"au_complet": ["Il ne manque rien", "Avoir une voiture à qui il ne manque aucune pièce.", "complete", 1],
	"comme_neuve": ["Sortie d'usine", "Avoir toutes ses pièces à 90 % ou plus.", "neuve", 1],
	"vignettes": ["Album de vignettes", "Coller 5 autocollants sur ta voiture.", "autocollants", 5],
	"victoire": ["Premier bouquet", "Gagner une épreuve.", "victoires", 1],
	"course": ["Il a raté un virage", "Battre Kévin à la course du village.", "course", 1],
	"montee": ["En haut le premier", "Gagner la montée d'Inès.", "montee", 1],
	"drift": ["Tout en travers", "Gagner le drift de Sofia.", "drift", 1],
	"endurance": ["C'est un métier", "Gagner l'endurance de Bernard.", "endurance", 1],
	"survie": ["Dernier debout", "Gagner la survie de Karim.", "survie", 1],
	"arene": ["Un coup de marteau et ça repart", "Gagner le casse-tôle de Momo.", "arene", 1],
	"grandval": ["Une ville pour toi tout seul", "Gagner la nuit de Grandval.", "grandval", 1],
	"horizon": ["La tête dans les nuages", "Monter au sommet de la tour Horizon.", "horizon", 1],
	"six_epreuves": ["Le tour du pays", "Gagner six épreuves différentes.", "epreuves", 6],
	"vingt_victoires": ["Plus de place sur l'étagère", "Gagner 20 épreuves.", "victoires", 20],
	"trois_voitures": ["Petite collection", "Posséder 3 voitures.", "voitures", 3],
	"huit_voitures": ["Le musée de Marcel", "Posséder 8 voitures.", "voitures", 8],
	"granges": ["Sous la bâche", "Racheter la voiture oubliée des Granges.", "granges", 1],
	"oubliee": ["Belle au bois dormant", "Sauver une voiture oubliée dans un lieu abandonné.", "oubliees", 1],
	"oubliees": ["Chasseur d'épaves", "Sauver les six voitures oubliées.", "oubliees", 6],
	"belvedere": ["Quelle vue !", "Monter jusqu'au belvédère du Corbeau.", "belvedere", 1],
	"cent_km": ["Rodage", "Rouler 100 km.", "km", 100],
	"cinq_cents_km": ["Avaleur de bitume", "Rouler 500 km.", "km", 500],
	"nuit": ["Oiseau de nuit", "Rouler 10 km de nuit.", "km_nuit", 10],
	"pluie": ["Essuie-glaces à fond", "Rouler 10 km sous la pluie.", "km_pluie", 10],
	"permis": ["Permis tout propre", "Rouler 25 km de suite sans perdre un point.", "km_sage", 25],
	"economies": ["Bas de laine", "Avoir 5 000 € en poche.", "argent", 5000],
	"entre_amis": ["À plusieurs, c'est mieux", "Rouler avec un ami dans la même partie.", "amis", 1],
}

var path := "user://succes.json"
var done := {}                           # identifiant -> date du jour où il a été gagné
var count := {}                          # compteurs gardés d'une partie à l'autre
var game: Node

var _last_km := -1.0
var _points := 12
var _wait := 0.0
var _unsaved := false


func _ready() -> void:
	load_file()


func load_file() -> void:
	done = {}
	count = {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if d is Dictionary:
		for id: Variant in (d as Dictionary).get("gagnes", {}):
			if LIST.has(id):
				done[id] = str(d["gagnes"][id])
		for key: Variant in (d as Dictionary).get("compteurs", {}):
			count[str(key)] = float(d["compteurs"][key])


func save_file() -> void:
	if not _unsaved:
		return
	_unsaved = false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"gagnes": done, "compteurs": count}, "\t"))


## Ajoute à un compteur (pièces montées, kilomètres…).
func add(key: String, amount := 1.0) -> void:
	count[key] = float(count.get(key, 0.0)) + amount
	_unsaved = true


func value_of(id: String) -> int:
	return mini(int(_values().get(LIST[id][2], 0)), int(LIST[id][3]))


## Une partie commence. Les succès gagnés avant que la machine ait un compte lui sont transmis maintenant.
func follow(what: Node) -> void:
	game = what
	_last_km = -1.0
	_points = State.points
	for id: String in done:
		Plateforme.service.unlock(id)


var _was_worse := {}                     # plaque et critère : cette voiture a été vue en moins bon état


## Un regard par seconde suffit : rien n'est calculé à chaque image.
func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 1.0
	if is_instance_valid(game) and game.get("playing") == true:
		look()


func look() -> void:
	_drive()
	look_without_game()


## Compare les compteurs aux buts.
func look_without_game() -> void:
	var now := _values()
	for id: String in LIST:
		if done.has(id):
			continue
		var line: Array = LIST[id]
		if float(now.get(line[2], 0)) >= float(line[3]):
			win(id)


## Kilomètres : au total, de nuit, sous la pluie, et sans faute.
func _drive() -> void:
	var step := State.odometer - _last_km
	_last_km = State.odometer
	if State.points < _points:
		count["km_sage"] = 0.0
	_points = State.points
	if step <= 0.0 or step > 0.25:           # premier regard, ou changement de voiture
		return
	add("km", step)
	add("km_sage", step)
	if game.world.night > 0.5:
		add("km_nuit", step)
	if game.world.rain > 0.2:
		add("km_pluie", step)


func _values() -> Dictionary:
	var out := count.duplicate()
	out["argent"] = State.money
	out["victoires"] = State.wins
	out["voitures"] = State.garage.size() + 1
	out["granges"] = State.barn
	out["oubliees"] = range(6).filter(func(i: int) -> bool: return int(State.finds.get(str(i), 0)) == 4).size()
	out["autocollants"] = State.stickers.size()
	out["propre"] = int(State.dirt < 0.02)
	out["poncee"] = int(State.rust < 0.02 and State.dirt < 0.9)
	out["phares"] = int(State.slots.get("headlight_l") != null) + int(State.slots.get("headlight_r") != null)
	var missing := 0
	var tired := 0
	var green := int(State.growth > 0.02)
	for slot: String in State.slots:
		var part: Variant = State.slots[slot]
		if part == null:
			missing += int(not slot in ["turbo", "spoiler"])
		else:
			tired += int(float(part["cond"]) < 0.9)
			green += int(float((part as Dictionary).get("growth", 0.0)) > 0.02)
	out["herbe"] = int(green == 0 and not State.slots.is_empty())
	out["complete"] = int(missing == 0 and not State.slots.is_empty())
	out["neuve"] = int(missing == 0 and tired == 0 and not State.slots.is_empty())
	for key: String in ["herbe", "propre", "poncee", "complete", "neuve"]:
		var mark := State.plate + key
		if int(out[key]) == 0:
			_was_worse[mark] = true
		elif not _was_worse.has(mark):
			out[key] = 0                       # achetée dans cet état : rien n'a été réparé
	var beaten := 0
	for id: String in Events.CAST:
		out[id] = int(State.records.get(id, {}).get("wins", 0))
		beaten += int(out[id] > 0)
	out["epreuves"] = beaten
	if is_instance_valid(game):
		out["amis"] = int(game.together() and not game.online.players.is_empty())
		var here: Vector3 = game._player_position()
		out["horizon"] = int(here.distance_to(game.world.city.tower.TOP) < 30.0)
		out["belvedere"] = int(here.distance_to(game.world.places.belvedere_point) < 45.0)
	return out


func win(id: String) -> void:
	if done.has(id):
		return
	done[id] = Time.get_date_string_from_system()
	_unsaved = true
	save_file()
	Plateforme.service.unlock(id)
	won.emit(id)
	if is_instance_valid(game) and game.get("hud") != null:
		game.hud.toast("%s  Succès : %s" % [Dessins.icon("succes"), LIST[id][0]])
		Son.play("ui_succes", -8.0, 1.0, "Interface")


## Page des succès, dans le menu pause.
func page(m: Modal, back: Callable) -> void:
	m.clear()
	m.set_subtitle("%d succès gagnés sur %d. Ils restent acquis, même si tu recommences une partie." % [done.size(), LIST.size()])
	m.add_button("← Retour", back)
	for id: String in done:
		m.add_button("%s  %s : %s" % [Dessins.icon("succes"), LIST[id][0], LIST[id][1]], Callable())
	for id: String in LIST:
		if not done.has(id):
			var goal: int = LIST[id][3]
			var so_far := "" if goal <= 1 else "      %d sur %d" % [value_of(id), goal]
			var line := UIKit.button("%s : %s%s" % [LIST[id][0], LIST[id][1], so_far], Callable())
			line.modulate = Color(1, 1, 1, 0.6)
			m.content.add_child(line)
	for b: Button in m.content.find_children("*", "Button", true, false).slice(1):
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
