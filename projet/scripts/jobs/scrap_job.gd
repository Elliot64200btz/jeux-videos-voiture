class_name ScrapJob
extends Job
## Tri chez Gérard : retrouver l'alu, le cuivre et l'acier dans la casse, les porter jusqu'aux bennes et bien viser.
## Payé au poids, au cours du jour. L'aimant dit si c'est de l'acier ; le plastique ne vaut rien.

const BINS := ["alu", "cuivre", "acier", "rebut"]
const BIN_NAMES := {"alu": "ALU", "cuivre": "CUIVRE", "acier": "ACIER", "rebut": "À JETER"}
const BIN_COLORS := {"alu": Color(0.32, 0.42, 0.50), "cuivre": Color(0.52, 0.20, 0.07), "acier": Color(0.10, 0.22, 0.42), "rebut": Color(0.20, 0.21, 0.20)}
const BIN_X := {"alu": 84.2, "cuivre": 86.5, "acier": 88.8, "rebut": 91.1}
const BIN_Z := 291.0
const SCALE := Vector3(81.9, Scrapyard.Y, 290.6)
## objet : nom, matière, poids en kilos, et ce que l'œil peut voir
const THINGS := {
	"culasse": ["Une culasse", "alu", 11.0, "gris clair, légère pour sa taille"],
	"carter": ["Un carter de boîte", "alu", 8.5, "gris clair et mat, l'aimant glisse dessus"],
	"radiateur_alu": ["Un radiateur récent", "alu", 4.5, "léger, ailettes argentées"],
	"canettes": ["Un sac de canettes", "alu", 3.0, "ça ne pèse rien, mais c'est du bon"],
	"radiateur_cuivre": ["Un vieux radiateur", "cuivre", 8.5, "lourd, avec des reflets rouges"],
	"cables": ["Un faisceau de câbles", "cuivre", 5.5, "des fils rouges sous la gaine"],
	"tuyau": ["Des tuyaux de chauffage", "cuivre", 4.5, "brun-rouge, un peu verts aux coudes"],
	"disque": ["Un disque de frein", "acier", 9.0, "rouillé et très lourd"],
	"ressort": ["Un ressort de suspension", "acier", 6.0, "la rouille orange ne trompe pas"],
	"cornieres": ["Des cornières", "acier", 15.0, "très lourd, rouillé"],
	"bidon_plastique": ["Un bidon", "rebut", 1.5, "du plastique, ça ne se fond pas ici"],
	"pare_chocs": ["Un pare-chocs", "rebut", 4.0, "ça plie sous les doigts : du plastique"],
}
## Coins de la casse où traînent les objets (à pied sec, jamais dans un tas).
const SPOTS := [[78.7, 265.6], [75.8, 235.4], [116.0, 299.8], [145.1, 265.2], [74.5, 295.5], [88.8, 264.9], [127.1, 291.6], [77.3, 241.7],
	[117.5, 252.4], [120.0, 263.3], [134.4, 270.7], [119.6, 270.3], [82.4, 244.9], [100.0, 266.3], [90.3, 256.1], [82.9, 257.0],
	[88.8, 275.3], [72.6, 316.9], [128.6, 297.5], [148.0, 230.6], [74.9, 303.3], [111.5, 262.9], [76.7, 259.5], [78.6, 280.9]]

var _items: Array = []                   # {id, node, at, state 0 au sol | 1 porté | 2 jeté, bin}
var _hand := -1
var _rates := {}
var _swing := -1.0                       # élan du lancer ; négatif : pas de lancer
var _swing_up := true
var _bin := ""
var _said := ""
var _tested := {}
var _drops := 0
var _screen: Label3D


static func lesson(_id: String) -> Array:
	return ["Gérard : « L'alu, c'est clair et léger. Le cuivre, c'est rouge et ça paie. L'acier, c'est lourd, rouillé, et l'aimant colle dessus. »",
		"Gérard : « Et le plastique, tu me le mets au rebut. Une benne mélangée, je la paie au prix de la misère. »",
		"Ramasse avec %s, essaie l'aimant avec %s. Plus c'est lourd, plus tu marches lentement." % [Controls.label("interact"), Controls.label("handbrake")],
		"Devant une benne, maintiens %s pour prendre ton élan et relâche dans la zone verte. Quand tu as fini, va te faire payer à la balance." % Controls.label("interact")]


static func hurdle(_j: Jobs) -> String:
	return ""


