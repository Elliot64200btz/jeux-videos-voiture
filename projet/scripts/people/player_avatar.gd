class_name PlayerAvatar
extends CharacterBody3D
## Le joueur à pied : marche, course, saut, franchissement d'un obstacle en s'aidant des mains. Un script peut aussi le
## conduire (go_to, go_along, jump) : montée en voiture, scène de film, fuite.

signal arrived(how: int)                    # fin de go_to : REACHED, GAVE_UP (le joueur a repris la main) ou BLOCKED

enum { REACHED, GAVE_UP, BLOCKED }

const WALK := 2.0
const RUN := 4.8
const LIFT := 3.3                           # vitesse d'appel : 0,55 m de haut
const REST := 0.30                          # temps au sol entre deux sauts
const LOW := 0.48                           # en dessous, un simple saut suffit
const HIGH := 1.20                          # obstacle le plus haut

var body: Humanoid
var camera_yaw := 0.0
var enabled := true
var burden := 0.0                        # poids porté, de 0 à 1 : on marche moins vite
var act := 0                                # ce que les amis voient (voir Moves.replay)

var _stride := 0.0
var _path: Array[Vector3] = []
var _path_run := false
var _path_time := 0.0
var _asked := false                         # saut demandé par un script
var _grounded := 1.0                        # secondes passées au sol
var _air := 0.0
var _fall := 0.0
var _appel := -1.0                          # appel du saut en cours : secondes restantes
var _safe := Vector3.INF                    # dernier sol ferme
var _climb: Motion
var _climb_at := Transform3D.IDENTITY
var _climb_t := 0.0
var _climb_speed := 0.0


func _ready() -> void:
	collision_layer = 4
	collision_mask = 1 | 2
	floor_snap_length = 0.35
	var shape := CapsuleShape3D.new()
	shape.radius = 0.28
	shape.height = 1.7
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = 0.87
	add_child(cs)


func setup(look: Dictionary) -> void:
	if body == null:
		body = Humanoid.new()
		add_child(body)
	body.build(look)
	body.fit_shoes()
	body.ignored = [get_rid()]
	body.gait.planted = true


func set_active(on: bool) -> void:
	stop()
	visible = on
	process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	collision_layer = 4 if on else 0
	collision_mask = 1 | 2 if on else 0
	velocity = Vector3.ZERO
	act = 0
	_climb = null
	_appel = -1.0
	_air = 0.0
	if on and body != null:
		body.gait.airborne = false
		body.gait.planted = true


# --- Conduit par un script -------------------------------------------------------------------------------

## Va jusqu'à ce point, en marchant ou en courant ; émet « arrived ». Le joueur qui touche au stick reprend la main.
func go_to(point: Vector3, running := false, seconds := 6.0) -> void:
	go_along([point], running, seconds)


func go_along(points: Array[Vector3], running := false, seconds := 6.0) -> void:
	_path = points.duplicate()
	_path_run = running
	_path_time = seconds


func going() -> bool:
	return not _path.is_empty()


func stop(how := GAVE_UP) -> void:
	if going():
		_path.clear()
		arrived.emit(how)


## Saute, ou franchit l'obstacle qui est devant.
func jump() -> void:
	_asked = true


## Se relève après s'être extrait d'une voiture retournée.
func crawl_out() -> void:
	body.gait.perform(Moves.crawl(), 0.01, 0.35)
	act = 5
	_appel = -1.0
	_grounded = -1.4


