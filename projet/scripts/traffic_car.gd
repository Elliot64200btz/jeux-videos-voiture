class_name TrafficCar
extends RigidBody3D
## Voiture de la circulation : guidée sur sa file tant que tout va bien, objet physique dès qu'on la touche.

var car_id := ""
var info := {}
var model: CarModel
var half := Vector2(0.85, 2.0)          # demi-largeur, demi-longueur
var mode := "off"                       # off, drive, free, crashed, back ; remote : conduite par l'ordinateur d'un ami

# file suivie
var pts := PackedVector3Array()
var lims := PackedFloat32Array()        # vitesse conseillée à chaque point
var dist := PackedFloat32Array()        # distance parcourue à chaque point
var marks: Array = []                   # carrefours à venir
var s := 0.0
var index := 0
var next_edge := ""
var next_forward := true

# conduite
var v := 0.0
var acc := 0.0
var side := 0.0                         # écart latéral par rapport à la file (négatif = à gauche)
var side_goal := 0.0
var passing := false
var over: Node3D                        # celui qu'on double
var aside := -4.0                       # file utilisée pour passer (négatif = à gauche)
var retreat := false                    # dépassement abandonné : freine puis se rabat derrière
var lean := 0.0
var back_up := 0.0                      # mètres de marche arrière restants
var wait := 0.0
var blocked := 0.0
var stuck := 0.0
var stopped_at := -1.0
var think := 0.0

# caractère
var hurry := 1.0
var gap_time := 1.5
var comfort := 2.4
var patience := 4.0

var hit_time := 0.0
var calm := 0.0
var last_velocity := Vector3.ZERO
var from := Transform3D.IDENTITY
var lit := false

# entre amis (voir TrafficShare)
var cast := 0                           # numéro du modèle : même voiture et même conducteur chez tout le monde
var tag := 0                            # numéro de cette voiture dans la partie
var epoch := 0                          # combien de fois elle a changé de main
var keeper := 0                         # joueur qui la conduit ; 0 : cet ordinateur
var news: Array = []                    # dernières nouvelles : [heure, place, orientation, vitesse, rotation]
var lost_at := -10000.0                 # heure à laquelle un ami me l'a prise des mains
var told_brake := false
var told_back := false
var turning := 0.0                      # vitesse de rotation (rad/s)

var _wheels: Array = []
var _spin := 0.0
var _engine: AudioStreamPlayer3D
var _rolling: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D
var _horn_time := 0.0
var _flash := 0.0
var _base_rpm := 2400.0
var _shapes: Array = []
var _pitch := 0.0
var _roll := 0.0
var _slip := PhysicsMaterial.new()


func setup(id: String, look: Dictionary, person: Dictionary) -> void:
	car_id = id
	info = Data.CARS[id]
	half = Vector2(float(info["width"]) * 0.5, float(info["half_length"]))
	collision_layer = 2 | GameCar.LOCAL
	collision_mask = 1 | 2
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	freeze = true
	mass = float(info["mass"]) + 80.0
	_slip.friction = 0.05
	physics_material_override = _slip
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.45, 0)
	model = CarModel.new()
	add_child(model)
	var slots := {}
	for slot in Data.car_slots(id):
		slots[slot] = null if slot in ["turbo", "spoiler"] else State.make_part(slot, "std", 1.0)
	if info.get("spoiler", false):
		slots["spoiler"] = State.make_part("spoiler", "std", 1.0)
	model.setup(id, slots, look, [])
	for p in model.wheel_positions():
		var pivot := Node3D.new()
		pivot.position = p + Vector3(0, float(info["tire_radius"]), 0)
		add_child(pivot)
		pivot.add_child(model.make_wheel(signf(p.x)))
		_wheels.append(pivot)
		var ball := SphereShape3D.new()
		ball.radius = float(info["tire_radius"]) * 0.96
		_shape(ball, pivot.position)
	var box: Vector3 = info["box"]
	var hull := BoxShape3D.new()
	hull.size = box
	_shape(hull, Vector3(0, 0.27 + box.y * 0.5, 0))
	var top := BoxShape3D.new()
	var roof: float = float(info["height"]) - float(info["belt"])
	top.size = Vector3(box.x * 0.74, roof, box.z * 0.4)
	_shape(top, Vector3(0, float(info["belt"]) + roof * 0.5 - 0.02, float(info["cowl"][1]) + box.z * 0.30))
	var driver := Humanoid.new()
	model.add_child(driver)
	driver.build(person)
	driver.drive(model)
	for mesh in driver.find_children("*", "GeometryInstance3D", true, false):
		mesh.visibility_range_end = 26.0
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	Graphics.set_moving(self)
	Graphics.set_inside(driver)
	model.lighten(0.78, 0.6, _wheels)
	add_child(Graphics.under_shadow(half.x * 2.0, half.y * 2.0))
	var family: String = info.get("sound", "petit4")
	_base_rpm = EngineAudio.RPMS[family][2]
	_engine = _voice("moteur_%s_std_2c" % family, 5.0, 95.0)
	_rolling = _voice("roulement", 6.0, 80.0)
	_horn = _voice("klaxon", 14.0, 160.0)
	show_at(false)


func _shape(shape: Shape3D, at: Vector3) -> void:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = at
	add_child(cs)
	_shapes.append(cs)


