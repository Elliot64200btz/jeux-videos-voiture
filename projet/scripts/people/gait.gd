class_name Gait
extends RefCounted
## À pied : marche, course et arrêts captés sur de vraies personnes, corrigés pour que les pieds restent plantés là où
## ils se posent (arrêts, demi-tours, pentes, trottoirs), que le corps penche dans les virages, et que sauts,
## franchissements et gestes se jouent par-dessus.

const REACH := 0.13                         # un pied planté se libère au-delà de cet écart
const STEP := 0.27                          # durée d'un petit pas de placement
const GROUND := 1                           # couche du décor ; les voitures sont sur la 2

var who: Humanoid
var rig: Posture
var planted := false                        # pieds corrigés au sol : le joueur, et les gens proches qui en ont besoin
var overlay: Motion                         # mouvement joué par-dessus la marche (saut, geste)
var frame: Node3D                           # repère du mouvement ; nul : le personnage
var anchor := Transform3D.IDENTITY          # repère fixe dans le monde, si « fixed »
var fixed := false
var clock := 0.0
var speed := 0.0
var airborne := false
var kind := ""                              # geste de travail en cours

var _blend: Array = []                      # pose de départ d'un enchaînement, et son repère dans le monde
var _blend_at := Transform3D.IDENTITY
var _blend_t := 1.0
var _blend_time := 0.2
var _left := 0.0                            # secondes de geste restantes (0 : sans fin)
var _own_plant := false
var _w := 0.0                               # part du mouvement
var _fade_in := 0.12
var _fade_out := 0.22
var _loop := false
var _hold := false                          # reste sur la dernière position
var _over := false
var unit := 1.0
var _lock := [Vector3.ZERO, Vector3.ZERO]   # où chaque pied est planté (monde)
var _turned := [0.0, 0.0]
var _on := [false, false]
var _slip := [Vector3.ZERO, Vector3.ZERO]   # écart en train de se résorber
var _step := [-1.0, -1.0]
var _from := [Vector3.ZERO, Vector3.ZERO]
var _low := [0.0, 0.0]                      # hauteur du sol sous chaque pied
var _tilt := [Vector3.UP, Vector3.UP]
var _was := [Vector3.ZERO, Vector3.ZERO]
var _drop := 0.0
var _lean := Vector2.ZERO
var _heading := 0.0
var _pace := 0.0
var _place := Vector3.INF


func _init(person: Humanoid) -> void:
	who = person
	rig = who.posture()
	unit = float(rig.body()["hips_y"]) * who.tall / 0.961


# --- Mouvements par-dessus la marche ------------------------------------------------------------------

## Joue un mouvement. « place » : repère fixe dans le monde (obstacle), sinon le personnage.
func perform(m: Motion, fade_in := 0.12, fade_out := 0.22, looping := false, holding := false) -> void:
	if overlay != null and _w > 0.05 and rig.active:
		link(rig.read(Transform3D.IDENTITY), who.global_transform, fade_in)
		_w = 1.0
	kind = ""
	_left = 0.0
	overlay = m
	clock = 0.0
	fixed = false
	_fade_in = fade_in
	_fade_out = fade_out
	_loop = looping
	_hold = holding
	_over = false
	_wake()


func perform_at(m: Motion, place: Transform3D, fade_in := 0.10, fade_out := 0.18) -> void:
	perform(m, fade_in, fade_out, false, true)
	anchor = place
	fixed = true


## Rend la main à la marche.
func finish(fade := -1.0) -> void:
	_over = true
	if fade > 0.0:
		_fade_out = fade


## Part d'une pose lue ailleurs (un autre mouvement, le siège d'une voiture) et la quitte en douceur.
func link(from: Array, at: Transform3D, seconds: float) -> void:
	_blend = from
	_blend_at = at
	_blend_t = 0.0
	_blend_time = maxf(0.01, seconds)
	_wake()


## Geste de travail, pendant « seconds » ou jusqu'à ce qu'on l'arrête. Les pieds restent plantés.
func gesture(what: String, seconds: float) -> void:
	var entry := Moves.gesture(what)
	if kind == what and overlay == entry[0] and not _over:
		_left = seconds
		return
	perform(entry[0], 0.35, 0.35, entry[1], entry[2])
	kind = what
	_left = seconds
	if not planted:
		planted = true
		_own_plant = true


## Oublie tout (il s'assoit au volant).
func drop() -> void:
	overlay = null
	kind = ""
	_blend_t = 1.0
	_w = 0.0
	planted = false
	_own_plant = false


func busy() -> bool:
	return overlay != null


func _wake() -> void:
	rig.before = pose
	rig.active = true


