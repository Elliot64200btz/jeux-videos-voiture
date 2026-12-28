extends RefCounted
## Un moteur qui tourne pour de bon : régime, pression du turbo, températures, rupteur, et ce qui s'abîme quand on lui en demande trop.
## Sert à l'établi (accélérer à vide) et au banc de puissance.

const Build := preload("res://scripts/motor/motor_build.gd")
const Sim := preload("res://scripts/motor/motor_sim.gd")

signal broke(slot: String)               # une pièce vient de lâcher
signal popped(force: float)              # détonation dans l'échappement
signal blew_off(force: float)            # le turbo relâche son air

var b: Dictionary                        # le moteur du joueur (motor_build.gd)
var e: Dictionary                        # sa fiche chiffrée
var on := false
var starting := 0.0                      # le démarreur tourne encore ce temps-là
var rpm := 0.0
var gas := 0.0                           # pied sur l'accélérateur
var puff := 0.0                          # pression du turbo, en bars
var water := 20.0
var oil := 20.0
var now := {}                            # dernier point calculé (motor_sim.gd)
var load_nm := 0.0                       # frein du banc
var load_inertia := 0.0                  # rouleau du banc
var armed := false                       # rupteur de départ actif
var cutting := 0.0                       # rupteur : coupure en cours
var harm := {}                           # dégâts en cours, par pièce : à 1, elle lâche
var pressed := {}                        # effort du moment, par pièce
var knock := 0.0                         # cliquetis entendu
var spin := 0.0                          # angle du vilebrequin, en radians, pour l'image
var age := 0.0

var _wobble := 0.0
var _air := 0.05                         # filet d'air du ralenti
var _pop_wait := 0.0
var _pushed := false                     # le turbo vient de souffler, pied au plancher
var _rng := RandomNumberGenerator.new()


func _init(build: Dictionary) -> void:
	_rng.seed = 7
	take(build)


## Reprend le moteur après un changement de pièce ou de réglage, sans l'arrêter.
func take(build: Dictionary) -> void:
	b = build
	e = Build.expand(b)
	if not on:
		_air = 0.30 if e["oil"] else 0.02


## Raison pour laquelle il ne démarrera pas, ou rien.
func why_not() -> String:
	if b.get("broken", "") != "":
		return Build.FAILS.get(b["broken"], {}).get("say", "Il est cassé.")
	var gone := Build.missing(b)
	if not gone.is_empty():
		return "Il manque : %s." % ", ".join(gone.slice(0, 4).map(func(id: String) -> String: return str(Build.slot(b, id)["name"]).to_lower())) + (" Et %d autres." % (gone.size() - 4) if gone.size() > 4 else "")
	return ""


func start() -> bool:
	if why_not() != "":
		return false
	starting = 0.9
	return true


func stop() -> void:
	on = false
	starting = 0.0


func limit() -> float:
	return minf(float(e["limit"]), float(e["launch"])) if armed and float(e["launch"]) > 0.0 else float(e["limit"])


func tick(delta: float) -> void:
	age += delta
	spin = fmod(spin + rpm * TAU / 60.0 * delta, 720.0 * TAU)
	knock = maxf(0.0, knock - delta * 14.0)
	if starting > 0.0:
		starting -= delta
		rpm = move_toward(rpm, 230.0 + 30.0 * sin(age * 38.0), 900.0 * delta)
		if starting <= 0.0:
			on = _catches()
			rpm = maxf(rpm, 320.0) if on else rpm
			if absi(int(b["parts"].get("distribution", {}).get("teeth", 0))) >= 3:
				break_part("soupapes")       # calée de travers : les pistons viennent taper les soupapes
				return
	if not on:
		if starting <= 0.0:
			rpm = move_toward(rpm, 0.0, (250.0 + rpm * 1.6) * delta)
		puff = move_toward(puff, 0.0, 3.0 * delta)
		now = {}
		_heat(delta, 0.0)
		return
	_turbo(delta)
	var want := _idle_help(delta)
	now = Sim.point(e, maxf(rpm, 300.0), want, puff)
	var push: float = now["nm"]
	var top := limit()
	if rpm > top and cutting <= 0.0:
		cutting = 0.055 if armed else 0.045
		if gas > 0.5:
			popped.emit(clampf(0.35 + puff * 0.4, 0.2, 1.0))
	if cutting > 0.0:
		cutting -= delta
		push = minf(0.0, push * 0.0 - _drag())
	elif rpm < float(e["idle"]) * 1.6:
		push += _rough() * float(now["nm"]) * 0.2
	var turning := float(e["inertia"]) + load_inertia
	rpm = maxf(0.0, rpm + (push - load_nm) / turning * 60.0 / TAU * delta)
	if rpm < 170.0:
		on = false                           # il cale
	knock = maxf(knock, float(now["knock"]))
	_heat(delta, now["heat"])
	_stress(delta)
	_pops(delta)


## Le moteur prend-il ? Mélange, étincelle et distribution doivent être à peu près justes.
func _catches() -> bool:
	var p := Sim.point(e, 700.0, 0.3, 0.0)
	return float(p["skip"]) < 0.6 and float(e["ve"]) > 0.25


