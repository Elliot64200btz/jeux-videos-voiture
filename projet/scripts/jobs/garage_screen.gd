class_name GarageScreen
extends JobScreen
## L'écran du garage : une suite d'étapes, chacune avec son geste (clé, pont, piston, bac, bidon, brosse).

const WHEEL_TORQUE := 110.0

var garage: GarageJob
var car: ParkedCar
var plan: Array = []                     # étapes du travail en cours
var order := 0                           # numéro du travail (un client peut en demander deux)
var index := -1
var step := {}
var nuts: Array = []
var grip := -1
var lift := 0.0

var _root: Node3D                        # tout ce qu'on pose sur la voiture
var _wrench: MeshInstance3D
var _box := AABB()                       # la batterie, dans le repère de la voiture
var _things := {}                        # objets de l'étape, par nom
var _side := -1.0
var _wheel := 0
var _hub := Vector3.ZERO                 # centre de la roue, dans le repère de la voiture
var _rest := 0.0                         # temps sans toucher à rien
var _wrong := 0.0
var _seq: Array = []                     # ordre de serrage
var _t := 0.0
var _value := 0.0
var _good := 0.0
var _bad := 0.0
var _flags: Array = []
var _warned := {}
var _oil: MeshInstance3D
var _pan := Vector3.ZERO
var _fall := Vector3.ZERO


func open() -> void:
	garage = job as GarageJob
	car = garage.car
	who("%s : %s" % [garage.client[0], garage.client[1]])
	_root = Node3D.new()
	car.add_child(_root)
	_wrench = JobProps.make("cle")
	_wrench.visible = false
	_root.add_child(_wrench)
	key_turn = 3.4
	_begin_order()


func _begin_order() -> void:
	var task: String = garage.orders[order]
	_wheel = garage.dice.randi() % (4 if task == "roue" else 2)
	var p: Vector3 = car.model.wheel_positions()[_wheel]
	_side = signf(p.x)
	_hub = p + Vector3(0, float(car.info["tire_radius"]), 0)
	match task:
		"roue": plan = _wheel_off() + [{"k": "press", "title": "Poser la roue neuve", "hint": "%s : présente la roue neuve", "do": _new_wheel, "gesture": "porter"}] + _wheel_on()
		"plaquettes": plan = _wheel_off() + _pads() + _wheel_on()
		"vidange": plan = _oil_change()
		"batterie": plan = _battery()
	index = -1
	say("Marcel : « %s »" % {"roue": "Pneu à plat. On change la roue, et proprement.", "plaquettes": "Elles sont mortes, écoute-moi ça. On les remplace.",
		"vidange": "De l'huile noire comme du café. Allez, on vide.", "batterie": "La batterie est à plat pour de bon. On en met une neuve."}[task])
	_next()


# --- Les travaux, étape par étape ----------------------------------------------------------------------------

func _wheel_off() -> Array:
	_make_wheel_nuts(true)
	return [
		{"k": "nuts", "mode": "free", "title": "Débloquer les vis, au sol", "view": "wheel", "hint": "Débloque chaque vis d'un quart de tour, vers la gauche"},
		{"k": "lift", "to": 0.62, "title": "Lever la voiture", "view": "wheel"},
		{"k": "nuts", "mode": "off", "title": "Dévisser la roue", "view": "wheel", "hint": "Dévisse les vis, vers la gauche"},
		{"k": "press", "title": "Retirer la roue", "hint": "%s : tire la roue vers toi", "do": _pull_wheel, "gesture": "porter"}]


func _wheel_on() -> Array:
	return [
		{"k": "align", "title": "Aligner les trous", "view": "wheel"},
		{"k": "nuts", "mode": "on", "title": "Visser à la main, en étoile", "view": "wheel", "star": true, "hint": "Visse chaque vis jusqu'au contact, en étoile"},
		{"k": "lift", "to": 0.0, "title": "Reposer la voiture", "view": "wheel"},
		{"k": "nuts", "mode": "set", "title": "Serrer au couple : 110 N·m", "view": "wheel", "star": true, "hint": "Serre jusqu'au clic, en étoile. Pas plus !", "weight": 3.0}]


func _pads() -> Array:
	return [
		{"k": "nuts", "mode": "off", "title": "Dévisser l'étrier", "view": "brake", "make": _make_caliper_nuts.bind(true), "hint": "Les deux vis de l'étrier, vers la gauche"},
		{"k": "press", "title": "Écarter l'étrier", "hint": "%s : bascule l'étrier et sors les vieilles plaquettes", "do": _open_caliper, "view": "brake"},
		{"k": "zone", "title": "Repousser le piston", "view": "brake", "weight": 1.5},
		{"k": "flip", "title": "Poser les plaquettes neuves", "view": "brake", "weight": 2.0},
		{"k": "press", "title": "Remettre l'étrier", "hint": "%s : referme l'étrier sur les plaquettes", "do": _shut_caliper, "view": "brake"},
		{"k": "nuts", "mode": "set", "title": "Serrer l'étrier : 30 N·m", "view": "brake", "make": _make_caliper_nuts.bind(false), "hint": "Visse puis serre jusqu'au clic : 30, pas 110 !", "weight": 2.0}]


func _oil_change() -> Array:
	return [
		{"k": "lift", "to": 1.55, "title": "Lever la voiture", "view": "side"},
		{"k": "nuts", "mode": "off", "title": "Dévisser le bouchon de vidange", "view": "sump", "make": _make_plug, "hint": "Le bouchon du carter, vers la gauche"},
		{"k": "stream", "title": "Garder le bac sous l'huile", "view": "drain", "weight": 2.0},
		{"k": "nuts", "mode": "set", "title": "Reposer le bouchon : 30 N·m", "view": "sump", "make": _plug_back, "hint": "Joint neuf, puis serre jusqu'au clic. Le carter est en alu !", "weight": 2.0},
		{"k": "lift", "to": 0.0, "title": "Reposer la voiture", "view": "side"},
		{"k": "pour", "title": "Remplir d'huile neuve", "view": "bay", "weight": 2.0}]


