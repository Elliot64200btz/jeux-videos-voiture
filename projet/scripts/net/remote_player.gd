class_name RemotePlayer
extends Node3D
## Un ami dans la partie : sa voiture, lui-même au volant ou à pied, et son nom au-dessus de lui.

const KIND := 2                          # paquet « à pied »
## Une couleur par joueur, loin de l'orangé qui veut dire « toi » dans le jeu.
const COLORS := [Color(0.42, 0.78, 1.0), Color(1.0, 0.45, 0.42), Color(0.56, 0.92, 0.46), Color(1.0, 0.60, 0.88),
	Color(0.74, 0.64, 1.0), Color(0.36, 0.92, 0.85), Color(0.84, 0.72, 0.60), Color(0.88, 0.96, 0.45)]
const BEHIND := 130.0                    # à pied, on le montre un peu dans le passé : son pas reste régulier
const DOINGS := {"bricole": "bricole sa voiture", "menu": "regarde un menu", "carte": "regarde la carte", "personnage": "se change", "absent": "s'est absenté", "telephone": "regarde son téléphone", "epreuve": "en pleine épreuve",
	"boulot_garage": "aide Marcel au garage", "boulot_tri": "trie les métaux", "boulot_livraison": "livre dans le village",
	"boulot_fleurs": "arrose les fleurs", "boulot_affiches": "colle des affiches", "boulot_dechets": "ramasse les déchets", "boulot_vitres": "lave les vitrines",
	"boulot_tonte": "tond la pelouse", "boulot_poubelles": "sort les poubelles", "boulot_marche": "monte le marché", "boulot_demenage": "déménage un canapé",
	"boulot_bois": "range du bois", "boulot_chantier": "monte un mur", "boulot_pompe": "sert à la pompe", "boulot_lavage": "lave une voiture",
	"boulot_depannage": "dépanne quelqu'un", "boulot_taxi": "fait le taxi", "boulot_pizza": "livre des pizzas", "boulot_express": "livre des colis urgents",
	"boulot_tour": "lave les vitres d'une tour"}

var id := 0
var home := -1                           # sa maison dans l'impasse, ou -1
var title := "Joueur"
var color := Color.WHITE
var car: GameCar
var body: Humanoid
var aboard := false
var doing := ""
var person := {}

var _online: Online
var _driver: Humanoid
var _said := ""                          # sa dernière phrase, affichée quelques secondes
var _said_time := 0.0
var _steps: Array = []                   # à pied : [heure, place, cap, allure]
var _stride := 0.0
var _pace := 0.0
var _act := 0                            # saut, geste… en cours (Moves.replay)
var entry: CarEntry                      # montée ou descente en cours
var _entry_at := -10000
var _ended := false
var _solid := false
var _my_jumps := -1
var _scraps: Array = []                  # pièces tombées de sa voiture : [objet, secondes restantes]


func setup(owner: Online, number: int, card: Dictionary) -> void:
	_online = owner
	id = number
	name = "Joueur%d" % number
	color = COLORS[(number - 1) % COLORS.size()]
	rename(card)


func rename(card: Dictionary) -> void:
	title = NetTidy.player_name(card.get("nom"))


## Où il se trouve, en voiture ou à pied.
func place() -> Vector3:
	if not aboard and body != null and body.visible:
		return body.global_position
	return car.global_position if car != null else Vector3.ZERO


func here() -> bool:
	return car != null and car.visible


func speed() -> float:
	return car.speed if car != null and aboard else _pace


# --- Nouvelles reçues -------------------------------------------------------------------------

## Sa voiture : modèle, pièces, peinture, bosses. Seules les parties qui ont changé arrivent.
func describe(d: Dictionary) -> void:
	var model := NetTidy.car_id(d.get("id"))
	if car == null or car.car_id != model:
		if not d.has("slots") or not d.has("look"):
			return
		_build(model, d)
		return
	if d.has("slots"):
		car.slots = NetTidy.slots(model, d["slots"])
	if d.has("impacts"):
		car.impacts = NetTidy.impacts(d["impacts"])
		car.model.impacts = car.impacts
	if d.has("look"):
		car.look = NetTidy.look(model, d["look"])
	if d.has("impacts"):
		car.model.refresh_impacts()
	if d.has("look"):
		car.refresh_look()
	car.refresh_parts()
	car.retune()


