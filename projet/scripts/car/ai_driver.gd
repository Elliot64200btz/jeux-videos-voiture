class_name AIDriver
extends Node
## Pilote adverse : trajectoire extérieur-corde-extérieur, freinage anticipé, dépassements, arrêts,
## et, dans l'arène, chasse aux autres voitures.

var car: GameCar
var path := PackedVector3Array()
var closed := true
var index := 0
var progress := 0
var a_lat := 6.0
var a_brake := 5.0
var max_speed := 60.0
var lane := 0.0                          # petite préférence de file, pour ne pas se suivre au centimètre
var width := 8.0
var active := false
var mode := "piste"                      # piste, arene
var others: Array = []                   # voitures à éviter (ou à percuter)
var hold := 0.0                          # secondes d'arrêt imposées (panne)
var pit_index := -1                      # arrêt au stand : où, combien de temps
var pit_time := 0.0
var pit_side := 0.0
var pace := 1.0
var arena := Vector3.ZERO

var _line := PackedFloat32Array()        # écart de la trajectoire idéale (droite positive)
var _radii := PackedFloat32Array()
var _spacing := 3.0
var _stuck := 0.0
var _still := 0.0
var _noise := 0.0
var _phase := 0.0
var _shift := 0.0
var _dodge := 0.0
var _look := 0.0
var _slow := INF
var _prey: Node3D
var _hunt := 0.0
var _move := "charge"
var _spot := Vector3.ZERO


func setup(game_car: GameCar, points: PackedVector3Array, start: int, loop := true, road := 8.0) -> void:
	car = game_car
	path = points
	closed = loop
	width = road
	index = start
	progress = 0
	_phase = randf() * TAU
	_spacing = path[10].distance_to(path[11])
	var n := path.size()
	var bend := PackedFloat32Array()
	bend.resize(n)
	for j in n:
		var a := path[_at(j - 3)]
		var b := path[j]
		var c := path[_at(j + 3)]
		var turn := (b - a).cross(c - b).y
		var area := absf(turn) * 0.5
		bend[j] = 0.0 if area < 0.05 else signf(turn) * 4.0 * area / (a.distance_to(b) * b.distance_to(c) * c.distance_to(a))
	# à la corde dans le virage, large avant et après
	_line.resize(n)
	var room := maxf(0.0, width * 0.5 - 1.7)
	for j in n:
		var sum := 0.0
		for k in range(-5, 6):
			sum += bend[_at(j + k)]
		_line[j] = -clampf(sum / 11.0 * 55.0, -1.0, 1.0) * room
	var real := PackedVector3Array()
	for j in n:
		real.append(path[j] + _right(j) * _line[j])
	_radii.resize(n)
	for j in n:
		var a := real[_at(j - 3)]
		var b := real[j]
		var c := real[_at(j + 3)]
		var area := absf((b - a).cross(c - a).y) * 0.5
		_radii[j] = 2000.0 if area < 0.05 else minf(2000.0, a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (4.0 * area))


func _at(j: int) -> int:
	var n := path.size()
	return posmod(j, n) if closed else clampi(j, 0, n - 1)


func _right(j: int) -> Vector3:
	var d := path[_at(j + 1)] - path[_at(j - 1)]
	return d.cross(Vector3.UP).normalized()


func point(j: int, offset: float) -> Vector3:
	return path[_at(j)] + _right(_at(j)) * offset


func _track() -> void:
	var pos := car.global_position
	var best := index
	var best_d := pos.distance_squared_to(path[index])
	for k in range(1, 14):
		var j := _at(index + k)
		var d := pos.distance_squared_to(path[j])
		if d < best_d:
			best_d = d
			best = j
	progress += posmod(best - index, path.size())
	index = best