func _battery() -> Array:
	return [
		{"k": "nuts", "mode": "off", "first": 0, "title": "Débrancher : le moins d'abord", "view": "battery", "make": _make_terminals.bind(true), "hint": "Desserre les cosses. Toujours le moins (noir) en premier !", "weight": 2.0},
		{"k": "press", "title": "Sortir la vieille batterie", "hint": "%s : soulève-la, elle pèse son poids", "do": _lift_battery, "gesture": "porter", "view": "battery"},
		{"k": "rub", "title": "Brosser les cosses", "view": "battery"},
		{"k": "flip", "title": "Poser la batterie neuve", "view": "battery", "weight": 1.5},
		{"k": "nuts", "mode": "set", "first": 1, "title": "Rebrancher : le plus d'abord", "view": "battery", "make": _make_terminals.bind(false), "hint": "Le plus (rouge) d'abord cette fois, puis serre jusqu'au clic : 9 N·m", "weight": 2.0}]


# --- Enchaînement ---------------------------------------------------------------------------------------------------

func _next() -> void:
	index += 1
	grip = -1
	hub = Vector2.INF
	_seq.clear()
	_rest = 0.0
	_wrong = 0.0
	_t = 0.0
	_value = 0.0
	_good = 0.0
	_bad = 0.0
	_wrench.visible = false
	set_tools([], Callable())
	if index >= plan.size():
		_order_done()
		return
	step = plan[index]
	if step.has("make"):
		(step["make"] as Callable).call()
	_look(step.get("view", ""))
	garage.gesture(step.get("gesture", "accroupi" if step.get("view", "") in ["wheel", "brake"] else ("penche" if step.get("view", "") in ["battery", "bay"] else "")))
	steps(_rows())
	match step["k"]:
		"align":
			_value = [-1.0, 1.0][garage.dice.randi() % 2] * garage.dice.randf_range(0.25, 0.42) * TAU / _count()
			_spin_wheel(0.0)
		"flip":
			_flags = [garage.dice.randf() < 0.6, garage.dice.randf() < 0.6] if garage.orders[order] == "plaquettes" else [true]
			_show_flip()
			set_tools([["turn", "Retourner  (%s / %s)" % [Controls.label("left"), Controls.label("right")]], ["put", "Poser  (%s)" % Controls.label("interact")]], _flip_button)
		"stream":
			_begin_stream()
		"pour":
			_begin_pour()
			set_tools([["ok", "C'est bon  (%s)" % Controls.label("handbrake")]], func(_id: String) -> void: second())


func _rows() -> Array:
	var out: Array = []
	for i in plan.size():
		out.append([plan[i]["title"], 2 if i < index else (1 if i == index else 0)])
	return out


func _mark(score: float, note := "") -> void:
	garage.marks.append([clampf(score, 0.0, 1.0), float(step.get("weight", 1.0))])
	if note != "" and not garage.remarks.has(note):
		garage.remarks.append(note)


func _order_done() -> void:
	garage.task_done(garage.orders[order])
	Son.play("ui_succes", -8.0, 1.0, "Interface")
	order += 1
	for n: Node in nuts:
		n.queue_free()
	nuts.clear()
	for key in _things:
		if is_instance_valid(_things[key]):
			_things[key].queue_free()
	_things.clear()
	car.model.opening["hood"] = 0.0
	if order < garage.orders.size():
		_begin_order()
	else:
		garage.done()


## Une phrase de Marcel, une seule fois par travail.
func _scold(id: String, text: String) -> void:
	if not _warned.has(id):
		_warned[id] = true
		say("Marcel : « %s »" % text)


# --- Vues et place du joueur ------------------------------------------------------------------------------------------

func _look(view: String) -> void:
	var half := float(car.info["half_length"])
	match view:
		"wheel":
			aim(car, _hub, Vector3(_side, 0.14, 0.20 * _side), 1.75)
			_stand(Vector3(_side * (float(car.info["width"]) * 0.5 + 0.62), 0, _hub.z - _side * 0.66), _hub)
		"brake":
			aim(car, _hub.lerp(_clamp(), 0.5) + Vector3(0, 0.03, 0), Vector3(_side, 0.24, 0.25 * _side), 1.10)
			_stand(Vector3(_side * (float(car.info["width"]) * 0.5 + 0.62), 0, _hub.z - _side * 0.66), _hub)
		"side":
			aim(car, Vector3(0, 0.6, -0.4), Vector3(-1.0, 0.18, -0.75), 4.6)
			_stand(Vector3(-1.55, 0, 0.9), Vector3(0, 0, 0))
		"sump":
			aim(car, _sump() + Vector3(0, 0.02, 0), Vector3(-0.75, -0.02, -1.0), 1.25)
			_stand(_sump() * Vector3(1, 0, 1) + Vector3(0.75, 0, -0.35), _sump())
		"drain":
			aim(car, Vector3(_sump().x, -0.75, _sump().z), Vector3(-0.55, 0.30, -1.0), 2.7)
			_stand(_sump() * Vector3(1, 0, 1) + Vector3(1.15, 0, 0.1), _sump())
		"bay":
			car.model.opening["hood"] = 1.0
			aim(car, Vector3(0.1, 0.85, -half + 0.62), Vector3(-0.35, 0.80, -1.0), 1.9)
			_stand(Vector3(0.75, 0, -half - 0.48), Vector3(0.2, 0, -half + 0.6))
		"battery":
			car.model.opening["hood"] = 1.0
			var b := _battery_box()
			aim(car, b.get_center() + Vector3(0, b.size.y * 0.4, 0), Vector3(-signf(b.get_center().x) * 0.25, 1.0, -0.95), 1.05)
			_stand(Vector3(b.get_center().x + 0.72, 0, -half - 0.46), b.get_center())


## Le joueur se tient là, tourné vers son travail (repère de la voiture, au sol).
func _stand(at: Vector3, toward: Vector3) -> void:
	var a: PlayerAvatar = job.game.avatar
	var p := Jobs.LIFT + Vector3(at.x, 0, at.z)
	a.global_position = p + Vector3(0, 0.02, 0)
	a.velocity = Vector3.ZERO
	var d := Jobs.LIFT + Vector3(toward.x, 0, toward.z) - p
	a.body.rotation.y = atan2(-d.x, -d.z)