## Le cours du jour, en euros le kilo.
static func rates() -> Dictionary:
	var r := JobBook.dice("cours")
	return {"alu": snappedf(r.randf_range(1.25, 1.75), 0.05), "cuivre": snappedf(r.randf_range(3.1, 4.1), 0.05),
		"acier": snappedf(r.randf_range(0.30, 0.45), 0.01), "rebut": 0.0}


## Bennes et balance, à demeure près de l'entrée de la casse.
static func dress(parent: Node3D) -> void:
	for id: String in BINS:
		var at := Vector3(BIN_X[id], Scrapyard.Y, BIN_Z)
		var bin := JobProps.put(parent, "benne", at, 0.0, 70.0)
		JobProps.tint(bin, "vert", BIN_COLORS[id], 0.6)
		JobProps.text(parent, BIN_NAMES[id], at + Vector3(0, 0.62, -0.60), 0.0, 0.30, Color(0.94, 0.93, 0.88), 40.0, "pochoir")
		JobProps.solid(parent, at + Vector3(0, 0.53, 0), Vector3(1.9, 1.06, 1.15))
	JobProps.put(parent, "balance", SCALE, 0.0, 60.0)
	JobProps.solid(parent, SCALE + Vector3(0, 0.6, 0.58), Vector3(0.3, 1.2, 0.2))


func begin() -> void:
	center = Vector3(108, 0, 268)
	reach = 78.0
	limit = 420.0
	_rates = rates()
	_screen = JobProps.text(self, "", SCALE + Vector3(0, 1.30, 0.50), 0.0, 0.085, Color(0.55, 1.0, 0.62), 14.0, "course")
	_screen.shaded = false
	_show_weight()
	var bag: Array = draw(["culasse", "carter", "radiateur_alu", "canettes"], 3) + draw(["radiateur_cuivre", "cables", "tuyau"], 2) \
		+ draw(["disque", "ressort", "cornieres"], 2) + draw(["bidon_plastique", "pare_chocs"], 1)
	bag.append(pick(["radiateur_cuivre", "cables", "tuyau"]))
	if JobBook.stars(boss) >= 2:
		bag.append(pick(["culasse", "radiateur_cuivre", "carter"]))
	var free: Array = SPOTS.duplicate()
	while not bag.is_empty() and not free.is_empty():
		var spot_: Array = free.pop_at(dice.randi() % free.size())
		var at := ground(spot_[0], spot_[1])
		if not is_clear(at):
			continue
		var what: String = bag.pop_back()
		var m := JobProps.put(self, what, at, dice.randf() * TAU, 70.0)
		_items.append({"id": what, "node": m, "at": at, "state": 0, "bin": ""})


