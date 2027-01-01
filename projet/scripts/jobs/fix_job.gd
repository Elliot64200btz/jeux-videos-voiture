extends "res://scripts/jobs/road_job.gd"
## Dépannage au bord de la route : trouver l'automobiliste en panne, écouter ce qu'il raconte, sortir le bon matériel.

const Village := preload("res://scripts/jobs/village.gd")
const JobYard := preload("res://scripts/jobs/job_yard.gd")
## panne : [objet, ce qu'il faut faire, durée, geste, ce que dit le conducteur]
const TROUBLES := {
	"essence": ["jerrican", "Verser l'essence", 3.0, "arroser", ["« Elle a toussé, toussé, et plus rien. La jauge ? Quelle jauge ? »", "« Elle s'est arrêtée toute seule en côte. J'ai fait le plein… en novembre. »"]],
	"batterie": ["cables_batterie", "Brancher les câbles", 2.6, "penche", ["« Quand je tourne la clé, ça fait clic, et les phares deviennent tout jaunes. »", "« J'ai fait la sieste avec la radio. Maintenant, plus rien ne s'allume. »"]],
	"roue": ["roue_secours", "Changer la roue", 4.2, "accroupi", ["« Ça a fait boum, et depuis elle penche. C'est grave ? »", "« Le volant tirait à droite, alors j'ai tiré à gauche. Puis ça a fumé. »"]],
}
const TOOLS := {"jerrican": "Le jerrican d'essence", "cables_batterie": "Les câbles de batterie", "roue_secours": "La roue de secours et le cric"}
const ROADS := ["nationale", "zone", "sud", "nationale"]
const PAY := 34.0

var _calls: Array = []                    # {at, yaw, trouble, who, done, wrong, time}
var _now := 0
var _client: ParkedCar
var _npc: NPC
var _heard := false
var _tool := ""
var _part := -1.0                         # travail en cours, de 0 à 1 ; négatif : non
var _state := 0                           # 0 en route, 1 sur place, 2 réparé
var _leave := 0.0
var _mark := 0.0


static func lesson(_id: String) -> Array:
	return ["Momo : « La dépanneuse est en panne. Oui, je sais. Tu prends ta voiture, je t'ai mis du matériel dans le coffre. »",
		"Va jusqu'à la voiture arrêtée, gare-toi derrière et parle au conducteur.",
		"Devine la panne d'après ce qu'il raconte, puis prends le bon matériel à l'arrière de ta voiture.",
		"Maintiens %s au bon endroit : le réservoir est à l'arrière, la batterie sous le capot, et la roue à plat se voit." % Controls.label("interact")]


static func hurdle(j: Jobs) -> String:
	return "Il faut une voiture qui roule." if j.game.story != null else ""


func begin() -> void:
	super()
	var kinds := draw(TROUBLES.keys(), 2)
	var me := game._player_position() as Vector3
	for k in 2:
		var spot := _roadside(me, 260.0 if k == 0 else 350.0, 800.0)
		_calls.append({"at": spot.origin, "yaw": spot.basis.get_euler().y, "trouble": kinds[k], "who": pick(Village.PEOPLE), "done": false, "wrong": 0,
			"time": road_length(me, spot.origin) / PACE + 90.0})
		me = spot.origin
	_call()


## Une place sur le bas-côté, à la bonne distance d'ici et sur une route droite et plate.
func _roadside(from: Vector3, near: float, far: float) -> Transform3D:
	var best := Transform3D()
	var best_score := INF
	for tries in 60:
		var road: Dictionary = game.world.region.roads[pick(ROADS)]
		var pts: PackedVector3Array = road["points"]
		var i := dice.randi_range(8, pts.size() - 9)
		var away := pts[i].distance_to(from)
		var along := (pts[i + 2] - pts[i - 2]).normalized()
		var bend := along.angle_to((pts[i + 6] - pts[i - 6]).normalized())
		var score := bend * 6.0 + absf(along.y) * 8.0 + maxf(0.0, near - away) * 0.02 + maxf(0.0, away - far) * 0.02 + dice.randf() * 0.4
		if score < best_score:
			best_score = score
			var right := along.cross(Vector3.UP).normalized()
			var p := pts[i] + right * (float(road["width"]) * 0.5 - 0.55)
			best = Transform3D(Basis.looking_at(Vector3(along.x, 0, along.z).normalized(), Vector3.UP), ground(p.x, p.z))
	return best


