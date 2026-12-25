class_name StreetCars
extends Node3D
## Voitures des habitants, garées dans le village. Immobiles tant qu'on les laisse tranquilles ;
## bousculées, elles glissent, se cabossent et leur alarme se déclenche.

signal knocked(car: StreetCar, strength: float)
signal settled(index: int)               # une voiture bousculée vient de s'immobiliser

## [x, z, cap en degrés, modèle, état]
const SPOTS := [
	[24.5, 43.6, 0.0, "berline", 0.8], [27.4, 43.4, 180.0, "griffe", 0.95],
	[62.5, 29.0, 90.0, "sechs", 0.85], [62.6, 69.0, -90.0, "moineau", 0.6], [14.2, 60.2, 180.0, "kompakt", 0.6],
	[39.0, 60.0, 0.0, "tsubame", 0.9], [-16.4, 42.4, 178.0, "fourgon", 0.8]]

## Celles de la rue principale se garent devant les maisons dont le trottoir est pavé.
const STREET := [["citadine", 0.75, 0.10], ["fourgon", 0.55, 0.45], ["kompakt", 0.9, 0.85]]

var world: World
var player: GameCar
var cars: Array = []
var _todo: Array = []


func setup(w: World) -> void:
	world = w
	_todo = SPOTS.duplicate()
	for k in STREET.size():
		if world.parking.is_empty():
			break
		var place: Vector2 = world.parking[int(STREET[k][2] * (world.parking.size() - 1) + 0.5)]
		_todo.append([place.x, place.y, 90.0 if k % 2 == 0 else -90.0, STREET[k][0], STREET[k][1]])


func _process(_delta: float) -> void:
	if _todo.is_empty():
		set_process(false)
		return
	var spot: Array = _todo.pop_front()
	var car := StreetCar.new()
	add_child(car)
	seed(hash([Traffic.today(), spot[0], spot[1]]))    # la même voiture chez tous les joueurs
	car.setup(spot[3], spot[4])
	randomize()
	car.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(spot[2])), Vector3(spot[0], world.ground_at(spot[0], spot[1]) + 0.05, spot[1]))
	car.knocked.connect(func(strength: float): knocked.emit(car, strength))
	car.settled.connect(func(): settled.emit(cars.find(car)))
	cars.append(car)


func _physics_process(delta: float) -> void:
	if player == null:
		return
	var at := player.global_position
	var speed := player.linear_velocity.length()
	for car: StreetCar in cars:
		car.watch(at, speed, delta)


