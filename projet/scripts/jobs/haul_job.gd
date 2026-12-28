extends Job
## Porter des choses d'un endroit à un autre : déménagement, bois de chauffage, parpaings du chantier, étals du marché,
## poubelles à rouler. Ce qui est fragile n'aime ni la course ni les sauts.

const Village := preload("res://scripts/jobs/village.gd")
const JobYard := preload("res://scripts/jobs/job_yard.gd")
## objet : [article et nom, poids de 0 à 1, fragile, bruit quand on le pose]
const LOADS := {
	"canape": ["le canapé", 0.95, false, "choc_moyen_0"], "chaise": ["une chaise", 0.2, false, "choc_leger_0"], "televiseur": ["la télé de mamie", 0.6, true, "choc_leger_1"],
	"plante": ["la plante verte", 0.35, true, "choc_leger_0"], "colis_moyen": ["un carton", 0.35, false, "choc_leger_0"], "colis_petit": ["le carton « VAISSELLE »", 0.35, true, "verre_2"],
	"buches": ["une brassée de bûches", 0.6, false, "choc_moyen_1"], "parpaing": ["un parpaing", 0.75, false, "choc_moyen_0"], "sac_ciment": ["un sac de ciment", 0.95, false, "choc_leger_0"],
	"caisse_tomates": ["une caisse de tomates", 0.45, true, "choc_leger_0"], "caisse_salades": ["une caisse de salades", 0.3, false, "choc_leger_0"],
	"caisse_oranges": ["une caisse d'oranges", 0.5, true, "choc_leger_0"], "poubelle": ["la poubelle", 0.45, false, "choc_leger_1"],
}

var _loads: Array = []                    # {what, node, from, to, yaw, state 0 posé | 1 porté | 2 arrivé, inside}
var _hand := -1
var _marks: Array = []                    # marque au sol de chaque destination
var _shake := 0.0
var _hurt := 0                            # objets abîmés
var _said := ""
var _pay := 6.0
var _air := false
var _door := {}


static func lesson(id: String) -> Array:
	var carry_text := "Prends avec %s, pose de la même façon sur la marque orange." % Controls.label("interact")
	match id:
		"moving":
			return ["Bernard : « Le camion a tout laissé sur le trottoir et il est reparti. Mme Garnier attend dans l'entrée. »", carry_text,
				"La télé, la plante et la vaisselle sont fragiles : ne cours pas et ne saute pas avec."]
		"wood":
			return ["Bernard : « Trois stères, livrés en vrac. Il faut les ranger contre le mur, sinon ça pourrit. »", carry_text,
				"Le tas monte rangée par rangée. Plus tu portes lourd, plus tu marches lentement."]
		"site":
			return ["Bernard : « Un mur, c'est comme une amitié : ça se monte rang par rang. »", carry_text,
				"Le mur que tu montes reste là : reviens les autres jours pour le voir grandir."]
		"market":
			return ["Lucien : « Le marché ouvre dans dix minutes et tout est encore par terre ! »",
				"Les tomates vont sur le premier étal, les salades sur le deuxième, les oranges sur le troisième. " + carry_text,
				"Les tomates et les oranges s'écrasent : pas de course avec."]
	return ["Solange : « Le camion passe dans un quart d'heure, et tout le monde a oublié. »",
		"Va chercher chaque poubelle contre sa maison et roule-la jusqu'au bord de la rue, sur la marque orange."]


static func hurdle(_j: Jobs) -> String:
	return ""


func begin() -> void:
	reach = 130.0                          # la maison du client peut être à l'autre bout du village
	match id:
		"moving": _moving()
		"wood": _wood()
		"site": _site()
		"market": _market()
		"bins": _bins()
	for l: Dictionary in _loads:
		_marks.append(_mark(l["to"]))
	_show_marks()


func _load(what: String, from: Vector3, yaw: float, to: Vector3, to_yaw: float, inside := false) -> void:
	_loads.append({"what": what, "node": JobProps.put(self, what, from, yaw, 70.0), "from": from, "to": to, "yaw": to_yaw, "state": 0, "inside": inside})


func _mark(at: Vector3) -> MeshInstance3D:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.30
	ring.outer_radius = 0.36
	ring.rings = 24
	ring.ring_segments = 4
	var m := MeshInstance3D.new()
	m.mesh = ring
	m.material_override = JobProps.paint(Color(1.0, 0.45, 0.08), 0.6, 0.0, 0.8)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.scale = Vector3(1, 0.12, 1)
	m.layers = 2
	add_child(m)
	m.position = at + Vector3(0, 0.02, 0)
	return m


