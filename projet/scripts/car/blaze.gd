class_name Blaze
extends RefCounted
## L'incendie d'une voiture du jeu : il naît sous le capot, gagne tout en une bonne minute, détruit les pièces, puis s'éteint.
## L'image et le son sont dans CarFire ; ici, seulement ce qui change pour la voiture et pour le joueur.

signal started(why: String)
signal grown(step: int)                  # 1 le capot brûle, 2 l'habitacle s'enfume, 3 embrasement
signal ended(lost: bool)                 # lost : il ne reste qu'une carcasse

const STEPS := [0.33, 0.60, 0.92]
## Pièces qui fondent ou explosent : il n'en reste rien.
const GONE := ["air_filter", "spark_plugs", "battery", "bumper_f", "bumper_r", "headlight_l", "headlight_r", "taillight_l", "taillight_r", "spoiler"]
## Ce qu'il faut au moins pour rouler : Marcel le trouve à la casse pour un joueur sans argent.
const NEEDED := ["engine", "spark_plugs", "battery", "alternator", "radiator", "tires", "brakes", "suspension", "headlight_l", "taillight_l"]
## Ce que la chaleur abîme d'abord, par seconde au plus fort du feu.
const FRAGILE := {"spark_plugs": 0.035, "battery": 0.035, "air_filter": 0.045, "radiator": 0.020, "alternator": 0.022, "turbo": 0.010, "engine": 0.014,
	"hood": 0.012, "headlight_l": 0.018, "headlight_r": 0.018, "bumper_f": 0.018}

var level := 0.0                         # même échelle que CarFire.level
var alight := false
var why := ""

var _left := 1.0                         # ce qu'il reste à brûler
var _step := 0
var _fire: CarFire
var _scorch: Decal


## Le feu de cette voiture, fabriqué au premier besoin.
func picture(car: GameCar) -> CarFire:
	if _fire == null:
		_fire = CarFire.new()
		car.add_child(_fire)
		_fire.setup(car.model)
		_fire.popped.connect(_on_popped.bind(car))
	return _fire


func ignite(car: GameCar, reason := "", from := 0.16) -> void:
	if alight or car.model.burnt("body") > 0.95:
		return
	alight = true
	level = from
	why = reason
	_left = 1.0
	_step = 0
	picture(car).level = level
	Son.play_at("feu_depart", car.global_position + Vector3.UP * 0.6, 2.0, randf_range(0.92, 1.05))
	started.emit(reason)


## Poudre : un feu qui démarre recule vite, un embrasement ne s'éteint plus ainsi. Renvoie vrai s'il vient de s'éteindre.
func douse(car: GameCar, much: float) -> bool:
	if not alight:
		return false
	level = maxf(0.0, level - much * lerpf(1.35, 0.10, smoothstep(0.35, 0.85, level)))
	if level > 0.05:
		return false
	_finish(car, false)
	return true


func step(car: GameCar, delta: float) -> void:
	if not alight:
		var haze: float = car.wear.smoulder * 0.17                # avant le feu : le capot fume de plus en plus noir
		if haze > 0.035 or _fire != null:
			picture(car).level = haze if haze > 0.035 else 0.0
		return
	if _left > 0.0:
		var pace := lerpf(0.0095, 0.0155, level) * (0.85 if GameWheel.wet > 0.5 else 1.0)
		if level < 0.30 and not car.engine_running and car.wear.leak <= 0.0:
			pace = -0.008                                   # plus d'essence qui arrive : un petit feu s'étouffe tout seul
		level = clampf(level + pace * delta, 0.0, 1.0)
		if level >= 1.0:
			_left -= delta / 34.0
		elif level <= 0.03:
			_finish(car, false)
			return
	else:
		level -= delta * 0.030                              # plus rien à brûler
		if level <= 0.22:
			_finish(car, true)
			return
	picture(car).level = level
	if _step < STEPS.size() and level >= STEPS[_step]:
		_step += 1
		grown.emit(_step)
	_eat(car, delta)


