class_name Driving
extends RefCounted
## Quelqu'un au volant. Cherche d'abord comment il s'assoit dans cette voiture selon sa taille et sa corpulence
## (avancé, redressé ou tassé : les pieds au plancher, la tête sous le toit, les mains au volant), puis suit la
## conduite : pédales, volant, levier de vitesses, virages et freinages.

const RIM_TILT := 0.42                      # doigts refermés vers l'intérieur de la jante
const HAND_UP := 1.00                       # course des mains sur la jante, vers le haut et vers le bas (radians)
const HAND_DOWN := 0.42
const BREATH := 1.5

static var _fits := {}

var who: Humanoid
var cockpit: Cockpit
var car: GameCar
var rig: Posture
var fit := {}
var steer := 0.0                            # volant (radians, positif vers la gauche)
var gas := 0.0
var stop := 0.0
var clutch := 0.0
var shift := 0.0                            # main droite : 0 sur le volant, 1 sur le levier
var lean := Vector3.ZERO                    # dos poussé par la conduite

var _k := 1.0                               # échelle du personnage assis
var _right := 0.0                           # pied droit : 0 accélérateur, 1 frein
var _feet := {}                             # pose de chaque pied sur chaque pédale
var _before := Vector3.ZERO
var _time := 0.0
var _hold := 0.0
var _gear := 1
var _back := 0.0
var _check := 0.0


func _init(person: Humanoid, model: CarModel, driven: GameCar = null) -> void:
	who = person
	car = driven
	cockpit = Cockpit.of(model)
	rig = who.posture()
	var fat := snappedf(who.fatness, 0.25)
	var key := "%s|%s|%.2f|%.2f" % [model.car_id, who.gender(), who.tall, fat]
	if not _fits.has(key):
		_fits[key] = settle(cockpit, rig.body(), snappedf(who.tall, 0.01), fat)
	fit = _fits[key]
	_k = fit["size"]
	for entry: Array in [["gas", cockpit.throttle, -0.06], ["brake", cockpit.brake, 0.36], ["clutch", cockpit.clutch, 0.04]]:
		_feet[entry[0]] = _within(Posture.LEFT if entry[0] == "clutch" else Posture.RIGHT, _on_pad(entry[1], entry[2]))
	_feet["rest"] = _within(Posture.LEFT, _at_rest())
	if not fit.has("open"):
		var plump := maxf(0.0, fat)
		fit["open"] = {"gas": _spread(Posture.RIGHT, _feet["gas"], plump), "brake": _spread(Posture.RIGHT, _feet["brake"], plump),
			"clutch": _spread(Posture.LEFT, _feet["clutch"], plump), "rest": _spread(Posture.LEFT, _feet["rest"], plump)}
	_time = randf() * 10.0


# --- Comment s'asseoir ? -------------------------------------------------------------------------------

## Cherche la meilleure assise : [taille, avancée, dossier, dos rond, tête penchée, enfoncement], par petites retouches.
static func settle(c: Cockpit, b: Dictionary, tall: float, fat: float) -> Dictionary:
	var best := [tall, 0.05, 0.20, 0.05, 0.0, 0.040]
	var low := [tall * 0.86, 0.0, -0.12, 0.0, -0.05, 0.034]
	var high := [tall, 0.26, 0.60, 0.60, 0.35, 0.078]
	var step := [0.04, 0.05, 0.12, 0.12, 0.10, 0.015]
	var backs := []
	for y: float in [0.45, 0.6, 0.75, 0.9]:
		backs.append(c.back_z(y))
	var seats := []
	for i in 6:
		seats.append(c.seat_y(c.seat_z + 0.10 - i * 0.07))
	var roofs := []
	for i in 6:
		roofs.append(c.roof_y(c.seat_z + 0.20 - i * 0.07))
	var place := {"seats": seats, "backs": backs, "roofs": roofs}
	var worth := _worth(c, b, place, best, tall, fat)
	for turn in 6:
		for i in best.size():
			for way: float in [-1.0, 1.0]:
				while true:
					var tried := best.duplicate()
					tried[i] = clampf(float(best[i]) + way * float(step[i]), low[i], high[i])
					if is_equal_approx(tried[i], best[i]):
						break
					var w := _worth(c, b, place, tried, tall, fat)
					if w >= worth - 0.00001:
						break
					worth = w
					best = tried
		for i in step.size():
			step[i] = float(step[i]) * 0.5
	var out := _seat(c, b, place, best, fat)
	out["size"] = best[0]
	out["recline"] = best[2]
	out["curl"] = best[3]
	out["nod"] = best[4]
	out["worth"] = worth
	return out


