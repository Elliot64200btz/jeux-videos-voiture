extends RefCounted
## Cascade réglée comme au cinéma : des voitures lancées sur un tracé d'angles arrondis, en glisse dans les virages, sans jamais se toucher.
## Chacune suit la même allure, avec son avance (en secondes) et son écart sur le côté, qui changent au fil de la scène.

const STEP := 0.5                         # mètres entre deux points du tracé
const PULL := 5.6                         # accélération et freinage, m/s²
const STOP := 9.5
const GEARS: Array[float] = [0.0, 13.0, 19.0, 26.0, 34.0, 43.0]      # vitesse (m/s) au rupteur, par rapport

var spots := PackedVector3Array()
var bends := PackedFloat32Array()         # courbure adoucie, + à gauche
var pace := PackedFloat32Array()          # allure en chaque point
var when := PackedFloat32Array()          # instant de passage en chaque point


## corners : les angles du parcours ; radius : rayon des virages ; corner : vitesse au milieu du virage.
func plan(corners: Array[Vector3], radius: float, corner: float, top: float) -> void:
	var n := corners.size()
	for i in range(1, n - 1):
		var a := (corners[i - 1] - corners[i]).normalized()
		var b := (corners[i + 1] - corners[i]).normalized()
		var from := corners[i] + a * radius
		var mid := corners[i] + (a + b) * radius
		_line(spots[-1] if not spots.is_empty() else corners[0], from)
		var steps := int(radius * PI * 0.5 / STEP)
		for k in range(1, steps + 1):
			var t := float(k) / steps * PI * 0.5
			spots.append(mid - b * radius * cos(t) - a * radius * sin(t))
	_line(spots[-1], corners[n - 1])
	var raw := PackedFloat32Array()
	for i in spots.size():
		var p := spots[maxi(i - 1, 0)]
		var q := spots[mini(i + 1, spots.size() - 1)]
		raw.append((q - spots[i]).signed_angle_to(spots[i] - p, Vector3.DOWN) / STEP if i > 0 and i < spots.size() - 1 else 0.0)
	for i in spots.size():
		var sum := 0.0
		for k in range(-14, 23):                # la glisse commence un peu avant le virage
			sum += raw[clampi(i + k, 0, raw.size() - 1)]
		bends.append(sum / 37.0)
		pace.append(top)
	for i in spots.size():
		pace[i] = minf(pace[i], lerpf(top, corner, clampf(absf(bends[i]) * radius * 1.25, 0.0, 1.0)))
	for i in range(1, spots.size()):
		pace[i] = minf(pace[i], sqrt(pace[i - 1] * pace[i - 1] + 2.0 * PULL * STEP))
	for i in range(spots.size() - 2, -1, -1):
		pace[i] = minf(pace[i], sqrt(pace[i + 1] * pace[i + 1] + 2.0 * STOP * STEP))
	var t := 0.0
	for i in spots.size():
		when.append(t)
		t += STEP / pace[i]


func _line(from: Vector3, to: Vector3) -> void:
	var n := int(from.distance_to(to) / STEP)
	for k in range(1 if not spots.is_empty() else 0, n + 1):
		spots.append(from.lerp(to, float(k) / n))


## Place, courbure et allure à un instant : [Vector3, float, float, Vector3 (droite)].
func at(t: float) -> Array:
	var i := clampi(when.bsearch(t) - 1, 0, spots.size() - 2)
	var f := clampf((t - when[i]) / (when[i + 1] - when[i]), 0.0, 1.0)
	var way := (spots[mini(i + 3, spots.size() - 1)] - spots[maxi(i - 2, 0)]).normalized()
	return [spots[i].lerp(spots[i + 1], f), lerpf(bends[i], bends[i + 1], f), lerpf(pace[i], pace[i + 1], f), way.cross(Vector3.UP)]


## Valeur d'une suite de repères [seconde, valeur] à un instant.
static func along(keys: Array, t: float) -> float:
	for k in range(1, keys.size()):
		if t < keys[k][0]:
			return lerpf(keys[k - 1][1], keys[k][1], smoothstep(0.0, 1.0, (t - keys[k - 1][0]) / (keys[k][0] - keys[k - 1][0])))
	return keys[-1][1]