func _call() -> void:
	var c: Dictionary = _calls[_now]
	_state = 0
	_heard = false
	_tool = ""
	seconds = 0.0
	_client = client_car(c["at"], c["yaw"])
	_client.model.look["dirt"] = 0.25
	if c["trouble"] == "roue":
		_client.model.look["burst"] = [3]
	_client.model.refresh_look()
	var turn := _client.global_basis
	var half := float(_client.info["half_length"])
	var side := float(_client.info["width"]) * 0.5
	var tri: Vector3 = c["at"] + turn * Vector3(0.3, 0, half + 9.0)
	JobProps.put(_client, "triangle", _client.to_local(ground(tri.x, tri.z)), 0.0, 90.0)
	var stand: Vector3 = c["at"] + turn * Vector3(side + 1.1, 0, half * 0.5)
	_npc = person(c["who"][0], Village.face_of(c["who"]), ground(stand.x, stand.z), float(c["yaw"]) + PI)
	said = "Momo : « Une voiture arrêtée au bord de la route. %s a l'air perdu. »" % c["who"][0]
	guide("Panne", c["at"])


func _work_place() -> Vector3:
	var half := float(_client.info["half_length"])
	var side := float(_client.info["width"]) * 0.5
	match _calls[_now]["trouble"]:
		"essence": return _client.global_transform * Vector3(side + 0.45, 0, half * 0.62)
		"batterie": return _client.global_transform * Vector3(0.2, 0, -half - 0.6)
	var wheel: Vector3 = _client.model.wheel_positions()[3]
	return _client.global_transform * Vector3(wheel.x + signf(wheel.x) * 0.65, 0, wheel.z)


func offer(at: Vector3) -> Array:
	if _state == 2 or _part >= 0.0:
		return []
	var c: Dictionary = _calls[_now]
	if not _heard:
		return ["Demander ce qui se passe", _listen_to] if _npc != null and at.distance_to(_npc.global_position) < 2.6 else []
	if _tool != "":
		var t: Array = TROUBLES[c["trouble"]]
		if _flat(at, _work_place()) < 1.3:
			return ["%s (maintiens)" % t[1], _begin_work] if _tool == t[0] else ["Essayer avec %s" % str(TOOLS[_tool]).to_lower(), _wrong]
		if _flat(at, _client.global_position) < float(_client.info["half_length"]) + 1.4 and _tool != t[0]:
			return ["Essayer avec %s" % str(TOOLS[_tool]).to_lower(), _wrong]
	if _flat(at, _boot()) < 1.6:
		return ["Prendre du matériel dans ton coffre", _open_boot]
	return []


func _boot() -> Vector3:
	return game.car.global_transform * Vector3(0, 0, float(game.car.info["half_length"]) + 0.6)


func _listen_to() -> void:
	_heard = true
	_state = 1
	_npc.converse(4.0, "inquiet")
	said = "%s : %s" % [_calls[_now]["who"][0], pick(TROUBLES[_calls[_now]["trouble"]][4])]


func _open_boot() -> void:
	var m := Modal.new("Ton coffre", "Qu'est-ce qu'il lui faut ?", 560.0, 300.0)
	game._open_modal(m)
	m.add_text(said, UIKit.TEXT)
	for t: String in TOOLS:
		m.add_button(TOOLS[t], func() -> void:
			m.close()
			_tool = t
			carry(t, 0.5 if t != "cables_batterie" else 0.1)
			Son.play("frottement", -12.0))