## Valeur lue entre des mesures régulières.
static func _read(list: Array, at: float) -> float:
	var i := clampi(int(floorf(at)), 0, list.size() - 2)
	return lerpf(list[i], list[i + 1], clampf(at - i, 0.0, 1.0))


## Place des articulations pour des réglages donnés (hauteur, profondeur), dans le repère de la voiture.
static func _seat(c: Cockpit, b: Dictionary, place: Dictionary, s: Array, fat: float) -> Dictionary:
	var k: float = s[0]
	var plump := maxf(0.0, fat)
	var back := _read(place["backs"], 1.1)
	var z := back - k * (0.100 + 0.030 * plump) + 0.018 - float(s[1])
	var y := _read(place["seats"], (c.seat_z + 0.10 - z) / 0.07) - float(s[5]) + k * (0.098 + 0.012 * plump)
	var rest: Dictionary = b["rest"]
	var at := func(bone: String) -> Vector2:
		var o: Vector3 = (rest[bone] as Transform3D).origin
		return Vector2(o.z, o.y)
	var a := -float(s[2])
	var bow := float(s[3]) / 3.0
	var hips := Vector2(z, y)
	var p := hips
	var turn := func(from: String, to: String, angle: float) -> Vector2:
		var d: Vector2 = (at.call(to) - at.call(from)) * k
		return Vector2(-(d.x * cos(angle) + d.y * sin(angle)), d.y * cos(angle) - d.x * sin(angle))
	p += turn.call("Hips", "LowerBack", a)
	p += turn.call("LowerBack", "Spine", a + bow)
	p += turn.call("Spine", "Spine1", a + bow * 2.0)
	var chest := a + bow * 3.0
	var shoulder: Vector2 = p + turn.call("Spine1", "LeftArm", chest)
	var shoulder_blade: Vector2 = p + Vector2(k * 0.10, 0.0)
	var nod: float = s[4]
	p += turn.call("Spine1", "Neck", chest)
	p += turn.call("Neck", "Neck1", lerpf(chest, nod, 0.33))
	p += turn.call("Neck1", "Head", lerpf(chest, nod, 0.67))
	var crown := p + Vector2(-0.20 * k * sin(nod), 0.205 * k * cos(nod))
	return {"hips": hips, "shoulder": shoulder, "blade": shoulder_blade, "head": p, "crown": crown}


