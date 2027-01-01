extends "res://scripts/jobs/road_job.gd"
## Livraisons en voiture : les pizzas de Lucien, qui refroidissent, et les colis urgents, qui n'aiment pas les chocs.

const Village := preload("res://scripts/jobs/village.gd")
const DoorScene := preload("res://scripts/jobs/door_scene.gd")
const Homes := preload("res://scripts/world/homes.gd")
const JobYard := preload("res://scripts/jobs/job_yard.gd")
## Colis express : [nom, place, phrase]
const FAR := [
	["Marcel, au garage", Vector3(-70.5, 0, 33.0), "« Mes joints ! Depuis mardi que je les attends. »"], ["Gérard, à la casse", Vector3(82.0, 0, 272.0), "« Une pièce neuve ? Ici ? Cache ça, malheureux. »"],
	["Momo, au Relais", Vector3(321.0, 0, 432.0), "« Les ampoules du totem ! On va enfin lire les prix. »"], ["Firmin, aux Granges", Vector3(-651.2, 0, 66.5), "« T'es venu jusqu'ici pour ça ? Tiens, des œufs. »"],
	["Solange, à la mairie", Vector3(37.0, 0, 29.6), "« Les médailles ! Chut, c'est une surprise. »"], ["Bernard, au chantier", Vector3(12.6, 0, 2.4), "« Mon niveau laser. Avant, je faisais à l'œil. Ça se voyait. »"],
	["Yanis, à la tour Horizon", Vector3(484.0, 0, 191.6), "« Mes mousquetons ! Je commençais à regarder le vide d'un drôle d'air. »"], ["Naïma, place de la République", Vector3(470.0, 0, 211.4), "« Des bougies neuves ! Ce soir, ils vont pleurer. »"],
]
const COLD := 210.0                       # secondes pour qu'une pizza devienne froide

var _stops: Array = []                    # {title, at, say, door, done, mark}
var _start := Vector3.ZERO
var _loaded := false
var _heat := 1.0
var _open: DoorScene
var _shut_in := 0.0
var _tips := 0
var _what := ""


static func lesson(id: String) -> Array:
	if id == "pizza":
		return ["Lucien : « Quatre pizzas, quatre adresses. Une pizza froide, c'est du carton avec du fromage. »",
			"Prends les pizzas au café avec %s, monte en voiture et suis la petite carte." % Controls.label("interact"),
			"À chaque adresse, descends et sonne à la porte. Plus c'est chaud, plus le pourboire est gros. Les chocs mélangent la garniture."]
	return ["Nadia : « Trois colis urgents, à déposer dans tout le pays. C'est fragile, et c'est pour hier. »",
		"Passe d'abord prendre les colis à la boulangerie, puis suis la petite carte. Descends pour remettre chaque colis en main propre.",
		"Le compteur, c'est l'état des colis : les chocs et les virages secs les abîment."]


static func hurdle(j: Jobs) -> String:
	return "Il faut une voiture qui roule." if j.game.story != null else ""


func begin() -> void:
	super()
	_what = "boite_pizza" if id == "pizza" else "colis_moyen"
	_start = JobYard.POSTS["lucien"][0] if id == "pizza" else Jobs.PAULETTE + Vector3(1.6, 0, 1.4)
	if id == "pizza":
		_pizza_doors()
	else:
		for f: Array in draw(FAR, 3):
			_stops.append({"title": f[0], "at": ground(f[1].x, f[1].z), "say": f[2], "door": {}, "done": false, "mark": 0.0})
	var way := 0.0
	var from := _start
	for s in _stops:
		way += road_length(from, s["at"])
		from = s["at"]
	limit = roundf((way / PACE + 32.0 * _stops.size() + 30.0) / 5.0) * 5.0
	said = "Lucien : « Elles sortent du four ! »" if id == "pizza" else "Les colis t'attendent à la boulangerie."
	guide("Pizzas" if id == "pizza" else "Colis", _start)


## Deux portes du village et deux voisins de l'impasse des Tilleuls.
func _pizza_doors() -> void:
	var list: Array = draw(Village.doors(game.world), 2)
	for k: int in draw(range(8).filter(func(i: int) -> bool: return i != game.home()), 2):
		var plot := Homes.plot(k)
		list.append({"at": Homes.doorstep(k), "sill": plot * Vector3(Homes.HOUSE.x, 0.10, 0.05), "yaw": plot.basis.get_euler().y, "number": Homes.number(k), "street": "impasse des Tilleuls", "who": pick(Village.PEOPLE)})
	for d: Dictionary in list:
		_stops.append({"title": "%s, %s" % [d["who"][0], Village.address(d)], "at": d["at"], "say": "", "door": d, "done": false, "mark": 0.0})


func tick(delta: float) -> void:
	super(delta)
	if _loaded and id == "pizza":
		_heat = maxf(0.0, _heat - delta / COLD)
	if _open != null:
		_shut_in -= delta
		if _shut_in <= 0.0:
			_open.shut()
			_open = null
	if _loaded and carried == "" and not game.driving and _next_stop(game.avatar.global_position) != null:
		carry(_what, 0.1)
	elif carried != "" and _loaded and not game.driving and _next_stop(game.avatar.global_position) == null and game.avatar.global_position.distance_to(_start) > 8.0:
		put_down()
	if game.driving and carried != "":
		put_down()
	if seconds > limit * 2.2:
		said = "C'est beaucoup trop tard : on arrête là."
		_finish()


