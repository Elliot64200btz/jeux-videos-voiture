class_name CarFollower
extends RefCounted
## Conduit chez moi la voiture d'un ami : entre deux nouvelles, il devine sa trajectoire, puis corrige en douceur.
## La voiture reste un objet lourd : on peut la pousser, elle nous pousse, et son propriétaire a le dernier mot.

const REACH := 0.40                      # secondes devinées au plus ; au-delà, la voiture s'arrête là où on la croit
const GRIP := 11.0                       # vitesse à laquelle un écart se rattrape

var online: Object                       # donne l'horloge commune (propriété "clock")
var last: CarState
var push := Vector3.ZERO                 # accélération estimée
var soft := 0.0                          # 1 juste après un contact : elle se laisse bousculer
var _seen_jumps := -1
var _must_jump := true
var _landed := false


func _init(owner: Object) -> void:
	online = owner


func receive(s: CarState) -> void:
	if last != null:
		var step := (s.stamp - last.stamp) * 0.001
		if step <= 0.0 and step > -20.0:
			return                                  # arrivée après une plus récente
		if step < 0.25 and s.jumps == _seen_jumps:
			push = push.lerp(((s.speed - last.speed) / maxf(step, 0.01)).limit_length(14.0), 0.5)
		else:
			push = Vector3.ZERO
	if s.jumps != _seen_jumps:
		_must_jump = true
		_seen_jumps = s.jumps
		push = Vector3.ZERO
	last = s


## Secondes écoulées depuis la dernière nouvelle.
func silence() -> float:
	return INF if last == null else (online.clock - last.stamp) * 0.001


static func _turned(spin: Vector3, seconds: float) -> Quaternion:
	var angle := spin.length() * seconds
	return Quaternion.IDENTITY if absf(angle) < 0.00001 else Quaternion(spin.normalized(), angle)


## Où elle devrait être maintenant : [centre de gravité, orientation, vitesse, rotation].
func guess(hub: Vector3) -> Array:
	var quiet := silence()
	var dt := clampf(quiet, -0.05, REACH)
	var v := last.speed
	var spin := last.spin
	var a := push if dt < 0.2 else push * (0.2 / dt)
	var at := last.place + last.turn * hub + _turned(spin, dt * 0.5) * (v + a * dt * 0.5) * dt
	var turn := (_turned(spin, dt) * last.turn).normalized()
	if quiet > REACH:
		return [at, turn, Vector3.ZERO, Vector3.ZERO]
	return [at, turn, _turned(spin, dt) * (v + a * dt), spin]


func touched() -> void:
	soft = 1.0


func drive(car: GameCar, delta: float) -> void:
	if last == null:
		return
	var goal := guess(car.center_of_mass)
	var hub := car.center_of_mass
	var gap: Vector3 = goal[0] - car.global_transform * hub
	var twist: Quaternion = goal[1] * car.global_basis.get_rotation_quaternion().inverse()
	if twist.w < 0.0:
		twist = -twist
	var angle := 2.0 * acos(clampf(twist.w, -1.0, 1.0))
	if _must_jump or gap.length() > 7.0 or angle > 2.4:
		var turn := Basis(goal[1] as Quaternion)
		car.teleport(Transform3D(turn, goal[0] - turn * hub))
		car.linear_velocity = goal[2]
		car.angular_velocity = goal[3]
		_must_jump = false
		_landed = true
		soft = 0.0
		return
	soft = maxf(0.0, soft - delta / 0.35)
	var axis := Vector3(twist.x, twist.y, twist.z).normalized() if angle > 0.0001 else Vector3.ZERO
	var v: Vector3 = goal[2] + gap * GRIP
	var w: Vector3 = goal[3] + axis * angle * GRIP
	car.linear_velocity = car.linear_velocity.move_toward(v, lerpf(260.0, 15.0, soft) * delta)
	car.angular_velocity = car.angular_velocity.move_toward(w, lerpf(160.0, 11.0, soft) * delta)


## Vrai une fois : la voiture vient d'être posée quelque part.
func landed() -> bool:
	var out := _landed
	_landed = false
	return out