static func _worth(c: Cockpit, b: Dictionary, place: Dictionary, s: Array, tall: float, fat: float) -> float:
	var k: float = s[0]
	var j := _seat(c, b, place, s, fat)
	var hips: Vector2 = j["hips"]
	var crown: Vector2 = j["crown"]
	var cost := 0.0
	# tête sous le toit
	cost += maxf(0.0, crown.y + 0.012 - _read(place["roofs"], (c.seat_z + 0.20 - crown.x) / 0.07)) * 45.0
	# bras : poignets un peu en arrière de la jante
	var shoulder: Vector2 = j["shoulder"]
	var wrist := Vector2(c.wheel.origin.z + 0.088 * k, c.wheel.origin.y + 0.050 * k)
	var arm := (float(b["upper"]) + float(b["fore"])) * k
	cost += maxf(0.0, shoulder.distance_to(wrist) - arm * 0.92 - 0.045 * k) * 30.0
	cost += maxf(0.0, arm * 0.62 - shoulder.distance_to(wrist)) * 12.0
	# jambes : débrayer à fond sans se tendre
	var ankle := Vector2(c.clutch.z + 0.14 * k, c.floor_y + (0.085 + float(b["ankle"])) * k)
	var leg := (float(b["thigh"]) + float(b["shin"])) * k
	cost += maxf(0.0, hips.distance_to(ankle) - leg * 0.955) * 45.0
	# haut du dos contre le dossier, sans le traverser
	var blade: Vector2 = j["blade"]
	cost += maxf(0.0, blade.x - 0.02 - _read(place["backs"], (blade.y - 0.45) / 0.15)) * 30.0
	# genoux sous le tableau de bord
	var knee := hips.x - float(b["thigh"]) * k * 0.96 - 0.055 * k
	cost += maxf(0.0, c.dash_z + 0.01 - knee) * 12.0
	# jambe droite au frein : sous la jante, même genou écarté
	var heel := Vector2(c.brake.z + 0.17 * k, c.floor_y + (0.09 + float(b["ankle"])) * k)
	var reach := maxf(0.05, hips.distance_to(heel))
	var thigh := float(b["thigh"]) * k
	var shin := float(b["shin"]) * k
	var along := clampf((reach * reach + thigh * thigh - shin * shin) / (2.0 * reach), -thigh, thigh)
	var toward := (heel - hips) / reach
	var above := Vector2(-toward.y, toward.x) * (1.0 if toward.x > 0.0 else -1.0)
	var bend := hips + toward * along + above * sqrt(maxf(0.0, thigh * thigh - along * along)) * 0.84
	var rim_low := c.wheel * (Vector3(0.68, -0.73, 0) * c.rim)
	var rim2 := Vector2(rim_low.z, rim_low.y)
	var gap := minf(rim2.distance_to(Geometry2D.get_closest_point_to_segment(rim2, hips, bend)), rim2.distance_to(Geometry2D.get_closest_point_to_segment(rim2, bend, heel)))
	var over := lerpf(hips.y, bend.y, (rim2.x - hips.x) / (bend.x - hips.x)) if rim2.x > bend.x else lerpf(bend.y, heel.y, (rim2.x - bend.x) / minf(-0.01, heel.x - bend.x))
	if rim2.y < over:
		gap = -gap                               # la jambe passerait dans le volant ou au-dessus
	cost += maxf(0.0, (0.080 + 0.016 * maxf(0.0, fat)) * k + 0.018 - gap) * 28.0
	# à l'aise si possible
	var ahead: float = s[1]
	cost += (tall - k) / tall * 6.0 + ahead * 1.5 + ahead * ahead * 14.0 + absf(float(s[2]) - 0.24) * 0.5 + absf(float(s[3]) - 0.10) * 0.4 + absf(float(s[4])) * 0.6 + (float(s[5]) - 0.034) * 4.0
	return cost


# --- Pieds ---------------------------------------------------------------------------------------------

## Pied sur une pédale : talon au plancher, plante sur la face de la pédale. Reculé tant qu'il touche quelque chose.
func _on_pad(pad: Vector3, yaw: float) -> Transform3D:
	var ball: float = rig.body()["ball"]
	var sole := (rig.heel + ball) * _k
	var pitch := asin(clampf((pad.y - cockpit.floor_y) / sole, 0.34, 0.68))
	return _clear(pad.x, pitch, pad.z + sole * cos(pitch) * cos(yaw), yaw)


## Pied gauche au repos : à plat sur le tablier s'il est à portée, sinon à plat sur le plancher.
func _at_rest() -> Transform3D:
	var ball: float = rig.body()["ball"]
	var sole := (rig.heel + ball) * _k
	var hips: Vector2 = fit["hips"]
	var pitch := 0.60
	var heel := cockpit.board_z(cockpit.rest_x, cockpit.floor_y + sole * sin(pitch)) + sole * cos(pitch)
	var body := rig.body()
	var leg: float = (float(body["thigh"]) + float(body["shin"])) * _k * 0.93
	var drop := hips.y - cockpit.floor_y - (float(body["ankle"]) + 0.05) * _k
	var nearest := hips.x - sqrt(maxf(0.04, leg * leg - drop * drop)) + rig.heel * _k
	if heel < nearest:
		pitch = clampf(0.60 - (nearest - heel) * 4.0, 0.10, 0.60)
		heel = nearest
	return _clear(cockpit.rest_x, pitch, heel, 0.06)


## Pose le talon et recule le pied jusqu'à ce que la semelle et le bout de la chaussure soient libres.
func _clear(at_x: float, pitch: float, heel: float, yaw: float) -> Transform3D:
	var ball: float = rig.body()["ball"]
	var tilt := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var heel_x := at_x + sin(yaw) * (rig.heel + ball) * _k * cos(pitch)
	var back := 0.0
	for i in 7:
		var along := lerpf(0.02, rig.heel + ball + 0.070, i / 6.0) * _k
		for side: float in [-0.058, -0.046, -0.034, -0.022, -0.011, 0.0, 0.011, 0.022, 0.034, 0.046]:      # le bras d'une pédale ne fait qu'un centimètre
			var p := Vector3(heel_x, cockpit.floor_y, heel) + tilt * Vector3(side * _k, 0.004, -along)
			p.y = maxf(p.y, cockpit.floor_y + 0.032)       # à plat, c'est le flanc de la chaussure qui touche
			var h := cockpit.hit(p + Vector3(0, 0, 0.30), p + Vector3(0, 0, -0.25))
			if h != Vector3.INF:
				back = maxf(back, h.z + 0.020 - p.z)
	return _settled(Posture.RIGHT if at_x > cockpit.clutch.x + 0.02 else Posture.LEFT, Transform3D(tilt, Vector3(heel_x, cockpit.floor_y + 0.002, heel + back) + tilt * Vector3(0, 0, -rig.heel * _k)))