func _sump() -> Vector3:
	return Vector3(0.0, 0.175, float(car.model.wheel_positions()[0].z) - 0.12)


## Mesurée une fois, avant que le capot s'ouvre : ensuite, la batterie a ses câbles, et leur milieu n'est plus le sien.
func _battery_box() -> AABB:
	if _box.size == Vector3.ZERO:
		var node: MeshInstance3D = car.model.nodes["battery"]
		_box = car.global_transform.affine_inverse() * node.global_transform * node.mesh.get_aabb()
	return _box


func _count() -> int:
	return 5 if float(car.info["tire_width"]) >= 195.0 else 4


# --- Vis -------------------------------------------------------------------------------------------------------------------

func _add_nut(at: Vector3, axis: Vector3, goal: float, tight: bool, size := 1.0) -> JobNut:
	var n := JobNut.new()
	_root.add_child(n)
	n.setup(at, axis, goal, tight, size)
	nuts.append(n)
	return n


func _clear_nuts() -> void:
	for n: Node in nuts:
		n.queue_free()
	nuts.clear()


func _make_wheel_nuts(tight: bool) -> void:
	_clear_nuts()
	var c := _hub + Vector3(_side * (float(car.info["tire_width"]) * 0.0005 + 0.006), 0, 0)
	for k in _count():
		var a := TAU * k / _count() + PI * 0.5
		_add_nut(c + Vector3(0, sin(a), cos(a)) * 0.054, Vector3(_side, 0, 0), WHEEL_TORQUE, tight, 1.15)


## Milieu de l'étrier, à cheval sur le bord du disque.
func _clamp() -> Vector3:
	var r := float(car.info["rim_radius"]) * 0.66
	return _hub + Vector3(_side * float(car.info["tire_width"]) * 0.000085, r * 0.10, _side * r)


func _make_caliper_nuts(tight: bool) -> void:
	_clear_nuts()
	for s in [-1.0, 1.0]:
		_add_nut(_clamp() + Vector3(_side * 0.040, float(car.info["rim_radius"]) * 0.27 * s, 0), Vector3(_side, 0, 0), 30.0, tight, 1.0)


func _make_plug() -> void:
	_clear_nuts()
	if not _things.has("sump"):
		var holder := Node3D.new()
		_root.add_child(holder)
		var mb := MeshBuilder.new()
		var iron := JobProps.paint(Color(0.16, 0.16, 0.17), 0.55, 0.6)
		mb.box(iron, _sump() + Vector3(0, 0.075, 0), Vector3(0.34, 0.11, 0.42))
		mb.box(iron, _sump() + Vector3(0, 0.132, 0), Vector3(0.38, 0.012, 0.46))
		mb.cylinder(iron, _sump() + Vector3(0, 0.006, 0), 0.030, 0.02, 14)
		mb.commit(holder)
		_things["sump"] = holder
		_things["filter"] = JobProps.put(_root, "filtre", _sump() + Vector3(0.24, 0.10, 0.06))
	_add_nut(_sump() + Vector3(0, 0.004, 0), Vector3.DOWN, 30.0, true, 1.5)


func _plug_back() -> void:
	_clear_nuts()
	var n := _add_nut(_sump() + Vector3(0, 0.004, 0), Vector3.DOWN, 30.0, false, 1.5)
	n.travel = 8.0


func _make_terminals(tight: bool) -> void:
	_clear_nuts()
	for k in 2:
		var p := _terminal(k)
		var key := "cosse%d" % k
		if not _things.has(key):
			var clamp_ := JobProps.put(_root, "cosse", p)
			clamp_.scale = Vector3.ONE * 1.25
			var ring := MeshInstance3D.new()
			var tube := TorusMesh.new()
			tube.inner_radius = 0.019
			tube.outer_radius = 0.027
			tube.rings = 20
			tube.ring_segments = 8
			ring.mesh = tube
			ring.material_override = JobProps.paint(Color(0.02, 0.02, 0.02) if k == 0 else Color(0.70, 0.03, 0.02), 0.5)
			ring.position.y = 0.006
			ring.layers = 2
			clamp_.add_child(ring)
			_things[key] = clamp_
		(_things[key] as Node3D).position = p
		_add_nut(p + Vector3(0.0, 0.020, 0.0), Vector3.UP, 9.0, tight, 0.85).travel = 5.0


## Borne moins (0) ou plus (1), sur le dessus de la batterie.
func _terminal(k: int) -> Vector3:
	var b := _battery_box()
	return Vector3(b.get_center().x + (-0.5 if k == 0 else 0.5) * b.size.x * 0.62, b.end.y + 0.004, b.get_center().z)


func _pending(i: int) -> bool:
	var n: JobNut = nuts[i]
	match step["mode"]:
		"free": return n.stuck > 0.0
		"off": return n.out < 1.0
		"on": return n.out > 0.0
	return n.torque < n.goal * 0.45 and not n.broken


func _nearest() -> int:
	var best := -1
	var best_d := 300.0
	for i in nuts.size():
		var p := seen((nuts[i] as JobNut).global_position)
		var d := spot.distance_to(p)
		if not _pending(i):
			if step["mode"] != "set" or (nuts[i] as JobNut).broken:
				continue
			d += 26.0                      # déjà serrée : on peut la reprendre, mais les autres passent d'abord
		if d < best_d:
			best_d = d
			best = i
	return best


func _work_nuts() -> void:
	if not held or tapped:
		grip = _nearest()
	_rest = 0.0 if held else _rest + get_process_delta_time()
	if grip < 0:
		_wrench.visible = false
	else:
		var n: JobNut = nuts[grip]
		hub = seen(n.global_position)
		_wrench.visible = true
		_wrench.scale = Vector3.ONE * (0.62 if n.goal < 20.0 else 1.0)
		var lean := n.basis.orthonormalized()
		_wrench.transform = Transform3D(lean.scaled_local(_wrench.scale) * Basis(Vector3.UP, 0.6 if _side < 0.0 else 2.4), n.position + n.axis * 0.004)
		if held and turned != 0.0:
			_turn_nut(n)
	var mode: String = step["mode"]
	var left := range(nuts.size()).filter(_pending).size()
	if left == 0 and (mode != "set" or _rest > 1.4 or nuts.all(func(n: JobNut) -> bool: return n.grade() >= 1.0)) and busy <= 0.0:
		_nuts_done()