## Le modificateur s'endort quand il n'a rien à corriger.
func rest() -> void:
	if overlay == null and _blend_t >= 1.0 and not planted and rig.active and rig.before == pose:
		rig.release()
		rig.active = false


## Vitesse au sol, à chaque pas : sert à pencher le corps.
func feel(delta: float) -> void:
	var at := who.global_position
	if _place == Vector3.INF or at.distance_to(_place) > 2.0:
		_place = at
		_heading = who.global_rotation.y
		_on = [false, false]
		_slip = [Vector3.ZERO, Vector3.ZERO]
	var turn := wrapf(who.global_rotation.y - _heading, -PI, PI) / maxf(delta, 0.001)
	_heading = who.global_rotation.y
	var pace := speed
	var push := (pace - _pace) / maxf(delta, 0.001)
	_pace = pace
	_place = at
	var goal := Vector2(clampf(push * 0.012, -0.10, 0.12), clampf(pace * turn * 0.030, -0.20, 0.20))
	_lean = _lean.lerp(goal, 1.0 - exp(-delta * (7.0 if goal.length() > _lean.length() else 5.0)))


# --- Chaque image -------------------------------------------------------------------------------------

func pose(delta: float) -> void:
	rig.release()
	rig.space = Transform3D.IDENTITY
	rig.lift = Transform3D.IDENTITY
	if _left > 0.0:
		_left -= delta
		if _left <= 0.0:
			_over = true
	if overlay != null:
		clock += delta
		var ended := _over or (not _loop and not _hold and clock > overlay.length)
		_w = move_toward(_w, 0.0 if ended else 1.0, delta / maxf(0.01, _fade_out if ended else _fade_in))
		if ended and _w <= 0.0:
			overlay = null
			kind = ""
			if _own_plant:
				planted = false
				_own_plant = false
	else:
		_w = 0.0
	if planted:
		_plant(delta)
	if overlay != null:
		var t := fmod(clock, overlay.length) if _loop and overlay.length > 0.0 else clock
		if fixed:
			_play_fixed(t)
		else:
			_play_over(t)
	if _blend_t < 1.0:
		_blend_t = minf(1.0, _blend_t + delta / _blend_time)
		rig.mix(moved(_blend, (who.global_transform * rig.space).affine_inverse() * _blend_at), smoothstep(0.0, 1.0, _blend_t))
	rest()


## Une pose lue dans un autre repère.
static func moved(from: Array, by: Transform3D) -> Array:
	var out := from.duplicate()
	var turn := by.basis.orthonormalized()
	out[0] = by * (from[0] as Transform3D)
	out[2] = turn * (from[2] as Basis)
	for i in 2:
		var at := 3 + i * 5
		out[at] = by * (from[at] as Transform3D)
		out[at + 1] = by * (from[at + 1] as Vector3)
		out[at + 2] = by * (from[at + 2] as Transform3D)
		out[at + 3] = by * (from[at + 3] as Vector3)
	return out


## Mouvement posé sur un repère du monde : tout le corps y passe.
func _play_fixed(t: float) -> void:
	rig.space = who.global_transform.affine_inverse() * anchor
	overlay.play(rig, t, smoothstep(0.0, 1.0, _w), 1.0)


## Mouvement dans le repère du personnage. Les pieds absents du mouvement restent plantés.
func _play_over(t: float) -> void:
	var feet: Array = rig.feet.duplicate()
	var weights: Array = rig.feet_w.duplicate()
	var bent: Array = rig.knees.duplicate()
	var w := smoothstep(0.0, 1.0, _w)
	overlay.play(rig, t, w, unit)
	for i in 2:
		if weights[i] > 0.0 and overlay.parts.has("pied_" + Motion.SIDES[i]):
			rig.feet[i] = (feet[i] as Transform3D).interpolate_with(rig.feet[i], w)
			rig.knees[i] = (bent[i] as Vector3).lerp(rig.knees[i], w)
			rig.feet_w[i] = maxf(weights[i], w)