## Ce que les autres voient : le feu, ou la fumée qui l'annonce.
func shown(car: GameCar) -> float:
	return level if alight else car.wear.smoulder * 0.17


## Voiture d'un ami : son feu, tel que son ordinateur le raconte.
func mirror(car: GameCar, much: float) -> void:
	level = much
	alight = much > 0.17
	if much > 0.03 or _fire != null:
		picture(car).level = much


func _eat(car: GameCar, delta: float) -> void:
	for slot: String in FRAGILE:
		if car.has_part(slot):
			car.slots[slot]["cond"] = maxf(0.02, car.cond(slot) - float(FRAGILE[slot]) * level * delta)
	if level > 0.30:
		car.engine_running = false                          # les fils ont fondu
		car.fuel = maxf(0.0, car.fuel - delta * 0.6 * level)
		car.wear.leak = 0.0


## Vitres et pneus éclatent pendant le feu ; la voiture s'affaisse.
func _on_popped(what: String, index: int, car: GameCar) -> void:
	if what == "pneu" and not car.burst(index):
		car.look["burst"] = (car.look.get("burst", []) as Array) + [index]
		car._deflate()
	elif what == "vitre":
		Debris.burst(car.get_parent(), car.global_transform * Vector3(0, float(car.info["belt"]) + 0.15, 0.3), Vector3.UP, "verre", 30)


func _finish(car: GameCar, lost: bool) -> void:
	alight = false
	level = 0.0
	_step = 0
	car.wear.rest()
	if _fire != null:
		_fire.level = 0.0
	if lost:
		char_out(car.slots, car.look)
		car.fuel = 0.0
		car.refresh_look()
		car.refresh_parts()
		car.retune()
	else:
		car.refresh_parts()
	if car.model.burnt("body") > 0.25:
		_scorch = Graphics.scorch(car.get_parent(), car.global_transform, car.info)
	ended.emit(lost)


## Il ne reste que la carcasse : tôles nues, plus rien de mou ni de fragile. La voiture, elle, reste au joueur.
static func char_out(slots: Dictionary, look: Dictionary) -> void:
	for slot: String in slots:
		if slots[slot] == null:
			continue
		if slot in GONE:
			slots[slot] = null
		else:
			slots[slot]["burnt"] = 1.0
			slots[slot]["cond"] = minf(float(slots[slot]["cond"]), 0.08 if slot in Data.PANELS else 0.03)
			slots[slot].erase("growth")
	look["burnt"] = 1.0
	look["windows"] = [0.0, 0.0, 1.0, 1.0, 1.0, 1.0, 1.0]
	look["stars"] = []
	look["stickers"] = []
	look["torn"] = 1.0
	look["growth"] = 0.0
	look["dirt"] = 0.15
	look["burst"] = [0, 1, 2, 3]


## Marcel refait la caisse : sablage, apprêt gris, fils neufs, vitres et sièges d'occasion. Le reste se remonte pièce par pièce.
## poor : pas assez d'argent pour repartir, il complète avec des pièces de casse. Renvoie vrai s'il a dû aider.
static func rebuild(slots: Dictionary, look: Dictionary, poor: bool) -> bool:
	if float(look.get("burnt", 0.0)) > 0.4:
		look["paint"] = Color(0.32, 0.33, 0.34)
		look["stripes"] = 0
		look["torn"] = 0.2
	look["burnt"] = 0.0
	look["windows"] = []
	look["rust"] = minf(float(look.get("rust", 0.0)), 0.25)
	look["dirt"] = 0.0
	look["burst"] = []
	var helped := false
	for slot: String in NEEDED if poor else []:
		if slots.get(slot) == null or float(slots[slot]["cond"]) < 0.2:
			slots[slot] = State.make_part(slot, "std", 0.40)
			helped = true
	return helped
