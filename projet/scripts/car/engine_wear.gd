class_name EngineWear
extends RefCounted
## Santé du moteur : réglages, chaleur, cliquetis, usure, fuite d'essence, et ce qui finit par y mettre le feu.
## Chaque voiture conduite en a un ; l'atelier s'en sert aussi pour annoncer l'effet d'un réglage avant de rouler.
## Le feu ne prend jamais par surprise en roulant : odeur, puis fumée, puis fumée noire, et il reste le temps de s'arrêter.

const Fit := preload("res://scripts/motor/motor_fit.gd")
const Gearbox := preload("res://scripts/car/gearbox.gd")

signal warned(id: String, text: String)
signal caught(why: String)

## Réglages possibles : [au plus bas, au plus haut, cran]. Zéro : comme à l'usine.
const RANGE := {"mix": [-10.0, 10.0, 1.0], "spark": [-10.0, 10.0, 1.0], "boost": [-0.2, 0.6, 0.05], "limit": [-1000.0, 1000.0, 100.0]}
const HOT := 106.0                       # l'aiguille entre dans le rouge
const TOO_HOT := 118.0                   # le moteur s'abîme, l'huile fume
const PACE := 0.2                        # secondes entre deux calculs

var knock := 0.0                         # cliquetis entendu, de 0 à 1
var smoulder := 0.0                      # 0 rien ; 0,3 ça sent le brûlé ; 0,65 fumée noire ; 1 le feu prend
var leak := 0.0                          # fuite d'essence après un choc, de 0 à 1
var misfire := 0.0                       # ratés dus au réglage, de 0 à 1
var why := ""                            # ce qui chauffe, pour l'expliquer au joueur
var held := false                        # en pleine épreuve on ne peut pas sortir : il fume, mais le feu attend

var _wait := 0.0
var _red := 0.0                          # secondes passées dans la zone rouge
var _said := {}


# --- Réglages ---------------------------------------------------------------------------

static func tune(look: Dictionary, key: String) -> float:
	var all: Variant = look.get("tune", {})
	var value: Variant = (all as Dictionary).get(key, 0.0) if all is Dictionary else 0.0
	return clampf(float(value), RANGE[key][0], RANGE[key][1])


static func has_turbo(slots: Dictionary) -> bool:
	return slots.get("turbo") != null


## Régime maximal autorisé par le limiteur.
static func rev_limit(info: Dictionary, look: Dictionary) -> float:
	return float(info["max_rpm"]) + tune(look, "limit")


## Effet des réglages sur la force du moteur (1 : comme à l'usine).
static func power(look: Dictionary, turbo: bool) -> float:
	var m := tune(look, "mix")
	var a := tune(look, "spark")
	# un peu plus d'essence et un peu plus d'avance qu'à l'usine donnent le meilleur ; au-delà, tout se perd
	var f := 1.020 - (0.0025 if m > 4.0 else 0.00125) * (m - 4.0) * (m - 4.0)
	f *= 1.025 - 0.0040 * (a - 3.0) * (a - 3.0) if a > 3.0 else (1.025 - 0.00278 * (a - 3.0) * (a - 3.0) if a > 0.0 else 1.0 + 0.0167 * a)
	if turbo:
		f *= 1.0 + 0.5 * tune(look, "boost")
	return f


static func thirst(look: Dictionary, turbo: bool) -> float:
	var m := tune(look, "mix")
	return (1.0 + (0.022 if m > 0.0 else 0.012) * m) * (1.0 + 0.004 * absf(tune(look, "spark"))) * (1.0 + (0.35 * maxf(0.0, tune(look, "boost")) if turbo else 0.0))


## Degrés de plus au radiateur, pied au plancher.
static func extra_heat(look: Dictionary, turbo: bool) -> float:
	var m := tune(look, "mix")
	var a := tune(look, "spark")
	var hot := -1.6 * m if m < 0.0 else -0.5 * m
	hot += -0.9 * a if a < 0.0 else 2.0 * maxf(0.0, a - 3.0)
	if turbo:
		hot += 22.0 * tune(look, "boost")
	return hot + 0.004 * maxf(0.0, tune(look, "limit"))


## Cliquetis pied au plancher : le mélange s'enflamme trop tôt et cogne sur les pistons.
static func knocking(look: Dictionary, turbo: bool, engine: float, heat: float) -> float:
	var much := tune(look, "spark") * 0.085 - tune(look, "mix") * 0.055 + (1.0 - engine) * 0.10 + maxf(0.0, heat - 95.0) * 0.016
	if turbo:
		much += tune(look, "boost") * 1.0
	return clampf(much - 0.42, 0.0, 1.0)