func _drag() -> float:
	return (18.0 + rpm * 0.006) * float(e["vd"]) * 500.0


## Au ralenti, un filet d'air tient le régime.
func _idle_help(delta: float) -> float:
	var idle: float = e["idle"]
	_wobble = lerpf(_wobble, _rng.randf_range(-1.0, 1.0), 1.0 - exp(-delta * 9.0))
	if rpm > idle * 1.5:
		_air = move_toward(_air, 0.25 if e["oil"] else 0.02, delta * 0.1)
		return gas if gas > 0.02 else 0.0
	var short := (idle - rpm) / idle
	if gas < 0.02 or short > 0.0:
		_air = clampf(_air + short * delta * (0.6 if e["oil"] else 0.25), 0.0, 0.5)
	return maxf(gas, clampf(_air + short * (0.9 if e["oil"] else 0.30), 0.0, 0.8))


## Arbres à cames pointus : il boite au ralenti.
func _rough() -> float:
	return _wobble * (0.25 + 0.9 * float(e["cam"]))


func _turbo(delta: float) -> void:
	var t: Dictionary = e["turbo"]
	if t.is_empty():
		puff = 0.0
		return
	if gas > 0.5:
		_pushed = true
	elif gas < 0.15 and _pushed:
		_pushed = false
		if puff > 0.15:
			blew_off.emit(clampf(puff, 0.2, 1.5))
	var goal := Sim.puff_goal(e, maxf(rpm, 300.0), 1.0 if cutting > 0.0 and armed else gas, puff)
	if armed and rpm > limit() * 0.93 and gas > 0.8:         # au départ, l'allumage retardé garde le turbo lancé
		goal = maxf(goal, minf(at_launch(), float(e["gate"])))
	var slow := float(t["lag"]) * (2.1 - 1.4 * clampf(rpm / float(e["tune"]), 0.0, 1.0)) if goal > puff else (0.10 if gas < 0.15 else 0.25)
	puff += (goal - puff) * (1.0 - exp(-delta / slow))


func at_launch() -> float:
	return Sim.at(e["boost"], e["cols"], float(e["launch"])) * 0.75


func _heat(delta: float, watts: float) -> void:
	var mass := 26000.0 * (0.6 + float(e["vd"]) * 350.0)      # joules pour un degré : eau, huile et métal
	var open := clampf((water - 84.0) / 8.0, 0.02, 1.0)       # thermostat
	water += (watts - float(e["cool"]) * open * (water - 20.0)) / mass * delta
	water = clampf(water, 20.0, 160.0)
	oil += (water + 8.0 + rpm * 0.0022 * clampf(watts / 60000.0, 0.0, 1.5) - oil) * (1.0 - exp(-delta / 25.0))


## Use et casse ce qui dépasse ses limites.
func _stress(delta: float) -> void:
	pressed = Sim.strain(e, now, water)
	for id: String in pressed:
		var over := float(pressed[id]) - 1.0
		if over <= 0.0:
			harm[id] = maxf(0.0, harm.get(id, 0.0) - delta * 0.02)
			continue
		var step := pow(over * 4.0, 2.0) * delta + over * 0.25 * delta
		harm[id] = harm.get(id, 0.0) + step
		wear(id, step * 0.5)
		if harm[id] >= 1.0:
			break_part(id)
			return
	# rodage : à mi-régime, les segments se font à leur cylindre
	if float(b.get("run", 1.0)) < 1.0 and rpm > float(e["idle"]) * 1.3 and water > 45.0:
		var gentle := rpm < float(e["limit"]) * 0.65
		b["run"] = minf(1.0, float(b["run"]) + delta / (45.0 if gentle else 120.0))
		if not gentle:
			wear("segments", delta * 0.0015)


func wear(id: String, amount: float) -> void:
	if b["parts"].has(id):
		b["parts"][id]["cond"] = maxf(0.05, float(b["parts"][id]["cond"]) - amount)


func break_part(id: String) -> void:
	b["broken"] = id
	if b["parts"].has(id):
		b["parts"][id]["cond"] = 0.0
	var also: Dictionary = Build.FAILS.get(id, {}).get("also", {})
	for other: String in also:
		if b["parts"].has(other):
			b["parts"][other]["cond"] = minf(b["parts"][other]["cond"], also[other])
	on = false
	starting = 0.0
	harm = {}
	broke.emit(id)


## Pétarades : essence qui finit de brûler dans la ligne quand on lève le pied.
func _pops(delta: float) -> void:
	_pop_wait -= delta
	if e["oil"] or _pop_wait > 0.0:
		return
	var rich := clampf((0.90 - Sim.at(e["lam"], e["cols"], rpm)) * 6.0, 0.0, 1.0)
	var loud := 1.0 - 0.75 * float(e["muffle"])
	var chance := 0.0
	if gas < 0.1 and rpm > float(e["idle"]) * 2.4:
		chance = (0.25 + rich) * loud * (1.5 if float(e["cam"]) > 1.0 else 1.0)
	elif armed and cutting > 0.0:
		chance = 6.0
	if _rng.randf() < chance * delta * 9.0:
		_pop_wait = _rng.randf_range(0.03, 0.16)
		popped.emit(_rng.randf_range(0.2, 0.6) + 0.4 * loud)
