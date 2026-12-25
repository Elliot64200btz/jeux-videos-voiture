class_name CarEntry
extends RefCounted
## Monter en voiture et en descendre. Les gestes sont posés sur les mesures du modèle (Cockpit) : poignée, seuil, siège,
## volant ; la main suit vraiment la portière. Sert au joueur, aux amis en ligne et aux scènes de film.
## Tout est dans le repère de la voiture ; « who » est le personnage assis au volant (Humanoid.drive).

const IN := 1.75
const OUT := 1.35
const SEATED := 1.40                        # montée : assis, la clé tourne
const WIDE := 0.72                          # ouverture de la portière

var who: Humanoid
var model: CarModel
var boarding := true
var left := true                            # portière du conducteur, sinon celle du passager
var rate := 1.0                             # 1 : tranquille ; 2 : pressé
var clock := 0.0
var shut := true                            # referme derrière lui
var moves_door := true                      # faux pour un ami : ses portières arrivent par le réseau
var motion: Motion
var ground := 0.0                           # hauteur du sol à côté de la voiture
var last: Array = []                        # dernière pose (repère de la voiture), pour passer la main au personnage à pied

var _rig: Posture
var _seat: Driving
var _from: Array = []
var _door := "door_l"
var _has_door := true
var _opened := false
var _closed := false


func _init(person: Humanoid, car: CarModel, getting_in: bool, by_left: bool, ground_y := 0.0, from: Array = []) -> void:
	who = person
	model = car
	boarding = getting_in
	left = by_left
	ground = ground_y
	_from = from
	_rig = who.posture()
	_seat = who.driving
	_door = "door_l" if left else "door_r"
	_has_door = model.has_part(_door)
	motion = _way_in() if boarding else _way_out()
	if not left:
		motion = motion.mirrored()
	_rig.before = pose
	_rig.active = true


## Où il se tient debout à côté de la portière.
static func stand(car: CarModel, by_left: bool) -> Vector3:
	var c := Cockpit.of(car)
	return Vector3((c.handle.x - 0.50) * (1.0 if by_left else -1.0), 0.0, c.handle.z + 0.36)


func length() -> float:
	return IN if boarding else OUT


func done() -> bool:
	return clock >= length()


## Cap du personnage debout, par rapport à la voiture.
func heading() -> float:
	return motion.at("bassin", clock)[4]


## Verticale du bassin au sol : la caméra et les amis suivent ce point.
func place() -> Vector3:
	var v := motion.at("bassin", clock)
	return Vector3(v[0], ground, v[2])


func advance(delta: float) -> void:
	clock += delta * rate
	var k := smoothstep(0.65, 1.15, clock)
	who.resize(lerpf(who.tall, _seat.fit["size"], k if boarding else 1.0 - k))
	if clock > (0.24 if boarding else 0.12) and not _opened:
		_opened = true
		_swing(true)
	if clock > (1.12 if boarding else 1.02) and not _closed and shut:
		_closed = true
		_swing(false)


func _swing(open: bool) -> void:
	if not _has_door:
		return
	var spot := model.global_transform * _aside(_seat.cockpit.handle)
	if moves_door:
		model.opening[_door] = WIDE if open else 0.0
	if open:
		Son.play_at("porte_ouvre", spot, -3.0)
	else:
		who.get_tree().create_timer(0.42).timeout.connect(func() -> void: Son.play_at("porte_ferme", spot, -1.0))


## Fin, ou abandon : il est au volant.
func settle() -> void:
	if _opened and not _closed and _has_door and moves_door and shut:
		_swing(false)
	_seat.place()
	_rig.lift = Transform3D.IDENTITY
	_rig.before = _seat.update
	_rig.active = true


func _aside(p: Vector3) -> Vector3:
	return p if left else Vector3(-p.x, p.y, p.z)


# --- À chaque image ----------------------------------------------------------------------------------------------

func pose(delta: float) -> void:
	_rig.space = who.transform.affine_inverse()
	_rig.lift = Transform3D.IDENTITY
	_seat.update(delta)
	var sitting := _rig.targets()
	_rig.release()
	motion.play(_rig, clock)
	_follow_door()
	if boarding:
		if not _from.is_empty() and clock < 0.26:
			_rig.mix(_from, smoothstep(0.0, 0.26, clock))
		var s := smoothstep(1.24, 1.70, clock)
		if s > 0.0:
			_rig.mix(sitting, 1.0 - s)
	else:
		_rig.mix(sitting, smoothstep(0.0, 0.28 if left else 0.50, clock))
	last = _rig.targets()