## Pieds plantés, bassin abaissé au besoin, corps penché.
func _plant(delta: float) -> void:
	var s := who.skeleton()
	var b := rig.body()
	var out := Transform3D(Posture.FLIP * rig.size, Vector3.ZERO)
	var world := who.global_transform
	var back := world.affine_inverse()
	var still := speed < 0.12
	var ground := who.get_world_3d().direct_space_state
	var lowest := 0.0
	for i in 2:
		var names: Array = Posture.LEGS[i]
		var foot := s.get_bone_global_pose(b["bone"][names[2]])
		var rest: Basis = (b["rest"][names[2]] as Transform3D).basis
		var flat := (foot.basis * rest.inverse()).orthonormalized()              # pied par rapport à sa pose à plat
		var turn := Posture.FLIP * flat * Posture.FLIP
		var tall_ankle: float = (float(b["ankle"]) + rig.sole) * rig.size
		# point de la semelle sous la cheville, et point d'appui sous la plante
		var under := out * foot.origin - turn * Vector3(0, tall_ankle, 0) + Vector3(0, rig.sole * rig.size, 0)
		var ball: Vector3 = under + turn * Vector3(0, 0, -float(b["ball"]) * rig.size)
		var at := world * ball
		var pace := (at - (_was[i] as Vector3)) / maxf(delta, 0.001)
		_was[i] = at
		var height := minf(ball.y, under.y)
		var slow := Vector2(pace.x, pace.z).length() < speed * 0.45 + 0.35
		var down := height < 0.045 * rig.size and not airborne
		# sol sous le pied
		if not airborne:
			var probe: Vector3 = (_lock[i] as Vector3) if _on[i] else at
			var ray := PhysicsRayQueryParameters3D.create(Vector3(probe.x, world.origin.y + 0.42, probe.z), Vector3(probe.x, world.origin.y - 0.45, probe.z), 3)
			ray.exclude = who.ignored
			var hit := ground.intersect_ray(ray)
			var level: float = clampf((hit["position"] as Vector3).y - world.origin.y, -0.40, 0.36) if hit else 0.0
			var normal: Vector3 = hit["normal"] if hit and (hit["normal"] as Vector3).y > 0.6 else Vector3.UP
			var k := 1.0 - exp(-delta * 18.0)
			_low[i] = lerpf(_low[i], level, k)
			_tilt[i] = (_tilt[i] as Vector3).lerp(normal, k).normalized()
		else:
			_low[i] = lerpf(_low[i], 0.0, 1.0 - exp(-delta * 8.0))
			_tilt[i] = (_tilt[i] as Vector3).lerp(Vector3.UP, 1.0 - exp(-delta * 8.0)).normalized()
		var lift := 0.0
		var heading := world.basis.get_euler().y
		if _step[i] >= 0.0:
			# petit pas pour reprendre sa place
			_step[i] = float(_step[i]) + delta / STEP
			var t: float = minf(1.0, _step[i])
			_slip[i] = ((_from[i] as Vector3) - at) * (1.0 - smoothstep(0.0, 1.0, t))
			lift = sin(t * PI) * 0.045
			if t >= 1.0:
				_step[i] = -1.0
				_on[i] = true
				_lock[i] = at
				_turned[i] = heading
				_slip[i] = Vector3.ZERO
		elif _on[i]:
			var off: Vector3 = (_lock[i] as Vector3) - at
			off.y = 0.0
			var twist := absf(wrapf(heading - float(_turned[i]), -PI, PI))
			if still:
				if (off.length() > 0.05 or twist > 0.45) and _step[1 - i] < 0.0:
					_step[i] = 0.0
					_from[i] = _lock[i]
					_on[i] = false
				_slip[i] = off
			elif not down or off.length() > REACH * rig.size:
				_on[i] = false
			else:
				_slip[i] = off
		elif down and (slow or still):
			_on[i] = true
			_lock[i] = at + (_slip[i] as Vector3)
			_turned[i] = heading
		if not _on[i] and _step[i] < 0.0:
			_slip[i] = (_slip[i] as Vector3) * exp(-delta * 11.0)
		var shift := back.basis * (_slip[i] as Vector3)
		var held := 0.0
		if _on[i] and still:
			held = wrapf(float(_turned[i]) - heading, -PI, PI)
		var slope := Quaternion(Vector3.UP, (back.basis * (_tilt[i] as Vector3)).normalized())
		rig.feet[i] = Transform3D(Basis(slope) * Basis(Vector3.UP, held) * turn, under + Vector3(shift.x, float(_low[i]) + lift, shift.z))
		rig.feet_w[i] = 1.0
		var knee := out * s.get_bone_global_pose(b["bone"][names[1]]).origin
		rig.knees[i] = knee + (rig.feet[i].origin - under) * 0.5 + Vector3(0, 0, -0.25)
		lowest = minf(lowest, float(_low[i]))
	_drop = lerpf(_drop, lowest, 1.0 - exp(-delta * 14.0))
	# corps entier penché autour des pieds
	var tilt := Basis(Vector3.BACK, _lean.y) * Basis(Vector3.RIGHT, -_lean.x)
	rig.lift = Transform3D(tilt, Vector3(0, _drop, 0))
	rig.add_lean = Vector3(_lean.x * 0.5, 0.0, 0.0)