# --- À chaque pas ------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _climb != null:
		_follow_climb(delta)
		return
	var dir := _wish(delta)
	if process_mode == Node.PROCESS_MODE_DISABLED:    # arrivé à la portière : il vient de monter en voiture
		return
	var running := _path_run if going() else Input.is_action_pressed("run")
	if act == 5:                                # il se relève
		dir = Vector3.ZERO
		if not body.gait.busy():
			act = 0
	var target := dir * (RUN if running else WALK) * lerpf(1.0, 0.5, burden)
	var press := _asked or (enabled and not going() and Input.is_action_just_pressed("jump"))
	_asked = false
	var flat := Vector2(velocity.x, velocity.z)
	var want := Vector2(target.x, target.z)
	if is_on_floor():
		if _air > 0.12:
			_touch_down(flat.length())
		_air = 0.0
		_fall = 0.0
		_grounded += delta
		if _appel < 0.0:
			velocity.y = 0.0
			if act in [1, 2, 3, 4] and _grounded > 0.25:
				act = 0
			flat = flat.move_toward(want, delta * (11.0 if want.length() > 0.1 else 9.0))
			if press and _grounded > REST:
				_take_off(dir, flat.length())
			if get_floor_normal().y > 0.7 and _grounded > 0.5:
				_safe = global_position
		else:
			_appel -= delta
			if _appel < 0.0:
				_leave_ground(Moves.hop(), 1)
	else:
		_air += delta
		_grounded = minf(_grounded, 0.0)
		velocity.y -= 9.8 * delta
		_fall = maxf(_fall, -velocity.y)
		flat = flat.move_toward(want.limit_length(maxf(flat.length(), WALK)), delta * (3.5 if want.length() > 0.1 else 0.8))
		if _air > 0.22 and not body.gait.airborne:
			body.gait.airborne = true
			body.gait.perform(Moves.hop(), 0.25, 0.15, false, true)
			body.gait.clock = 0.34
			act = 1
		if _air > 4.0 and _safe != Vector3.INF:      # tombé hors du monde
			global_position = _safe + Vector3.UP * 0.1
			velocity = Vector3.ZERO
			flat = Vector2.ZERO
			_air = 0.0
	velocity.x = flat.x
	velocity.z = flat.y
	if _climb != null:
		return
	move_and_slide()
	if dir.length() > 0.1:
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * (10.0 if is_on_floor() else 3.0)))
	var pace := Vector2(velocity.x, velocity.z).length()
	body.animate(pace, delta)
	body.gait.feel(delta)
	if not is_on_floor():
		return
	_stride += pace * delta
	if _stride > (1.15 if pace > 3.0 else 0.72):
		_stride = 0.0
		Son.step(_ground(), global_position, pace > 3.0)


## Direction voulue, par le joueur ou par le chemin à suivre.
func _wish(delta: float) -> Vector3:
	var input := Vector2.ZERO
	if enabled:
		input = Vector2(Input.get_action_strength("right") - Input.get_action_strength("left"),
			Input.get_action_strength("move_back") - Input.get_action_strength("move_forward"))
	if going():
		if input.length() > 0.5:
			stop()
		else:
			_path_time -= delta
			var to := _path[0] - global_position
			to.y = 0.0
			if to.length() < (0.12 if _path.size() == 1 else 0.40):
				_path.pop_front()
				if _path.is_empty():
					arrived.emit(REACHED)
				return Vector3.ZERO if _path.is_empty() else to.normalized()
			if _path_time <= 0.0:
				stop(BLOCKED)
				return Vector3.ZERO
			var last := _path.size() == 1
			return to.normalized() * (clampf(to.length() * (1.4 if _path_run else 2.5), 0.16, 1.0) if last else 1.0)
	var dir := Basis(Vector3.UP, camera_yaw) * Vector3(input.x, 0, input.y)
	return dir.normalized() if dir.length() > 1.0 else dir


# --- Saut ------------------------------------------------------------------------------------------------------

func _take_off(dir: Vector3, pace: float) -> void:
	body.stop_gesture()
	var forward := dir.normalized() if dir.length() > 0.1 else -body.global_basis.z
	if _start_climb(forward, pace):
		return
	if pace > 2.6:
		var foot := body.leading_foot()
		_leave_ground(Moves.stride(foot), 2 + foot)
	else:
		_appel = 0.09
		body.gait.perform(Moves.crouch(), 0.06, 0.10, false, true)
		act = 1


func _leave_ground(m: Motion, code: int) -> void:
	velocity.y = LIFT
	_grounded = 0.0
	_appel = -1.0
	act = code
	body.gait.airborne = true
	body.gait.perform(m, 0.07, 0.15, false, true)
	Son.step(_ground(), global_position, true)


func _touch_down(pace: float) -> void:
	_grounded = 0.0
	body.gait.airborne = false
	var deep := clampf((_fall - 2.2) / 6.0, 0.0, 1.0)
	if _fall < 1.6 and act == 0:
		body.gait.finish(0.12)
		return
	var ground := _ground()
	Son.step(ground, global_position, true)
	Son.play_at("pas_%s_%d" % [ground, randi() % 4], global_position, -3.0 + deep * 5.0, 0.82)
	if pace > 2.6:
		body.land_on(1 - maxi(0, act - 2) if act in [2, 3] else Posture.LEFT)
	act = 4
	body.gait.perform(Moves.land(deep, pace > 1.2), 0.05, 0.22)


# --- Franchissement --------------------------------------------------------------------------------------------

