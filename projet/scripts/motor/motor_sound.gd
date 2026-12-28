extends Node3D
## Fait entendre un moteur de l'établi : sa voix (motor_voice.gd), le démarreur, le turbo, les détonations, le cliquetis, la casse.
## follow() à chaque image ; la voix est refaite, dans un autre fil, dès qu'une pièce qui s'entend a changé.

const Voice := preload("res://scripts/motor/motor_voice.gd")
const Build := preload("res://scripts/motor/motor_build.gd")

var voice := {}
var recipe := {}

var _on: Array[AudioStreamPlayer3D] = []
var _off: Array[AudioStreamPlayer3D] = []
var _task := -1
var _asked := {}
var _made := {}
var _whistle: AudioStreamPlayer3D
var _starter: AudioStreamPlayer3D
var _pops: Array[AudioStreamPlayer3D] = []
var _air: AudioStreamPlayer3D
var _ping: AudioStreamPlayer3D
var _next := 0
var _ping_now := 0.0
var _cut := 1.0
var _was_starting := false

static var _extra := {}                  # flottement du turbo : commun à tous les moteurs


func _ready() -> void:
	_whistle = _player(Son.stream("turbo"))
	_starter = _player(Son.stream("demarreur"))
	_air = _player(null)
	_ping = _player(Son.stream("cliquetis"))
	for i in 4:
		_pops.append(_player(null))


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _player(what: AudioStream) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = what
	p.unit_size = 5.0
	p.max_distance = 70.0
	p.max_db = 3.0
	p.bus = "Voitures"
	p.volume_db = -80.0
	add_child(p)
	return p


## Prépare la voix de ce moteur. now : attendre qu'elle soit prête (essais).
func prepare(b: Dictionary, now := false) -> void:
	if b.is_empty():
		return
	_collect(now)
	var r := Voice.recipe(b)
	if r == recipe and not voice.is_empty():
		return
	var known := Voice.known(r)
	if not known.is_empty():
		_take(r, known)
		return
	if _task >= 0:                       # une autre se prépare : follow() redemandera
		return
	if _extra.is_empty():
		_extra = {"flutter": _flutter()}
	_asked = r
	_task = WorkerThreadPool.add_task(func() -> void: _made = Voice.bake(r), false, "voix du moteur")
	_collect(now)


func _collect(wait: bool) -> void:
	if _task < 0 or not (wait or WorkerThreadPool.is_task_completed(_task)):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	Voice.keep(_asked, _made)
	_take(_asked, _made)


func _take(r: Dictionary, made: Dictionary) -> void:
	recipe = r
	voice = made
	for p in _on + _off:
		p.queue_free()
	_on.clear()
	_off.clear()
	for s: Array in voice["steps"]:
		_on.append(_player(s[1]))
		_off.append(_player(s[2]))


func quiet() -> void:
	for p in _on + _off:
		p.stop()
	_whistle.stop()
	_starter.stop()
	_ping.stop()
	_ping_now = 0.0
	_was_starting = false


## run : motor_run.gd ; b : le moteur lui-même.
func follow(run: RefCounted, b: Dictionary, delta: float) -> void:
	prepare(b)
	var starting: bool = run.starting > 0.0
	if starting and not _was_starting:
		_starter.volume_db = -4.0
		_starter.play()
	_was_starting = starting
	if voice.is_empty():
		return
	var e: Dictionary = run.e
	var rpm: float = run.rpm
	var gain := 0.0
	if run.on:
		gain = lerpf(0.42, 1.0, pow(clampf(rpm / float(e["limit"]), 0.0, 1.0), 0.8)) * float(voice["loud"])
	elif rpm > 60.0 and not starting:            # il s'arrête en soufflant
		gain = 0.25 * clampf(rpm / 700.0, 0.0, 1.0)
	_cut = 0.22 if run.cutting > 0.0 else move_toward(_cut, 1.0, delta * 22.0)
	gain *= _cut
	var push: float = clampf(run.gas, 0.0, 1.0)
	_blend(_on, rpm, gain * sqrt(0.10 + 0.90 * push))
	_blend(_off, rpm, gain * 0.62 * sqrt(1.0 - push))
	# turbo : il siffle d'autant plus haut qu'il tourne vite
	var puff: float = run.puff if run.on else 0.0
	_play(_whistle, clampf(puff, 0.0, 2.2) * (0.13 if e.has("turbo") and recipe["open"] else 0.07), 0.55 + 0.42 * sqrt(maxf(puff, 0.0)))
	_ping_now = move_toward(_ping_now, clampf((run.knock - 0.5) * 0.22, 0.0, 0.75) if run.on else 0.0, delta * 4.0)
	_play(_ping, _ping_now, 0.92 + 0.16 * clampf(rpm / 6000.0, 0.0, 1.0))