## Monte ou descend le pied jusqu'à ce que sa chaussure touche juste le plancher.
func _settled(side: int, foot: Transform3D) -> Transform3D:
	var b := rig.body()
	var up := Vector3(0, float(b["ankle"]) + rig.sole, 0)
	var limb := _limb(side, foot, 0.3)
	var shin: Vector3 = (limb[1] as Vector3) - (limb[2] as Vector3)
	var straight: Vector3 = (b["rest"]["LeftLeg"] as Transform3D).origin - (b["rest"]["LeftFoot"] as Transform3D).origin
	var lean := Basis(Vector3.RIGHT, atan2(shin.z, shin.y) - atan2(-straight.z, straight.y))
	var low := INF
	for q in rig.outline:
		var p := Vector3(0, q.y, -q.x)
		low = minf(low, lerpf((foot.basis * p).y, (lean * p).y, q.z))
	if low != INF:
		foot.origin.y = cockpit.floor_y + 0.003 - (low + (foot.basis * up).y) * _k
	return foot


## Ramène le pied à portée de jambe : un talon posé au plancher vaut mieux qu'un pied en l'air sur la pédale.
func _within(side: int, foot: Transform3D) -> Transform3D:
	var b := rig.body()
	var leg := (float(b["thigh"]) + float(b["shin"])) * _k * 0.965
	for i in 24:
		var limb := _limb(side, foot, 0.3)
		if (limb[0] as Vector3).distance_to(limb[2]) <= leg:
			break
		foot.origin.z += 0.01
	return foot


## Même appui, la pointe relevée autour du talon.
func _raised(pose: Transform3D, angle: float) -> Transform3D:
	var heel := pose * Vector3(0, 0, rig.heel * _k)
	var b := pose.basis * Basis(Vector3.RIGHT, angle)
	return _settled(Posture.RIGHT, Transform3D(b, heel + b * Vector3(0, 0, -rig.heel * _k)))


## Va d'une pédale à l'autre en levant un peu le pied.
func _between(a: Transform3D, b: Transform3D, t: float) -> Transform3D:
	var out := a.interpolate_with(b, smoothstep(0.0, 1.0, t))
	out.origin += Vector3(0, 0.030, 0.012) * sin(t * PI)
	return out


## Écartement du genou (0 : droit devant) qui laisse la jante passer entre les cuisses.
func _spread(side: int, foot: Transform3D, plump: float) -> float:
	var best := 0.3
	var least := INF
	for i in 15:
		var s := 0.05 + i * 0.065
		var limb := _limb(side, foot, s)
		var knee: Vector3 = limb[1]
		if side == Posture.LEFT and knee.x < cockpit.panel + (0.070 + 0.015 * plump) * _k:
			break
		if side == Posture.RIGHT and knee.x > cockpit.x + 0.33:
			break
		var clash := 0.0
		for j in 18:
			var p := cockpit.wheel * Vector3(cos(j * TAU / 18.0) * cockpit.rim, sin(j * TAU / 18.0) * cockpit.rim, 0)
			for part in 2:
				var on := Geometry3D.get_closest_point_to_segment(p, limb[part], limb[part + 1])
				var along: float = on.distance_to(limb[part]) / maxf(0.01, (limb[part] as Vector3).distance_to(limb[part + 1]))
				var thick := lerpf(0.098 + 0.032 * plump, 0.070 + 0.010 * plump, along) if part == 0 else lerpf(0.070 + 0.010 * plump, 0.055, along)
				clash = maxf(clash, thick * _k + 0.0155 - on.distance_to(p))
		var cost := maxf(0.0, clash) * 90.0 + absf(s - 0.32)
		if cost < least:
			least = cost
			best = s
	return best