## Rien dessus : ni voiture à vendre, ni carcasse, ni pièce posée.
func is_clear(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := SphereShape3D.new()
	s.radius = 0.55
	q.shape = s
	q.transform = Transform3D(Basis(), at + Vector3(0, 0.75, 0))
	q.collision_mask = 3
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func offer(at: Vector3) -> Array:
	if _swing >= 0.0:
		return []
	if _hand >= 0:
		var near := _near_bin(at)
		if near != "":
			return ["Lancer dans la benne %s (maintiens, puis relâche)" % BIN_NAMES[near], _start_swing.bind(near)]
		return ["Poser", _put]
	if at.distance_to(SCALE) < 1.9:
		if _thrown() == 0:
			return ["Rien à peser pour l'instant", Callable()]
		return ["Faire la pesée et se faire payer", _weigh]
	var best := _closest(at)
	if best >= 0:
		var t: Array = THINGS[_items[best]["id"]]
		return ["Ramasser : %s%s" % [str(t[0]).to_lower(), "      [%s] Essayer l'aimant" % Controls.label("handbrake") if not _tested.has(best) else ""], _take.bind(best)]
	return []


func _closest(at: Vector3) -> int:
	var best := -1
	var best_d := 1.7
	for i in _items.size():
		if _items[i]["state"] == 0:
			var d := Vector2(at.x - _items[i]["at"].x, at.z - _items[i]["at"].z).length()
			if d < best_d:
				best_d = d
				best = i
	return best


func _near_bin(at: Vector3) -> String:
	if at.z > 290.3 or at.z < 287.1:
		return ""
	for id: String in BINS:
		if absf(at.x - BIN_X[id]) < 1.05:
			return id
	return ""


func _take(i: int) -> void:
	var t: Array = THINGS[_items[i]["id"]]
	_hand = i
	_items[i]["state"] = 1
	(_items[i]["node"] as Node3D).visible = false
	carry(_items[i]["id"], clampf(float(t[2]) / 16.0, 0.12, 0.85))
	Son.play("frottement", -14.0, 1.1)
	_said = ("%s, %s : %s." % [t[0], t[3], "au rebut" if t[1] == "rebut" else "c'est du %s" % {"alu": "l'alu", "cuivre": "cuivre", "acier": "l'acier"}[t[1]]]).replace("du l'", "de l'") if help == 2 \
		else ("%s : %s." % [t[0], t[3]] if help == 1 else "%s." % t[0])


func _put() -> void:
	var a: PlayerAvatar = game.avatar
	var ahead := a.global_position - a.body.global_basis.z * 0.7
	_land(_hand, ground(ahead.x, ahead.z))
	_hand = -1
	put_down()
	Son.play("choc_leger_0", -10.0)


func _land(i: int, at: Vector3) -> void:
	_items[i]["state"] = 0
	_items[i]["at"] = at
	var n: Node3D = _items[i]["node"]
	n.visible = true
	n.global_position = at


# --- Le lancer -------------------------------------------------------------------------------------------------

func _start_swing(bin: String) -> void:
	_bin = bin
	_swing = 0.0
	_swing_up = true
	game.avatar.enabled = false
	game.avatar.body.rotation.y = PI            # face à la benne


## La bonne force dépend du poids : plus c'est lourd, plus il faut d'élan.
func _aim() -> Vector2:
	var kilos := float(THINGS[_items[_hand]["id"]][2])
	var mid := lerpf(0.44, 0.76, clampf(kilos / 15.0, 0.0, 1.0))
	return Vector2(mid - 0.13, mid + 0.13)


func tick(delta: float) -> void:
	if _swing >= 0.0:
		_swing += delta * (0.85 if _swing_up else -0.85)
		if _swing >= 1.0:
			_swing_up = false
		elif _swing <= 0.0:
			_swing = 0.0
			_swing_up = true
		if not Input.is_action_pressed("interact"):
			_throw()
	elif Input.is_action_just_pressed("handbrake"):
		_magnet()
	if limit - seconds <= 0.0:
		_said = "C'est l'heure : Gérard ferme les bennes."
		_weigh()


func _throw() -> void:
	var zone := _aim()
	var power := _swing
	_swing = -1.0
	game.avatar.enabled = true
	var i := _hand
	_hand = -1
	var from: Vector3 = arms.global_position
	put_down()
	gesture("ramasser")
	var n: Node3D = _items[i]["node"]
	n.visible = true
	n.global_position = from
	var good := power >= zone.x and power <= zone.y
	var x := float(BIN_X[_bin])
	var to := Vector3(x + randf_range(-0.4, 0.4), Scrapyard.Y + 0.55, BIN_Z + randf_range(-0.15, 0.2))
	if not good:
		to = ground(x + randf_range(-0.3, 0.3), BIN_Z - (1.25 if power < zone.x else 1.7))
	_items[i]["state"] = 3                    # en l'air
	_items[i]["bin"] = _bin
	var peak := 1.0 + power * 0.9
	var t := n.create_tween()
	t.tween_method(func(k: float) -> void:
		n.global_position = from.lerp(to, k) + Vector3.UP * peak * 4.0 * k * (1.0 - k) * 0.5
		n.rotation.x = k * 2.0, 0.0, 1.0, 0.55)
	t.tween_callback(_arrive.bind(i, good, to, power < zone.x))


func _arrive(i: int, good: bool, to: Vector3, short: bool) -> void:
	stop_gesture()
	var n: Node3D = _items[i]["node"]
	n.rotation.x = 0.0
	if not good:
		_drops += 1
		_land(i, to)
		Son.play_at("choc_moyen_0", to, -6.0)
		_said = "Trop court ! Ça rebondit sur le bord." if short else "Trop fort ! Ça tape le fond et ça revient."
		return
	_items[i]["state"] = 2
	n.position.y = Scrapyard.Y + 0.35 + 0.05 * _thrown()
	var kind: String = THINGS[_items[i]["id"]][1]
	Son.play_at("choc_moyen_1" if kind != "rebut" else "choc_leger_0", to, -2.0, {"alu": 1.35, "cuivre": 1.1, "acier": 0.8, "rebut": 1.0}[kind])
	if kind == _items[i]["bin"]:
		_said = "Dans la bonne benne : %s kg." % str(THINGS[_items[i]["id"]][2]).replace(".", ",")
	else:
		Son.play("ui_refus", -12.0, 1.0, "Interface")
		_said = "Gérard : « Hé ! C'est pas la bonne benne, ça ! »"
	_show_weight()


func _magnet() -> void:
	var i := _hand if _hand >= 0 else _closest(game.avatar.global_position)
	if i < 0:
		return
	_tested[i] = true
	var steel: bool = THINGS[_items[i]["id"]][1] == "acier"
	Son.play("choc_leger_1" if steel else "ui_survol", -6.0, 1.7 if steel else 0.7)
	_said = "L'aimant colle : c'est de l'acier." if steel else "L'aimant ne colle pas : alu, cuivre… ou plastique."


func _thrown() -> int:
	var n := 0
	for it in _items:
		n += 1 if it["state"] == 2 else 0
	return n


func _kilos(bin: String) -> float:
	var kg := 0.0
	for it in _items:
		if it["state"] == 2 and it["bin"] == bin and THINGS[it["id"]][1] == bin:
			kg += float(THINGS[it["id"]][2])
	return kg


func _show_weight() -> void:
	var kg := 0.0
	for id: String in ["alu", "cuivre", "acier"]:
		kg += _kilos(id)
	_screen.text = ("%.1f kg" % kg).replace(".", ",")


# --- Feuille, carte et paie ------------------------------------------------------------------------------------------

func tasks() -> Array:
	var rows: Array = []
	for id: String in ["alu", "cuivre", "acier"]:
		rows.append(["%s : %s le kilo   →  %s kg" % [JobProps.title(str(BIN_NAMES[id]).to_lower()), JobBook.euros(_rates[id]), str(_kilos(id)).replace(".", ",")], 1 if _kilos(id) == 0.0 else 2])
	rows.append(["Il reste %d objets à trouver" % (_items.size() - _thrown()), 1])
	return rows


func note() -> String:
	return _said


func gauge() -> Array:
	if _swing < 0.0:
		return []
	var zone := _aim()
	var good := _swing >= zone.x and _swing <= zone.y
	return ["Élan : relâche dans le vert !" if good else "Élan", _swing, Color(0.40, 0.88, 0.45) if good else UIKit.ORANGE]


func goals() -> Array:
	var out: Array = [[Vector2(SCALE.x, SCALE.z), "Balance"]]
	if help > 0:
		for it in _items:
			if it["state"] == 0:
				out.append([Vector2(it["at"].x, it["at"].z), "À trier"])
	return out


func due() -> int:
	return int(_pay() * 0.6)


func _pay() -> float:
	var sum := 0.0
	for id: String in ["alu", "cuivre", "acier"]:
		sum += _kilos(id) * float(_rates[id])
	return sum


func doing() -> String:
	return "boulot_tri"


func tidy() -> void:
	_swing = -1.0
	game.avatar.enabled = true
	super.tidy()


func _weigh() -> void:
	var mixed := 0
	for it in _items:
		if it["state"] == 2 and THINGS[it["id"]][1] != it["bin"]:
			mixed += 1
	var lines: Array = []
	var more := JobBook.raise(boss)
	for id: String in ["alu", "cuivre", "acier"]:
		if _kilos(id) > 0.0:
			lines.append(["%s : %s kg à %s" % [JobProps.title(str(BIN_NAMES[id]).to_lower()), str(_kilos(id)).replace(".", ","), JobBook.euros(_rates[id])], int(round(_kilos(id) * float(_rates[id]) * more))])
	if mixed > 0:
		lines.append(["Bennes mélangées, à retrier", -6 * mixed])
	var sorted := _thrown() - mixed
	if mixed == 0 and sorted == _items.size():
		lines.append(["Prime : tout est trié, rien ne traîne", 12])
	var q := clampf(float(sorted) / maxi(1, _items.size()) - 0.15 * mixed - 0.02 * _drops, 0.0, 1.0)
	Son.play("bip", -8.0)
	var said: String
	if mixed > 0:
		said = "Gérard : « Y avait %d intrus dans mes bennes. Le métal, c'est comme le pinard : mélangé, c'est foutu. »" % mixed
	elif q >= 0.85:
		said = pick(["Gérard : « Trié comme à la banque ! Allez, tiens, et compte pas devant moi. »", "Gérard : « Impeccable. Si mes chiens triaient comme toi, je serais riche. »"])
	elif q >= 0.5:
		said = "Gérard : « Bon début. Il en traîne encore, mais ce qui est trié est bien trié. »"
	else:
		said = "Gérard : « C'est tout ? Même ma balance s'ennuie. »"
	jobs.finish(q, lines, said)