func pop(force: float) -> void:
	if voice.is_empty():
		return
	var p := _pops[_next]
	_next = (_next + 1) % _pops.size()
	p.stream = voice["pops"][randi() % 3]
	_shot(p, linear_to_db(clampf(force * float(voice["loud"]) * 0.55, 0.05, 1.8)), randf_range(0.88, 1.15))


## Le turbo relâche son air : par sa soupape, ou en repassant à travers la roue si on l'a enlevée.
func blow(force: float, flutter: bool) -> void:
	_air.stream = _extra.get("flutter") if flutter else Son.stream("decharge")
	_shot(_air, linear_to_db(clampf(force * 0.75, 0.15, 1.2)), randf_range(0.94, 1.07) * lerpf(1.12, 0.88, clampf(force / 1.5, 0.0, 1.0)))


func _shot(p: AudioStreamPlayer3D, db: float, pitch: float) -> void:
	if p.stream == null:
		return
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


## Fond les deux boucles voisines du régime.
func _blend(voices: Array[AudioStreamPlayer3D], rpm: float, gain: float) -> void:
	var steps: Array = voice["steps"]
	for i in voices.size():
		var here: float = steps[i][0]
		var w := 1.0
		if rpm <= here and i > 0:
			w = clampf((rpm - float(steps[i - 1][0])) / (here - float(steps[i - 1][0])), 0.0, 1.0)
		elif rpm > here and i + 1 < voices.size():
			w = clampf((float(steps[i + 1][0]) - rpm) / (float(steps[i + 1][0]) - here), 0.0, 1.0)
		_play(voices[i], sqrt(w) * gain, rpm / here)


func _play(p: AudioStreamPlayer3D, gain: float, pitch: float) -> void:
	if gain < 0.004:
		if p.playing:
			p.stop()
		return
	p.volume_db = linear_to_db(gain)
	p.pitch_scale = clampf(pitch, 0.15, 4.0)
	if not p.playing:
		p.play(randf() * 0.5)


## L'air sous pression revient à travers la roue du compresseur, par à-coups de plus en plus lents.
static func _flutter() -> AudioStreamWAV:
	var hiss := Voice._hiss()
	var n := int(0.75 * Voice.SR)
	var x := PackedFloat32Array()
	x.resize(n)
	var turn := 0.0
	for i in n:
		var t := i / float(Voice.SR)
		turn += lerpf(34.0, 17.0, t / 0.75) / Voice.SR
		var a := fmod(turn, 1.0)
		x[i] = hiss[i & 32767] * exp(-a * 5.5) * minf(1.0, a * 30.0) * exp(-t / 0.30)
	x = Voice._bell(Voice._pass(x, 2600.0, 6000.0, 0.05, 300.0, 300.0), 1300.0, 2.0, 3.0)
	return Voice._wav(_top(x, 0.7), false)


static func _top(x: PackedFloat32Array, to: float) -> PackedFloat32Array:
	var top := 0.0001
	for v in x:
		top = maxf(top, absf(v))
	for i in x.size():
		x[i] *= to / top * minf(1.0, (x.size() - i) / 60.0)
	return x
