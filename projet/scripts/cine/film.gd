class_name CineFilm
extends Node3D
## Rejoue des cascades enregistrées (CineTake) devant des caméras de cinéma : rails, travellings, vues embarquées, ralentis.
## Les voitures sont celles du jeu : mêmes modèles, mêmes dégâts, mêmes sons, même fumée. Le film avance en vraies secondes.
##
## Un plan : {"act", "at" (instant de la cascade), "for" (secondes à l'écran), "speed" (1 normal, 0,2 ralenti, ou [début, fin]),
##   "cam" (nom d'un mouvement ci-dessous) et ses réglages : "pos", "look", "fov", "on" (voiture visée), "shake"…}
## Une valeur donnée deux fois, [a, b], passe de l'une à l'autre pendant le plan.

signal finished

const TICKS := 120

var world: World
var shots: Array = []
var acts := {}                           # nom -> {"hour", "sky", "take" (nom du fichier), "cast" (préfixe des voitures)…}
var cam: Camera3D
var lens: CameraAttributesPractical
var clock := 0.0                         # secondes de film
var index := -1
var time := 0.0                          # instant de la cascade en cours
var running := false
var soundtrack: AudioStreamPlayer        # le montage suit la musique, même si l'ordinateur saute une image

var _takes := {}
var _cars := {}                          # rôle -> GameCar
var _roles := {}                         # acte -> [GameCar, …] dans l'ordre de la cascade
var _next := {}                          # acte -> prochain événement à jouer
var _act := ""
var _shot_time := 0.0
var _paths := {}                         # acte -> trajectoires lissées, pour les caméras
var _noise := FastNoiseLite.new()
var _drivers := {}
var _aim := Vector3.INF
var _sounds: Array = []                  # effets posés sur les pistes de son
var _bolts: Array = []
var _shake := 0.0
var _sky_wait := 0
var _light := 1.0                        # exposition voulue par l'acte
var _rim: OmniLight3D                    # projecteur de cinéma : détache la voiture du noir
var _fill: OmniLight3D
var cues: Array = []                     # [seconde du film, sorte, force] : la musique tombe dessus


func setup(owner_world: World) -> void:
	world = owner_world
	process_priority = -50                # avant les voitures et l'image
	_noise.frequency = 1.0
	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 12000.0
	lens = CameraAttributesPractical.new()
	cam.attributes = lens
	add_child(cam)
	_rim = _projector(Color(0.62, 0.74, 1.0), 20.0)
	_fill = _projector(Color(0.80, 0.86, 1.0), 14.0)


