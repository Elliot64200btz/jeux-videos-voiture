extends RefCounted
## Un passage au banc : le moteur, accélérateur à fond, lance un gros rouleau du bas en haut du compte-tours. On note son couple tout du long.

const Sim := preload("res://scripts/motor/motor_sim.gd")
const Run := preload("res://scripts/motor/motor_run.gd")
const LAST := 8.0                        # durée visée d'un passage, en secondes

var run: Run
var stage := ""                          # "depart", "tirage", "fini", "casse"
var rows := []                           # [régime, Nm, ch, pression, mélange, cliquetis, température d'échappement, débit d'essence]
var peak := {"nm": 0.0, "nm_rpm": 0.0, "ch": 0.0, "ch_rpm": 0.0}
var worst := {}                          # effort maximal vu pour chaque pièce
var knock := 0.0
var hottest := 0.0
var from := 0.0

var _wait := 0.0
var _next := 0.0
var _smooth := 0.0


func _init(engine: Run) -> void:
	run = engine


func begin() -> void:
	from = maxf(float(run.e["idle"]) * 1.35, float(run.e["limit"]) * 0.24)
	run.armed = false
	run.gas = 1.0
	stage = "depart"
	rows = []
	worst = {}
	knock = 0.0
	hottest = 0.0
	peak = {"nm": 0.0, "nm_rpm": 0.0, "ch": 0.0, "ch_rpm": 0.0}
	_wait = 1.6
	_next = from
	# rouleau choisi pour que le passage dure toujours à peu près le même temps
	var sum := 0.0
	for r: Dictionary in Sim.sweep(run.e, from, run.e["limit"], 10):
		sum += maxf(5.0, r["nm"])
	run.load_inertia = maxf(0.05, sum / 10.0 * LAST / ((float(run.e["limit"]) - from) * TAU / 60.0) - float(run.e["inertia"]))


func tick(delta: float) -> void:
	if stage in ["", "fini", "casse"]:
		return
	if stage == "depart":                # le frein tient le régime le temps que le turbo se lance
		_wait -= delta
		run.gas = 1.0
		run.load_nm = (float(run.now.get("nm", 0.0)) if not run.now.is_empty() else 0.0) + (run.rpm - from) * 0.35
		if _wait <= 0.0:
			stage = "tirage"
			run.load_nm = 0.0
			_smooth = float(run.now.get("nm", 0.0))
	else:
		_note(delta)
		if run.rpm >= float(run.e["limit"]) - 25.0 or run.cutting > 0.0:
			_end("fini")
	if not run.on:
		_end("casse" if run.b.get("broken", "") != "" else "fini")


func stop() -> void:
	_end("fini")


func _end(how: String) -> void:
	stage = how
	run.gas = 0.0
	run.load_nm = 0.0
	run.load_inertia = 0.0


func _note(delta: float) -> void:
	var p := run.now
	if p.is_empty():
		return
	_smooth = lerpf(_smooth, p["nm"], 1.0 - exp(-delta * 14.0))
	var ch := _smooth * run.rpm * TAU / 60.0 / Sim.CH
	if _smooth > peak["nm"]:
		peak["nm"] = _smooth
		peak["nm_rpm"] = run.rpm
	if ch > peak["ch"]:
		peak["ch"] = ch
		peak["ch_rpm"] = run.rpm
	knock = maxf(knock, p["knock"])
	hottest = maxf(hottest, p["egt"])
	for id: String in run.pressed:
		worst[id] = maxf(worst.get(id, 0.0), run.pressed[id])
	if run.rpm >= _next:
		_next = run.rpm + (float(run.e["limit"]) - from) / 70.0
		rows.append([roundf(run.rpm), snappedf(_smooth, 0.1), snappedf(ch, 0.1), snappedf(p["boost"], 0.01), snappedf(p["lam"], 0.01), snappedf(p["knock"], 0.1), roundf(p["egt"]), snappedf(p["duty"], 0.01)])