## La main gauche ne lâche pas la portière qu'elle ouvre, retient ou referme.
func _follow_door() -> void:
	if not _has_door:
		return
	var c := _seat.cockpit
	var now: Transform3D = model.nodes[_door].transform * model.rest_of(_door).affine_inverse()
	var i := Posture.LEFT if left else Posture.RIGHT
	var outside := _aside(c.handle) + Vector3(-0.02 if left else 0.02, 0, 0)
	var inside := _aside(c.pull)
	var rim := _aside(Vector3(c.handle.x + 0.05, c.handle.y + 0.13, c.handle.z + 0.06))
	var pairs: Array = [[outside, 0.10, 0.20, 0.44, 0.54], [rim, 0.46, 0.60, 0.92, 1.04], [inside, 1.04, 1.16, 1.46, 1.56]] if boarding \
		else [[inside, 0.05, 0.14, 0.40, 0.52], [rim, 0.46, 0.60, 0.92, 1.02], [outside, 1.00, 1.08, 1.24, 1.34]]
	for p: Array in pairs:
		var w := smoothstep(p[1], p[2], clock) * (1.0 - smoothstep(p[3], p[4], clock))
		if w > 0.0:
			var hand := Transform3D(now.basis * _rig.hands[i].basis, now * (p[0] as Vector3))
			_rig.hands[i] = (_rig.hands[i] as Transform3D).interpolate_with(hand, w)
			_rig.grip[i] = lerpf(_rig.grip[i], 0.75, w)
			_rig.grip_w[i] = 1.0


# --- Mouvements ---------------------------------------------------------------------------------------------------

func _way_in() -> Motion:
	var c := _seat.cockpit
	var fit := _seat.fit
	var hips: Vector2 = fit["hips"]
	var s := hips.x
	var low := hips.y
	var g := ground
	var u := who.gait.unit
	var o := c.handle.x
	var z := c.handle.z
	var fl := c.floor_y
	var step: float = maxf(c.sill.y, fl) + 0.15
	var w := c.wheel.origin
	return Motion.of({
		"bassin": [[0.0, [o - 0.50, g + 0.93 * u, z + 0.36, 0.05, -1.15, 0]], [0.22, [o - 0.46, g + 0.92 * u, z + 0.30, 0.14, -1.15, 0]], [0.48, [o - 0.44, g + 0.91 * u, z + 0.14, 0.12, -0.80, 0]],
			[0.78, [o - 0.18, g + 0.83 * u, lerpf(s, z, 0.5) + 0.04, 0.42, -0.40, -0.34]], [1.00, [lerpf(o, c.x, 0.55), low + 0.10, s + 0.03, 0.34, -0.12, -0.28]],
			[1.22, [c.x - 0.02, low + 0.01, s, -float(fit["recline"]) * 0.4, 0.05, -0.04]], [1.45, [c.x, low, s, -float(fit["recline"]), 0, 0]]],
		"dos": [[0.0, [0, 0, 0]], [0.22, [0.08, -0.10, 0]], [0.78, [0.32, 0.05, -0.20]], [1.00, [0.32, 0.10, -0.14]], [1.30, [0.06, 0.18, 0.04]], [1.55, [float(fit["curl"]), 0, 0]]],
		"tete": [[0.0, [0.25, -1.25]], [0.48, [0.35, -0.95]], [0.78, [0.45, -0.50]], [1.00, [0.35, -0.15]], [1.28, [0.12, 0.45]], [1.60, [0.0, 0]]],
		"pied_d": [[0.0, [o - 0.40, g, z + 0.26, 0, -1.0]], [0.46, [o - 0.40, g, z + 0.24, -0.35, -0.9]], [0.62, [o - 0.02, step, lerpf(s, z, 0.4) - 0.10, -0.35, -0.5]],
			[0.80, [c.x - 0.02, fl, s - 0.40, 0, -0.1]], [1.45, [c.x + 0.02, fl, s - 0.44, 0, 0]]],
		"pied_g": [[0.0, [o - 0.60, g, z + 0.44, 0, -1.1]], [0.22, [o - 0.60, g, z + 0.44, -0.2, -1.1]], [0.34, [o - 0.50, g + 0.07, z + 0.20, -0.2, -0.8]], [0.46, [o - 0.40, g, z - 0.02, 0, -0.45]],
			[1.00, [o - 0.40, g, z - 0.02, -0.45, -0.35]], [1.15, [o - 0.08, step + 0.02, s - 0.26, -0.40, -0.15]], [1.30, [c.x - 0.16, fl + 0.05, s - 0.42, 0, 0]], [1.40, [c.x - 0.17, fl, s - 0.44, 0, 0]]],
		"main_g": [[0.0, [o - 0.62, g + 0.86 * u, z + 0.30, -1.2, -1.0, 1.2]], [0.20, [o - 0.02, c.handle.y, z, 0.1, -1.45, 0.2]], [0.46, [o - 0.10, c.handle.y, z, 0.1, -1.30, 0.2]], [0.62, [o - 0.30, c.handle.y + 0.13, z, 0.0, -0.4, 0.6]],
			[1.02, [o - 0.25, c.handle.y + 0.10, z - 0.10, 0.0, 0.2, 0.6]], [1.16, [c.pull.x, c.pull.y, c.pull.z, 0.0, 0.5, 0.8]], [1.50, [c.pull.x, c.pull.y, c.pull.z, 0.0, 0.2, 0.9]]],
		"main_d": [[0.0, [o - 0.30, g + 0.86 * u, z + 0.14, -1.2, -1.1, -1.2]], [0.42, [o - 0.12, g + 1.15 * u, z + 0.05, 0.3, -1.0, -0.6]], [0.58, [o + 0.12, c.top + 0.01, z - 0.14, 0.2, -0.9, 0.0]], [0.80, [o + 0.12, c.top + 0.01, z - 0.14, 0.1, -0.6, 0.0]],
			[1.00, [c.x + 0.06, w.y + c.rim * 0.9, w.z + 0.05, 0.2, 0.1, 0.0]], [1.24, [c.x + 0.10, w.y + c.rim * 0.8, w.z + 0.05, 0.2, 0.1, -0.2]], [1.42, [c.x + 0.17, w.y - 0.04, w.z - 0.02, 0.1, 0.2, -1.2]]]})