func _turn_nut(n: JobNut) -> void:
	var mode: String = step["mode"]
	var by := clampf(turned, -0.6, 0.6)
	if mode in ["free", "off"] and by > 0.0:
		_wrong += by
		if _wrong > 1.4:
			_wrong = 0.0
			say("Marcel : « Dans l'autre sens ! À gauche, on dévisse. »")
		return
	if mode == "free" and n.stuck <= 0.0:
		return
	if mode == "on" and by < 0.0 and n.out >= 1.0:
		_wrong -= by
		if _wrong > 1.4:
			_wrong = 0.0
			say("Marcel : « Pour visser, c'est à droite. »")
		return
	if mode == "set" and n.out > 0.0:
		by *= 1.5                              # à la main, ça file
	hum("cliquet", -13.0 if n.torque <= 0.0 else -7.0, 1.0 if n.torque <= 0.0 else 0.8)
	if step.has("first") and _seq.is_empty() and grip != int(step["first"]) and (n.stuck < 0.5 or mode == "set" and n.out < 0.7):
		_spark(n)
	var first_touch := not _seq.has(grip) and (n.torque > 0.0 if mode == "set" else n.out < 0.9)
	match n.turn(by):
		"cede":
			Son.play("choc_leger_1", -10.0, 1.5)
			if not _seq.has(grip):
				_seq.append(grip)
		"sortie":
			Son.play("vis_tombe", -9.0, randf_range(0.92, 1.08))
			grip = -1
		"contact":
			Son.play("ui_clic", -9.0, 0.7)
			if mode == "on":
				grip = -1
		"clic":
			Son.play("declic", -3.0)
			busy = 0.05
		"casse":
			Son.play("arracher", -6.0, 1.3)
			garage.broken += 1
			say("Marcel : « Crac. Trop fort ! Celle-là, c'est pour ta pomme. »")
	if first_touch and (mode == "on" or mode == "set") and grip >= 0:
		_seq.append(grip)


## Étoile respectée : jamais deux vis voisines à la suite.
func _star() -> float:
	var n := nuts.size()
	if _seq.size() < n:
		return 1.0
	var good := 0
	var all := 0
	for i in range(1, _seq.size()):
		if n == 4 and i % 2 == 0:
			continue
		var gap := posmod(int(_seq[i]) - int(_seq[i - 1]), n)
		all += 1
		good += 1 if gap != 1 and gap != n - 1 else 0
	return float(good) / maxi(all, 1)


func _nuts_done() -> void:
	var mode: String = step["mode"]
	if mode == "set":
		var sum := 0.0
		var loose := 0
		var tight := 0
		for n: JobNut in nuts:
			sum += n.grade()
			loose += 1 if n.torque < n.goal * 0.9 else 0
			tight += 1 if n.torque > n.goal * 1.12 else 0
		var note := ""
		if tight > 0:
			note = "« Serré comme un bourrin : la prochaine fois, arrête-toi au clic. »"
		elif loose > 0:
			note = "« J'ai resserré %d vis derrière toi. »" % loose
		_mark(sum / nuts.size(), note)
		say("Marcel : « %s »" % ("Couple parfait." if sum >= nuts.size() * 0.95 else ("Mou… et une roue molle, ça se perd." if loose > tight else "Doucement, Hercule.")))
	if step.get("star", false):
		var s := _star()
		_mark(s, "« L'étoile ! Sinon la roue se pose de travers. »" if s < 0.75 else "")
		if s < 0.75:
			_scold("star", "En étoile, j'ai dit. Pas en rond.")
	if mode == "off" and step.has("first"):
		_mark(0.0 if _warned.has("spark") else 1.0, "« On débranche le moins d'abord. Tu t'en souviendras, avec tes sourcils. »" if _warned.has("spark") else "")
		for k in 2:
			(_things["cosse%d" % k] as Node3D).position += Vector3(-0.10 + 0.20 * k, 0.06, 0.05)
	Son.play("ui_clic", -8.0, 1.2, "Interface")
	_next()


## La clé touche la carrosserie : étincelle.
func _spark(n: JobNut) -> void:
	_seq.append(grip)
	Son.play("etincelle", -8.0, 1.4)
	_warned["spark"] = true
	_flash(n.global_position)
	say("Marcel : « Aïe ! Le %s d'abord, sinon ta clé fait court-circuit. »" % ("moins" if step["mode"] == "off" else "plus"))


func _flash(at: Vector3) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(0.7, 0.85, 1.0)
	l.light_energy = 6.0
	l.omni_range = 2.5
	job.add_child(l)
	l.global_position = at + Vector3(0, 0.1, 0)
	var t := l.create_tween()
	t.tween_property(l, "light_energy", 0.0, 0.35)
	t.tween_callback(l.queue_free)


# --- Pont, roue, étrier ------------------------------------------------------------------------------------------------------

func _work_lift(delta: float) -> void:
	var to := float(step["to"])
	if held:
		lift = move_toward(lift, to, delta * (0.42 if to < 1.0 else 0.62))
		hum("pompe", -14.0, 0.75 if to > lift else 0.6)
		garage.raise(lift)
		_look(step["view"])
		if is_equal_approx(lift, to):
			Son.play("choc_leger_0", -12.0, 0.8)
			_next()


## Petite animation lancée par une pression : do(t) reçoit 0 à 1.
func _work_press(delta: float) -> void:
	if _t == 0.0 and tapped:
		_t = 0.001
		Son.play("frottement", -14.0, 1.2)
	if _t > 0.0:
		_t = minf(1.0, _t + delta / 0.75)
		(step["do"] as Callable).call(smoothstep(0.0, 1.0, _t))
		if _t >= 1.0:
			_next()


func _wheel_node() -> Node3D:
	return _things["new_wheel"] if _things.has("new_wheel") else car.model._static_wheels[_wheel]