## Point vers lequel plie le genou, plus ou moins écarté.
func _knee(side: int, foot: Transform3D, spread: float) -> Vector3:
	return _limb(side, foot, spread)[1]


## Hanche, genou et cheville.
func _limb(side: int, foot: Transform3D, s: float) -> Array:
	var b := rig.body()
	var hips: Vector2 = fit["hips"]
	var way := -1.0 if side == Posture.LEFT else 1.0
	var hip := Vector3(cockpit.x + way * absf((b["hip"] as Vector3).x) * _k, hips.y, hips.x)
	var ankle := foot * Vector3(0, (float(b["ankle"]) + rig.sole) * _k, 0)
	var l1: float = float(b["thigh"]) * _k
	var l2: float = float(b["shin"]) * _k
	var d := ankle - hip
	var far := minf(d.length(), (l1 + l2) * 0.998)
	var dir := d.normalized()
	var x := (l1 * l1 - l2 * l2 + far * far) / (2.0 * far)
	var r := sqrt(maxf(0.0001, l1 * l1 - x * x))
	var up := (Vector3.UP - dir * dir.y).normalized()
	var out := up.cross(dir) * way
	if out.x * way < 0.0:
		out = -out
	return [hip, hip + dir * x + (up * sqrt(1.0 - s * s) + out * s) * r, hip + dir * far]


# --- Mains ---------------------------------------------------------------------------------------------

## Main posée sur la jante, à un angle donné (0 : à droite, PI : à gauche).
func rim_hand(angle: float) -> Transform3D:
	var w := cockpit.wheel
	var out := (w.basis * Vector3(cos(angle), sin(angle), 0)).normalized()
	var toward := w.basis.z.normalized()
	var z := toward * cos(RIM_TILT) + out * sin(RIM_TILT)
	var y := out * cos(RIM_TILT) - toward * sin(RIM_TILT)
	return Transform3D(Basis(y.cross(z), y, z), w.origin + out * cockpit.rim)


## Main sur la jante, ramenée vers 9 h 15 tant que le bras est trop court pour monter plus haut.
func _reach(side: int, lift: float) -> Transform3D:
	var b := rig.body()
	var way := -1.0 if side == Posture.LEFT else 1.0
	var at: Vector2 = fit["shoulder"]
	var shoulder := Vector3(cockpit.x + way * 0.18 * _k, at.y, at.x - 0.03 * _k)
	var length: float = (float(b["upper"]) + float(b["fore"]) + 0.02) * _k
	var hand := Transform3D.IDENTITY
	for i in 5:
		hand = rim_hand(PI - lift if side == Posture.LEFT else lift)
		if shoulder.distance_to(hand * Vector3(0, 0.028 * _k, float(b["palm"]) * 0.8 * _k)) < length:
			break
		lift *= 0.7
	return hand


## Course de la main : suit la jante, puis la laisse glisser.
static func _slide(turn: float, up: float, down: float) -> float:
	var most := up if turn > 0.0 else down
	return most * tanh(turn / most)


func lever_hand() -> Transform3D:
	var b := Basis(Vector3.UP, -0.42) * Basis(Vector3.RIGHT, -0.38) * Basis(Vector3.BACK, 0.18)
	return Transform3D(b, cockpit.knob + Vector3(0.0, -0.020, 0.0))


# --- Chaque image ----------------------------------------------------------------------------------------

## Lit ce que fait la voiture.
func _watch(delta: float) -> void:
	if car == null:
		return
	steer = car.true_steering_amount * 7.5
	var busy := car.is_shifting or car.current_gear != _gear
	_gear = car.current_gear
	_hold = 0.16 if busy else maxf(0.0, _hold - delta)
	shift = move_toward(shift, 1.0 if _hold > 0.0 else 0.0, delta / (0.15 if _hold > 0.0 else 0.30))
	var pressing := car.clutch_amount > 0.5 and (_hold > 0.0 or absf(car.speed) < 2.0) and car.engine_running
	clutch = move_toward(clutch, 1.0 if pressing else 0.0, delta / (0.12 if pressing else 0.26))
	var braking := clampf(maxf(car.brake_input, 0.0), 0.0, 1.0)
	_right = move_toward(_right, 1.0 if braking > 0.04 else 0.0, delta / 0.16)
	stop = lerpf(stop, braking, 1.0 - exp(-delta * 14.0))
	gas = lerpf(gas, clampf(car.throttle_input, 0.0, 1.0), 1.0 - exp(-delta * 12.0))
	var v := car.linear_velocity
	var pull := car.global_basis.inverse() * ((v - _before) / maxf(delta, 0.004))
	_before = v
	if pull.length() > 40.0:
		pull = Vector3.ZERO
	var goal := Vector3(clampf(pull.z * 0.011, -0.07, 0.11), 0.0, clampf(pull.x * 0.012, -0.10, 0.10))
	lean = lean.lerp(goal, 1.0 - exp(-delta * 5.0))
	_back = lerpf(_back, 1.0 if car.current_gear == -1 and car.local_velocity.z > 0.4 else 0.0, 1.0 - exp(-delta * 4.0))


