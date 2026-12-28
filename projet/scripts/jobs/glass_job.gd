extends "res://scripts/jobs/hold_job.gd"
## Laveur de vitres à la tour Horizon : une nacelle pendue sous la terrasse, trois étages, quatre vitres par étage, et le vide dessous.

const Tower := preload("res://scripts/world/city_tower.gd")
const Plan := preload("res://scripts/world/city_plan.gd")
const JobYard := preload("res://scripts/jobs/job_yard.gd")
const ChoreJob := preload("res://scripts/jobs/chore_job.gd")

const FLOORS := 3
const PANES := 4
const STEP := 3.7                          # hauteur d'un étage
const LONG := 6.6
const FACE := Tower.MIDDLE.x - Tower.HALF.x    # façade ouest
const FIRST := Plan.Y + 168.7 - STEP + 0.35    # plancher de la nacelle au premier étage
const RINSE := 4

var _cradle: AnimatableBody3D
var _floor := 0
var _lower := -1.0                         # descente en cours : 0 à 1
var _swing_t := 0.0
var _up := false
var _bucket: Node3D


static func lesson(_id: String) -> Array:
	return ["Yanis : « Première règle : on ne regarde pas en bas. Deuxième règle : tout le monde regarde en bas. »",
		"La nacelle s'arrête à trois étages. À chacun, quatre vitres : mets-toi devant et maintiens %s." % Controls.label("interact"),
		"La raclette se salit : trempe-la dans le seau, au bout de la nacelle, toutes les quatre vitres."]


static func hurdle(j: Jobs) -> String:
	var w: Weather = j.game.world.weather
	return "Trop de vent là-haut : la nacelle reste au sol." if w.kind in ["orage", "pluie"] else ""


func begin() -> void:
	boss_at = JobYard.POSTS[boss][0]
	center = Vector3(Tower.MIDDLE.x, Plan.Y + 85.0, Tower.MIDDLE.y)
	reach = 125.0
	verb = "Nettoyer la vitre"
	hold = 1.9
	near = 1.0
	uses = RINSE
	left = RINSE
	pay = 7.5
	limit = 125.0
	refill = "Rincer la raclette dans le seau"
	empty = "La raclette est sale : rince-la dans le seau"
	refill_reach = 1.2
	refill_at = Vector3(FACE - 0.6, 0, Tower.MIDDLE.y + LONG * 0.5 - 0.45)
	_build()
	for f in FLOORS:
		for k in PANES:
			_pane(f, Tower.MIDDLE.y + 1.5 * (k - (PANES - 1) * 0.5) - 0.3)
	said = "Ne regarde pas en bas. Bon, d'accord : une fois."
	_climb()


func _height(f: int) -> float:
	return FIRST - STEP * f


func _pane(f: int, z: float) -> void:
	var mud := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.42, 2.5)
	mud.mesh = quad
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = ChoreJob._smears()
	m.albedo_color = Color(0.66, 0.62, 0.54, 0.92)
	m.roughness = 0.95
	mud.material_override = m
	mud.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mud.visibility_range_end = 60.0
	add_child(mud)
	mud.position = Vector3(FACE - 0.03, _height(f) + 1.5, z)
	mud.rotation.y = -PI / 2
	add_spot(Vector3(FACE - 0.62, _height(f), z), mud.position, {"mud": m, "floor": f})


## Plancher, garde-corps, moteurs et câbles ; le côté de la façade reste ouvert.
func _build() -> void:
	_cradle = AnimatableBody3D.new()
	_cradle.collision_layer = 2                # arrête le laveur, pas la caméra
	_cradle.sync_to_physics = false
	add_child(_cradle)
	var mb := MeshBuilder.new()
	var alu := JobProps.paint(Color(0.62, 0.63, 0.65), 0.4, 0.8)
	var orange := JobProps.paint(Color(0.85, 0.30, 0.04), 0.5)
	var cable := JobProps.paint(Color(0.10, 0.10, 0.11), 0.5, 0.5)
	mb.box(alu, Vector3(0, -0.04, 0), Vector3(0.95, 0.08, LONG))
	for y: float in [0.55, 1.05]:
		mb.box(alu, Vector3(-0.45, y, 0), Vector3(0.05, 0.05, LONG))
	mb.box(orange, Vector3(-0.45, 0.14, 0), Vector3(0.03, 0.20, LONG))
	for k in 6:
		mb.box(alu, Vector3(-0.45, 0.52, LONG * (k / 5.0 - 0.5) * 0.985), Vector3(0.05, 1.05, 0.05))
	for end: float in [-1.0, 1.0]:
		var z := end * LONG * 0.5
		for y: float in [0.55, 1.05]:
			mb.box(alu, Vector3(0, y, z), Vector3(0.95, 0.05, 0.05))
		mb.box(orange, Vector3(0, 0.95, z + end * 0.16), Vector3(0.36, 0.42, 0.26))
		mb.box(cable, Vector3(0, 21.0, z + end * 0.16), Vector3(0.025, 40.0, 0.025))
	mb.commit(_cradle)
	for part: Array in [[Vector3(0, -0.10, 0), Vector3(1.3, 0.2, LONG)], [Vector3(-0.50, 1.5, 0), Vector3(0.10, 3.0, LONG)],
			[Vector3(0, 1.5, LONG * 0.5 + 0.03), Vector3(1.3, 3.0, 0.10)], [Vector3(0, 1.5, -LONG * 0.5 - 0.03), Vector3(1.3, 3.0, 0.10)]]:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part[1]
		cs.shape = box
		cs.position = part[0]
		_cradle.add_child(cs)
	_bucket = JobProps.put(_cradle, "seau_mousse", Vector3(0, 0, LONG * 0.5 - 0.3))
	_cradle.position = Vector3(FACE - 0.62, _height(0), Tower.MIDDLE.y)


