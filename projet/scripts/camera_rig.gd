class_name CameraRig
extends Node3D
## Caméra : poursuite, capot, habitacle, 1re/3e personne à pied, vue menu.

var cam: Camera3D
var car: GameCar
var person: PlayerAvatar
var mode := "menu"
var car_view := 0
var foot_view := 0
var yaw := 0.0
var pitch := -0.18
var menu_center := Vector3.ZERO

var _glide := 0.0                       # passage d'une vue à l'autre : secondes restantes
var _glide_time := 1.0
var _glide_from := Transform3D.IDENTITY
var zoom := 1.0                           # longue-vue
var _glide_fov := 70.0
var _plain := Transform3D.IDENTITY
var _look := Vector2.ZERO
var _dir := Vector3.ZERO
var _base := Vector3.ZERO
var _push := 0.0
var _before := Vector3.ZERO
var _idle := 10.0
var _orbit := -0.2                      # l'accueil s'ouvre de face : l'avant de la voiture et le visage du joueur
## Vue d'atelier : point visé, puis angles et distance voulus autour de lui.
var focus := Vector3.ZERO
var _want := Vector3(0.0, 0.3, 5.0)       # lacet, hauteur (radians), distance
var _now := Vector3(0.0, 0.3, 5.0)
var _focus_now := Vector3.ZERO
var lens := 48.0                            # angle de vue de l'atelier (degrés)
var shift := 0.0                           # décalage à l'écran, pour laisser la place aux panneaux
var rise := 0.0                            # part de l'écran prise en bas par un panneau : l'image remonte d'autant
var keep_clear := AABB()                   # volume de la voiture : ce qui est devant est masqué
var clear_of: Node3D                       # ou d'un autre objet, dont keep_clear donne alors le volume (banc moteur)


func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.08
	cam.far = 12000.0
	add_child(cam)
	cam.current = true


func next_view() -> void:
	if mode == "car":
		car_view = (car_view + 1) % 4
	elif mode == "foot":
		foot_view = (foot_view + 1) % 2
	_look = Vector2.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if mode == "foot":
			yaw -= event.relative.x * 0.0032 / zoom
			pitch = clampf(pitch - event.relative.y * 0.0028 / zoom, -1.1, 0.7)
		elif mode == "car":
			_look.x = clampf(_look.x - event.relative.x * 0.003, -PI, PI)
			_look.y = clampf(_look.y - event.relative.y * 0.0022, -0.6, 0.5)
			_idle = 0.0


## Tourne la tête, ou la vue autour de la voiture, comme le ferait la souris.
func look_by(move: Vector2) -> void:
	if mode == "foot":
		yaw -= move.x * 0.0046 / zoom
		pitch = clampf(pitch - move.y * 0.0036 / zoom, -1.1, 0.7)
	elif mode == "car":
		_look.x = clampf(_look.x - move.x * 0.005, -PI, PI)
		_look.y = clampf(_look.y - move.y * 0.003, -0.6, 0.5)
		_idle = 0.0