## Cibles de l'image : à donner au modificateur (Posture.before).
func update(delta: float) -> void:
	_time += delta
	_watch(delta)
	pose()


func pose() -> void:
	var hips: Vector2 = fit["hips"]
	var breath := sin(_time * BREATH) * 0.008
	rig.hips = Transform3D(Basis(Vector3.RIGHT, float(fit["recline"])), Vector3(cockpit.x, hips.y, hips.x))
	rig.hips_w = 1.0
	rig.spine = Vector3(float(fit["curl"]) + lean.x + breath + minf(0.05, absf(steer) * 0.02), clampf(steer * 0.05, -0.14, 0.14) - _back * 0.45, lean.z)
	rig.spine_w = 1.0
	var turn := clampf(steer * 0.09, -0.32, 0.32) * (1.0 - _back) - _back * 1.25
	rig.gaze = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -float(fit["nod"]) - lean.x * 0.3) * Basis(Vector3.BACK, lean.z * 0.3)
	rig.gaze_w = 1.0
	# pieds
	var on_gas := _raised(_feet["gas"], 0.13 * (1.0 - gas))
	var on_brake := _raised(_feet["brake"], 0.10 * (1.0 - stop))
	rig.feet[Posture.RIGHT] = _between(on_gas, on_brake, _right)
	rig.feet[Posture.LEFT] = _between(_feet["rest"], _feet["clutch"], clutch)
	var open: Dictionary = fit["open"]
	rig.knees[Posture.RIGHT] = _knee(Posture.RIGHT, rig.feet[Posture.RIGHT], lerpf(open["gas"], open["brake"], _right))
	rig.knees[Posture.LEFT] = _knee(Posture.LEFT, rig.feet[Posture.LEFT], lerpf(open["rest"], open["clutch"], clutch))
	rig.feet_w[0] = 1.0
	rig.feet_w[1] = 1.0
	# mains
	var left := _reach(Posture.LEFT, _slide(-steer, HAND_UP, HAND_DOWN))
	var right := _reach(Posture.RIGHT, _slide(steer, HAND_UP, HAND_DOWN))
	if shift > 0.0:
		var t := smoothstep(0.0, 1.0, shift)
		right = right.interpolate_with(lever_hand(), t)
		right.origin += Vector3(0.02, 0.05, 0.05) * sin(t * PI)
	rig.hands[Posture.LEFT] = left
	rig.hands[Posture.RIGHT] = right
	var shoulder: Vector2 = fit["shoulder"]
	for i in 2:
		var way := -1.0 if i == Posture.LEFT else 1.0
		rig.hands_w[i] = 1.0
		rig.elbows[i] = Vector3(cockpit.x + way * 0.42, shoulder.y - 0.62, shoulder.x - 0.12)
		rig.grip[i] = 1.0
		rig.grip_w[i] = 1.0


## De loin, la posture reste figée : elle ne coûte plus rien.
func look_after(delta: float) -> void:
	_check -= delta
	if car == null or _check > 0.0:
		return
	_check = 0.3
	var camera := who.get_viewport().get_camera_3d()
	var close := camera == null or camera.global_position.distance_squared_to(who.global_position) * pow(camera.fov / 70.0, 2.0) < 420.0
	if close != rig.active:
		rig.active = close
		if not close:
			rig.apply()


## Place le personnage et son modificateur dans la voiture.
func place() -> void:
	var hips: Vector2 = fit["hips"]
	who.transform = Transform3D(Basis.IDENTITY, Vector3(cockpit.x, 0.0, hips.x))
	who.resize(_k)
	rig.space = who.transform.affine_inverse()