# --- Les cinq chantiers -----------------------------------------------------------------------------------------

func _moving() -> void:
	var doors: Array = Village.doors(game.world).filter(func(d: Dictionary) -> bool: return d["street"] == "rue du Lavoir")
	_door = pick(doors)
	var face := Basis(Vector3.UP, _door["yaw"])
	center = _door["at"]
	# le côté où le trottoir continue : la rue du Lavoir finit à chaque bout sur une autre route
	var side := 1.0 if absf((_door["at"] + face * Vector3(12.0, 0, 0)).z - 46.0) < 26.0 else -1.0
	var things := ["canape", "televiseur", "plante", "colis_petit", "chaise", "chaise", "colis_moyen", "colis_moyen"]
	for i in things.size():
		var out: Vector3 = _door["at"] + face * Vector3(side * (9.0 + 1.25 * (i / 2)), 0, 2.6 + 1.0 * (i % 2))
		_load(things[i], ground(out.x, out.z), _door["yaw"] + dice.randf_range(-0.5, 0.5), _door["at"] + face * Vector3(0, 0, 0.1), 0.0, true)
	_pay = 7.0
	limit = 210.0
	_said = "Tout ça doit entrer au %s." % Village.address(_door)


func _wood() -> void:
	var doors: Array = Village.doors(game.world).filter(func(d: Dictionary) -> bool: return d["street"] == "rue Basse")
	_door = pick(doors)
	var face := Basis(Vector3.UP, _door["yaw"])
	center = _door["at"]
	for i in 9:
		var heap: Vector3 = _door["at"] + face * Vector3(-1.0 + dice.randf_range(-1.1, 1.1), 0, 9.0 + dice.randf_range(-0.9, 0.9))
		var slot: Vector3 = _door["sill"] + face * Vector3(2.2 + 0.52 * (i % 3), 0, 0.42)
		_load("buches", ground(heap.x, heap.z), dice.randf() * TAU, ground(slot.x, slot.z) + Vector3(0, 0.27 * (i / 3), 0), _door["yaw"])
	_pay = 6.0
	limit = 200.0
	_said = "Range tout contre le mur du %s." % Village.address(_door)


func _site() -> void:
	center = JobYard.SITE
	var first := jobs.yard.bricks()
	for i in 8:
		var from := JobYard.SITE + Vector3(-7.4 + 0.62 * (i % 4), 0, 5.4 + 0.42 * (i / 4))
		var slot: Transform3D = JobYard.brick(first + i)
		_load("parpaing", ground(from.x, from.z), 0.0, slot.origin, slot.basis.get_euler().y)
	for i in 2:
		var from := JobYard.SITE + Vector3(-3.6 + 0.8 * i, 0, 5.6)
		_load("sac_ciment", ground(from.x, from.z), 0.1 * i, JobYard.SITE + Vector3(3.6, 0.02 + 0.13 * i, 1.4), 0.0)
	_pay = 7.0
	limit = 240.0
	_said = "Huit parpaings et deux sacs de ciment à côté de la bétonnière."


func _market() -> void:
	center = Vector3(14, 0, 30)
	var kinds := ["caisse_tomates", "caisse_salades", "caisse_oranges"]
	for k in 3:
		var stall := Vector3(7.0 + 8.0 * k, 0.05, 37.6)
		JobProps.put(self, "etal", stall, 0.0, 90.0)
		JobProps.solid(self, stall + Vector3(0, 0.39, 0), Vector3(2.4, 0.78, 0.8))
		for i in 3:
			_load(kinds[k], Vector3(1.2 + 0.62 * ((k * 3 + i) % 5), 0.05, 27.6 + 0.6 * ((k * 3 + i) / 5)), 0.0, stall + Vector3(-0.72 + 0.72 * i, 0.775, 0.0), 0.0)
	_loads.shuffle()
	_pay = 6.0
	limit = 190.0
	_said = "Tomates, salades, oranges : un étal pour chaque."