func _climb() -> void:
	game.hands_off()
	await game.taxi.darken()
	if jobs.current == self:
		_up = true
		game.world.city.tower.set_down(_cradle.position, -PI / 2)
		_hold_tool()
		await get_tree().create_timer(0.5).timeout
	await game.taxi.lighten()
	if game.modal == null:
		game.hands_on()


func _hold_tool() -> void:
	carry("raclette", 0.0)


func _ready_for(i: int) -> bool:
	return _up and _lower < 0.0 and spots[i]["floor"] == _floor


func _floor_done() -> bool:
	return spots.all(func(s: Dictionary) -> bool: return s["floor"] != _floor or s["done"])


func offer(at: Vector3) -> Array:
	if not _up and count_done() < spots.size():
		return []
	if _lower >= 0.0:
		return ["…", Callable()]
	if _up and _busy < 0 and _floor_done() and _floor < FLOORS - 1:
		return ["Descendre d'un étage", _go_down]
	return super(at)


func _go_down() -> void:
	_lower = 0.0
	game.avatar.enabled = false
	Son.play("pompe", -16.0, 0.6)


func tick(delta: float) -> void:
	super(delta)
	if jobs.current != self or not _up:
		return
	_swing_t += delta
	var before := _cradle.position.y
	if _lower >= 0.0:
		_lower = minf(1.0, _lower + delta / 2.6)
		_cradle.position.y = lerpf(_height(_floor), _height(_floor + 1), smoothstep(0.0, 1.0, _lower))
		game.avatar.global_position.y += _cradle.position.y - before
		if _lower >= 1.0:
			_lower = -1.0
			_floor += 1
			game.avatar.enabled = game.modal == null
			said = ["", "Plus que deux étages. Les pigeons te jugent.", "Dernier étage !"][_floor]
	_cradle.rotation.x = sin(_swing_t * 0.9) * 0.0035


func working(i: int, _delta: float) -> void:
	(spots[i]["mud"] as StandardMaterial3D).albedo_color.a = 0.92 * (1.0 - float(spots[i]["part"]))


func completed(_i: int) -> void:
	if _floor_done():
		said = "Étage terminé." if _floor < FLOORS - 1 else said
	else:
		said = "On voit de nouveau le ciel dedans." if left > 0 else "La raclette laisse des traces. Le seau est au bout de la nacelle."


func refilled() -> void:
	said = "Raclette propre."
	get_tree().create_timer(0.9).timeout.connect(func() -> void:
		if arms != null and _busy < 0:
			gesture("porter"))


func all_done() -> void:
	super()
	_return()


## Retour sur le trottoir, à côté de Yanis.
func _return() -> void:
	game.hands_off()
	await game.taxi.darken()
	if jobs.current == self:
		_land()
	await get_tree().create_timer(0.4).timeout
	await game.taxi.lighten()
	if game.modal == null:
		game.hands_on()


func _land() -> void:
	if _up:
		_up = false
		game.world.city.tower.set_down(boss_at + Vector3(-1.4, 0, 1.6), 0.0)


func goals() -> Array:
	return super() if not _up else []


func tasks() -> Array:
	var n := count_done()
	return [["Vitres propres : %d sur %d" % [n, spots.size()], 2 if n == spots.size() else 1],
		["Étage %d sur %d" % [_floor + 1, FLOORS], 2 if n == spots.size() else 1],
		["Raclette propre" if left > 0 else "Raclette sale", 1], ["Te faire payer par Yanis", 1 if n == spots.size() else 0]]


func verdict(q: float) -> String:
	return "« Impeccable. Au quarantième, une dame t'a fait un signe. Elle disait bravo. Je crois. »" if q >= 0.8 else "« C'est propre. Enfin… c'est moins sale. D'en bas, personne ne verra. »"


func doing() -> String:
	return "boulot_tour"


func tidy() -> void:
	_land()
	super()
