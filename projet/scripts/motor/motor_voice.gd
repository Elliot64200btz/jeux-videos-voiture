extends RefCounted
## La voix d'un moteur, fabriquée d'après ses vraies pièces : ordre d'allumage, taille des cylindres, longueur des tubes, arbres à cames, turbo, silencieux.
## Une fois faite, ce sont de simples boucles à plusieurs régimes : elles ne coûtent rien à jouer.
## recipe() lit le moteur ; bake() calcule (une seconde environ, dans un autre fil) ; les voix déjà faites sont gardées.

const Specs := preload("res://scripts/motor/motor_specs.gd")
const Build := preload("res://scripts/motor/motor_build.gd")
const SR := 32000
const NOISE := 32768
const STEPS := [0.0, 0.26, 0.42, 0.60, 0.80, 1.02]     # régimes des boucles, en part du rupteur (0 : ralenti)

static var _noise := PackedFloat32Array()
static var _ready_ := {}                 # recette -> voix
static var _order: Array[String] = []
static var _task := -1                   # voix en cours de fabrication
static var _asked := {}
static var _made := {}


## Tout ce qui change le son, et rien d'autre : deux moteurs de même recette partagent leur voix.
static func recipe(b: Dictionary) -> Dictionary:
	var s := Build.spec(b)
	var e := Build.expand(b)
	var layout := str(s["layout"])
	var head := Build.opt_of(b, "collecteur")
	return {"layout": layout, "angle": float(s.get("angle", 90.0)), "one": snappedf(Specs.size(s) / Specs.count(s), 20.0), "oil": e["oil"], "rot": e["rot"],
		"cam": snappedf(e["cam"], 0.25), "muffle": snappedf(e["muffle"], 0.05), "line": Build.has(b, "ligne"), "head": head if head != "" else "origine",
		"turbo": 0 if (e["turbo"] as Dictionary).is_empty() else int(e["turbo"].get("count", 1)), "open": Build.opt_of(b, "filtre") != "origine", "quick": snappedf(e["quick"], 0.25),
		"idle": snappedf(e["idle"], 50.0), "limit": snappedf(e["limit"], 500.0), "rough": snappedf(float(e["weak"]), 0.1)}


## Voix déjà faite, ou rien.
static func known(r: Dictionary) -> Dictionary:
	return _ready_.get(str(r), {})


## Demande une voix : la rend si elle est prête, sinon la fabrique dans un autre fil et ne rend rien. Redemander jusqu'à l'avoir.
static func ask(r: Dictionary, wait := false) -> Dictionary:
	_collect(wait)
	var voice := known(r)
	if voice.is_empty() and _task < 0:
		_hiss()
		_asked = r
		_task = WorkerThreadPool.add_task(func() -> void: _made = bake(r), false, "voix du moteur")
		if wait:
			_collect(true)
			voice = known(r)
	return voice


static func _collect(wait: bool) -> void:
	if _task < 0 or not (wait or WorkerThreadPool.is_task_completed(_task)):
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	keep(_asked, _made)


## Avant de quitter : ne pas laisser un calcul en route.
static func finish() -> void:
	_collect(true)


static func keep(r: Dictionary, voice: Dictionary) -> void:
	var key := str(r)
	if not _ready_.has(key):
		_order.append(key)
	_ready_[key] = voice
	while _order.size() > 6:
		_ready_.erase(_order.pop_front())


static func _hiss() -> PackedFloat32Array:
	if _noise.is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = 11
		var n := PackedFloat32Array()
		n.resize(NOISE)
		for i in NOISE:
			n[i] = rng.randfn()
		_noise = n
	return _noise


## {"steps": [[régime, boucle en charge, boucle pied levé]…], "pops": [détonations], "loud": force}
static func bake(r: Dictionary) -> Dictionary:
	_hiss()
	var steps := []
	for k in STEPS.size():
		var rpm: float = r["idle"] if k == 0 else float(r["limit"]) * float(STEPS[k])
		if k > 0 and rpm < float(r["idle"]) * 1.25:
			continue
		steps.append([rpm, _wav(loop(r, rpm, true), true), _wav(loop(r, rpm, false), true)])
	var pops := []
	for k in 3:
		pops.append(_wav(pop(r, k), false))
	var out := {"steps": steps, "pops": pops, "loud": lerpf(2.1, 1.0, sqrt(float(r["muffle"]))) * (0.82 if r["turbo"] > 0 else 1.0)}
	return out