func _pull_wheel(t: float) -> void:
	var w := _wheel_node()
	if not _things.has("disc"):
		# le moyeu, le disque et l'étrier apparaissent derrière la roue
		var disc := JobProps.put(_root, "disque", _hub + Vector3(_side * (float(car.info["tire_width"]) * 0.00007 - 0.011), 0, 0))
		disc.transform.basis = Basis(Vector3.BACK, -_side * PI / 2).scaled_local(Vector3(1, 0, 1) * float(car.info["rim_radius"]) * 0.80 / 0.13 + Vector3.UP)
		_things["disc"] = disc
		var cal := car.model.make_caliper(_side)
		_root.add_child(cal)
		cal.position = _hub
		_things["caliper"] = cal
	w.position = _hub + Vector3(_side * (0.42 * t + 0.25 * maxf(0.0, t - 0.5)), -lift * smoothstep(0.35, 1.0, t), -_side * 0.9 * smoothstep(0.45, 1.0, t))
	w.rotation.z = 0.0


func _new_wheel(t: float) -> void:
	if not _things.has("new_wheel"):
		var fresh := car.model.make_wheel(_side, _wheel)
		car.model.add_child(fresh)
		_things["new_wheel"] = fresh
	(_things["new_wheel"] as Node3D).position = _hub + Vector3(_side * lerpf(0.8, 0.16, t), -lift * (1.0 - smoothstep(0.0, 0.7, t)), _side * 0.8 * (1.0 - t))


func _spin_wheel(by: float) -> void:
	_value += by
	var w := _wheel_node()
	w.position = _hub + Vector3(_side * lerpf(0.16, 0.0, _t), 0, 0)
	w.rotation = Vector3(0, PI if _side < 0.0 else 0.0, 0)
	w.rotate_object_local(Vector3.RIGHT, _value)


func _align_error() -> float:
	var pitch := TAU / _count()
	return absf(wrapf(_value, -pitch * 0.5, pitch * 0.5))


func _work_align(delta: float) -> void:
	hub = seen(car.global_transform * _hub)
	if _t > 0.0:                               # les trous sont en face : la roue glisse sur ses goujons
		_t = minf(1.0, _t + delta * 2.6)
		_spin_wheel(0.0)
		if _t >= 1.0:
			Son.play("choc_leger_0", -9.0, 0.9)
			_make_wheel_nuts(false)
			_mark(1.0)
			_next()
		return
	if held and turned != 0.0:
		_spin_wheel(-turned * _side * 0.6)
	if _align_error() < 0.055 and not held:
		_good += delta
		if _good > 0.15:
			_value = snappedf(_value, TAU / _count())
			_t = 0.01
	else:
		_good = 0.0


func _open_caliper(t: float) -> void:
	var cal: Node3D = _things["caliper"]
	cal.position = _hub + Vector3(_side * 0.04, 0.17, _side * 0.05) * t
	if not _things.has("old0"):
		for k in 2:
			_things["old%d" % k] = _pad("plaquette_usee", k, true)
	for k in 2:
		var old: Node3D = _things["old%d" % k]
		var floor_ := Vector3(_clamp().x + _side * (0.34 + 0.07 * k), -lift + 0.02, _clamp().z + _side * (0.10 - 0.16 * k))
		old.position = _pad_at(k).lerp(floor_, smoothstep(0.4, 1.0, t))      # elles tombent par terre, à plat
		old.rotation.z = PI / 2 * smoothstep(0.4, 1.0, t)


func _shut_caliper(t: float) -> void:
	var cal: Node3D = _things["caliper"]
	for k in 2:
		(_things["old%d" % k] as Node3D).visible = false
	cal.position = _hub + Vector3(_side * 0.04, 0.17, _side * 0.05) * (1.0 - t)


func _pad_at(k: int) -> Vector3:
	return _clamp() + Vector3(_side * (0.022 if k == 0 else -0.024), 0, 0)


## Une plaquette de part et d'autre du disque : k = 0 côté extérieur. right_way : garniture contre le disque.
func _pad(mesh_name: String, k: int, right_way: bool) -> Node3D:
	var holder := Node3D.new()
	_root.add_child(holder)
	holder.position = _pad_at(k)
	holder.rotation.y = 0.0 if right_way else PI
	var disc := Vector3(-_side if k == 0 else _side, 0, 0)       # de quel côté est le disque
	var m := JobProps.put(holder, mesh_name, Vector3.ZERO)
	m.basis = Basis(Vector3.UP, (-disc).cross(Vector3.UP), -disc)
	return holder


# --- Piston : pousser régulièrement ----------------------------------------------------------------------------------------------

func _work_zone(delta: float) -> void:
	hub = seen(car.global_transform * (_clamp() + Vector3(0, 0.17, 0)))
	_value = clampf(_value + (0.62 if held else -0.55) * delta, 0.0, 1.0)
	if _value > 0.42 and _value < 0.68:
		_good += delta
		hum("frottement", -20.0, 0.6)
	elif _value > 0.80:
		_bad += delta
		_scold("piston", "Pas comme une brute ! Tu vas faire déborder le liquide.")
	if _good > 2.6:
		_mark(1.0 - _bad * 0.7, "« Il y avait du liquide de frein partout. »" if _bad > 0.5 else "")
		Son.play("choc_leger_1", -12.0, 0.8)
		_next()


# --- Bon sens : plaquettes et batterie ------------------------------------------------------------------------------------------------

func _show_flip() -> void:
	if garage.orders[order] == "plaquettes":
		for k in 2:
			if _things.has("pad%d" % k):
				continue
			if k <= int(_value):
				var right_way: bool = _flags[k]
				var m := _pad("plaquette_neuve", k, right_way)
				m.position += Vector3(_side * 0.13, 0.06, -_side * 0.05)
				_things["pad%d" % k] = m
	elif not _things.has("fresh"):
		var node: MeshInstance3D = car.model.nodes["battery"]
		var fresh := Node3D.new()
		_root.add_child(fresh)
		var b := _battery_box()
		fresh.position = b.get_center() + Vector3(0, 0.26, 0)
		var copy: MeshInstance3D = node.duplicate()
		copy.visible = true
		fresh.add_child(copy)
		copy.global_transform = fresh.global_transform * Transform3D(Basis(), -b.get_center()) * car.global_transform.affine_inverse() * node.global_transform
		for k in 2:
			var post := MeshInstance3D.new()
			var tube := CylinderMesh.new()
			tube.top_radius = 0.016
			tube.bottom_radius = 0.018
			tube.height = 0.024
			post.mesh = tube
			post.layers = 2
			post.material_override = JobProps.paint(Color(0.05, 0.05, 0.05) if k == 0 else Color(0.80, 0.04, 0.03), 0.4)
			fresh.add_child(post)
			post.position = _terminal(k) - b.get_center() + Vector3(0, 0.008, 0)
		_things["fresh"] = fresh
		_flags = [garage.dice.randf() < 0.5]
		fresh.rotation.y = 0.0 if _flags[0] else PI