func _way_out() -> Motion:
	var c := _seat.cockpit
	var fit := _seat.fit
	var hips: Vector2 = fit["hips"]
	var s := hips.x
	var low := hips.y
	var g := ground
	var u := who.gait.unit
	var o := c.handle.x
	var z := c.handle.z
	var fl := c.floor_y
	var step: float = maxf(c.sill.y, fl) + 0.15
	var w := c.wheel.origin
	return Motion.of({
		"bassin": [[0.0, [c.x, low, s, -float(fit["recline"]), 0, 0]], [0.22, [c.x - 0.02, low + 0.01, s, -float(fit["recline"]) * 0.3, 0.25, 0.02]], [0.48, [lerpf(o, c.x, 0.55), low + 0.07, s + 0.02, 0.36, 0.55, 0.26]],
			[0.72, [o - 0.14, lerpf(low + 0.1, g + 0.80 * u, 0.55), s + 0.10, 0.52, 0.55, 0.16]], [0.98, [o - 0.42, g + 0.90 * u, z + 0.12, 0.18, 0.30, 0]], [1.25, [o - 0.50, g + 0.93 * u, z + 0.36, 0.06, -0.45, 0]]],
		"dos": [[0.0, [float(fit["curl"]), 0, 0]], [0.25, [0.08, 0.28, 0.04]], [0.50, [0.32, 0.16, 0.14]], [0.72, [0.34, 0.05, 0.08]], [1.00, [0.08, 0, 0]], [1.25, [0.05, -0.12, 0]]],
		"tete": [[0.0, [0, 0]], [0.20, [0.20, 0.95]], [0.60, [0.45, 0.80]], [1.00, [0.20, 0.20]], [1.25, [0.25, -0.80]]],
		"pied_g": [[0.0, [c.x - 0.17, fl, s - 0.44, 0, 0]], [0.16, [c.x - 0.17, fl, s - 0.44, -0.2, 0.1]], [0.32, [o - 0.04, step + 0.02, s - 0.28, -0.30, 0.4]], [0.48, [o - 0.30, g, s - 0.10, 0.05, 0.6]],
			[0.98, [o - 0.30, g, s - 0.10, -0.35, 0.5]], [1.10, [o - 0.48, g + 0.07, z + 0.20, -0.2, 0.1]], [1.22, [o - 0.62, g, z + 0.42, 0, -0.35]]],
		"pied_d": [[0.0, [c.x + 0.02, fl, s - 0.44, 0, 0]], [0.56, [c.x + 0.02, fl, s - 0.40, -0.35, 0.2]], [0.74, [o - 0.02, step, s - 0.10, -0.5, 0.4]], [0.92, [o - 0.38, g, z + 0.10, 0, 0.3]], [1.12, [o - 0.38, g, z + 0.10, 0, 0.0]],
			[1.24, [o - 0.40, g, z + 0.28, 0, -0.45]]],
		"main_g": [[0.0, [c.x - c.rim, w.y, w.z, 0, 0, 0.6]], [0.14, [c.pull.x, c.pull.y, c.pull.z, 0.0, 0.3, 0.9]], [0.44, [c.pull.x - 0.2, c.pull.y, c.pull.z, 0.0, 0.8, 0.9]], [0.62, [o - 0.30, c.handle.y + 0.13, z - 0.10, 0.1, 0.6, 0.5]],
			[1.00, [o - 0.30, c.handle.y + 0.05, z, 0.3, -0.6, 0.3]], [1.12, [o - 0.08, c.handle.y, z, 0.7, -1.2, 0.1]], [1.35, [o - 0.70, g + 0.86 * u, z + 0.32, -1.2, -0.4, 1.3]]],
		"main_d": [[0.0, [c.x + c.rim, w.y, w.z, 0, 0, -0.6]], [0.26, [c.x + 0.08, w.y + c.rim * 0.85, w.z + 0.04, 0.2, 0.2, 0]], [0.46, [c.x + 0.04, w.y + c.rim * 0.9, w.z + 0.05, 0.2, 0.3, 0]], [0.66, [o + 0.12, c.top + 0.01, s - 0.06, 0.2, 0.4, 0]],
			[0.84, [o + 0.10, c.top + 0.01, s - 0.04, 0.1, 0.4, 0]], [1.10, [o - 0.22, g + 0.95 * u, z + 0.10, -0.9, 0.1, -1.2]], [1.35, [o - 0.28, g + 0.86 * u, z + 0.24, -1.2, -0.4, -1.3]]]})