## Regarde autour : quelqu'un devant, quelqu'un à côté ?
func _watch(forward_speed: float) -> void:
	_dodge = 0.0
	_slow = INF
	var inv := car.global_transform.affine_inverse()
	var right := _right(index)
	var mine := (car.global_position - path[index]).dot(right)
	var limit := width * 0.5 - 1.1
	for o in others:
		if not is_instance_valid(o) or o == car or not o.visible:
			continue
		var local: Vector3 = inv * o.global_position
		if absf(local.y) > 3.0:
			continue
		var theirs: float = (o.global_position - path[index]).dot(right)
		var their_speed: float = -(car.global_basis.inverse() * o.linear_velocity).z
		if local.z < -3.0 and local.z > -(9.0 + maxf(0.0, forward_speed - their_speed) * 1.8) and absf(local.x) < 2.1:
			var pass_right := limit - theirs > theirs + limit
			var goal := theirs + (2.4 if pass_right else -2.4)
			if absf(goal) <= limit + 0.5:
				_dodge = clampf(goal, -limit, limit) - (_line[index] + lane)
			else:
				_slow = minf(_slow, their_speed + 0.5)
			if local.z > -7.0 and absf(local.x) < 1.7:
				_slow = minf(_slow, their_speed + 1.0)
		elif absf(local.z) <= 4.4 and absf(local.x) < 2.7:
			_dodge = clampf(mine - signf(local.x) * 1.2, -limit, limit) - (_line[index] + lane)


func _physics_process(delta: float) -> void:
	if car == null:
		return
	if mode == "arene":
		if active:
			_fight(delta)
		else:
			car.park()
		return
	if path.is_empty():
		return
	if not active:
		car.park()
		return
	_track()
	var forward_speed := -car.local_velocity.z
	_look -= delta
	if _look <= 0.0:
		_look = 0.08
		_watch(forward_speed)
	_noise += delta
	_shift = move_toward(_shift, _dodge, delta * 3.2)
	var wander := sin(_noise * 0.7 + _phase) * 0.22 + sin(_noise * 0.23 + _phase * 2.0) * 0.18
	var ahead := int((4.5 + absf(forward_speed) * 0.42) / _spacing) + 1
	var j := _at(index + ahead)
	var side := _line[j] + lane + wander + _shift
	if pit_index >= 0:
		var gap := absi(j - pit_index) if not closed else mini(posmod(j - pit_index, path.size()), posmod(pit_index - j, path.size()))
		if gap < 13:
			side = lerpf(pit_side, side, smoothstep(5.0, 13.0, float(gap)))
	if hold > 0.0:
		side = lerpf(side, width * 0.5 + 0.6, clampf(1.0 - forward_speed / 18.0, 0.0, 1.0))
	else:
		side = clampf(side, -width * 0.5 + 0.9, width * 0.5 - 0.9) if pit_index < 0 else side
	var target := point(j, side)
	var local := car.global_transform.affine_inverse() * target
	var angle := atan2(-local.x, -local.z)
	var steer := clampf(angle / car.max_steering_angle * 1.6, -1.0, 1.0)

	var allowed := max_speed
	var dist := 0.0
	for k in 42:
		var v := sqrt(a_lat * pace * _radii[_at(index + k)])
		allowed = minf(allowed, sqrt(v * v + 2.0 * a_brake * dist))
		dist += _spacing
	allowed = minf(allowed, _slow)
	if hold > 0.0:
		hold -= delta * (1.0 if forward_speed < 1.0 else 0.0)
		allowed = maxf(0.0, forward_speed - 6.0 * 0.5)
		if forward_speed < 2.0:
			allowed = 0.0
	if pit_index >= 0:
		var to_pit := posmod(pit_index - index, path.size())
		if to_pit < 60 and pit_time > 0.0:
			allowed = minf(allowed, sqrt(2.0 * 3.2 * maxf(0.0, to_pit * _spacing - 1.0)))
			if to_pit <= 1 or (to_pit < 4 and forward_speed < 0.8):
				allowed = 0.0
				if forward_speed < 0.8:
					pit_time -= delta
					if pit_time <= 0.0:
						pit_index = -1
	_pedals(allowed, forward_speed, steer)
	car.blink_state(2 if hold > 0.0 else 0)

	# Bloqué contre un obstacle : on se replace sur la route
	if absf(forward_speed) < 1.0 and allowed > 3.0:
		_stuck += delta
	else:
		_stuck = 0.0
	if _stuck > 3.5 or car.global_basis.y.y < 0.3:
		_stuck = 0.0
		var here := point(index, _line[index])
		car.teleport(Transform3D(Basis.looking_at(path[_at(index + 2)] - path[index], Vector3.UP), here + Vector3.UP * 0.2))