## Une voiture de la cascade : son ballant, son braquage, ses rapports.
class Rider:
	var car: GameCar
	var lead: Array                         # avance, en secondes : [[seconde, valeur]…]
	var side: Array                         # écart vers la droite, en mètres
	var slip := 30.0                        # dérive maximale, en degrés
	var phase := 0.0
	var _places: Array = []
	var _roll := Vector2.ZERO
	var _pitch := Vector2.ZERO
	var _steer := 0.0
	var _nose := INF
	var _v := 0.0
	var _beta := 0.0
	var _gear := 3

	func _init(c: GameCar) -> void:
		car = c
		_places = c.wheel_array.map(func(w: GameWheel) -> Vector3: return w.position)

	func place(run: RefCounted, t: float) -> Vector3:
		var g: Array = run.at(t + run.along(lead, t))
		return (g[0] as Vector3) + (g[3] as Vector3) * run.along(side, t)

	func step(run: RefCounted, t: float, h: float, world: World) -> void:
		var spot := place(run, t)
		var move := (place(run, t + 0.02) - place(run, t - 0.02)) / 0.04
		var v := move.length()
		var way := atan2(-move.z, move.x)
		var bend: float = run.at(t + run.along(lead, t))[1]
		var push := (v - _v) / h if _v > 0.0 else 0.0
		_v = v
		var want := clampf(bend / 0.066, -1.0, 1.0) * slip + sin(t * 2.3 + phase) * 1.2
		_beta = lerpf(_beta, deg_to_rad(want), 1.0 - exp(-h * 7.0))
		var nose := way + _beta
		var turning := wrapf(nose - _nose, -PI, PI) / h if _nose != INF else 0.0
		_nose = nose
		var lat := bend * v * v * cos(_beta) - push * sin(_beta)
		var lon := bend * v * v * sin(_beta) + push * cos(_beta)
		_roll.y += ((-lat * 0.0075 - _roll.x) * 95.0 - _roll.y * 9.0) * h
		_roll.x += _roll.y * h
		_pitch.y += ((lon * 0.0034 - _pitch.x) * 110.0 - _pitch.y * 10.0) * h
		_pitch.x += _pitch.y * h
		var basis := Basis(Vector3.UP, nose - PI / 2) * Basis(Vector3.RIGHT, _pitch.x) * Basis(Vector3.BACK, -_roll.x)
		var ground := world.ground_at(spot.x, spot.z)
		car.global_transform = Transform3D(basis, Vector3(spot.x, ground + 0.012 + (sin(t * 61.0 + phase) + sin(t * 43.0)) * 0.0011 * clampf(v / 20.0, 0.0, 1.0), spot.z))
		var axle: Vector3 = car.global_transform * ((_places[0] + _places[1]) * 0.5) - car.global_position
		var seen := basis.inverse() * (move + Vector3.UP.cross(axle) * turning)
		_steer = lerpf(_steer, clampf((atan2(-seen.x, -seen.z) + bend * 1.3) / car.max_steering_angle, -1.0, 1.0), 0.16)
		car.true_steering_amount = _steer
		car.linear_velocity = move
		car.angular_velocity = Vector3.UP * turning
		var slide := clampf(absf(rad_to_deg(_beta)) / 24.0, 0.0, 1.0)
		car.throttle_amount = 1.0 if push > -1.0 else 0.0
		car.brake_input = clampf(-push / 9.0, 0.0, 1.0)
		car.handbrake_input = 0.0
		var ahead := v * cos(_beta)
		var over := lerpf(1.0, 1.35 + sin(t * 3.1 + phase) * 0.08, slide * car.throttle_amount)
		if _gear < 5 and ahead > GEARS[_gear] * 0.97:
			_gear += 1
		elif _gear > 2 and ahead < GEARS[_gear - 1] * 0.62:
			_gear -= 1
		car.current_gear = _gear
		car.motor_rpm = lerpf(car.motor_rpm, clampf(ahead * over / GEARS[_gear], 0.2, 1.0) * car.max_rpm * 0.97, 1.0 - exp(-h * 18.0))
		for i in 4:
			var w: GameWheel = car.wheel_array[i]
			var mount: Vector3 = car.global_transform * (_places[i] as Vector3)
			w.spring_current_length = clampf((mount.y - ground) / basis.y.y - w.tire_radius, 0.0, w.spring_length)
			w.spin = ahead * (over if i > 1 else 1.0) / w.tire_radius
			w.sliding = slide if i > 1 else slide * 0.35
			w.surface_type = "Road"
		car._contact_age = 1.0
		car.engine_running = true