## L'adresse toute proche où il reste à livrer, ou null.
func _next_stop(at: Vector3) -> Variant:
	for s in _stops:
		if not s["done"] and _flat(at, s["at"]) < 14.0:
			return s
	return null


func offer(at: Vector3) -> Array:
	if not _loaded:
		return ["Prendre les pizzas" if id == "pizza" else "Prendre les colis", _load_up] if _flat(at, _start) < 2.4 else []
	for s in _stops:
		if not s["done"] and _flat(at, s["at"]) < (1.5 if not s["door"].is_empty() else 2.6):
			return [("Sonner chez %s" % s["door"]["who"][0]) if not s["door"].is_empty() else "Remettre le colis à %s" % str(s["title"]).get_slice(",", 0), _deliver.bind(s)]
	return []


func _load_up() -> void:
	_loaded = true
	watch = true
	calm = 1.0
	carry(_what, 0.15)
	Son.play("frottement", -14.0)
	said = "Première adresse : %s." % _stops[0]["title"]
	guide(_stops[0]["title"], _stops[0]["at"])


func bumped() -> void:
	said = "Bing ! La garniture a changé de pizza." if id == "pizza" else "Bing ! Ça a bougé dans le coffre."


func _deliver(s: Dictionary) -> void:
	s["done"] = true
	var late := seconds > limit
	s["mark"] = clampf(calm * (0.35 + 0.65 * _heat if id == "pizza" else 1.0) - (0.25 if late else 0.0), 0.0, 1.0)
	put_down()
	gesture("ramasser")
	var tip := int(round(6.0 * float(s["mark"]))) if float(s["mark"]) > 0.55 else 0
	_tips += tip
	var words: String = s["say"]
	if not s["door"].is_empty():
		Son.play_at("sonnette", s["at"] + Vector3(0, 1.5, 0), 0.0)
		if _open != null:
			_open.shut()
		_open = DoorScene.new()
		_open.open(self, s["door"], Village.face_of(s["door"]["who"]), "content" if _heat > 0.6 and calm >= 0.5 else "serieux")
		_shut_in = 3.2
		words = "« Elle fume encore ! Merci ! »" if _heat > 0.6 else ("« Tiède… Bon, j'ai un four. »" if _heat > 0.3 else "« Je l'avais commandée pour ce soir, pas pour cet été. »")
		if calm < 0.5:
			words = "« C'est normal que les olives soient au plafond de la boîte ? »"
	said = "%s : %s%s" % [str(s["title"]).get_slice(",", 0), words, "   Pourboire : %d €." % tip if tip > 0 else ""]
	Son.play("ui_succes", -10.0, 1.0, "Interface")
	get_tree().create_timer(1.1).timeout.connect(func() -> void:
		if carried == "" and is_instance_valid(game.avatar):
			stop_gesture())
	for n in _stops:
		if not n["done"]:
			guide(n["title"], n["at"])
			return
	get_tree().create_timer(2.4).timeout.connect(_finish)


func tasks() -> Array:
	var rows: Array = [] if _loaded else [["Prendre %s" % ("les pizzas au café" if id == "pizza" else "les colis à la boulangerie"), 1]]
	for s in _stops:
		rows.append([s["title"], 2 if s["done"] else (1 if _loaded else 0)])
	return rows


func gauge() -> Array:
	if not _loaded:
		return []
	if id == "pizza":
		return ["Chaleur" if calm > 0.6 else "Chaleur (garniture mélangée !)", _heat, Color(1.0, 0.36, 0.16).lerp(Color(0.45, 0.65, 0.95), 1.0 - _heat)]
	return ["État des colis", calm, Color(0.40, 0.88, 0.45) if calm > 0.75 else UIKit.ORANGE]


func goals() -> Array:
	if not _loaded:
		return [[Vector2(_start.x, _start.z), "Pizzas" if id == "pizza" else "Colis"]]
	var out: Array = []
	for s in _stops:
		if not s["done"]:
			out.append([Vector2(s["at"].x, s["at"].z), str(s["title"]).get_slice(",", 0)])
	return out


func _each() -> float:
	return 12.0 if id == "pizza" else 27.0


func _count() -> int:
	return _stops.filter(func(s: Dictionary) -> bool: return s["done"]).size()


func due() -> int:
	return int(_count() * _each() * 0.6) + _tips


func doing() -> String:
	return "boulot_pizza" if id == "pizza" else "boulot_express"


func _finish() -> void:
	var sum := 0.0
	for s in _stops:
		sum += float(s["mark"])
	var q := sum / _stops.size()
	var lines: Array = [["%d livraisons sur %d" % [_count(), _stops.size()], int(round((_count() * 0.5 + sum * 0.5) * _each() * JobBook.raise(boss)))]]
	if _tips > 0:
		lines.append(["Pourboires", _tips])
	var remark: String
	if id == "pizza":
		remark = "Lucien : « %s »" % ("Quatre appels, quatre compliments. Et un pour la conduite !" if q >= 0.7 else "La prochaine fois, mets le chauffage dans le coffre.")
	else:
		remark = "Nadia : « %s »" % ("Signé, livré, pas un coin d'abîmé. Impressionnant." if q >= 0.7 else "Un client a reçu un puzzle. Il avait commandé un miroir.")
	jobs.finish(q, lines, remark)