func _build(model: String, d: Dictionary) -> void:
	var before := car
	car = GameCar.new()
	car.configure(model, NetTidy.slots(model, d.get("slots")), NetTidy.look(model, d.get("look")), NetTidy.impacts(d.get("impacts")))
	car.follower = CarFollower.new(_online)
	car.visible = false
	add_child(car)
	car.lighten()
	car.set_solid(false)
	_solid = false
	car.part_lost.connect(func(_slot: String, _part: Dictionary, scrap: RigidBody3D) -> void: _scraps.append([scrap, 25.0]))
	if before != null:
		if before.follower.last != null:
			car.follower.receive(before.follower.last)
		_online.car_gone(before)
		before.queue_free()
	_driver = null
	_seat()
	_online.car_came(car)


func dress(d: Dictionary) -> void:
	person = NetTidy.person(d)
	if body == null:
		body = Humanoid.new()
		body.visible = false
		body.top_level = true
		add_child(body)
	body.build(person)
	if _driver != null:
		_driver.queue_free()
		_driver = null
	_seat()


## Assoit son personnage au volant de sa voiture.
func _seat() -> void:
	if car == null or person.is_empty() or _driver != null:
		return
	_driver = Humanoid.new()
	car.add_child(_driver)
	_driver.build(person)
	_driver.drive(car.model, car)
	Graphics.set_inside(_driver)
	for mesh: GeometryInstance3D in _driver.find_children("*", "GeometryInstance3D", true, false):
		mesh.visibility_range_end = 30.0
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_driver.visible = aboard


## Il monte ou descend : son conducteur fait les gestes, ses portières suivent les siennes.
func _begin_entry(getting_in: bool) -> void:
	if entry != null or _driver == null or not car.visible or car.global_position.distance_to(_online.game.camera.cam.global_position) > 40.0:
		return
	if _ended == getting_in and Time.get_ticks_msec() - _entry_at < 2500:
		return
	_entry_at = Time.get_ticks_msec()
	var here := car.global_transform.affine_inverse() * (_steps[-1][1] as Vector3)
	entry = CarEntry.new(_driver, car.model, getting_in, here.x < 0.0)
	entry.moves_door = false
	_driver.visible = true


func hear_car(bytes: PackedByteArray) -> void:
	if car == null:
		return
	var s := CarState.read(bytes)
	if s == null:
		return
	car.follower.receive(s)
	if not car.visible:
		car.visible = true
		if _online.link.me > id:
			_make_room.call_deferred()
	if s.aboard != aboard or (_driver != null and _driver.visible != s.aboard and entry == null):
		aboard = s.aboard
		if _driver != null:
			_driver.visible = aboard or entry != null
	if aboard:
		_steps.clear()


## Sa voiture vient d'apparaître, peut-être là où est garée la mienne.
func _make_room() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if car != null and is_instance_valid(car):
		_online.game.make_room(car)


static func write_walk(at: float, where: Vector3, heading: float, pace: float, act := 0) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(21)
	b[0] = KIND
	b[1] = clampi(roundi(pace * 30.0), 0, 255)
	b.encode_u32(2, int(at) & 0xffffffff)
	for i in 3:
		b.encode_float(6 + i * 4, where[i])
	b.encode_s16(18, clampi(roundi(wrapf(heading, -PI, PI) / PI * 32767.0), -32767, 32767))
	b[20] = clampi(act, 0, 255)
	return b


func hear_walk(b: PackedByteArray) -> void:
	if b.size() != 21:
		return
	var where := Vector3(b.decode_float(6), b.decode_float(10), b.decode_float(14))
	if not where.is_finite() or absf(where.x) > 4000.0 or absf(where.z) > 4000.0 or absf(where.y) > 2000.0:
		return
	var at := float(b.decode_u32(2))
	if not _steps.is_empty() and at <= _steps[-1][0]:
		return
	_steps.append([at, where, b.decode_s16(18) / 32767.0 * PI, b[1] / 30.0, b[20]])
	if b[20] in [30, 31]:
		_begin_entry(b[20] == 30)
	if _steps.size() > 24:
		_steps.pop_front()


func hit(d: Variant) -> void:
	if car == null or not car.visible or not d is Array or d.size() != 4:
		return
	var lost: Array = (d[3] as Array).slice(0, 6).filter(func(s: Variant) -> bool: return s is String) if d[3] is Array else []
	car.show_hit(NetTidy.point(d[0], 4.0), NetTidy.point(d[1], 1.0), NetTidy.number(d[2], 0.0, 40.0), lost)


func open_doors(d: Variant) -> void:
	if car == null or not d is Dictionary:
		return
	for n in car.model.opening:
		if d.has(n):
			car.model.opening[n] = NetTidy.number(d[n], 0.0, 1.0)