class StreetCar:
	extends RigidBody3D
	signal knocked(strength: float)
	signal settled
	var info := {}
	var model: CarModel
	var _last := Vector3.ZERO
	var _calm := 0.0
	var _alarm := 0.0
	var _quiet := 0.0
	var _home := Vector3.INF
	var _horn: AudioStreamPlayer3D

	func setup(id: String, cond: float) -> void:
		info = Data.CARS[id]
		add_to_group("roulants")
		collision_layer = 2 | GameCar.LOCAL
		collision_mask = 1 | 2
		freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		freeze = true
		mass = float(info["mass"])
		var grip := PhysicsMaterial.new()
		grip.friction = 0.72                       # frein à main serré
		physics_material_override = grip
		center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		center_of_mass = Vector3(0, 0.45, 0)
		var used := State.used_car(id, cond)
		var look := State.entry_look(used)
		look["rust"] = minf(look["rust"], 0.3)
		model = CarModel.new()
		add_child(model)
		var slots: Dictionary = used["slots"]
		for slot in slots:
			if slots[slot] == null and not slot in ["turbo", "spoiler"]:
				slots[slot] = State.make_part(slot, "std", 0.7)
		model.setup(id, slots, look, used["impacts"])
		model.add_static_wheels(randf_range(-0.12, 0.12))
		for p in model.wheel_positions():
			var ball := SphereShape3D.new()
			ball.radius = float(info["tire_radius"])
			_shape(ball, p + Vector3(0, float(info["tire_radius"]), 0))
		var box: Vector3 = info["box"]
		var hull := BoxShape3D.new()
		hull.size = box
		_shape(hull, Vector3(0, 0.27 + box.y * 0.5, 0))
		var top := BoxShape3D.new()
		var roof: float = float(info["height"]) - float(info["belt"])
		top.size = Vector3(box.x * 0.76, roof, box.z * 0.42)
		_shape(top, Vector3(0, float(info["belt"]) + roof * 0.5 - 0.02, float(info["cowl"][1]) + box.z * 0.30))
		add_child(Graphics.under_shadow(float(info["width"]), float(info["length"])))
		Graphics.set_moving(self)
		model.lighten(0.64, 0.45)
		_horn = AudioStreamPlayer3D.new()
		_horn.stream = Son.stream("klaxon")
		_horn.bus = "Voitures"
		_horn.unit_size = 9.0
		_horn.max_distance = 140.0
		_horn.volume_db = -5.0
		_horn.position.y = 0.6
		add_child(_horn)
		model.set_process(false)

	func _shape(shape: Shape3D, at: Vector3) -> void:
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = at
		add_child(cs)

	## Poussée loin de sa place : les autres conducteurs doivent la contourner.
	func strayed() -> bool:
		return _home.is_finite() and global_position.distance_to(_home) > 1.2

	## Bousculée chez un ami : elle prend ici la même place.
	func mirror(t: Transform3D, at_once := false) -> void:
		if not freeze or t.origin.distance_to(global_position) > 60.0:
			return
		if not _home.is_finite():
			_home = global_position
		global_transform = t if at_once else global_transform.interpolate_with(t, 0.5)
		if _alarm <= 0.0 and _quiet <= 0.0 and not at_once:
			_quiet = 20.0
			_alarm = 11.0
			model.blinker = 2
			model.set_process(true)

	## Libre de bouger quand quelqu'un arrive dessus, figée le reste du temps.
	func watch(who: Vector3, speed: float, delta: float) -> void:
		if _alarm > 0.0:
			_alarm -= delta
			var on := fmod(_alarm, 0.9) > 0.45 and _alarm > 0.0
			if on != _horn.playing:
				_horn.playing = on
			if _alarm <= 0.0:
				model.blinker = 0
				model.set_process(false)
		_quiet -= delta
		var d := global_position.distance_to(who)
		if freeze:
			if speed > 0.3 and d < float(info["half_length"]) + 3.2 + speed * 0.12:
				if not _home.is_finite():
					_home = global_position
				freeze = false
				sleeping = false
				_last = Vector3.ZERO
				_calm = 0.0
			return
		var dv := linear_velocity - _last
		_last = linear_velocity
		dv.y *= 0.3
		if dv.length() > 0.9:
			var inv := global_transform.affine_inverse()
			var at := inv * who
			var w := float(info["width"]) * 0.5
			var h := float(info["half_length"])
			at = Vector3(clampf(at.x, -w, w), 0.6, clampf(at.z, -h, h))
			if absf(at.x) < w * 0.95 and absf(at.z) < h * 0.95:
				at.z = signf(at.z) * h
			var strength := dv.length()
			model.add_impact(at, (global_basis.inverse() * dv).normalized(), clampf((strength - 0.6) * 0.016, 0.01, 0.18), clampf(0.3 + strength * 0.03, 0.34, 0.8))
			Son.play_at("choc_%s_%d" % ["leger" if strength < 3.0 else ("moyen" if strength < 7.0 else "fort"), randi() % 3], global_position + Vector3(0, 0.6, 0))
			if _quiet <= 0.0:
				_quiet = 4.0
				_alarm = 11.0
				model.blinker = 2
				model.set_process(true)
				knocked.emit(strength)
		if linear_velocity.length() < 0.08 and angular_velocity.length() < 0.08 and (d > float(info["half_length"]) + 5.0 or speed < 0.2):
			_calm += delta
			if _calm > 0.6:
				freeze = true
				settled.emit()
		else:
			_calm = 0.0
