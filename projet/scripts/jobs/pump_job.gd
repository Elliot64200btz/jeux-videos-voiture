extends Job
## Pompiste au Relais 107 : les clients arrivent, disent ce qu'ils veulent ; on choisit le bon pistolet, on remplit,
## on lâche au bon montant. Le pare-brise en plus, c'est le pourboire.

const JobYard := preload("res://scripts/jobs/job_yard.gd")
const Y := 0.55
const LITER := {"super": 1.85, "gazole": 1.72}
const NAMES := {"super": "Super sans plomb", "gazole": "Gazole"}
const FLOW := 9.0                         # euros par seconde, pistolet ouvert
const SOFT := 0.35                        # part du débit sur les deux derniers euros
const LANES := [316.75, 323.25]
const SPEED := 5.0
const TALK := [["« Vingt et un euros, pas un de plus : c'est tout ce que j'ai sur moi ! »", 21], ["« Mettez-m'en pour trente euros, s'il vous plaît. »", 30], ["« Quinze euros, juste pour rentrer. »", 15],
	["« Quarante, jeune gens, je pars voir la mer. »", 40], ["« Vingt-cinq, et si vous avez une minute pour le pare-brise… »", 25], ["« Trente-cinq. Et ne me dites pas le prix au litre, je préfère pas savoir. »", 35]]

var _queue: Array = []                    # clients à venir : {fuel, ask, say, clean}
var _car: ParkedCar
var _client: Dictionary = {}
var _way: Curve3D
var _far := 0.0
var _rolled := 0.0
var _state := "attente"                   # attente | arrive | sert | part
var _wait := 1.5
var _nozzle := "super"
var _amount := 0.0
var _open := false
var _wiping := -1.0
var _wiped := false
var _served: Array = []                   # note de 0 à 1 par client
var _tips := 0
var _said := ""
var _hiss: AudioStreamPlayer
var _screen: Label3D
var _hose: MeshInstance3D


static func lesson(_id: String) -> Array:
	return ["Momo : « Règle numéro un : gazole et super, c'est pas pareil. Règle numéro deux : relire la règle numéro un. »",
		"Le client dit ce qu'il veut. Change de pistolet avec %s, puis maintiens %s à l'arrière de sa voiture pour servir." % [Controls.label("handbrake"), Controls.label("interact")],
		"Relâche au bon montant : le débit ralentit à la fin pour t'aider. Tu peux t'y reprendre, mais pas revenir en arrière.",
		"S'il te reste du temps, un coup de raclette devant la voiture et le client laisse un pourboire."]


static func hurdle(j: Jobs) -> String:
	for x: float in LANES:
		if not j.free_spot(Vector3(x, Y, 425.0), 4.5):
			return "Il y a une voiture devant les pompes. Libère la place d'abord."
	return ""


func begin() -> void:
	center = Vector3(320, Y, 426)
	reach = 42.0
	var words := draw(TALK, 4)
	for w: Array in words:
		_queue.append({"fuel": "gazole" if dice.randf() < 0.42 else "super", "ask": w[1], "say": w[0], "clean": str(w[0]).contains("pare-brise")})
	if not _queue.any(func(c: Dictionary) -> bool: return c["fuel"] == "gazole"):
		_queue[1]["fuel"] = "gazole"
	limit = 60.0 * _queue.size()
	_hiss = AudioStreamPlayer.new()
	_hiss.stream = Son.stream("pompe")
	_hiss.bus = "Bruitages"
	_hiss.volume_db = -8.0
	add_child(_hiss)
	_screen = JobProps.text(self, "", Vector3(320, Y + 2.35, 425), 0.0, 0.16, Color(0.55, 1.0, 0.62), 30.0, "course")
	_screen.shaded = false
	_screen.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_said = "Un client arrive."