static func _wav(x: PackedFloat32Array, looped: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(x.size() * 2)
	for i in x.size():
		data.encode_s16(i * 2, int(clampf(x[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.data = data
	if looped:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = x.size()
	return w


## Instants d'arrivée des bouffées à la sortie, en parts de cycle, et leur force.
static func puffs(r: Dictionary, rpm: float) -> Array:
	var layout: String = r["layout"]
	var kind := layout.substr(0, 1)
	var n := int(layout.substr(1))
	var out := []
	var cycle := 120.0 / rpm
	if r["rot"]:                                         # chaque rotor souffle une fois par tour d'arbre
		for k in n * 2:
			out.append([k / float(n * 2), 1.0 + (0.05 if k % n == 0 else -0.05)])
		return out
	var even: bool = r["head"] != "origine"              # tubes de même longueur : les bouffées arrivent bien rangées
	var order: Array = Specs.ORDER[layout]
	for k in n:
		var c: int = order[k]
		var late := 0.0                                  # mètres de tube en plus
		var force := 1.0
		match kind:
			"L":
				late = 0.0 if even else [0.0, 0.10, 0.05, 0.13, 0.03, 0.08][(c - 1) % 6]
				force = 1.0 + (0.03 if even else 0.10) * [0.9, -0.6, 0.35, -1.0, 0.5, -0.2][(c - 1) % 6]
			"H":                                         # à plat : un côté est bien plus loin que l'autre, d'où le grondement
				late = (0.0 if c % 2 == 1 else (0.06 if even else 0.95)) + (0.0 if even else 0.10 * ((c - 1) / 2))
				force = 1.0 + (0.05 if even else 0.28) * (1.0 if c % 2 == 1 else -1.0)
			"V":                                         # une ligne par rangée : on entend un côté plus que l'autre
				late = (0.0 if c % 2 == 1 else 0.10) + (0.0 if even else 0.05 * ((c - 1) / 2 % 3))
				force = 1.0 + (0.42 if n == 8 else 0.10) * (1.0 if c % 2 == 1 else -1.0)
		out.append([k / float(n) + late / 480.0 / cycle, force])
	return out


## Une boucle de quelques cycles, à ce régime.
static func loop(r: Dictionary, rpm: float, loaded: bool) -> PackedFloat32Array:
	var hiss := _hiss()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(rpm) * 2 + int(loaded) + 5
	var cycle := 120.0 / rpm
	var cycles := maxi(8, roundi(0.85 / cycle))
	var n := roundi(cycles * cycle * SR)
	var per := float(n) / cycles                         # échantillons par cycle
	var cam := float(r["cam"])
	var low := clampf(1.5 - rpm / (float(r["idle"]) * 2.2), 0.0, 1.0)          # près du ralenti
	# --- forme d'une bouffée : 256 valeurs sur 240 degrés
	var span := 240.0
	var sharp := (3.0 if r["rot"] else 5.0) if loaded else (6.0 if r["rot"] else 12.0)
	if r["turbo"] > 0:                                   # la turbine arrondit les bouffées
		sharp *= 1.9
	var fall := 34.0 if r["rot"] else 46.0
	var shape := PackedFloat32Array()
	shape.resize(257)
	for i in 257:
		var a := span * i / 256.0
		shape[i] = ((1.0 - exp(-a / sharp)) * exp(-a / fall) + (0.30 * pow(sin(PI * a / 180.0), 2.0) if a < 180.0 else 0.0)) * (1.0 - smoothstep(210.0, 240.0, a))
	var raw := PackedFloat32Array()
	raw.resize(n)
	var long := int(per * span / 720.0)
	var shake := (0.0025 if loaded else 0.005) + 0.006 * cam * low
	var uneven := 0.05 + 0.20 * cam * low + 0.6 * float(r["rough"])
	for p: Array in puffs(r, rpm):
		for c in cycles:
			var force: float = (float(p[1]) if loaded else 1.0 + (float(p[1]) - 1.0) * 1.6) * (1.0 + rng.randfn() * uneven)
			if cam * low > 0.6 and rng.randf() < 0.16 * cam * low:       # il boite : une explosion ne prend pas
				force *= 0.25
			var from := int((c + float(p[0]) + rng.randfn() * shake) * per)
			var step := 256.0 / long
			for i in long:
				raw[posmod(from + i, n)] += force * shape[int(i * step)]
	var mean := 0.0
	for v in raw:
		mean += v
	mean /= n
	# --- souffle des gaz, tuyaux, silencieux, air
	var body := 140.0 * pow(480.0 / maxf(150.0, float(r["one"])), 0.30)
	var open := 1.0 - float(r["muffle"])
	var fc := lerpf(430.0, 2300.0, pow(open, 1.5)) * (0.85 + 0.35 * rpm / 6000.0) * (0.85 if r["turbo"] > 0 else 1.0) * (1.25 if r["rot"] else 1.0)
	var leak := lerpf(0.05, 0.50, pow(open, 1.6))
	var ring := lerpf(0.42, 0.62, clampf(open * 2.0, 0.0, 1.0))
	var tail := 3.0 if r["line"] else 0.8
	var out := raw
	var blow := (0.55 if loaded else 0.30) * 0.55 * (1.35 if r["rot"] else 1.0)
	for i in n:
		out[i] = (raw[i] - mean) + hiss[(i * 7 + 13) & 32767] * raw[i] * blow
	out = _comb(out, 0.42, 0.35, 1900.0)
	out = _comb(out, 1.25, ring * 0.7, 1900.0)
	out = _comb(out, tail, ring, 1900.0)
	out = _pass(out, fc, fc * 3.6, leak, 45.0, 300.0 if open < 0.2 else 450.0)
	out = _bell(out, body, 1.1, 1.5)
	out = _bell(out, 480.0 * pow(480.0 / maxf(150.0, float(r["one"])), 0.12), 1.6, 1.7)
	out = _bell(out, 1150.0, 2.2, 1.6 if not r["rot"] else 2.4)
	_level(out, 1.0)
	# --- admission : souffle rauque, pied au plancher
	if loaded:
		var suck := PackedFloat32Array()
		suck.resize(n)
		var count := (n_of(r) if not r["rot"] else n_of(r) * 2)
		for i in n:
			var a := fposmod(i / per * count + 0.52, 1.0)
			suck[i] = sin(PI * minf(1.0, a * 1.4)) * (1.0 + 0.5 * hiss[(i * 3 + 71) & 32767]) - 0.45
		suck = _pass(suck, 900.0, 3000.0, 0.0, 90.0, 60.0)
		suck = _bell(suck, 230.0, 2.2, 3.0)
		suck = _bell(suck, 560.0, 3.0, 2.0)
		_level(suck, (0.32 if r["turbo"] > 0 else 0.55) * (1.7 if r["open"] else 1.0) * (1.0 + 0.8 * minf(1.0, float(r["quick"]))) * (0.35 + 0.4 * rpm / 6000.0))
		for i in n:
			out[i] += suck[i]
	# --- mécanique : soupapes, injection, ou claquement du diesel
	var hits := n_of(r) * 2
	var tick := PackedFloat32Array()
	tick.resize(n)
	var gone := (0.0028 if r["oil"] else 0.0016) * SR
	for i in n:
		var d := fposmod(i / per * hits + 0.03 * hits, 1.0) * per / hits
		tick[i] = hiss[(i * 5 + 311) & 32767] * exp(-d / gone)
	tick = _pass(tick, 4200.0 if r["oil"] else 6500.0, 9000.0, 0.0, 700.0 if r["oil"] else 1700.0, 700.0 if r["oil"] else 1500.0)
	tick = _bell(tick, 1650.0 if r["oil"] else 3100.0, 4.0, 2.8)
	_level(tick, ((0.62 if rpm < 1600.0 else 0.42) if r["oil"] else (0.05 if r["rot"] else 0.10)) * (1.0 if loaded else 0.8))
	for i in n:
		out[i] = out[i] + tick[i]
	_level(out, 1.0)
	var drive := 0.62 if loaded else 0.42
	for i in n:
		out[i] = tanh(out[i] * drive)
	_level(out, 0.20)
	return out


static func n_of(r: Dictionary) -> int:
	return int(str(r["layout"]).substr(1))


## Détonation dans l'échappement : sèche et claquante sans silencieux, étouffée avec.
static func pop(r: Dictionary, seed_: int) -> PackedFloat32Array:
	var hiss := _hiss()
	var n := int(0.32 * SR)
	var x := PackedFloat32Array()
	x.resize(n)
	var open := 1.0 - float(r["muffle"])
	var bass := 85.0 + 14.0 * seed_
	for i in n:
		var t := i / float(SR)
		x[i] = hiss[(i + seed_ * 7001) & 32767] * (exp(-t / 0.007) + 0.22 * exp(-t / 0.05)) + 1.6 * sin(TAU * bass * t * (1.0 - t)) * exp(-t / 0.045)
	x = _pass(x, lerpf(520.0, 3600.0, open), lerpf(1900.0, 8000.0, open), 0.03, 40.0, 60.0)
	x = _comb(x, 0.9, 0.35, 2200.0)
	var top := 0.0001
	for v in x:
		top = maxf(top, absf(v))
	for i in n:
		x[i] = x[i] / top * 0.85 * minf(1.0, (n - i) / 400.0)
	return x


# --- Petits filtres : la boucle passe deux fois, la première pour que le raccord ne s'entende pas ------------------

static func _comb(x: PackedFloat32Array, meters: float, back: float, soft: float) -> PackedFloat32Array:
	var n := x.size()
	var d := clampi(roundi(2.0 * meters / 470.0 * SR), 1, n - 1)
	var y := x.duplicate()
	var k := 1.0 - exp(-TAU * soft / SR)
	var s := 0.0
	for turn in 2:
		for i in n:
			s += (y[i - d if i >= d else i - d + n] - s) * k
			y[i] = x[i] - back * s
	return y


## Deux passe-bas (a, b), une fuite vers les aigus, deux passe-haut (c, d).
static func _pass(x: PackedFloat32Array, a: float, b: float, leak: float, c: float, d: float) -> PackedFloat32Array:
	var n := x.size()
	var y := PackedFloat32Array()
	y.resize(n)
	var ka := 1.0 - exp(-TAU * a / SR)
	var kb := 1.0 - exp(-TAU * minf(b, SR * 0.45) / SR)
	var kl := 1.0 - exp(-TAU * 5200.0 / SR)
	var kc := 1.0 - exp(-TAU * c / SR)
	var kd := 1.0 - exp(-TAU * d / SR)
	var s1 := 0.0
	var s2 := 0.0
	var s3 := 0.0
	var h1 := 0.0
	var h2 := 0.0
	for turn in 2:
		for i in n:
			var v := x[i]
			s1 += (v - s1) * ka
			s2 += (s1 - s2) * kb
			s3 += (v - s3) * kl
			v = s2 + leak * s3
			h1 += (v - h1) * kc
			v -= h1
			h2 += (v - h2) * kd
			y[i] = v - h2
	return y


## Résonance : gain à cette fréquence.
static func _bell(x: PackedFloat32Array, f: float, q: float, gain: float) -> PackedFloat32Array:
	var n := x.size()
	var w := TAU * f / SR
	var g := sqrt(gain)
	var al := sin(w) / (2.0 * q)
	var a0 := 1.0 + al / g
	var b0 := (1.0 + al * g) / a0
	var b1 := -2.0 * cos(w) / a0
	var b2 := (1.0 - al * g) / a0
	var a2 := (1.0 - al / g) / a0
	var y := PackedFloat32Array()
	y.resize(n)
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for turn in 2:
		for i in n:
			var v := x[i]
			var o := b0 * v + b1 * x1 + b2 * x2 - b1 * y1 - a2 * y2
			x2 = x1
			x1 = v
			y2 = y1
			y1 = o
			y[i] = o
	return y


static func _level(x: PackedFloat32Array, to: float) -> void:
	var sum := 0.0
	for v in x:
		sum += v * v
	var k := to / maxf(1.0e-6, sqrt(sum / x.size()))
	for i in x.size():
		x[i] *= k