## Ratés : trop pauvre, il a des trous ; trop riche, il noie ses bougies ; trop de pression sur un moteur fatigué.
static func missing(look: Dictionary) -> float:
	var m := tune(look, "mix")
	return clampf(maxf((-m - 5.0) * 0.16, (m - 7.0) * 0.16), 0.0, 0.8)


## Ce que ces réglages donneront sur la route, pour l'atelier : force et essence en pour cent, degrés, usure, risque.
static func forecast(info: Dictionary, slots: Dictionary, look: Dictionary) -> Dictionary:
	var turbo := has_turbo(slots)
	var engine := 0.0 if slots.get("engine") == null else float(slots["engine"]["cond"])
	var hot := extra_heat(look, turbo)
	var ping := knocking(look, turbo, engine, 92.0 + hot * 0.7)
	var over := maxf(0.0, tune(look, "limit"))
	var boost := maxf(0.0, tune(look, "boost")) if turbo else 0.0
	var tear := 1.0 + ping * 9.0 + over * 0.0022 * (1.6 - engine) + boost * 2.5 * (1.6 - engine) + maxf(0.0, -tune(look, "mix") - 3.0) * 0.22 \
		+ maxf(0.0, tune(look, "mix") - 5.0) * 0.15 + minf(0.0, tune(look, "limit")) * 0.0004
	var risk := clampf(ping * 1.1 + maxf(0.0, hot - 9.0) * 0.045 + missing(look) * 0.45 + boost * (0.75 - engine) * 1.3 + over * 0.0006 * (0.8 - engine), 0.0, 1.0)
	return {"power": (power(look, turbo) - 1.0) * 100.0, "thirst": (thirst(look, turbo) - 1.0) * 100.0, "heat": hot, "knock": ping,
		"wear": tear, "missing": missing(look), "risk": risk, "revs": rev_limit(info, look)}


## L'avis de Marcel sur ces réglages : une phrase simple, la plus importante d'abord.
static func opinion(info: Dictionary, slots: Dictionary, look: Dictionary) -> String:
	var f := forecast(info, slots, look)
	var engine := 0.0 if slots.get("engine") == null else float(slots["engine"]["cond"])
	if f["risk"] > 0.55:
		return "Arrête tout ! Réglé comme ça, il va casser, ou prendre feu. Reviens vers le milieu."
	if f["knock"] > 0.05:
		return "Il va cliqueter : un bruit de billes dans une boîte. C'est le mélange qui explose trop tôt, et ça troue les pistons. Moins d'avance, ou plus d'essence."
	if f["missing"] > 0.05:
		return "Trop pauvre : il va avoir des trous et péter dans l'échappement." if tune(look, "mix") < 0.0 else "Trop riche : fumée noire, bougies noyées, et l'essence file."
	if f["heat"] > 9.0:
		return "Il va chauffer. Surveille l'aiguille de température, et garde un radiateur en bon état."
	if tune(look, "limit") > 400.0 and engine < 0.75:
		return "Monter si haut avec un moteur fatigué, c'est risquer de le casser. Refais-le d'abord."
	if has_turbo(slots) and tune(look, "boost") > 0.15 and engine < 0.6:
		return "Souffler plus fort dans un moteur usé, c'est comme gonfler un vieux ballon. Refais-le d'abord."
	if f["power"] >= 2.5:
		return "Beau travail : il tire mieux, sans forcer. Garde ça."
	if f["thirst"] <= -3.0:
		return "Réglé pour économiser : un peu moins de force, mais moins d'essence aussi."
	if absf(f["power"]) < 0.6 and absf(f["thirst"]) < 1.5:
		return "Comme à l'usine : ni mieux ni pire. Essaie un peu plus d'essence et un peu plus d'avance, tout doucement."
	return "Ça tourne, sans plus. Il y a mieux à trouver."


# --- Accidents -------------------------------------------------------------------------------

## Chances qu'un choc mette le feu tout de suite. strength : variation de vitesse encaissée, en m/s.
## tired : âge des durites et des fils (0 neuf, 1 épave).
static func crash_odds(kind: String, strength: float, tired: float, tank: float) -> float:
	var share: float = {"front": 1.0, "rear": 0.65, "roof": 0.55}.get(kind, 0.30)
	# un tonneau, c'est plusieurs chocs plus faibles, mais l'essence se répand à chaque tour
	return 0.50 * (smoothstep(3.0, 20.0, strength) if kind == "roof" else smoothstep(12.0, 46.0, strength)) * share * (0.75 + 0.5 * clampf(tired, 0.0, 1.0)) * (1.0 if tank > 0.5 else 0.2)


