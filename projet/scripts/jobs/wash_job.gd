extends "res://scripts/jobs/hold_job.gd"
## Station de lavage du Relais : rincer, savonner, rincer encore, essuyer. La voiture passe vraiment de la boue au brillant.

const JobYard := preload("res://scripts/jobs/job_yard.gd")
const BAY := Vector3(350.0, 0.55, 434.0)
## [action, geste, outil, durée, ce que devient la saleté, conseil]
const STEPS := [
	["Décoller la boue", "arroser", "lance", 1.5, 0.62, "D'abord le jet : on ne frotte jamais une carrosserie pleine de sable."],
	["Savonner", "frotter", "eponge", 1.3, 0.16, "L'éponge maintenant, sans appuyer."],
	["Essuyer", "frotter", "chamois", 1.1, 0.0, "La peau de chamois, sinon le soleil laisse des taches."],
]

var _car: ParkedCar
var _step := 0
var _spray: CPUParticles3D


static func lesson(_id: String) -> Array:
	return ["Momo : « Le client revient d'un chemin de terre. On ne sait même plus de quelle couleur elle est. »",
		"Fais le tour de la voiture : devant, derrière et les deux côtés. Maintiens %s à chaque endroit." % Controls.label("interact"),
		"Trois passages dans l'ordre : le jet, l'éponge, la peau de chamois. L'outil change tout seul."]


static func hurdle(j: Jobs) -> String:
	return "" if j.free_spot(BAY, 5.0) else "Il y a une voiture sur la place de lavage."


func begin() -> void:
	center = BAY
	reach = 45.0
	boss_at = JobYard.POSTS[boss][0]
	pay = 5.0
	limit = 150.0
	near = 1.25
	_car = client_car(BAY, 0.4)
	_car.model.look["dirt"] = 1.0
	_car.model.look["leaves"] = 0.4
	_car.model.refresh_look()
	JobProps.put(self, "nettoyeur", BAY + Vector3(-3.4, 0, -0.6), 0.6)
	JobProps.put(self, "seau_mousse", BAY + Vector3(-3.0, 0, 0.3))
	var half: Vector3 = _car.info["box"] * 0.5
	var turn := _car.global_basis
	for s in STEPS.size():
		for side: Vector3 in [Vector3(0, 0, -half.z - 0.75), Vector3(half.x + 0.75, 0, 0), Vector3(0, 0, half.z + 0.75), Vector3(-half.x - 0.75, 0, 0)]:
			add_spot(BAY + turn * side, BAY + turn * (side * 0.3), {"step": s})
	_take_tool()


func _ready_for(i: int) -> bool:
	return spots[i]["step"] == _step


func label_of(_i: int) -> String:
	return STEPS[mini(_step, STEPS.size() - 1)][0]


func _take_tool() -> void:
	var s: Array = STEPS[_step]
	work = s[1]
	hold = s[3]
	said = s[5]
	carry(s[2], 0.05)
	if _step == 0:
		_spray = _jet()
	elif _spray != null:
		_spray.queue_free()
		_spray = null


func _jet() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = 70
	p.lifetime = 0.30
	p.local_coords = false
	p.direction = Vector3(0, -0.12, -1)
	p.spread = 7.0
	p.initial_velocity_min = 6.0
	p.initial_velocity_max = 8.0
	var drop := BoxMesh.new()
	drop.size = Vector3(0.007, 0.007, 0.07)
	p.mesh = drop
	p.particle_flag_align_y = false
	p.material_override = JobProps.paint(Color(0.86, 0.92, 0.96), 0.05)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.avatar.body.add_child(p)
	p.position = Vector3(0.05, 1.05, -1.0)
	return p


func working(_i: int, _delta: float) -> void:
	if _spray != null:
		_spray.emitting = true
	var before: float = 1.0 if _step == 0 else float(STEPS[_step - 1][4])
	var share := 0.0
	for s in spots:
		if s["step"] == _step:
			share += float(s["part"]) * 0.25
	_car.model.look["dirt"] = lerpf(before, float(STEPS[_step][4]), share)
	if Engine.get_process_frames() % 6 == 0:
		_car.model.refresh_look()


func tick(delta: float) -> void:
	super(delta)
	if _spray != null and _busy < 0:
		_spray.emitting = false


func completed(_i: int) -> void:
	_car.model.refresh_look()
	Son.play("frottement", -14.0, 1.4)
	for s in spots:
		if s["step"] == _step and not s["done"]:
			return
	if _step < STEPS.size() - 1:
		_step += 1
		_take_tool()


func all_done() -> void:
	super()
	put_down()


func tasks() -> Array:
	var rows: Array = []
	for k in STEPS.size():
		var n := spots.filter(func(s: Dictionary) -> bool: return s["step"] == k and s["done"]).size()
		rows.append(["%s : %d sur 4" % [STEPS[k][0], n], 2 if n == 4 else (1 if k == _step else 0)])
	rows.append(["Te faire payer par Momo", 1 if count_done() == spots.size() else 0])
	return rows


func verdict(q: float) -> String:
	return "« Rouge ! Elle était rouge ! Enfin… elle est propre, quoi. »" if q >= 0.8 else "« Le client a payé, mais il a gardé ses lunettes de soleil. »"


func doing() -> String:
	return "boulot_lavage"


func tidy() -> void:
	if _spray != null:
		_spray.queue_free()
		_spray = null
	super()