## Cherche une arête à portée de main devant lui ; monte dessus, ou passe par-dessus si elle est étroite.
func _start_climb(forward: Vector3, pace: float) -> bool:
	var space := get_world_3d().direct_space_state
	var near := INF
	var wall := {}
	for height: float in [0.30, 0.50, 0.70, 0.90, 1.05]:
		var from := global_position + Vector3.UP * height
		var hit := _ray(space, from, from + forward * (0.95 + pace * 0.10))
		if hit and absf((hit["normal"] as Vector3).y) < 0.75 and from.distance_to(hit["position"]) < near:
			near = from.distance_to(hit["position"])
			wall = hit
	if wall.is_empty():
		return false
	var inward: Vector3 = -(wall["normal"] as Vector3)
	inward.y = 0.0
	inward = inward.normalized()
	if inward.dot(forward) < 0.6:
		return false
	var z0: float = ((wall["position"] as Vector3) - global_position).dot(inward)
	var edge := global_position + inward * z0
	var down := _ray(space, edge + inward * 0.16 + Vector3.UP * 1.5, edge + inward * 0.16 + Vector3.UP * 0.2)
	if down.is_empty() or (down["normal"] as Vector3).y < 0.7:
		return false
	var top: float = (down["position"] as Vector3).y
	var h := top - global_position.y
	if h < LOW or h > HIGH or not _ray(space, global_position + Vector3.UP * 1.42, edge + inward * 0.3 + Vector3(0, 1.42, 0)).is_empty():
		return false
	edge.y = top
	var place := Transform3D(Basis.looking_at(inward, Vector3.UP), edge)
	var u := body.gait.unit
	var narrow := 0.0
	var low := 0.0
	if pace > 2.6:                                # en courant, un obstacle étroit se passe d'un bond
		for d: float in [0.2, 0.4, 0.6]:
			var behind := _ray(space, edge + inward * (d + 0.55) + Vector3.UP * 0.5, edge + inward * (d + 0.55) + Vector3.DOWN * 1.6)
			var over := _ray(space, edge + inward * d + Vector3.UP * 0.5, edge + inward * d + Vector3.DOWN * 0.3)
			if over.is_empty() and behind and (behind["position"] as Vector3).y < top - 0.35:
				narrow = d
				low = (behind["position"] as Vector3).y - top
				break
	if narrow > 0.0 and _free(place * Vector3(0, low + 0.03, -narrow - 0.78)):
		_climb = Moves.vault(h, z0, narrow, low, u)
		_climb_speed = 3.4
		act = 80 + roundi(h * 20.0)
	elif _free(place * Vector3(0, 0.03, -0.36)):
		_climb = Moves.climb(h, z0, u)
		_climb_speed = 0.6
		act = 40 + roundi(h * 20.0)
	else:
		return false
	_climb_at = place
	_climb_t = 0.0
	body.gait.airborne = true
	body.gait.perform_at(_climb, place, 0.10, 0.20)
	Son.step(_ground(), global_position, true)
	return true


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, 1 | 2)
	q.exclude = [get_rid()]
	return space.intersect_ray(q)


## Y a-t-il la place de tenir debout ici ?
func _free(at: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.radius = 0.25
	shape.height = 1.55
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(), at + Vector3.UP * 0.86)
	q.collision_mask = 1 | 2
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _follow_climb(delta: float) -> void:
	_climb_t += delta
	var root := _climb.at("racine", _climb_t)
	global_position = _climb_at * Vector3(root[0], root[1], root[2])
	body.rotation.y = lerp_angle(body.rotation.y, _climb_at.basis.get_euler().y, minf(1.0, delta * 14.0))
	body.animate(0.0, delta)
	if _climb_t < _climb.length:
		return
	_climb = null
	var ahead := -_climb_at.basis.z * _climb_speed
	velocity = Vector3(ahead.x, 0, ahead.z)
	_grounded = 0.0
	_air = 0.0
	act = 0
	body.gait.airborne = false
	body.gait.finish(0.22)
	Son.step(_ground(), global_position, true)


## Nature du sol sous les pieds, pour le bruit des pas.
func _ground() -> String:
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var o := c.get_collider() as Node
		if o != null and c.get_normal().y > 0.6:
			if o.is_in_group("Grass") or o.is_in_group("Dirt"):
				return "herbe"
			return "beton" if absf(global_position.x + 80.0) < 17.0 and absf(global_position.z - 45.0) < 22.0 else "bitume"
	return "bitume"