func _next() -> void:
	_client = _queue.pop_front()
	var lane: float = LANES[_served.size() % 2]
	_car = client_car(Vector3(288, Y, 409), -PI / 2)
	_way = Curve3D.new()
	_way.bake_interval = 0.4
	for p: Array in [[288, 409, 7], [304, 410.5, 6], [lane, 419.0, 4.5], [lane, 425.0, 3]]:
		var side: Vector3 = Vector3(1, 0, 0) if p[1] < 412 else Vector3(0, 0, 1)
		_way.add_point(Vector3(p[0], Y, p[1]), -side * float(p[2]), side * float(p[2]))
	_far = 0.0
	_state = "arrive"
	_amount = 0.0
	_wiped = false
	_screen.position = Vector3(lane, Y + 2.35, 425.0)


func _leave() -> void:
	var lane := _car.global_position.x
	_way = Curve3D.new()
	_way.bake_interval = 0.4
	for p: Array in [[lane, 425.0, 0, 1, 3], [lane + 4.5, 435.5, 1, 0.15, 4], [340.0, 436.0, 1, 0, 6], [355.0, 424.0, 0, -1, 6], [356.0, 407.0, 0, -1, 5]]:
		var side := Vector3(p[2], 0, p[3]).normalized() * float(p[4])
		_way.add_point(Vector3(p[0], Y, p[1]), -side, side)
	_far = 0.0
	_state = "part"
	_screen.text = ""
	Son.play_at("demarreur", _car.global_position, -8.0)


func _roll(delta: float) -> bool:
	var total := _way.get_baked_length()
	var nose := _car.global_position - _car.global_basis.z * (float(_car.info["half_length"]) + 1.0)
	var blocked: bool = _in_the_way(nose)
	var pace := 0.0 if blocked else minf(SPEED, 0.5 + (total - _far) * 1.1)
	if _state == "part":
		pace = 0.0 if blocked else minf(SPEED, 0.8 + _far * 0.9)
	_far = minf(total, _far + pace * delta)
	_rolled += pace * delta / float(_car.info["tire_radius"])
	var at := _way.sample_baked(_far, true)
	var ahead := _way.sample_baked(minf(total, _far + 1.4), true) - _way.sample_baked(maxf(0.0, _far - 1.2), true)
	var yaw := atan2(-ahead.x, -ahead.z)
	var steer := clampf(angle_difference(_car.rotation.y, yaw) * 7.0, -0.5, 0.5)
	_car.global_transform = Transform3D(Basis(Vector3.UP, yaw), at)
	_car.model.turn_static_wheels(_rolled, steer)
	return _far >= total - 0.05


func _in_the_way(nose: Vector3) -> bool:
	for n: Node3D in [game.avatar, game.car]:
		if n != null and Vector2(n.global_position.x - nose.x, n.global_position.z - nose.z).length() < (1.5 if n == game.avatar else 3.0):
			return true
	return false


func tick(delta: float) -> void:
	match _state:
		"attente":
			_wait -= delta
			if _wait <= 0.0:
				if _queue.is_empty():
					_finish()
				else:
					_next()
		"arrive":
			if _roll(delta):
				_state = "sert"
				Son.play_at("klaxon", _car.global_position, -16.0, 1.1)
				_said = "%s  %s." % [_client["say"], "C'est un diesel" if _client["fuel"] == "gazole" else "Elle roule au super"]
		"sert":
			_serve(delta)
		"part":
			if _roll(delta):
				_car.queue_free()
				_car = null
				_state = "attente"
				_wait = 1.2


func _tail() -> Vector3:
	var half: Vector3 = _car.info["box"] * 0.5
	return _car.global_position + _car.global_basis * Vector3(signf(320.0 - _car.global_position.x) * (half.x + 0.55), 0, half.z * 0.55)


func _nose() -> Vector3:
	return _car.global_position + _car.global_basis * Vector3(-(float(_car.info["width"]) * 0.5 + 0.35), 0, -float(_car.info["box"].z) * 0.24)