func _wrong() -> void:
	_calls[_now]["wrong"] = int(_calls[_now]["wrong"]) + 1
	Son.play("ui_refus", -10.0, 1.0, "Interface")
	said = "%s : %s" % [_calls[_now]["who"][0], pick(["« Vous êtes sûr que c'est ça ? Moi, je ne crois pas… »", "« Euh… et ça sert à quoi, dans mon cas ? »"])]
	put_down()
	_tool = ""


func _begin_work() -> void:
	_part = 0.0
	put_down()
	game.avatar.enabled = false
	var to: Vector3 = _client.global_position - game.avatar.global_position
	game.avatar.body.rotation.y = atan2(-to.x, -to.z)
	gesture(TROUBLES[_calls[_now]["trouble"]][3])


func tick(delta: float) -> void:
	super(delta)
	if _state == 2:
		_leave -= delta
		if _leave <= 0.0:
			_go_on()
		return
	if _part < 0.0:
		return
	var t: Array = TROUBLES[_calls[_now]["trouble"]]
	if not Input.is_action_pressed("interact"):
		_part = -1.0
		game.avatar.enabled = true
		stop_gesture()
		carry(t[0], 0.4)
		return
	_part += delta / float(t[2])
	if t[0] == "roue_secours" and Engine.get_process_frames() % 22 == 0:
		Son.play_at("cliquet", _client.global_position, -8.0)
	if _part >= 1.0:
		_repaired()


func _repaired() -> void:
	var c: Dictionary = _calls[_now]
	c["done"] = true
	_part = -1.0
	_tool = ""
	_state = 2
	_leave = 5.0
	game.avatar.enabled = true
	stop_gesture()
	_client.model.look["burst"] = []
	_client.model.refresh_look()
	Son.play_at("demarreur", _client.global_position, 0.0)
	var late := seconds > float(c["time"])
	var mark := clampf(1.0 - 0.3 * int(c["wrong"]) - (0.2 if late else 0.0), 0.1, 1.0)
	_mark += mark
	said = "%s : %s" % [c["who"][0], pick(["« Elle ronronne ! Vous êtes un magicien. »", "« Ma femme ne me croira jamais. Merci ! »", "« Je vous embrasserais, si vous n'aviez pas autant de cambouis. »"])]
	Son.play("ui_succes", -8.0, 1.0, "Interface")


func _go_on() -> void:
	if _now == _calls.size() - 1:
		_finish()
		return
	_client.queue_free()
	_npc.queue_free()
	_now += 1
	_call()


func tasks() -> Array:
	var c: Dictionary = _calls[_now]
	return [["Dépannage %d sur %d : %s" % [_now + 1, _calls.size(), c["who"][0]], 2 if c["done"] else 1], ["Écouter le conducteur", 2 if _heard else 0],
		["Prendre le bon matériel dans ton coffre", 2 if _tool == TROUBLES[c["trouble"]][0] or c["done"] else (1 if _heard else 0)], ["Réparer", 2 if c["done"] else 0]]


func gauge() -> Array:
	return [TROUBLES[_calls[_now]["trouble"]][1], _part, UIKit.ORANGE] if _part >= 0.0 else []


func goals() -> Array:
	var at: Vector3 = _calls[_now]["at"]
	return [[Vector2(at.x, at.z), "Panne"]]


func due() -> int:
	return int(_calls.filter(func(c: Dictionary) -> bool: return c["done"]).size() * PAY * 0.8)


func doing() -> String:
	return "boulot_depannage"


func tidy() -> void:
	game.avatar.enabled = true
	super()


func _finish() -> void:
	var q := _mark / _calls.size()
	jobs.finish(q, [["%d dépannages" % _calls.size(), int(round(PAY * _calls.size() * (0.5 + 0.5 * q) * JobBook.raise(boss)))]],
		"Momo : « %s »" % ("Deux coups de fil, deux mercis. La dépanneuse, je la vends !" if q >= 0.75 else "Le monsieur demande pourquoi tu voulais mettre de l'essence dans son pneu."))