func _voice(sound: String, unit: float, far: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = Son.stream(sound)
	p.unit_size = unit
	p.max_distance = far
	p.bus = "Voitures"
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	p.position.y = 0.5
	add_child(p)
	return p


func show_at(on: bool) -> void:
	visible = on
	for cs in _shapes:
		cs.set_deferred("disabled", not on)
	if not on:
		mode = "off"
		keeper = 0
		tag = 0
		news = []
		freeze = true
		global_position = Vector3(0, -400, 0)
		_engine.stop()
		_rolling.stop()
		_horn.stop()


func honk(seconds: float) -> void:
	_horn_time = maxf(_horn_time, seconds)


func flash(seconds := 0.9) -> void:
	_flash = maxf(_flash, seconds)


func honking() -> bool:
	return _horn_time > 0.0


func flashing() -> bool:
	return _flash > 0.0


func braking() -> bool:
	return told_brake if mode == "remote" else acc < -0.7 or (v < 0.4 and mode == "drive")


## Point de la file à la distance "at", décalé de "shift" vers la droite.
func point_at(at: float, shift: float, from_index := -1) -> Vector3:
	var i := index if from_index < 0 else from_index
	while i < pts.size() - 2 and dist[i + 1] < at:
		i += 1
	while i > 0 and dist[i] > at:
		i -= 1
	var a := pts[i]
	var b := pts[i + 1]
	var t := clampf((at - dist[i]) / maxf(dist[i + 1] - dist[i], 0.01), -1.0, 2.0)
	var p := a.lerp(b, t)
	if absf(shift) > 0.01:
		var d := b - a
		p += Vector3(-d.z, 0, d.x).normalized() * shift
	return p


## Place exacte sur la route : essieu avant et essieu arrière suivent la file.
func pose() -> Transform3D:
	var front: float = info["front_axle"]
	var rear: float = float(info["wheelbase"]) - front
	var a := point_at(s + front, side + lean * 0.42)      # l'avant braque le premier
	var b := point_at(s - rear, side)
	var d := (a - b).normalized()
	return Transform3D(Basis.looking_at(d, Vector3.UP), b + d * rear)


func advance(delta: float) -> void:
	lean = move_toward(lean, clampf(side_goal - side, -1.0, 1.0) * clampf(v / 4.0, 0.0, 1.0), delta * 1.8)
	while index < pts.size() - 2 and dist[index + 1] < s:
		index += 1
	_settle(pose(), delta)


## Conduite par un ami : elle va où il le dit.
func follow(t: Transform3D, speed: Vector3, delta: float) -> void:
	var was := v
	v = -speed.dot(t.basis.z)
	acc = lerpf(acc, clampf((v - was) / maxf(delta, 0.001), -8.0, 3.5), 0.1)
	_settle(t, delta)


func _settle(t: Transform3D, delta: float) -> void:
	var turn := wrapf(t.basis.get_euler().y - global_basis.get_euler().y, -PI, PI) / maxf(delta, 0.001)
	turning = lerpf(turning, turn, 0.3)
	global_transform = t
	_pitch = lerpf(_pitch, clampf(-acc * 0.0075, -0.03, 0.035), minf(1.0, delta * 5.0))
	_roll = lerpf(_roll, clampf(-turn * v * 0.0055, -0.05, 0.05), minf(1.0, delta * 5.0))
	model.rotation = Vector3(_pitch, 0, _roll)
	_spin -= v / float(info["tire_radius"]) * delta
	var steer := clampf(atan2(turn * float(info["wheelbase"]), maxf(v, 2.0)), -0.6, 0.6)
	for i in 4:
		_wheels[i].basis = Basis(Vector3.UP, steer if i < 2 else 0.0) * Basis(Vector3.RIGHT, _spin)


func update_life(delta: float, listener: Vector3) -> void:
	_flash -= delta
	model.set_signals(lit != (_flash > 0.0 and fmod(_flash, 0.3) > 0.15), braking(), told_back if mode == "remote" else back_up > 0.0)
	_horn_time -= delta
	if (_horn_time > 0.0) != _horn.playing:
		_horn.playing = _horn_time > 0.0
	var near := global_position.distance_to(listener) < 95.0
	if near != _engine.playing:
		_engine.playing = near
		_rolling.playing = near
	if not near:
		return
	var low := 0.0
	var rpm := 900.0
	for top in [8.0, 14.0, 21.0, 30.0, 60.0]:
		if v < top:
			rpm = lerpf(1500.0 if low > 0.0 else 900.0, 3100.0, (v - low) / (top - low))
			break
		low = top
	_engine.pitch_scale = clampf(rpm / _base_rpm, 0.3, 2.0)
	_engine.volume_db = -13.0 + clampf(acc, 0.0, 2.0) * 3.0 + v * 0.10
	_rolling.volume_db = linear_to_db(clampf(v / 28.0, 0.0, 1.0) * 0.55 + 0.0001)
	_rolling.pitch_scale = 0.75 + v * 0.014


## Le joueur arrive au contact : la voiture devient un objet physique, à la même vitesse.
func release() -> void:
	mode = "free"
	calm = 0.0
	_slip.friction = 0.05
	freeze = false
	linear_velocity = -global_basis.z * v
	last_velocity = linear_velocity
	sleeping = false


func crash(dv: Vector3, other: Vector3) -> float:
	var strength := dv.length()
	var inv := global_transform.affine_inverse()
	var at := inv * other
	var w := half.x
	var h := half.y
	at = Vector3(clampf(at.x, -w, w), 0.6, clampf(at.z, -h, h))
	if absf(at.x) < w * 0.95 and absf(at.z) < h * 0.95:
		at.z = signf(at.z) * h
	model.add_impact(at, (global_basis.inverse() * dv).normalized(), clampf((strength - 1.0) * 0.013, 0.01, 0.17), clampf(0.3 + strength * 0.03, 0.34, 0.8))
	mode = "crashed"
	hit_time = 0.0
	v = 0.0
	acc = 0.0
	_slip.friction = 0.9
	model.blinker = 2
	return strength