func _bins() -> void:
	center = Vector3(-20, 0, 25)
	var doors: Array = Village.doors(game.world).filter(func(d: Dictionary) -> bool: return d["street"] == "rue Principale")
	for d: Dictionary in draw(doors, 6):
		var face := Basis(Vector3.UP, d["yaw"])
		var from: Vector3 = d["sill"] + face * Vector3(-1.6, 0, 0.65)
		var to: Vector3 = d["sill"] + face * Vector3(-1.6, 0, 3.55)
		_load("poubelle", ground(from.x, from.z), float(d["yaw"]) + PI, ground(to.x, to.z), d["yaw"])
	_pay = 5.5
	limit = 170.0
	_said = "Six poubelles, rue Principale."


# --- Prendre et poser ---------------------------------------------------------------------------------------------

func offer(at: Vector3) -> Array:
	if _hand >= 0:
		var l: Dictionary = _loads[_hand]
		if _flat(at, _place_of(l)) < _arm(l):
			return ["Donner %s" % LOADS[l["what"]][0] if l["inside"] else "Poser ici", _drop]
		return ["Poser par terre", _put_here]
	var best := -1
	var best_d := 1.7
	for i in _loads.size():
		if _loads[i]["state"] == 0:
			var d := _flat(at, _loads[i]["from"])
			if d < best_d:
				best_d = d
				best = i
	if best >= 0:
		return [("Rouler %s" if _loads[best]["what"] == "poubelle" else "Prendre %s") % LOADS[_loads[best]["what"]][0], _take.bind(best)]
	return []


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Un étal ou un mur empêche d'approcher : la marque reste valable à bout de bras.
func _arm(l: Dictionary) -> float:
	return 1.45 if l["what"] != "poubelle" else 1.2


## À quel emplacement va cet objet : le premier libre de son espèce, pour monter les rangées dans l'ordre.
func _place_of(l: Dictionary) -> Vector3:
	return _loads[_slot_of(l)]["to"]


func _slot_of(l: Dictionary) -> int:
	for i in _loads.size():
		if _loads[i]["what"] == l["what"] and not _loads[i].get("filled", false):
			return i
	return _loads.find(l)


func _take(i: int) -> void:
	_hand = i
	var l: Dictionary = _loads[i]
	l["state"] = 1
	(l["node"] as Node3D).visible = false
	var info: Array = LOADS[l["what"]]
	carry(l["what"], info[1])
	if l["what"] == "poubelle":
		roll(Vector3(0, -0.98, -0.42), 0.0)
		Son.play("roulement", -20.0, 1.5)
	else:
		Son.play("frottement", -14.0, 1.0)
	_shake = 0.0
	if info[2] and help > 0:
		_said = "Fragile ! On marche, on ne court pas."
	_show_marks()


func _drop() -> void:
	var l: Dictionary = _loads[_hand]
	var slot := _slot_of(l)
	var to: Dictionary = _loads[slot]
	to["filled"] = true
	l["state"] = 2
	_hand = -1
	put_down()
	gesture("ramasser")
	get_tree().create_timer(0.8).timeout.connect(_rest)
	var n: Node3D = l["node"]
	if l["inside"]:
		Son.play_at("porte_ferme", to["to"], -10.0, 0.8)
	else:
		n.visible = true
		n.global_position = to["to"]
		n.rotation = Vector3(0, to["yaw"], 0)
	Son.play_at(LOADS[l["what"]][3], to["to"], -8.0, randf_range(0.9, 1.1))
	if id == "site" and l["what"] == "parpaing":
		n.visible = false
		jobs.yard.add_brick()
	var rest := _loads.size() - _arrived()
	_said = "Encore %d." % rest if rest > 0 else ""
	_show_marks()
	if rest == 0:
		_finish()


func _rest() -> void:
	if _hand < 0:
		stop_gesture()


func _put_here() -> void:
	var l: Dictionary = _loads[_hand]
	var a: PlayerAvatar = game.avatar
	var ahead := a.global_position - a.body.global_basis.z * 0.8
	l["from"] = ground(ahead.x, ahead.z)
	l["state"] = 0
	_hand = -1
	put_down()
	var n: Node3D = l["node"]
	n.visible = true
	n.global_position = l["from"]
	n.rotation = Vector3(0, a.body.rotation.y, 0)
	Son.play(LOADS[l["what"]][3], -14.0)
	_show_marks()


func _show_marks() -> void:
	var goal := _slot_of(_loads[_hand]) if _hand >= 0 else -1
	for i in _marks.size():
		(_marks[i] as Node3D).visible = i == goal