func hit(car: GameCar, kind: String, strength: float) -> void:
	var tired := 0.5 * (1.0 - car.cond("engine")) + 0.5 * float(car.look.get("rust", 0.0))
	var odds := crash_odds(kind, strength, tired, car.fuel)
	if odds <= 0.0 or car.blaze.alight or held:
		return
	CarFire.warm_up()
	if randf() < odds:
		leak = maxf(leak, 0.6)
		why = "Le choc a coupé une durite d'essence, et une étincelle a suffi."
		caught.emit(why)
	elif randf() < odds * 1.3:
		leak = maxf(leak, clampf(strength * 0.02, 0.25, 0.8))
		_warn("fuite", "Ça sent l'essence ! Une durite est percée. Ne redémarre pas : appelle Marcel (menu pause) et fais-la remorquer.")


# --- En roulant --------------------------------------------------------------------------------

func step(car: GameCar, delta: float) -> void:
	_wait += delta
	if _wait < PACE:
		return
	var dt := _wait
	_wait = 0.0
	if leak > 0.0 and car.use_fuel:
		car.fuel = maxf(0.0, car.fuel - leak * 0.05 * dt)
		if car.fuel <= 0.0:
			leak = 0.0
	if not car.engine_running or not car.has_part("engine"):
		knock = 0.0
		misfire = 0.0
		_red = 0.0
		smoulder = maxf(0.0, smoulder - 0.030 * dt)          # contact coupé : ça refroidit
		if smoulder < 0.05:
			_said.erase("brule")
			_said.erase("noir")
		return
	_live(car, dt)


## Le moteur tourne : il s'use un peu, beaucoup s'il souffre, et ce qui souffre trop finit par brûler.
func _live(car: GameCar, dt: float) -> void:
	var turbo := has_turbo(car.slots)
	var engine := car.cond("engine")
	var revs := car.motor_rpm / (float(car.info["max_rpm"]) if car.motor.is_empty() else car.max_rpm)
	var push := absf(car.throttle_amount)
	var load := push * clampf(revs, 0.0, 1.1)
	var heat := car.temperature
	knock = knocking(car.look, turbo, engine, heat) * smoothstep(0.40, 0.80, load)
	misfire = missing(car.look) * (0.4 + 0.6 * push)
	_push_box(car, dt)
	if not car.motor.is_empty() and _push_built(car, push, heat, dt):
		return
	_red = _red + dt if revs > 0.955 and push > 0.4 else maxf(0.0, _red - dt * 0.7)
	var boost := maxf(0.0, tune(car.look, "boost")) if turbo else 0.0
	# usure : les kilomètres, les hauts régimes, la chaleur, puis ce que les réglages lui font subir
	var tear := absf(car.speed) * 0.001 * 0.00035 + 0.000002
	tear += 0.00016 * smoothstep(0.86, 1.0, revs) * push + 0.0009 * maxf(0.0, revs - 1.02) * 10.0 * (1.4 - engine)
	tear += 0.00022 * maxf(0.0, heat - HOT) * 0.2 + 0.0018 * knock
	tear += 0.00035 * boost * load * (1.5 - engine) + 0.00006 * maxf(0.0, -tune(car.look, "mix") - 3.0) * load
	car.slots["engine"]["cond"] = maxf(0.05, engine - tear * dt)
	if car.has_part("spark_plugs"):
		car.slots["spark_plugs"]["cond"] = maxf(0.05, car.cond("spark_plugs") - (0.000012 + 0.00022 * maxf(0.0, tune(car.look, "mix") - 5.0) + 0.0006 * knock) * dt)
	if boost > 0.0 and car.has_part("turbo"):
		car.slots["turbo"]["cond"] = maxf(0.05, car.cond("turbo") - 0.00030 * boost * load * dt)
	_smoulder(car, dt, engine, load, boost, heat)
	_tell(car, engine, heat)


## Moteur construit : le cliquetis vient de ses vrais réglages, et ce qui dépasse la limite d'une pièce finit par la casser. Vrai s'il vient de casser.
func _push_built(car: GameCar, push: float, heat: float, dt: float) -> bool:
	var full := smoothstep(0.70, 0.95, push)
	knock = clampf(Fit.at(car.motor, "knock", car.motor_rpm) * 0.12 + maxf(0.0, heat - 100.0) * 0.012, 0.0, 1.0) * full
	var over := Fit.at(car.motor, "strain", car.motor_rpm) * lerpf(0.6, 1.0, full) + maxf(0.0, heat - 112.0) * 0.02 - 1.0
	if over <= 0.0:
		car.harm = maxf(0.0, car.harm - dt * 0.02)
		return false
	car.harm += (pow(over * 4.0, 2.0) + over * 0.25) * dt * 0.5          # sur la route, on laisse un peu plus de temps qu'au banc pour entendre et lever le pied
	var id := Fit.worst(car.motor, car.motor_rpm)
	if car.harm > 0.25:
		_warn("force", "Le moteur force : %s à la limite. Lève le pied, ou renforce-le à l'établi." % str(Fit.Build.slot(car.motor["b"], id).get("name", id)).to_lower())
	if car.harm < 1.0 or held:
		car.harm = minf(car.harm, 1.0)
		return false
	car.harm = 0.0
	why = Fit.break_part(car.slots, id)
	knock = 0.0
	smoulder = maxf(smoulder, 0.5)
	car.engine_running = false
	_said.erase("casse")
	_warn("casse", "%s Marcel peut remorquer la voiture (menu pause)." % why)
	return true