func _ray(from: Vector3, to: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		return from.lerp(hit.position, 0.92)
	return to


func start_orbit(at: Vector3) -> void:
	focus = at
	_focus_now = at
	var d := cam.global_position - at
	_now = Vector3(atan2(d.x, d.z), clampf(asin(clampf(d.y / maxf(0.1, d.length()), -1.0, 1.0)), -0.05, 1.3), clampf(d.length(), 1.2, 7.0))
	_want = _now


func set_orbit(turn: float, height: float, distance: float) -> void:
	_want = Vector3(_now.x + wrapf(turn - _now.x, -PI, PI), clampf(height, -0.05, 1.35), distance)


func turn_orbit(turn: float, height: float) -> void:
	_want.x += turn
	_want.y = clampf(_want.y + height, -0.05, 1.35)


func zoom_orbit(factor: float) -> void:
	_want.z = clampf(_want.z * factor, 0.9, 8.0)


## Coupe la vue juste avant la voiture : ni pilier ni mur ne cache le travail.
func _clear_view() -> void:
	var what: Node3D = clear_of if clear_of != null else car
	if what == null or keep_clear.size == Vector3.ZERO:
		return
	var inv := cam.global_transform.affine_inverse() * what.global_transform
	var nearest := INF
	for i in 8:
		nearest = minf(nearest, -(inv * keep_clear.get_endpoint(i)).z)
	cam.near = clampf(nearest - 0.25, 0.08, 6.0)


## Où sera la caméra une fois le mouvement fini.
func goal_position() -> Vector3:
	return focus + Vector3(sin(_want.x) * cos(_want.y), sin(_want.y), cos(_want.x) * cos(_want.y)) * _want.z


func snap() -> void:
	var left := _glide
	_process(100.0)
	_glide = left


## Quitte la vue actuelle en douceur : la prochaine image part d'ici et rejoint le nouveau point de vue.
func glide(seconds: float) -> void:
	_glide_from = cam.global_transform
	_glide_fov = cam.fov
	_glide_time = seconds
	_glide = seconds
	_plain = cam.global_transform


func gliding() -> bool:
	return _glide > 0.0


func _process(delta: float) -> void:
	if _glide > 0.0:
		cam.global_transform = _plain
	_follow(delta)
	if _glide > 0.0:
		_plain = cam.global_transform
		_glide -= delta
		var s := smoothstep(0.0, 1.0, 1.0 - maxf(0.0, _glide) / _glide_time)
		cam.global_transform = _glide_from.interpolate_with(cam.global_transform, s)
		cam.fov = lerpf(_glide_fov, cam.fov, s)


func _follow(delta: float) -> void:
	var stick := Vector2(Plateforme.axis(JOY_AXIS_RIGHT_X), Plateforme.axis(JOY_AXIS_RIGHT_Y))
	if stick.length() > 0.2:
		if mode == "foot":
			yaw -= stick.x * delta * 2.6
			pitch = clampf(pitch - stick.y * delta * 2.0, -1.1, 0.7)
		else:
			_look = Vector2(-stick.x * 2.2, -stick.y * 0.4)
			_idle = 0.0
	cam.h_offset = -1.5 if mode == "menu" else 0.0
	cam.v_offset = 0.0
	cam.near = 0.08
	match mode:
		"atelier":
			var k := 1.0 - exp(-delta * 6.0)
			_now = _now.lerp(_want, k)
			_focus_now = _focus_now.lerp(focus, k)
			cam.global_position = _focus_now + Vector3(sin(_now.x) * cos(_now.y), sin(_now.y), cos(_now.x) * cos(_now.y)) * _now.z
			cam.fov = lens
			cam.look_at(_focus_now)
			var view := get_viewport().get_visible_rect().size
			cam.h_offset = -shift * tan(deg_to_rad(cam.fov * 0.5)) * view.x / maxf(1.0, view.y) * _now.z
			cam.v_offset = -rise * tan(deg_to_rad(cam.fov * 0.5)) * _now.z
			_clear_view()
		"car":
			_update_car(delta)
		"foot":
			_update_foot()
		"menu":
			_orbit += delta * 0.12
			var p := menu_center + Vector3(sin(_orbit) * 6.2, 1.7, cos(_orbit) * 6.2)
			cam.global_position = p
			cam.fov = 55.0
			cam.look_at(menu_center + Vector3(0, 0.55, 0))


func _update_car(delta: float) -> void:
	if car == null:
		return
	_idle += delta
	if _idle > 1.4:
		_look = _look.lerp(Vector2.ZERO, minf(1.0, delta * 2.5))
	var xf := car.global_transform
	var forward := -xf.basis.z
	if car_view >= 2:
		var eye: Vector3 = car.info["eye"] if car_view == 3 else Vector3(0, 1.12, float(car.info["nose_z"]) * 0.42)
		var rot := Basis(Vector3.UP, _look.x) * Basis(Vector3.RIGHT, _look.y - 0.055)
		cam.global_transform = Transform3D((xf.basis * rot).orthonormalized(), xf * eye)
		cam.fov = 66.0 if car_view == 3 else 72.0
		return
	forward.y = 0.0
	forward = forward.normalized()
	var vel := car.linear_velocity
	vel.y = 0.0
	var dir := forward
	if vel.length() > 4.0 and vel.normalized().dot(forward) > 0.2:
		dir = forward.slerp(vel.normalized(), 0.4).normalized()
	# la caméra pivote avec un léger retard, recule à l'accélération et avance au freinage
	if _dir == Vector3.ZERO or _dir.dot(dir) < -0.95 or delta > 1.0:
		_dir = dir
	_dir = _dir.slerp(dir, 1.0 - exp(-delta * 6.5)).normalized()
	var pull := (vel - _before).dot(forward) / maxf(delta, 0.001)
	_before = vel
	_push = lerpf(_push, clampf(pull * 0.055, -0.35, 0.45), minf(1.0, delta * 3.0))
	var pace := clampf(vel.length() / 45.0, 0.0, 1.0)
	var distance := (5.0 if car_view == 0 else 3.9) + _push + pace * 0.5
	var height := (1.42 if car_view == 0 else 1.12) + pace * 0.10
	_base.y = xf.origin.y if absf(_base.y - xf.origin.y) > 1.5 or delta > 1.0 else lerpf(_base.y, xf.origin.y, 1.0 - exp(-delta * 14.0))
	_base.x = xf.origin.x
	_base.z = xf.origin.z
	var back := (-_dir).rotated(Vector3.UP, _look.x)
	var anchor := _base + Vector3.UP * 1.0
	var goal := _base + back * distance + Vector3.UP * clampf(height - _look.y * 3.0, 0.4, 4.0)
	cam.global_position = _ray(anchor, goal)
	cam.look_at(_base + Vector3.UP * 0.92 - back * 1.6)
	cam.fov = lerpf(cam.fov, 60.0 + pace * 17.0, minf(1.0, delta * 3.0))


func _update_foot() -> void:
	if person == null:
		return
	person.camera_yaw = yaw
	var rot := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	cam.fov = 72.0 / zoom
	cam.near = 3.0 if zoom > 1.0 else 0.08     # la longue-vue passe par-dessus le garde-corps
	person.body.visible = foot_view == 0
	if foot_view == 1:
		cam.global_transform = Transform3D(rot, person.global_position + Vector3(0, person.body.eye_height(), 0))
		return
	var pivot := person.global_position + Vector3(0, person.body.eye_height() - 0.12, 0)
	var goal := pivot + rot * Vector3(0.38, 0.12, 2.7)
	cam.global_position = _ray(pivot, goal)
	cam.global_transform.basis = rot
