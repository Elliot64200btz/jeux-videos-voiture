class_name EngineAudio
extends Node3D
## Sons d'une voiture : boucles moteur à plusieurs régimes fondues entre elles, pneus, vent,
## turbo, démarreur, chocs et klaxon.

const RPMS := {
	"petit4": [850, 1500, 2400, 3500, 4800, 6300], "gros4": [850, 1500, 2400, 3500, 4800, 6400],
	"turbo4": [900, 1600, 2600, 3800, 5200, 7000], "six": [800, 1500, 2400, 3600, 5000, 6600],
	"diesel": [850, 1400, 2100, 3000, 3900, 4800],
}
const Voice := preload("res://scripts/motor/motor_voice.gd")
const EXHAUSTS := {"std": "std", "sport": "sport", "holed": "perce"}

var family := "petit4"
var exhaust_type := ""
var detail := false:             # voix complètes, réservées à la voiture du joueur
	set(value):
		if value != detail:
			detail = value
			if is_node_ready():
				_build_engine()

var _built := {}                 # moteur construit à l'établi : sa vraie voix remplace celle de la famille
var _own := {}
var _asking := {}
var _on: Array = []              # [régime, lecteur]
var _off: Array = []
var _extra := {}
var _boost := 0.0
var _miss := 0.0
var _crash_player: AudioStreamPlayer3D
var _crash_time := 0.0


func _ready() -> void:
	_crash_player = _player("", 14.0, 160.0)
	set_exhaust("std")