## La boîte de vitesses, quand le moteur est trop fort pour elle.
func _push_box(car: GameCar, dt: float) -> void:
	var event := Gearbox.strain(car, dt)
	if event == "":
		return
	_said.erase(event)
	_warn(event, Gearbox.SAYS[event])
	if event == "boite_casse":
		car.lose_gears()
	else:
		car.shift_time = Gearbox.shift_time(car.look)


func _smoulder(car: GameCar, dt: float, engine: float, load: float, boost: float, heat: float) -> void:
	var causes := {
		"Le moteur a trop chauffé : l'huile et les durites ont pris feu.": clampf((heat - TOO_HOT) * 0.0011, 0.0, 0.020),
		"Il cognait depuis trop longtemps : un piston s'est percé et l'huile a pris feu.": 0.011 * maxf(0.0, knock - 0.12) * 1.6,
		"Trop de pression du turbo dans un moteur fatigué : l'huile a coulé sur le turbo rouge.": 0.050 * boost * maxf(0.0, 0.62 - engine) * load * 2.0,
		"Trop longtemps dans la zone rouge avec un moteur usé.": 0.010 * smoothstep(12.0, 30.0, _red) * smoothstep(0.60, 0.25, engine),
		"Le mélange trop pauvre a fait pétarader jusque dans l'admission.": 0.014 * maxf(0.0, misfire - 0.35) * float(tune(car.look, "mix") < 0.0) * load,
		"Trop riche : l'essence non brûlée a mis le feu à l'échappement.": 0.012 * maxf(0.0, misfire - 0.35) * float(tune(car.look, "mix") > 0.0) * load,
		"L'essence coulait sur le moteur chaud.": 0.030 * leak,
	}
	var total := 0.0
	var worst := 0.0
	for text: String in causes:
		total += causes[text]
		if causes[text] > worst:
			worst = causes[text]
			why = text
	if total <= 0.0004:
		smoulder = maxf(0.0, smoulder - 0.008 * dt)
		return
	smoulder = minf(1.0, smoulder + minf(total, 0.022) * dt)       # jamais moins de 45 s : le temps de réagir
	if held:
		smoulder = minf(smoulder, 0.9)
	elif smoulder >= 1.0:
		smoulder = 0.0
		caught.emit(why)


func _tell(car: GameCar, engine: float, heat: float) -> void:
	if heat > HOT:
		_warn("chaud", "L'aiguille de température est dans le rouge. Lève le pied, ou arrête-toi et coupe le contact le temps qu'il refroidisse.")
	elif heat < 98.0:
		_said.erase("chaud")
	if knock > 0.10:
		_warn("cliquetis", "Tu entends ce bruit de billes ? Le moteur cliquette : il est mal réglé. Vois l'onglet « Réglages » à l'atelier.")
	if smoulder > 0.65:
		_warn("noir", "Fumée noire sous le capot : ça va prendre feu ! Arrête-toi et coupe le contact, vite.")
	elif smoulder > 0.28:
		_warn("brule", "Ça sent le brûlé… Lève le pied, ou coupe le contact et laisse refroidir.")
	elif smoulder < 0.05:
		_said.erase("brule")
		_said.erase("noir")
	if engine < 0.22:
		_warn("fatigue", "Le moteur est à bout : il perd sa force et brûle de l'huile. Ne le pousse plus, et passe à l'atelier.")
	if car.look.get("burnt", 0.0) > 0.05 and heat > 60.0:
		_warn("faisceau", "Des fils ont brûlé sous le capot. Roule doucement jusqu'à l'atelier.")


## Une alerte ne se répète pas tant que le danger n'est pas passé.
func _warn(id: String, text: String) -> void:
	if not _said.has(id):
		_said[id] = true
		CarFire.warm_up()
		warned.emit(id, text)


## Trous à l'accélération d'un moteur mal réglé : 1 il tire, presque 0 il a un raté.
func stumble() -> float:
	if misfire <= 0.0:
		return 1.0
	var t := Time.get_ticks_msec() * 0.001
	return 1.0 - misfire * (0.95 if sin(t * 21.0) * sin(t * 6.7) > 0.25 else 0.15)


## Pièces changées ou voiture réparée : on repart de zéro.
func rest() -> void:
	knock = 0.0
	misfire = 0.0
	smoulder = 0.0
	leak = 0.0
	_red = 0.0
	_said.clear()


func danger() -> bool:
	return smoulder > 0.28 or leak > 0.0