func _projector(color: Color, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.omni_range = reach
	l.omni_attenuation = 0.8
	l.light_size = 0.6
	l.light_volumetric_fog_energy = 0.0   # lampe de cinéma : elle éclaire la voiture, pas la pluie
	l.light_specular = 0.0                # sinon la route mouillée et chaque pli de tôle renvoient une tache blanche
	l.shadow_enabled = false
	l.light_energy = 0.0
	l.visible = false
	add_child(l)
	return l


# --- Préparation -------------------------------------------------------------------------------

## Charge les cascades et construit les voitures, une par image pour que l'écran d'attente vive encore.
func load_cast() -> void:
	for a: String in acts:
		var act: Dictionary = acts[a]
		if not act.has("take"):
			continue
		var take: CineTake = load("res://assets/cine/%s.res" % act["take"])
		_takes[a] = take
		_roles[a] = []
		for c: Dictionary in take.cars:
			var role := "%s/%s" % [act.get("cast", ""), c["id"]]
			if not _cars.has(role):
				_cars[role] = _build(c)
				_drivers[role] = _seat(_cars[role], _outfit(c["person"], _roles[a].size()))
				await get_tree().process_frame
			_roles[a].append(_cars[role])
		_paths[a] = _smooth(take)
		_next[a] = 0
	for role: String in _cars:
		_show_car(_cars[role], false)


func _build(c: Dictionary) -> GameCar:
	var car := GameCar.new()
	car.wear.held = true                                   # au cinéma, un choc ne met jamais le feu par hasard
	car.configure(c["id"], (c["slots"] as Dictionary).duplicate(true), (c["look"] as Dictionary).duplicate(true), [])
	car.damage_enabled = false
	car.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	car.freeze = true
	add_child(car)
	car.set_physics_process(false)
	car.collision_layer = 0
	car.collision_mask = 0
	car.gravity_scale = 0.0
	car.engine_running = true
	CineTake.wound(car, c.get("wounds", []))
	return car


## Tenue d'un conducteur, selon sa place dans la prise (0 : le héros). À changer par chaque film.
func _outfit(person: Dictionary, _place: int) -> Dictionary:
	return person


func _seat(car: GameCar, person: Dictionary) -> Humanoid:
	var h := Humanoid.new()
	car.add_child(h)
	h.build(person)
	h.drive(car.model, car)
	Graphics.set_inside(h)
	return h


func _show_car(car: GameCar, on: bool) -> void:
	car.visible = on
	car.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


## Trajectoires adoucies sur une demi-seconde : les caméras suivent sans trembler ni prendre de retard.
func _smooth(take: CineTake) -> Array:
	var out: Array = []
	var span := int(take.hz * 0.30)
	for k in take.rows.size():
		var r: PackedFloat32Array = take.rows[k]
		var n := r.size() / CineTake.ROW
		var spots := PackedVector3Array()
		var ways := PackedVector3Array()
		spots.resize(n)
		ways.resize(n)
		var sum := Vector3.ZERO
		var way := Vector3.ZERO
		var count := 0
		var a := 0
		var b := -1
		for i in n:
			while b < mini(n - 1, i + span):
				b += 1
				sum += _at(r, b)
				way += _forward(r, b)
				count += 1
			while a < i - span:
				sum -= _at(r, a)
				way -= _forward(r, a)
				a += 1
				count -= 1
			spots[i] = sum / count
			ways[i] = (way / count).normalized()
		out.append([spots, ways])
	return out


static func _at(r: PackedFloat32Array, i: int) -> Vector3:
	var o := i * CineTake.ROW
	return Vector3(r[o], r[o + 1], r[o + 2])


static func _forward(r: PackedFloat32Array, i: int) -> Vector3:
	var o := i * CineTake.ROW + 3
	return -Basis(Quaternion(r[o], r[o + 1], r[o + 2], r[o + 3]).normalized()).z


# --- Lecture -----------------------------------------------------------------------------------

func length() -> float:
	var out := 0.0
	for s: Dictionary in shots:
		out += float(s["for"])
	return out


func start_time(shot: int) -> float:
	var out := 0.0
	for i in shot:
		out += float(shots[i]["for"])
	return out


func play(from := 0) -> void:
	cam.current = true
	world.weather.camera = cam
	world.weather.running = false
	world.weather._next_bolt = INF
	clock = start_time(from)
	index = from - 1
	running = true
	_begin(from)


func stop() -> void:
	running = false
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = TICKS
	_slow_sounds(1.0)
	if world != null:
		world.environment.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		world.weather.film_exposure = 0.0


func _begin(n: int) -> void:
	index = n
	_shot_time = 0.0
	_aim = Vector3.INF
	var s: Dictionary = shots[n]
	if s["act"] != _act:
		_enter(s["act"])
	time = float(s.get("at", 0.0))
	_bolts = (s.get("bolts", []) as Array).duplicate()
	cam.near = float(s.get("near", 0.05))
	lens.dof_blur_far_enabled = s.has("sharp") and Graphics.level <= Graphics.BALANCED
	if s.has("sharp"):
		lens.dof_blur_far_distance = float(s["sharp"])
		lens.dof_blur_far_transition = float(s.get("soft", float(s["sharp"]) * 1.5))
		lens.dof_blur_amount = float(s.get("blur", 0.06))
	_changed(s)
	_pose_all(0.0)
	_film(0.0, 0.0)


## Lumière, temps, voitures et décor d'un acte.
func _enter(name_: String) -> void:
	for car: GameCar in _roles.get(_act, []):
		if not car in _roles.get(name_, []):
			_show_car(car, false)
	_dress(_act, false)
	_act = name_
	var act: Dictionary = acts[name_]
	# le ciel et ses reflets d'un coup, sans attendre : on change de lieu et d'heure à la coupe
	world.environment.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	_sky_wait = 4
	world.weather.set_hour(float(act.get("hour", 12.0)))
	world.weather.choose(act.get("sky", "clair"), true)
	world.weather._next_bolt = INF
	for car: GameCar in _roles.get(name_, []):
		_show_car(car, true)
	_light = float(act.get("exposure", 1.0))
	_dress(name_, true)


## À compléter par chaque film : figurants, portiques, accessoires d'un acte.
func _dress(_name: String, _on: bool) -> void:
	pass


## À compléter par chaque film : ce qui se passe au début d'un plan.
func _changed(_shot: Dictionary) -> void:
	pass


static func between(v: Variant, k: float) -> Variant:
	return lerp(v[0], v[1], k) if v is Array else v


func _process(delta: float) -> void:
	if not running:
		return
	var real := delta / maxf(Engine.time_scale, 0.0001)
	if soundtrack != null and soundtrack.playing and Engine.get_write_movie_path() == "":
		var late := soundtrack.get_playback_position() + AudioServer.get_time_since_last_mix() - (clock + real)
		real = maxf(0.0, real + (late if absf(late) > 0.35 else clampf(late, -0.004, 0.008)))
	clock += real
	_shot_time += real
	var s: Dictionary = shots[index]
	while _shot_time >= float(s["for"]):
		var over := _shot_time - float(s["for"])
		if index + 1 >= shots.size():
			_pose_all(0.0)
			_film(1.0, real)
			stop()
			finished.emit()
			return
		_begin(index + 1)
		_shot_time = over
		s = shots[index]
	var u := clampf(_shot_time / float(s["for"]), 0.0, 1.0)
	var rate: float = between(s.get("speed", 1.0), smoothstep(0.0, 1.0, u))
	if absf(Engine.time_scale - rate) > 0.001:
		Engine.time_scale = rate
		Engine.physics_ticks_per_second = clampi(int(TICKS / rate), TICKS, 600)
		_slow_sounds(rate)
	time += real * rate
	while not _bolts.is_empty() and _shot_time >= float(_bolts[0]):
		_bolts.pop_front()
		world.weather._bolt = 0.55
		Son.play("tonnerre", -2.0, randf_range(0.9, 1.1), "Ambiance")
	_pose_all(delta)
	_film(u, real)
	# la météo la remet aussi, plus tard dans la même image : sans la prévenir, l'image clignote
	world.weather.film_exposure = lerpf(1.15, 1.75, world.night) * float(s.get("exposure", _light))
	world.environment.tonemap_exposure = world.weather.film_exposure
	_sky_wait -= 1
	if _sky_wait == 0:
		world.environment.sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	Son.set_scene(1.0 if s.get("inside", false) else 0.0, world.night, world.rain)


## Au ralenti, les bruits descendent dans les graves.
func _slow_sounds(rate: float) -> void:
	if _sounds.is_empty():
		if rate > 0.95:
			return
		for bus: String in ["Voitures", "Bruitages"]:
			var fx := AudioEffectPitchShift.new()
			var i := AudioServer.get_bus_index(bus)
			AudioServer.add_bus_effect(i, fx)
			_sounds.append([i, fx])
	for row: Array in _sounds:
		(row[1] as AudioEffectPitchShift).pitch_scale = clampf(lerpf(0.42, 1.0, rate), 0.42, 1.0)
		for k in AudioServer.get_bus_effect_count(row[0]):
			if AudioServer.get_bus_effect(row[0], k) == row[1]:
				AudioServer.set_bus_effect_enabled(row[0], k, rate < 0.95)


func _exit_tree() -> void:
	stop()
	for row: Array in _sounds:
		for k in range(AudioServer.get_bus_effect_count(row[0]) - 1, -1, -1):
			if AudioServer.get_bus_effect(row[0], k) == row[1]:
				AudioServer.remove_bus_effect(row[0], k)
	_sounds.clear()


# --- Voitures ----------------------------------------------------------------------------------

func _pose_all(_delta: float) -> void:
	if not _takes.has(_act):
		return
	var take: CineTake = _takes[_act]
	var events: Array = take.events
	while _next[_act] < events.size() and float(events[_next[_act]][0]) <= time:
		_happen(_roles[_act][events[_next[_act]][1]], events[_next[_act]])
		_next[_act] += 1
	var cars: Array = _roles[_act]
	for k in cars.size():
		_pose(cars[k], take.rows[k], time * take.hz)


## Rejoue un choc ou un frottement noté pendant la cascade.
func _happen(car: GameCar, e: Array) -> void:
	if e[2] != "frotte":
		cues.append([clock, e[2], e[5] if e[2] == "choc" else 0.0, _roles[_act].find(car)])
	match e[2]:
		"choc":
			seed(int(e[7]))
			car.hit_at(e[3], e[4], e[5], e[6])
			_shake = maxf(_shake, clampf(float(e[5]) * 0.05, 0.0, 1.0) * clampf(1.0 - cam.global_position.distance_to(car.global_position) / 60.0, 0.0, 1.0))
		"frotte":
			car.model.scratch(e[3], e[4], e[5], e[6], e[7])
		"pneu":
			StuntCar.pop_tire(car, e[3])


func _pose(car: GameCar, r: PackedFloat32Array, at: float) -> void:
	var last := r.size() / CineTake.ROW - 1
	at = clampf(at, 0.0, last - 0.001)
	var i := int(at)
	var f := at - i
	var a := i * CineTake.ROW
	var b := a + CineTake.ROW
	var place := Vector3(r[a], r[a + 1], r[a + 2]).lerp(Vector3(r[b], r[b + 1], r[b + 2]), f)
	var turn := Quaternion(r[a + 3], r[a + 4], r[a + 5], r[a + 6]).normalized().slerp(Quaternion(r[b + 3], r[b + 4], r[b + 5], r[b + 6]).normalized(), f)
	car.global_transform = Transform3D(Basis(turn), place)
	car.linear_velocity = Vector3(r[a + 7], r[a + 8], r[a + 9]).lerp(Vector3(r[b + 7], r[b + 8], r[b + 9]), f)
	car.angular_velocity = Vector3(r[a + 10], r[a + 11], r[a + 12])
	car.local_velocity = car.global_basis.inverse() * car.linear_velocity
	car.speed = car.local_velocity.length()
	car.true_steering_amount = lerpf(r[a + CineTake.STEER], r[b + CineTake.STEER], f)
	car.throttle_amount = r[a + CineTake.GAS]
	car.motor_rpm = lerpf(r[a + CineTake.RPM], r[b + CineTake.RPM], f)
	car.brake_input = r[a + CineTake.BRAKE]
	car.handbrake_input = r[a + CineTake.HAND]
	car.current_gear = int(r[a + CineTake.GEAR])
	var flags := int(r[a + CineTake.FLAGS])
	car.engine_running = flags & CineTake.ENGINE != 0
	if car.lights_on != (flags & CineTake.LIGHTS != 0):
		car.set_lights(not car.lights_on)
	for spot: SpotLight3D in car._spots:      # au crépuscule, des phares moins forts, comme sur un vrai plateau
		spot.light_energy = 26.0 * float(acts[_act].get("beams", 1.0))
		spot.light_volumetric_fog_energy = GameCar.FOG_GLOW / maxf(1.0, _light)      # image éclaircie : la brume le serait aussi
	car.temperature = 116.0 if flags & CineTake.STEAM != 0 else 82.0
	car._contact_age = 0.0 if flags & CineTake.SCRAPE != 0 else 1.0
	car._contact = Vector3(r[a + CineTake.CX], r[a + CineTake.CY], r[a + CineTake.CZ])
	var ground := int(r[a + CineTake.GROUND])
	for w in 4:
		var wheel: GameWheel = car.wheel_array[w]
		wheel.spin = r[a + CineTake.SPIN + w]
		wheel.sliding = r[a + CineTake.SLIDE + w]
		wheel.spring_current_length = lerpf(r[a + CineTake.SPRING + w], r[b + CineTake.SPRING + w], f)
		var soil := ground >> w * 2 & 3
		if soil > 0:
			wheel.surface_type = ["Road", "Dirt", "Grass"][soil - 1]
		if w < 2:
			wheel.steer(car.true_steering_amount, car.max_steering_angle)


func car_of(k: int) -> GameCar:
	return _roles[_act][k]


func driver_of(k: int) -> Humanoid:
	return _drivers["%s/%s" % [acts[_act].get("cast", ""), car_of(k).car_id]]


# --- Caméras -----------------------------------------------------------------------------------

## Repère adouci d'une voiture : avance avec elle, sans ses secousses.
func _frame_of(k: int, at := -1.0) -> Transform3D:
	var p: Array = _paths[_act][k]
	var spots: PackedVector3Array = p[0]
	var ways: PackedVector3Array = p[1]
	var x := clampf((time if at < 0.0 else at) * (_takes[_act] as CineTake).hz, 0.0, spots.size() - 1.001)
	var i := int(x)
	var way := ways[i].lerp(ways[i + 1], x - i)
	way.y *= 0.5
	return Transform3D(Basis.looking_at(way.normalized(), Vector3.UP), spots[i].lerp(spots[i + 1], x - i))


func _film(u: float, real: float) -> void:
	var s: Dictionary = shots[index]
	var k: float = u if s.get("ease", "") == "droit" else smoothstep(0.0, 1.0, u)
	var on := int(s.get("on", 0))
	var pos: Vector3 = between(s.get("pos", Vector3.ZERO), k)
	var look: Vector3 = between(s.get("look", Vector3.ZERO), k)
	cam.fov = between(s.get("fov", 45.0), k)
	var from := pos
	var to := look
	var tilt := deg_to_rad(float(between(s.get("tilt", 0.0), k)))
	var stiff := false
	match s["cam"]:
		"rail":                                   # deux points du monde ; "sol" : hauteurs comptées depuis le terrain
			if s.get("sol", true):
				from.y += world.ground_at(from.x, from.z)
				to.y += world.ground_at(to.x, to.z)
		"trepied":                                # posée quelque part, elle suit la voiture du regard avec un léger retard
			from.y += world.ground_at(from.x, from.z)
			var goal := _frame_of(on, time + float(s.get("lead", 0.0))) * look
			_aim = goal if _aim == Vector3.INF else _aim.lerp(goal, 1.0 - exp(-real * float(s.get("snap", 14.0))))
			to = _aim
		"voisine":                                # roule avec la voiture, sans ses secousses
			var f := _frame_of(on)
			from = f * pos
			to = f * look
		"ciel":                                   # hélicoptère : suit la voiture sans tourner avec elle
			var f := _frame_of(on)
			from = f.origin + pos
			to = f.origin + look
		"bord":                                   # vissée sur la voiture
			var body := car_of(on).global_transform
			from = body * pos
			to = body * look
			stiff = true
	var shake: float = float(between(s.get("shake", 0.25), k)) + _shake * 3.0
	_shake = move_toward(_shake, 0.0, real * 2.2)
	var up := Vector3.UP
	if stiff:
		up = up.lerp(car_of(on).global_basis.y, float(s.get("roll", 1.0))).normalized()
	cam.global_position = from
	if from.distance_squared_to(to) > 0.0001:
		cam.look_at(to, up)
	# respiration d'une caméra tenue à la main
	var c := clock * float(s.get("nerves", 1.0))
	cam.global_basis = cam.global_basis * Basis.from_euler(Vector3(_noise.get_noise_2d(c * 1.7, 3.0), _noise.get_noise_2d(c * 1.6, 41.0), _noise.get_noise_2d(c * 1.3, 87.0) * 0.7) * 0.035 * shake)
	if tilt != 0.0:
		cam.rotate_object_local(Vector3.BACK, tilt)
	_projectors(s, on)
	_extra(s, u, real)


## "rim" et "fill" d'un acte ou d'un plan : [place autour de la voiture, force].
func _projectors(s: Dictionary, on: int) -> void:
	for pair: Array in [[_rim, "rim"], [_fill, "fill"]]:
		var light: OmniLight3D = pair[0]
		var want: Variant = s.get(pair[1], acts[_act].get(pair[1], null))
		light.visible = want != null and _takes.has(_act)
		if light.visible:
			light.global_position = _frame_of(on) * (want[0] as Vector3)
			light.light_energy = float(want[1]) * (0.12 if s.get("inside", false) else 1.0)   # sans ombre, il traverserait le toit


## À compléter par chaque film : titres, fondus, personnages.
func _extra(_shot: Dictionary, _u: float, _real: float) -> void:
	pass