func offer(at: Vector3) -> Array:
	if _state != "sert" or _open or _wiping >= 0.0:
		return []
	if _amount < float(_client["ask"]) - 0.3 and _flat(at, _tail()) < 1.5:
		return ["Servir : %s (maintiens)      [%s] Changer de pistolet" % [NAMES[_nozzle], Controls.label("handbrake")], _start]
	if not _wiped and _flat(at, _nose()) < 1.3:
		return ["Nettoyer le pare-brise (maintiens)", _wipe]
	if _amount > 0.5 and at.distance_to(_car.global_position) < 4.2:
		return ["Encaisser", _cash]
	return []


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _start() -> void:
	_open = true
	game.avatar.enabled = false
	_face(_car.global_position)
	gesture("arroser")
	_show_hose()
	Son.play("declic", -8.0)


func _wipe() -> void:
	_wiping = 0.0
	game.avatar.enabled = false
	_face(_car.global_position - _car.global_basis.z * 0.8)
	gesture("frotter")


func _face(at: Vector3) -> void:
	var to: Vector3 = at - game.avatar.global_position
	game.avatar.body.rotation.y = atan2(-to.x, -to.z)


func _serve(delta: float) -> void:
	var held := Input.is_action_pressed("interact")
	if _open:
		var rest := float(_client["ask"]) - _amount
		_amount += FLOW * (SOFT * clampf(rest / 2.0, 0.35, 1.0) if rest < 2.0 else 1.0) * delta
		_screen.text = "%.2f €\n%.2f L" % [_amount, _amount / LITER[_nozzle]]
		if not _hiss.playing:
			_hiss.play()
		if _nozzle != _client["fuel"]:
			_ruined()
		elif not held:
			_open = false
			_hiss.stop()
			_free_hands()
			var off := _amount - float(_client["ask"])
			_said = "Pile poil ! Va encaisser." if absf(off) < 0.3 else ("Il en manque encore un peu." if off < 0.0 else "Oups, ça dépasse de %s." % JobBook.euros(off))
	elif _wiping >= 0.0:
		if not held:
			_wiping = -1.0
			_free_hands()
			return
		_wiping += delta / 2.0
		if _wiping >= 1.0:
			_wiping = -1.0
			_wiped = true
			_free_hands()
			Son.play("frottement", -12.0, 1.6)
			_said = "« Oh, il y avait un paysage, là-derrière ! »"
	elif Input.is_action_just_pressed("handbrake"):
		_nozzle = "gazole" if _nozzle == "super" else "super"
		Son.play("declic", -10.0, 0.9)
		_said = "Pistolet en main : %s." % NAMES[_nozzle]


func _free_hands() -> void:
	game.avatar.enabled = true
	stop_gesture()
	if _hose != null:
		_hose.queue_free()
		_hose = null


