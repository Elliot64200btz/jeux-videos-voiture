extends "res://scripts/jobs/road_job.gd"
## Taxi : un client attend, on s'arrête devant lui, il monte à côté. Il paie la course au kilomètre, et il juge la conduite.

const Riding := preload("res://scripts/people/riding.gd")
const Village := preload("res://scripts/jobs/village.gd")
## Où les gens attendent et où ils vont : [nom, place au bord de la route].
const STOPS := [
	["la mairie", Vector3(49.5, 0.08, 34.0)], ["la boulangerie", Vector3(-13.2, 0.08, 40.0)], ["le garage de Marcel", Vector3(-58.0, 0.05, 48.0)],
	["la casse de Gérard", Vector3(66.0, 0, 268.0)], ["le Relais 107", Vector3(338.0, 0.55, 409.0)], ["Auto-Pièces 107", Vector3(716.0, 14.0, -392.0)],
	["la rue Basse", Vector3(-2.8, 0.08, 74.0)], ["le hameau des Granges", Vector3(-637.0, 14.4, 40.0)], ["l'entrée du village", Vector3(100.0, 0.08, 17.0)],
	["la tour Horizon, à Grandval", Vector3(500.0, 4.08, 194.6)], ["la place de la République, à Grandval", Vector3(500.0, 4.08, 209.4)],
	["l'hôtel Mistral, à Grandval", Vector3(660.0, 4.08, 264.6)], ["le parc Pasteur, à Grandval", Vector3(580.0, 4.08, 279.4)],
	["la rue des Forges, à Grandval", Vector3(437.4, 4.08, 100.0)],
]
const WORDS := {
	"bonjour": ["« Bonjour ! %s, et doucement, je sors de table. »", "« %s, s'il vous plaît. J'ai rendez-vous, mais pas avec la mort. »", "« Ah, enfin ! %s. Vous conduisez depuis longtemps ? »", "« %s. Et si vous pouviez éviter les trous… »"],
	"fort": ["« Hé ! On n'est pas au rallye ! »", "« Mon dos… »", "« J'ai laissé mon estomac dans le virage. »", "« Vous avez votre permis, au moins ? »"],
	"choc": ["« Mais regardez la route ! »", "« Ça, c'était un mur, non ? »", "« Je descends au prochain feu ! »"],
	"bien": ["« Une vraie berline de ministre. Gardez la monnaie ! »", "« J'ai failli m'endormir. C'est un compliment. »", "« Je vous rappellerai, vous. »"],
	"mal": ["« Je rentrerai à pied. »", "« Tenez, votre argent. Et un conseil : le bus. »"],
	"moyen": ["« Bon. On est entiers. Merci. »", "« C'était… vivant. »"],
}
const FARES := 3

var _rides: Array = []                    # {from, to, who, look, state 0 attend | 1 à bord | 2 déposé, pay, time}
var _now := 0
var _npc: NPC
var _seated: Humanoid
var _seat: Driving
var _still := 0.0
var _ride_time := 0.0
var _hush := 0.0
var _cash := 0
var _marks := 0.0


static func lesson(_id: String) -> Array:
	return ["Nadia : « Ici Nadia, la centrale. Ta voiture roule ? Alors tu es taxi. C'est tout, l'entretien est fini. »",
		"Trois clients à la suite. Arrête-toi tout près de la personne qui attend : elle monte toute seule.",
		"La course se paie au kilomètre, avec un pourboire si tu conduis en douceur. Les coups de frein et les virages secs font baisser la jauge.",
		"Si tu descends de voiture, le client patiente. Un peu."]


static func hurdle(j: Jobs) -> String:
	return "Il faut une voiture qui roule." if j.game.story != null else ""


func begin() -> void:
	super()
	var at := game._player_position() as Vector3
	var free: Array = range(STOPS.size())
	for k in FARES:
		var near: Array = free.filter(func(i: int) -> bool: return at.distance_to(STOPS[i][1]) > 25.0 and at.distance_to(STOPS[i][1]) < (700.0 if k == 0 else 2000.0))
		var from: int = _closest_of(near, at)
		var goals_: Array = range(STOPS.size()).filter(func(i: int) -> bool: return i != from and STOPS[i][1].distance_to(STOPS[from][1]) > 110.0)
		var to: int = pick(goals_)
		free.erase(from)
		var who: Array = pick(Village.PEOPLE)
		var way := road_length(STOPS[from][1], STOPS[to][1])
		_rides.append({"from": from, "to": to, "who": who, "state": 0, "pay": int(round(7.0 + way * 0.021)), "time": way / PACE + 35.0, "calm": 1.0})
		at = STOPS[to][1]
	_wait_there()


func _closest_of(list: Array, at: Vector3) -> int:
	var best: int = list[0]
	for i: int in list:
		if at.distance_to(STOPS[i][1]) * (0.8 + 0.4 * dice.randf()) < at.distance_to(STOPS[best][1]):
			best = i
	return best


func _ride() -> Dictionary:
	return _rides[_now]