func _flip_button(id: String) -> void:
	if step.get("k") != "flip" or busy > 0.0:
		return
	var k := int(_value)
	if id == "turn":
		_flags[k] = not _flags[k]
		busy = 0.22
		var thing: Node3D = _things["pad%d" % k] if _things.has("pad%d" % k) else _things["fresh"]
		thing.create_tween().tween_property(thing, "rotation:y", thing.rotation.y + PI, 0.2)
		Son.play("ui_survol", -6.0, 0.8)
		return
	busy = 0.3
	Son.play("choc_leger_0", -11.0, 1.1)
	if garage.orders[order] == "plaquettes":
		var pad: Node3D = _things["pad%d" % k]
		pad.create_tween().tween_property(pad, "position", _pad_at(k), 0.22)
		_mark(1.0 if _flags[k] else 0.0, "" if _flags[k] else "« Une plaquette à l'envers ! La garniture, c'est contre le disque. Je l'ai retournée. »")
		if not _flags[k]:
			say("Marcel : « Du métal contre du métal ? Tu veux freiner avec quoi ? »")
			pad.create_tween().tween_property(pad, "rotation:y", pad.rotation.y + PI, 0.3).set_delay(0.25)
		_value += 1.0
		if _value >= 2.0:
			_next()
		else:
			_show_flip()
		return
	var fresh: Node3D = _things["fresh"]
	_mark(1.0 if _flags[0] else 0.0, "" if _flags[0] else "« Le rouge va avec le rouge. À l'envers, tu grilles tout. »")
	if not _flags[0]:
		_flash(fresh.global_position)
		Son.play("etincelle", -8.0, 1.2)
		say("Marcel : « Stop ! Plus et moins à l'envers. Je la retourne. »")
		fresh.create_tween().tween_property(fresh, "rotation:y", 0.0, 0.3)
	fresh.create_tween().tween_property(fresh, "position", _battery_box().get_center(), 0.3)
	_next()


func _work_flip() -> void:
	if busy > 0.0:
		return
	if Input.is_action_just_pressed("left") or Input.is_action_just_pressed("right"):
		_flip_button("turn")
	elif Input.is_action_just_pressed("interact"):
		_flip_button("put")


# --- Batterie ---------------------------------------------------------------------------------------------------------------------------

func _lift_battery(t: float) -> void:
	var node: MeshInstance3D = car.model.nodes["battery"]
	if not _things.has("dead"):
		var copy: MeshInstance3D = node.duplicate()
		_root.add_child(copy)
		copy.global_transform = node.global_transform
		copy.set_meta("home", copy.position)
		node.visible = false
		_things["dead"] = copy
	var dead: Node3D = _things["dead"]
	dead.position = (dead.get_meta("home") as Vector3) + Vector3(0.45 * smoothstep(0.4, 1.0, t), 0.42 * t, -0.35 * smoothstep(0.4, 1.0, t))
	if t >= 1.0:
		dead.visible = false
		_flags = [1.0, 1.0]                      # saleté des deux cosses


func _work_rub() -> void:
	var near := -1
	for k in 2:
		if float(_flags[k]) > 0.0 and seen((_things["cosse%d" % k] as Node3D).global_position).distance_to(spot) < 85.0:
			near = k
	garage.gesture("frotter" if held and near >= 0 else "penche")
	if held and near >= 0:
		var push := moved.length()
		if by_keys():
			push = maxf(push, 7.0)
		if push > 0.5:
			hum("frottement", -15.0, 1.5)
			_flags[near] = float(_flags[near]) - push * 0.0022
	if float(_flags[0]) <= 0.0 and float(_flags[1]) <= 0.0:
		_mark(1.0)
		_next()


## Le stick ou les touches poussent : le geste compte même si le repère bute au bord.
func by_keys() -> bool:
	return absf(Input.get_axis("left", "right")) + absf(Input.get_axis("move_forward", "move_back")) > 0.3


# --- Vidange ----------------------------------------------------------------------------------------------------------------------------------

func _begin_stream() -> void:
	_pan = _sump() * Vector3(1, 0, 1) + Vector3(-0.35, -lift + 0.0, -0.30)
	if not _things.has("pan"):
		_things["pan"] = JobProps.put(_root, "bac", _pan)
		var inside := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = 0.215
		disc.bottom_radius = 0.215
		disc.height = 0.004
		inside.mesh = disc
		inside.material_override = JobProps.paint(Color(0.015, 0.009, 0.004), 0.05)
		inside.layers = 2
		inside.position.y = 0.02
		(_things["pan"] as Node3D).add_child(inside)
		_things["pan_oil"] = inside
	_oil = MeshInstance3D.new()
	_oil.mesh = ImmediateMesh.new()
	_oil.material_override = JobProps.paint(Color(0.02, 0.011, 0.004), 0.08)
	_oil.layers = 2
	_root.add_child(_oil)
	_things["stream"] = _oil