func wave() -> void:
	if body != null and body.visible:
		body.wave()


# --- À chaque image ---------------------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if car == null:
		return
	var mine: GameCar = _online.game.car
	if car.follower.landed() or (mine != null and mine.jumps != _my_jumps):
		_my_jumps = mine.jumps if mine != null else -1
		if _solid and _overlaps(mine, 0.2):
			_solid = false
			car.set_solid(false)
	var allowed := _online.contest.touches(id)
	if _solid and not allowed:
		_solid = false
		car.set_solid(false)
	if not _solid and allowed and car.follower.last != null and not _overlaps(mine, 0.5):
		_solid = true
		car.set_solid(true)


func _overlaps(mine: GameCar, margin: float) -> bool:
	if mine == null or car == null:
		return false
	# sa voiture vue depuis la mienne, dans une boîte alignée sur la mienne
	var rel := mine.global_transform.affine_inverse() * car.global_transform
	var across := absf(rel.basis.z.x)
	var along := absf(rel.basis.z.z)
	var w := float(car.info["width"]) * 0.5
	var l := float(car.info["half_length"])
	return absf(rel.origin.y) < 2.5 and absf(rel.origin.x) < float(mine.info["width"]) * 0.5 + w * along + l * across + margin \
		and absf(rel.origin.z) < float(mine.info["half_length"]) + l * along + w * across + margin


func _process(delta: float) -> void:
	for row: Array in _scraps.duplicate():
		row[1] -= delta
		if row[1] <= 0.0 or not is_instance_valid(row[0]):
			_scraps.erase(row)
			if is_instance_valid(row[0]):
				row[0].queue_free()
	_said_time -= delta
	_walk(delta)


## À pied : entre deux positions reçues, un peu en retard pour toujours savoir où il va.
func _walk(delta: float) -> void:
	if body == null:
		return
	if entry != null:
		entry.advance(delta)
		if entry.done():
			entry.settle()
			_ended = entry.boarding
			entry = null
			_driver.visible = aboard
	var on_foot := not aboard and not _steps.is_empty() and entry == null
	if body.visible != on_foot:
		body.visible = on_foot
		if on_foot:
			body.global_position = _steps[-1][1]
			body.rotation.y = _steps[-1][2]
	if not on_foot:
		_pace = 0.0
		return
	var at := _online.clock - BEHIND
	while _steps.size() > 2 and _steps[1][0] <= at:
		_steps.pop_front()
	var a: Array = _steps[0]
	var b: Array = _steps[mini(1, _steps.size() - 1)]
	var k := clampf((at - a[0]) / maxf(b[0] - a[0], 1.0), 0.0, 1.0) if b != a else 1.0
	var goal: Vector3 = (a[1] as Vector3).lerp(b[1], k)
	if body.global_position.distance_to(goal) > 5.0:
		body.global_position = goal
	body.global_position = body.global_position.lerp(goal, minf(1.0, delta * 18.0))
	body.rotation.y = lerp_angle(body.rotation.y, lerp_angle(a[2], b[2], k), minf(1.0, delta * 14.0))
	_pace = move_toward(_pace, lerpf(a[3], b[3], k), delta * 20.0)
	body.animate(_pace, delta)
	body.gait.feel(delta)
	if a[4] != _act:
		_act = a[4]
		Moves.replay(body, _act)
	_stride += _pace * delta
	if _stride > (1.15 if _pace > 3.0 else 0.72):
		_stride = 0.0
		Son.step("bitume", body.global_position, _pace > 3.0)


# --- Son nom à l'écran (voir NameTags) ------------------------------------------------------------------

func shown() -> bool:
	return here() or (body != null and body.visible)


## Juste au-dessus de sa tête ou de son toit.
func top() -> Vector3:
	if not aboard and body != null and body.visible:
		return body.global_position + Vector3.UP * (body.eye_height() + 0.36)
	return car.global_position + Vector3.UP * (float(car.info["height"]) + 0.42)


## Ce qu'il vient de dire, ou ce qu'il fait quand il ne tient ni le volant ni ses jambes.
func note() -> String:
	if car != null and car.follower.last != null and car.follower.silence() > 3.0:
		return "connexion difficile…"
	return "« %s »" % _said if _said_time > 0.0 else DOINGS.get(doing, "")


func say(text: String) -> void:
	_said = text if text.length() < 46 else text.left(44) + "…"
	_said_time = 4.0 + text.length() * 0.06