func tick(delta: float) -> void:
	if _hand >= 0 and LOADS[_loads[_hand]["what"]][2]:
		_care(delta)
	if seconds > limit * 1.7:
		_said = "Il se fait tard : on s'arrête là."
		_finish()


## Courir ou sauter avec un objet fragile : la jauge monte, et au bout il est abîmé.
func _care(delta: float) -> void:
	var a: PlayerAvatar = game.avatar
	var pace := Vector2(a.velocity.x, a.velocity.z).length()
	var jumped := not a.is_on_floor() and absf(a.velocity.y) > 1.5
	if jumped and not _air:
		_shake += 0.45
	_air = jumped
	_shake = clampf(_shake + (0.55 if pace > 2.1 else -0.30) * delta, 0.0, 1.0)
	arms.rotation.z = sin(seconds * 9.0) * 0.12 * _shake
	if _shake >= 1.0:
		_shake = 0.0
		if not _loads[_hand].get("hurt", false):
			_loads[_hand]["hurt"] = true
			_hurt += 1
			Son.play("verre_1", -10.0, 1.2)
			_said = "Aïe. Ça a fait un drôle de bruit là-dedans."


# --- Feuille, carte et paie ------------------------------------------------------------------------------------------

func _arrived() -> int:
	return _loads.filter(func(l: Dictionary) -> bool: return l["state"] == 2).size()


func tasks() -> Array:
	var counts := {}
	for l in _loads:
		var c: Array = counts.get(l["what"], [0, 0])
		counts[l["what"]] = [c[0] + (1 if l["state"] == 2 else 0), c[1] + 1]
	var rows: Array = []
	for what: String in counts:
		var c: Array = counts[what]
		rows.append(["%s : %d sur %d" % [JobProps.title(str(LOADS[what][0]).trim_prefix("une ").trim_prefix("un ").trim_prefix("la ").trim_prefix("le ")), c[0], c[1]], 2 if c[0] == c[1] else 1])
	return rows


func note() -> String:
	return _said


func gauge() -> Array:
	return ["Secousses", _shake, Color(1.0, 0.42, 0.30) if _shake > 0.65 else UIKit.ORANGE] if _hand >= 0 and LOADS[_loads[_hand]["what"]][2] else []


func goals() -> Array:
	if _hand >= 0:
		var to := _place_of(_loads[_hand])
		return [[Vector2(to.x, to.z), "Ici"]]
	var out: Array = []
	for l in _loads:
		if l["state"] == 0:
			out.append([Vector2(l["from"].x, l["from"].z), ""])
	return out


func due() -> int:
	return int(_arrived() * _pay * 0.6)


func doing() -> String:
	return {"moving": "boulot_demenage", "wood": "boulot_bois", "site": "boulot_chantier", "market": "boulot_marche", "bins": "boulot_poubelles"}[id]


func _finish() -> void:
	var n := _arrived()
	var late := clampf((seconds - limit) / limit, 0.0, 0.6) * 0.5
	var q := clampf(float(n) / _loads.size() - 0.15 * _hurt - late, 0.0, 1.0)
	var lines: Array = [["%d sur %d à leur place" % [n, _loads.size()], int(round(n * _pay * JobBook.raise(boss)))]]
	if _hurt > 0:
		lines.append(["Abîmé en route : %d" % _hurt, -5 * _hurt])
	if n == _loads.size() and seconds < limit * 0.7:
		lines.append(["Prime : fini en avance", 10])
	var said: String
	if q >= 0.8:
		said = {"moving": "« Rien de cassé ? Même pas la vaisselle ? Toi, je te garde. »", "wood": "« Droit, serré, au sec. On passera un bel hiver. »",
			"site": "« De niveau du premier coup. Mon apprenti met trois jours. »", "market": "« Tout est prêt, et les clients arrivent. Tiens, une orange ! »",
			"bins": "« Le camion est passé. Pour une fois, il n'a oublié personne. »"}[id]
	elif _hurt > 0:
		said = "« Quand tu l'as posé, ça a fait “gling”. Ça ne faisait pas “gling” avant. »"
	else:
		said = "« C'est fait… mais mon grand-père allait plus vite. Avec sa canne. »"
	jobs.finish(q, lines, "%s : %s" % [JobBook.BOSSES[boss]["name"], said])