## L'huile jaillit loin, puis de moins en moins : le bac doit suivre.
func _work_stream(delta: float) -> void:
	var flat := Vector3(_pan.x, _pan.y + 0.10, _pan.z)
	var at: Variant = on_plane(car.global_transform * flat, Vector3.UP)
	if at is Vector3:
		var goal: Vector3 = car.global_transform.affine_inverse() * (at as Vector3)
		var home := _sump()
		goal.x = clampf(goal.x, home.x - 0.75, home.x + 0.75)
		goal.z = clampf(goal.z, home.z - 0.75, home.z + 0.75)
		_pan.x = move_toward(_pan.x, goal.x, delta * 1.5)
		_pan.z = move_toward(_pan.z, goal.z, delta * 1.5)
	(_things["pan"] as Node3D).position = _pan
	if _t < 0.6:                                     # une seconde pour se placer avant que ça coule
		_t += delta * 0.4
		_fall = _sump() + Vector3(-0.30, 0, -0.18)
		return
	_t += delta
	var flow := clampf(1.0 - (_t - 0.6) / 9.0, 0.0, 1.0)
	var reach_ := 0.44 * pow(flow, 0.75)
	var turn := -2.6 + 0.9 * sin(_t * 0.55) + 0.25 * sin(_t * 2.1)
	_fall = _sump() + Vector3(cos(turn), 0, sin(turn)) * reach_
	var miss := Vector2(_fall.x - _pan.x, _fall.z - _pan.z).length()
	hum("pluie_toit", -20.0 + 8.0 * flow, 0.8)
	if miss < 0.215:
		_good += delta * flow
	else:
		_bad += delta * flow
		_scold("oil", "Le bac ! Le bac sous l'huile, pas mes chaussures !")
	(_things["pan_oil"] as Node3D).position.y = 0.02 + 0.055 * clampf(_good / 4.2, 0.0, 1.0)
	_draw_stream(flow)
	if flow <= 0.0:
		var part := _bad / maxf(_good + _bad, 0.01)
		_mark(1.0 - part * 1.6, "« Il y a plus d'huile par terre que dans le bac. »" if part > 0.3 else "")
		(_things["stream"] as Node3D).visible = false
		_next()


func _draw_stream(flow: float) -> void:
	var im: ImmediateMesh = _oil.mesh
	im.clear_surfaces()
	if flow <= 0.01:
		return
	var from := _sump()
	var to := Vector3(_fall.x, _pan.y + 0.03, _fall.z)
	var look := (car.global_transform.affine_inverse() * rig.cam.global_position - from).normalized()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 13:
		var t := i / 12.0
		var p := Vector3(lerpf(from.x, to.x, t), lerpf(from.y, to.y, t * t), lerpf(from.z, to.z, t))
		var w := (0.010 + 0.004 * sin(_t * 20.0 + i)) * (0.35 + 0.65 * flow)
		var across := look.cross(Vector3.UP).normalized() * w
		im.surface_set_normal(look)
		im.surface_add_vertex(p - across)
		im.surface_set_normal(look)
		im.surface_add_vertex(p + across)
	im.surface_end()


func _begin_pour() -> void:
	if _things.has("can"):
		return
	var half := float(car.info["half_length"])
	var at := Vector3(0.06, 0.92, -half + 0.70)
	_things["funnel"] = JobProps.put(_root, "entonnoir", at)
	_things["can"] = JobProps.put(_root, "bidon_huile", at + Vector3(0.24, 0.26, 0.0))


func _work_pour(delta: float) -> void:
	var can: Node3D = _things["can"]
	can.rotation.z = lerpf(can.rotation.z, 1.75 if held else 0.55, minf(1.0, delta * 7.0))
	if held:
		_value = minf(1.05, _value + delta * 0.145)
		_rest = 0.0
		hum("pluie_toit", -14.0, 1.5)
	else:
		_rest += delta
	_good = lerpf(_good, _value, minf(1.0, delta * 1.3))         # la jauge met un moment à monter


func second() -> void:
	if step.get("k") != "pour" or _value < 0.2:
		return
	var off := maxf(0.62 - _value, _value - 0.80)
	_mark(1.0 if off <= 0.0 else (0.7 if off < 0.08 else (0.35 if off < 0.2 else 0.1)),
		"" if off <= 0.0 else ("« Trop d'huile, ça fume. J'en ai retiré. »" if _value > 0.8 else "« Il manquait de l'huile. Entre le mini et le maxi, c'est pas compliqué. »"))
	say("Marcel : « %s »" % ("Pile entre mini et maxi." if off <= 0.0 else ("Trop ! Ça va fumer." if _value > 0.8 else "Un peu court, ton niveau.")))
	_next()


# --- À chaque image -----------------------------------------------------------------------------------------------------------------------------------

func work(delta: float) -> void:
	if step.is_empty() or index >= plan.size():
		return
	var press := Controls.label("interact")
	var ways := "Maintiens %s sur une vis et tourne en rond, ou %s / %s." % [press, Controls.label("left"), Controls.label("right")]
	match step["k"]:
		"nuts":
			hint(step["hint"] + (".\n" + ways if job.help > 0 else "."))
			_work_nuts()
		"lift":
			hint("Maintiens %s pour %s la voiture." % [press, "lever" if float(step["to"]) > lift else "redescendre"])
			_work_lift(delta)
		"press":
			hint(str(step["hint"]) % press)
			_work_press(delta)
		"align":
			hint("Fais tourner la roue jusqu'à ce que ses trous tombent en face des filetages.\nMaintiens %s et tourne, puis relâche." % press)
			_work_align(delta)
		"zone":
			hint("Maintiens %s pour pousser le piston, relâche pour souffler.\nReste dans le vert." % press)
			_work_zone(delta)
		"flip":
			hint("La garniture noire doit toucher le disque." if garage.orders[order] == "plaquettes" else "Le plus rouge en face du câble rouge.")
			_work_flip()
		"stream":
			hint("Déplace le bac : l'huile doit tomber dedans." + ("" if by_mouse() else "  (%s)" % Controls.label("right")))
			_work_stream(delta)
		"pour":
			hint("Maintiens %s pour verser. La jauge monte avec un peu de retard : arrête-toi entre mini et maxi." % press)
			_work_pour(delta)
		"rub":
			hint("Maintiens %s et frotte les cosses de gauche à droite, jusqu'à ce qu'elles brillent." % press)
			_work_rub()


func by_mouse() -> bool:
	return Input.get_connected_joypads().is_empty()