## Le tuyau, de la pompe au réservoir, avec le pistolet au bout.
func _show_hose() -> void:
	var half: Vector3 = _car.info["box"] * 0.5
	var side := signf(320.0 - _car.global_position.x)
	var tank := _car.global_transform * Vector3(side * (half.x + 0.02), 0.78, half.z * 0.62)
	var from := Vector3(320.0 - side * 5.62, Y + 1.15, 425.0)
	var points := PackedVector3Array()
	for i in 13:
		var t := i / 12.0
		points.append(from.lerp(tank, t) - Vector3(0, sin(t * PI) * 0.55, 0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		var along := (points[i + 1] - points[i]).normalized()
		var right := along.cross(Vector3.UP).normalized() * 0.017
		var up := right.cross(along).normalized() * 0.017
		for k in 6:
			var a := right * cos(TAU * k / 6.0) + up * sin(TAU * k / 6.0)
			var b := right * cos(TAU * (k + 1) / 6.0) + up * sin(TAU * (k + 1) / 6.0)
			for corner: Array in [[i, a], [i, b], [i + 1, b], [i, a], [i + 1, b], [i + 1, a]]:
				st.set_normal((corner[1] as Vector3).normalized())
				st.add_vertex(points[corner[0]] + corner[1])
	_hose = MeshInstance3D.new()
	_hose.mesh = st.commit()
	_hose.material_override = JobProps.paint(Color(0.02, 0.02, 0.022), 0.5)
	add_child(_hose)
	var gun := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.20, 0.05, 0.05)
	gun.mesh = box
	gun.material_override = JobProps.paint(Color(0.10, 0.45, 0.16) if _nozzle == "super" else Color(0.75, 0.55, 0.05), 0.4)
	_hose.add_child(gun)
	gun.position = tank + (from - tank).normalized() * 0.08


## Le mauvais carburant : on s'en aperçoit tout de suite à l'odeur, mais le mal est fait.
func _ruined() -> void:
	_open = false
	_hiss.stop()
	_free_hands()
	_served.append(0.0)
	_said = "« Mais c'est du %s que vous me mettez ! » Momo va devoir vidanger le réservoir." % NAMES[_nozzle].to_lower()
	Son.play("ui_refus", -8.0, 1.0, "Interface")
	_leave()


func _cash() -> void:
	var off := absf(_amount - float(_client["ask"]))
	var note_ := clampf(1.1 - off * 0.22, 0.2, 1.0)
	_served.append(note_)
	var tip := (3 if _wiped else 0) + (2 if off < 0.3 else 0) + (2 if _wiped and _client["clean"] else 0)
	_tips += tip
	Son.play("ui_argent", -8.0, 1.0, "Interface")
	_said = ("« Merci ! Gardez la monnaie. »   Pourboire : %d €." % tip) if tip > 0 else "« Mouais. Au revoir. »"
	_leave()


# --- Feuille, carte et paie ------------------------------------------------------------------------------------------

func tasks() -> Array:
	var rows: Array = [["Clients servis : %d sur %d" % [_served.size(), _served.size() + _queue.size() + (1 if _state in ["arrive", "sert"] else 0)], 1]]
	if _state == "sert":
		rows.append(["Il veut %d € de %s" % [_client["ask"], NAMES[_client["fuel"]].to_lower()], 1])
		rows.append(["Pare-brise", 2 if _wiped else 0])
	rows.append(["En main : %s" % NAMES[_nozzle], 1])
	return rows


func note() -> String:
	return _said


func gauge() -> Array:
	if _wiping >= 0.0:
		return ["Pare-brise", _wiping, UIKit.ORANGE]
	if _state != "sert" or _amount <= 0.0:
		return []
	var ask := float(_client["ask"])
	return ["%s sur %d €" % [JobBook.euros(_amount), int(ask)], clampf(_amount / ask, 0.0, 1.0), Color(0.40, 0.88, 0.45) if absf(_amount - ask) < 0.3 else (Color(1.0, 0.42, 0.30) if _amount > ask else UIKit.ORANGE)]


func goals() -> Array:
	return [[Vector2(320, 425), "Pompes"]]


func due() -> int:
	var sum := 0.0
	for s: float in _served:
		sum += s
	return int(sum * 11.0 * 0.6) + _tips


func doing() -> String:
	return "boulot_pompe"


func tidy() -> void:
	game.avatar.enabled = true
	super()


func _finish() -> void:
	var sum := 0.0
	for s: float in _served:
		sum += s
	var q := sum / maxi(1, _served.size())
	var lines: Array = [["%d clients" % _served.size(), int(round(sum * 11.0 * JobBook.raise(boss)))]]
	if _tips > 0:
		lines.append(["Pourboires", _tips])
	if _served.has(0.0):
		lines.append(["Vidange d'un réservoir", -8])
	jobs.finish(q, lines, "Momo : « %s »" % ("Quatre clients, quatre sourires. Même moi, j'y arrive pas." if q >= 0.85 else ("Ça va. Regarde mieux les chiffres, pas les clients." if q >= 0.55 else "J'ai siphonné un réservoir à la bouche. À. La. Bouche.")))