func _player(sound: String, unit: float, far := 120.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.unit_size = unit
	p.max_distance = far
	p.bus = "Voitures"
	p.volume_db = -80.0
	p.max_db = 4.0
	if sound != "":
		p.stream = Son.stream(sound)
	if not detail:
		p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	add_child(p)
	return p


func set_exhaust(kind: String) -> void:
	if kind == exhaust_type:
		return
	exhaust_type = kind
	_build_engine()


## Moteur construit : sa voix se prépare dans un autre fil ; en attendant, on garde celle de la voiture.
func set_built(b: Dictionary) -> void:
	_built = b
	_asking = {} if b.is_empty() else Voice.recipe(b)
	if b.is_empty() and not _own.is_empty():
		_own = {}
		_build_engine()


func _ask_voice() -> void:
	var made := Voice.ask(_asking)
	if made.is_empty():
		return
	_asking = {}
	if made != _own:
		_own = made
		_build_engine()


func _exit_tree() -> void:
	Voice.finish()


func _build_engine() -> void:
	for pair in _on + _off:
		pair[1].queue_free()
	_on = []
	_off = []
	if not _own.is_empty():
		for s: Array in _own["steps"]:
			_on.append([float(s[0]), _speaker(s[1])])
			_off.append([float(s[0]), _speaker(s[2])])
		return
	var steps: Array = RPMS[family]
	for i in steps.size():
		if not detail and i % 2 == 1:
			continue
		var base := "moteur_%s_%s_%d" % [family, EXHAUSTS[exhaust_type], i]
		_on.append([float(steps[i]), _player(base + "c", 8.0)])
		if detail and i > 0:
			_off.append([float(steps[i]), _player(base + "d", 8.0)])


func _speaker(what: AudioStream) -> AudioStreamPlayer3D:
	var p := _player("", 8.0)
	p.stream = what
	return p


## Fond les deux boucles voisines du régime demandé.
func _blend(voices: Array, rpm: float, gain: float) -> void:
	for i in voices.size():
		var here: float = voices[i][0]
		var w := 0.0
		if rpm <= here:
			var before: float = voices[i - 1][0] if i > 0 else 0.0
			w = 1.0 if i == 0 else clampf((rpm - before) / (here - before), 0.0, 1.0)
		else:
			var after: float = voices[i + 1][0] if i + 1 < voices.size() else 1e9
			w = 1.0 if i + 1 == voices.size() else clampf((after - rpm) / (after - here), 0.0, 1.0)
		_voice(voices[i][1], sqrt(w) * gain, rpm / here)


func _voice(p: AudioStreamPlayer3D, gain: float, pitch := 1.0) -> void:
	if gain < 0.004:
		if p.playing:
			p.stop()
		return
	p.volume_db = linear_to_db(gain)
	p.pitch_scale = clampf(pitch, 0.2, 4.0)
	if not p.playing:
		p.play(randf() * 0.8)


func _loop(sound: String, gain: float, pitch := 1.0, unit := 6.0) -> void:
	if not _extra.has(sound):
		if gain < 0.004:
			return
		_extra[sound] = _player(sound, unit)
	_voice(_extra[sound], gain, pitch)


func update_car(car: GameCar, delta: float) -> void:
	_crash_time -= delta
	if not _asking.is_empty():
		_ask_voice()
	var rpm := car.motor_rpm
	var push := car.throttle_amount
	var speed := car.speed
	if car.engine_running:
		var high := clampf((rpm - car.idle_rpm) / (car.max_rpm - car.idle_rpm), 0.0, 1.1)
		var level := lerpf(0.30, 1.0, pow(high, 0.8)) * (float(_own["loud"]) if not _own.is_empty() else (1.35 if exhaust_type == "sport" else (1.7 if exhaust_type == "holed" else 1.0)))
		# ratés : bougies ou moteur fatigués
		var weak := 1.0 - minf(car.cond("spark_plugs"), car.cond("engine") * 1.3)
		_miss -= delta
		if weak > 0.55 and _miss < -0.10 and randf() < (weak - 0.5) * delta * 9.0:
			_miss = randf_range(0.03, 0.09)
		if _miss > 0.0:
			level *= 0.35
		if detail:
			_blend(_on, rpm, level * sqrt(0.10 + 0.90 * push))
			_blend(_off, rpm, level * 0.60 * sqrt(1.0 - push))
		else:
			_blend(_on, rpm, level * (0.45 + 0.55 * push))
	else:
		for pair in _on + _off:
			_voice(pair[1], 0.0)
	var turbo: bool = car.has_part("turbo") and car.engine_running
	if detail and turbo:
		var goal := push * clampf((rpm - 1800.0) / 2200.0, 0.0, 1.0)
		if goal < 0.2 and _boost > 0.6:
			Son.play_at("decharge", global_position, -10.0 if exhaust_type != "sport" else -4.0, randf_range(0.95, 1.08))
			_boost = 0.0
		_boost = move_toward(_boost, goal, delta * (1.6 if goal > _boost else 6.0))
		_loop("turbo", _boost * 0.10, 0.6 + 0.75 * _boost)
	elif _extra.has("turbo"):
		_voice(_extra["turbo"], 0.0)
	# pneus et roulement
	var squeal := 0.0
	var loose := 0.0
	var road := 0.0
	for w: GameWheel in car.wheel_array:
		if not w.is_colliding():
			continue
		if w.surface_type == "Road":
			squeal = maxf(squeal, w.sliding)
			road += 0.25
		else:
			loose += 0.25
	var fast := clampf(speed / 40.0, 0.0, 1.0)
	_loop("crissement", smoothstep(0.12, 0.9, squeal) * 0.85 * (1.0 - 0.8 * GameWheel.wet), lerpf(0.86, 1.10, fast) + 0.05 * squeal, 9.0)
	if detail:
		_loop("roulement", road * pow(fast, 1.1) * 0.55 + GameWheel.wet * fast * 0.35, 0.75 + 0.6 * fast)
		_loop("gravier", loose * clampf(speed / 14.0, 0.0, 1.0) * 0.6, 0.8 + 0.4 * fast)
		_loop("vent", fast * fast * 0.75, 0.75 + 0.55 * fast)
		_loop("frottement", clampf(speed / 12.0, 0.0, 1.0) * 0.7 if car.scraping() else 0.0, 0.9 + 0.2 * fast)
		# pneu à plat : la gomme claque à chaque tour de roue (la boucle fait 4 tours en 1,2 s)
		var limp: bool = car.flat != 0.0 or not (car.look.get("burst", []) as Array).is_empty()
		if limp or _extra.has("pneu_plat"):
			var turns := speed / (TAU * float(car.info["tire_radius"]))
			_loop("pneu_plat", smoothstep(0.4, 2.0, turns) * 0.9 if limp else 0.0, clampf(turns / 3.33, 0.35, 2.6))


func horn(on: bool) -> void:
	_loop("klaxon", 0.9 if on else 0.0, 1.0, 14.0)


func crash(strength: float) -> void:
	if _crash_time > 0.0:
		return
	_crash_time = 0.12
	var kind := "leger" if strength < 5.0 else ("moyen" if strength < 10.0 else "fort")
	_crash_player.stream = Son.stream("choc_%s_%d" % [kind, randi() % 3])
	_crash_player.volume_db = clampf(-8.0 + strength * 0.8, -8.0, 3.0)
	_crash_player.pitch_scale = randf_range(0.93, 1.07)
	_crash_player.play()


func starter(tired: bool) -> void:
	Son.play_at("demarreur_faible" if tired else "demarreur", global_position, -3.0, randf_range(0.97, 1.03))