func draw_on(on: Control) -> void:
	if step.is_empty() or index >= plan.size() or (step["k"] in ["align", "zone"] and hub == Vector2.INF):
		return
	match step["k"]:
		"nuts": _draw_nuts(on)
		"align": _draw_align(on)
		"zone":
			dial(on, hub, 74.0, _value, Vector2(0.42, 0.68), Color(1.0, 0.45, 0.3) if _value > 0.80 else UIKit.ORANGE)
			words(on, hub + Vector2(0, 74), "%d %%" % int(clampf(_good / 2.6, 0.0, 1.0) * 100.0))
		"stream":
			var p := seen(car.global_transform * Vector3(_fall.x, _pan.y + 0.06, _fall.z))
			on.draw_arc(p, 13.0, 0, TAU, 24, Color(1.0, 0.75, 0.2, 0.9), 3.0, true)
			if job.help > 0 and _t < 0.6:
				words(on, p + Vector2(0, -24), "ça va tomber ici")
		"pour":
			var box := Rect2(PANEL + (size.x - PANEL) * 0.5 - 190.0, size.y * 0.60, 380.0, 26.0)
			bar(on, box, _good, Vector2(0.62, 0.80))
			words(on, box.position + Vector2(box.size.x * 0.62, -12), "mini", 15)
			words(on, box.position + Vector2(box.size.x * 0.80, -12), "maxi", 15)
		"rub":
			for k in 2:
				if float(_flags[k]) > 0.0:
					var p := seen((_things["cosse%d" % k] as Node3D).global_position)
					on.draw_arc(p, 40.0, 0, TAU, 36, Color(0, 0, 0, 0.5), 8.0, true)
					on.draw_arc(p, 40.0, -PI / 2, -PI / 2 + TAU * (1.0 - float(_flags[k])), 36, UIKit.ORANGE, 5.0, true)
			_pointer(on)


func _pointer(on: Control) -> void:
	on.draw_circle(spot, 7.0, Color(0, 0, 0, 0.55))
	on.draw_circle(spot, 4.5, Color(1, 1, 1, 0.95))


func _draw_nuts(on: Control) -> void:
	var mode: String = step["mode"]
	for i in nuts.size():
		var n: JobNut = nuts[i]
		var p := seen(n.global_position)
		if p == Vector2.INF or (mode == "off" and n.out >= 1.0):
			continue
		var todo := _pending(i)
		var tint := Color(1, 1, 1, 0.85) if todo else Color(0.45, 0.9, 0.5, 0.9)
		if mode == "set" and not todo and job.help > 0:
			var g := n.grade()
			tint = Color(0.45, 0.9, 0.5) if g >= 1.0 else (Color(1.0, 0.8, 0.3) if g >= 0.7 else Color(1.0, 0.4, 0.3))
		on.draw_arc(p, 19.0, 0, TAU, 28, Color(0, 0, 0, 0.55), 6.0, true)
		on.draw_arc(p, 19.0, 0, TAU, 28, tint, 2.5, true)
		if job.help == 2 and step.get("star", false) and todo:
			words(on, p + Vector2(0, -26), str(_star_rank(i)), 18, UIKit.ORANGE)
		if step.has("first"):
			words(on, p + Vector2(0, -26), "−" if i == 0 else "+", 26, Color.WHITE if i == 0 else Color(1.0, 0.42, 0.35))
	if grip < 0:
		_pointer(on)
		return
	var n: JobNut = nuts[grip]
	if mode == "set" and n.out <= 0.0:
		var full := n.goal * JobNut.BREAK
		dial(on, hub, 78.0, n.torque / full, Vector2(0.9, 1.12) / JobNut.BREAK if job.help > 0 else Vector2.ZERO,
			Color(1.0, 0.35, 0.25) if n.torque > n.goal * 1.12 else UIKit.ORANGE)
		words(on, hub + Vector2(0, 84), "%d N·m" % int(n.torque), 20)
	else:
		var part := (1.0 - n.stuck / 0.9) if mode == "free" or n.stuck > 0.0 else (n.out if mode == "off" else 1.0 - n.out)
		on.draw_arc(hub, 34.0, 0, TAU, 40, Color(0, 0, 0, 0.5), 9.0, true)
		on.draw_arc(hub, 34.0, -PI / 2, -PI / 2 + TAU * clampf(part, 0.0, 1.0), 40, UIKit.ORANGE, 6.0, true)
		_draw_way(on, mode in ["free", "off"])
	if not held:
		_pointer(on)


## Flèche ronde : le sens dans lequel tourner.
func _draw_way(on: Control, left: bool) -> void:
	var phase := fmod(Time.get_ticks_msec() * 0.0016, 1.0) * TAU * (-1.0 if left else 1.0)
	var r := 58.0
	var a := phase
	var b := phase + 1.5 * (-1.0 if left else 1.0)
	on.draw_arc(hub, r, a, b, 24, Color(1, 1, 1, 0.75), 4.0, true)
	var tip := hub + Vector2.from_angle(b) * r
	var along := Vector2.from_angle(b + PI / 2 * (-1.0 if left else 1.0))
	var out := Vector2.from_angle(b)
	on.draw_colored_polygon(PackedVector2Array([tip + along * 14.0, tip + out * 9.0, tip - out * 9.0]), Color(1, 1, 1, 0.9))


## Ordre conseillé en étoile : 1, 3, 5, 2, 4 pour cinq vis ; en croix pour quatre.
func _star_rank(i: int) -> int:
	return ([0, 2, 1, 3] if nuts.size() == 4 else [0, 2, 4, 1, 3]).find(i) + 1


func _draw_align(on: Control) -> void:
	if _t > 0.0:
		return
	var c := _hub + Vector3(_side * (float(car.info["tire_width"]) * 0.0005 + 0.17), 0, 0)
	var ok := _align_error() < 0.055
	for k in _count():
		var a := TAU * k / _count() + PI * 0.5
		on.draw_circle(seen(car.global_transform * (c + Vector3(0, sin(a), cos(a)) * 0.054)), 6.5, Color(1, 1, 1, 0.95))
		var b := a + _value * -1.0
		on.draw_arc(seen(car.global_transform * (c + Vector3(0, sin(b), cos(b)) * 0.054)), 12.0, 0, TAU, 24, Color(0.45, 0.9, 0.5) if ok else UIKit.ORANGE, 4.0, true)
	_draw_way(on, _value * _side > 0.0)