func _pedals(allowed: float, forward_speed: float, steer: float) -> void:
	car.steering_input = steer
	car.handbrake_input = 0.0
	car.clutch_input = 0.0
	if car.current_gear == -1:
		car.throttle_input = 0.0
		car.brake_input = 1.0
	elif allowed < 0.5 and forward_speed < 0.8:
		car.park()
		car.brake_input = 0.4
	elif forward_speed < allowed - 0.4:
		car.throttle_input = clampf((allowed - forward_speed) / 4.0, 0.25, 1.0)
		car.brake_input = 0.0
	elif forward_speed > allowed + 1.0:
		car.throttle_input = 0.0
		car.brake_input = clampf((forward_speed - allowed) / 6.0, 0.1, 0.7 if forward_speed < 3.0 else 1.0)
	else:
		car.throttle_input = 0.22
		car.brake_input = 0.0


## Arène : prend de l'élan, charge la voiture choisie, recule après le choc et recommence.
func _fight(delta: float) -> void:
	var me := car.global_position
	var forward_speed := -car.local_velocity.z
	_hunt -= delta
	if _prey == null or not is_instance_valid(_prey) or not _prey.get_meta("en_vie", true) or _hunt < -14.0:
		_pick_prey()
	if _prey == null:
		car.park()
		return
	var to_prey := _prey.global_position - me
	to_prey.y = 0.0
	var gap := to_prey.length()
	var from_center := me - arena
	from_center.y = 0.0
	match _move:
		"recul":
			# au mur derrière aussi : on repart en avant
			var pushing := car.current_gear == -1 and car.throttle_input > 0.5
			_still = _still + delta if absf(forward_speed) < 0.5 and pushing else 0.0
			if not pushing:
				_hunt += delta                   # le temps de passer la marche arrière ne compte pas
			if _hunt <= 0.0 or _still > 0.9:
				_still = 0.0
				if from_center.length() > 27.0:
					_start_move("retour", 5.0)
				else:
					_start_move("charge" if gap > 9.0 else "elan", 3.0)
		"retour":
			if _hunt <= 0.0 or from_center.length() < 17.0:
				_start_move("charge", 6.0)
		"elan":
			# s'éloigner pour pouvoir frapper fort
			if _hunt <= 0.0 or gap > 19.0 or me.distance_to(_spot) < 5.0:
				_start_move("charge", 6.0)
		_:
			if _hunt <= 0.0:
				_start_move("elan" if gap < 10.0 else "charge", 3.5)
	# coincé : en prise, plein gaz, et pourtant à l'arrêt
	_stuck = _stuck + delta if absf(forward_speed) < 1.0 and _move != "recul" and car.current_gear > 0 and car.throttle_input > 0.5 else 0.0
	if _stuck > 0.7:
		_stuck = 0.0
		_start_move("recul", randf_range(1.5, 2.4))
	var goal: Vector3 = arena if _move == "retour" else _spot if _move == "elan" else _prey.global_position + _prey.linear_velocity * clampf(gap / maxf(forward_speed, 7.0), 0.0, 1.2) * 0.8
	var local := car.global_transform.affine_inverse() * goal
	var angle := atan2(-local.x, -local.z)
	car.handbrake_input = 0.0
	car.clutch_input = 0.0
	var backwards := car.current_gear == -1
	if _move == "recul":
		car.steering_input = -clampf(angle * 1.2, -1.0, 1.0)
		car.throttle_input = 1.0 if backwards else 0.0
		car.brake_input = 0.0 if backwards else 1.0
	elif backwards:
		car.throttle_input = 0.0
		car.brake_input = 1.0
	else:
		car.steering_input = clampf(angle / car.max_steering_angle * 1.4, -1.0, 1.0)
		var top := lerpf(17.0, 7.0, clampf(absf(angle) - 0.35, 0.0, 1.0)) * pace
		car.throttle_input = 1.0 if forward_speed < top else 0.0
		car.brake_input = 0.6 if forward_speed > top + 3.0 else 0.0


func _pick_prey() -> void:
	_prey = null
	var best := INF
	for o in others:
		if o == car or not is_instance_valid(o) or not o.get_meta("en_vie", true):
			continue
		var d: float = o.global_position.distance_to(car.global_position) * randf_range(0.5, 1.5)
		if d < best:
			best = d
			_prey = o
	_start_move("charge", 6.0)


func _start_move(kind: String, seconds: float) -> void:
	_still = 0.0
	_move = kind
	_hunt = seconds
	if kind == "elan" and _prey != null:
		var away := car.global_position - _prey.global_position
		away.y = 0.0
		away = away.normalized().rotated(Vector3.UP, randf_range(-0.7, 0.7))
		_spot = car.global_position + away * 20.0
		var out := _spot - arena
		out.y = 0.0
		_spot = arena + out.limit_length(27.0)