func _wait_there() -> void:
	var r := _ride()
	var at := _spot(r["from"])
	_npc = person(r["who"][0], Village.face_of(r["who"]), at, 0.0)
	said = "Nadia : « %s t'attend devant %s. »" % [r["who"][0], STOPS[r["from"]][0]]
	guide(r["who"][0], at)


func _spot(i: int) -> Vector3:
	var p: Vector3 = STOPS[i][1]
	return ground(p.x, p.z)


func tick(delta: float) -> void:
	super(delta)
	_hush = maxf(0.0, _hush - delta)
	var r := _ride()
	if r["state"] == 0:
		if _npc != null and game._player_position().distance_to(_npc.global_position) < 30.0:
			var to: Vector3 = game.car.global_position - _npc.global_position
			_npc.rotation.y = lerp_angle(_npc.rotation.y, atan2(-to.x, -to.z), minf(1.0, delta * 3.0))
		_still = _still + delta if car_stopped_near(_spot(r["from"]), 6.5) else 0.0
		if _still > 0.7:
			_climb_in()
		return
	_ride_time += delta
	if _seat != null and is_instance_valid(_seated):
		_seat.update(delta)
	_still = _still + delta if car_stopped_near(_spot(r["to"]), 9.0) else 0.0
	if _still > 0.6:
		_drop_off()


func _climb_in() -> void:
	var r := _ride()
	r["state"] = 1
	_still = 0.0
	_ride_time = 0.0
	calm = 1.0
	watch = true
	_npc.queue_free()
	_npc = null
	_seated = Humanoid.new()
	game.car.add_child(_seated)
	_seated.build(Village.face_of(r["who"]))
	_seat = Riding.ride(_seated, game.car.model)
	Graphics.set_inside(_seated)
	Son.play_at("porte_ferme", game.car.global_position, -4.0)
	var where: String = STOPS[r["to"]][0]
	said = "%s : %s" % [r["who"][0], str(pick(WORDS["bonjour"])) % (where.left(1).to_upper() + where.substr(1))]
	_hush = 5.0
	guide(where, _spot(r["to"]))


func jolted() -> void:
	_complain("fort")


func bumped() -> void:
	_complain("choc")


func _complain(kind: String) -> void:
	if _hush <= 0.0:
		_hush = 5.0
		said = "%s : %s" % [_ride()["who"][0], WORDS[kind][randi() % WORDS[kind].size()]]


func _drop_off() -> void:
	var r := _ride()
	r["state"] = 2
	r["calm"] = calm
	watch = false
	_still = 0.0
	_get_out()
	var late := _ride_time > float(r["time"])
	var tip := 0 if late or calm < 0.7 else int(round(float(r["pay"]) * 0.25 * calm))
	_cash += int(round(float(r["pay"]) * (0.5 + 0.5 * calm))) + tip
	_marks += clampf(calm - (0.2 if late else 0.0), 0.0, 1.0)
	said = "%s : %s%s" % [r["who"][0], pick(WORDS["bien" if calm > 0.8 else ("moyen" if calm > 0.45 else "mal")]), "   Pourboire : %d €." % tip if tip > 0 else ""]
	Son.play("ui_argent", -8.0, 1.0, "Interface")
	if _now == _rides.size() - 1:
		_finish()
		return
	_now += 1
	var before := said
	_wait_there()
	said = before + "\n" + said


func _get_out() -> void:
	_seat = null
	if is_instance_valid(_seated):
		_seated.queue_free()
	_seated = null
	Son.play_at("porte_ferme", game.car.global_position, -4.0)


func tasks() -> Array:
	var rows: Array = []
	for i in _rides.size():
		var r: Dictionary = _rides[i]
		if i <= _now:
			rows.append(["%s : %s → %s (%d €)" % [r["who"][0], STOPS[r["from"]][0], STOPS[r["to"]][0], r["pay"]], 2 if r["state"] == 2 else 1])
	rows.append(["Course %d sur %d" % [_now + 1, _rides.size()], 0])
	return rows


func gauge() -> Array:
	return ["Confort du client", calm, Color(0.40, 0.88, 0.45) if calm > 0.75 else (UIKit.ORANGE if calm > 0.4 else Color(1.0, 0.42, 0.30))] if _ride()["state"] == 1 else []


func goals() -> Array:
	var r := _ride()
	var at: Vector3 = STOPS[r["to"] if r["state"] == 1 else r["from"]][1]
	return [[Vector2(at.x, at.z), STOPS[r["to"]][0] if r["state"] == 1 else r["who"][0]]]


func due() -> int:
	return _cash


func doing() -> String:
	return "boulot_taxi"


func tidy() -> void:
	if is_instance_valid(_seated):
		_seated.queue_free()
	_seat = null
	super()


func _finish() -> void:
	var q := _marks / _rides.size()
	jobs.finish(q, [["%d courses" % _rides.size(), int(round(_cash * JobBook.raise(boss)))]],
		"Nadia : « %s »" % ("Trois clients, trois étoiles. Je te garde les vacanciers !" if q >= 0.8 else ("Ils sont arrivés, c'est l'essentiel." if q >= 0.5 else "La dame a demandé si tu faisais aussi ambulance.")))
