class_name Police
extends Node3D
## Radars fixes, contrôles de gendarmerie au bord des routes et permis à points.
## Pas de police partout : quelques endroits connus, annoncés par un panneau, et une patrouille qui change de place.

## Route, distance depuis son début, sens contrôlé, vitesse autorisée.
const RADARS := [["nationale", 3140.0, true, 50], ["zone", 84.0, false, 50], ["nationale", 1180.0, false, 90]]
const SPOTS := [["nationale", 640.0, true, 90], ["nationale", 1960.0, false, 90], ["zone", 330.0, false, 70], ["nationale", 2620.0, true, 90]]
const STOP_TIME := 16.0
const NAMES := ["Adjudant Morel", "Gendarme Vidal"]

var main: Node
var patrol := -1                         # emplacement de la patrouille, -1 : elle est rentrée

var _checks: Array = []                  # points de contrôle : {at, dir, half, limit, last, radar}
var _flash: ColorRect
var _lamp: OmniLight3D
var _flash_time := 0.0
var _car: ParkedCar
var _officer: NPC
var _tripod: Node3D
var _bar_lights: Array = []
var _call := {}                          # contrôle en cours : {time, speed, limit, reason}
var _still := 0.0
var _last_hour := -1.0
var _moved_at := -100.0
var _stand := Vector3.ZERO


func setup(game: Node) -> void:
	main = game
	var places: Places = main.world.places
	var mb := MeshBuilder.new()
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.46, 0.48, 0.50)
	grey.roughness = 0.6
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.02, 0.02, 0.025)
	black.roughness = 0.12
	for r in RADARS:
		var spot := _road_point(r[0], r[1], r[2])
		var at: Vector3 = spot.at + spot.right * (spot.half + 1.7)
		at.y = main.world.ground_at(at.x, at.z)
		var yaw := atan2(-spot.dir.x, -spot.dir.z)
		var b := Basis(Vector3.UP, yaw)
		mb.box(grey, at + Vector3(0, 0.12, 0), Vector3(0.95, 0.24, 0.85), yaw)
		mb.box(grey, at + Vector3(0, 0.86, 0), Vector3(0.72, 1.30, 0.62), yaw)
		mb.box(grey, at + Vector3(0, 1.54, 0), Vector3(0.80, 0.07, 0.70), yaw)
		# la vitre regarde les voitures qui arrivent
		mb.box(black, at + b * Vector3(0, 1.18, 0.31), Vector3(0.54, 0.44, 0.03), yaw)
		mb.box(black, at + b * Vector3(0, 0.60, 0.31), Vector3(0.40, 0.24, 0.03), yaw)
		_wall(at + Vector3(0, 0.8, 0), Vector3(0.8, 1.6, 0.7), yaw)
		_checks.append({"at": spot.at, "dir": spot.dir, "half": spot.half, "limit": r[3], "last": NAN, "radar": at + Vector3(0, 1.2, 0)})
		places.sign_post(r[0], r[1] + (-150.0 if r[2] else 150.0), r[2], ["radar", "limite_%d" % r[3]], 1.35)
	mb.commit(self)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(1.0, 0.72, 0.50)
	_lamp.omni_range = 26.0
	_lamp.light_energy = 0.0
	_lamp.visible = false
	add_child(_lamp)
	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	_flash = ColorRect.new()
	_flash.color = Color(1.0, 0.94, 0.86, 0.0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_flash)
	_build_patrol()
	_place_patrol(randi() % SPOTS.size())


func _road_point(road_id: String, meters: float, forward: bool) -> Dictionary:
	var road: Dictionary = main.world.region.roads[road_id]
	var i := clampi(int(meters / 4.0), 1, road.points.size() - 2)
	var d: Vector3 = (road.points[i + 1] - road.points[i - 1])
	d.y = 0.0
	d = d.normalized() * (1.0 if forward else -1.0)
	return {"at": road.points[i], "dir": d, "right": d.cross(Vector3.UP), "half": float(road.width) * 0.5}


func _wall(center: Vector3, size: Vector3, yaw: float) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.transform = Transform3D(Basis(Vector3.UP, yaw), center)
	add_child(body)


# --- La patrouille ------------------------------------------------------------------------------------------

func _build_patrol() -> void:
	_car = ParkedCar.new()
	add_child(_car)
	var look := Events.look("rallye", Color(0.008, 0.045, 0.20), 0.35)
	look["finish"] = "verni"
	look["rust"] = 0.0
	look["dirt"] = 0.06
	look["rim"] = Color(0.5, 0.5, 0.52)
	var name_ := Livery.make("texte")
	name_.merge({"text": "GENDARMERIE", "font": "large", "size": 0.21, "x": 0.12, "y": 0.60}, true)
	var hood := name_.duplicate()
	hood.merge({"side": "dessus", "angle": 90.0, "size": 0.17, "x": -1.40, "y": 0.0}, true)
	look["stickers"] = [name_, hood]
	_car.setup("rallye", State.stock_slots("rallye", 1.0), look, [], 0.0)
	# rampe bleue sur le toit
	var top := float(_car.info["height"])
	var bm := MeshBuilder.new()
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.03, 0.03, 0.035)
	bm.box(dark, Vector3(0, top + 0.02, 0.10), Vector3(0.98, 0.05, 0.20))
	bm.commit(_car)
	for side in [-1.0, 1.0]:
		var lens := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.36, 0.10, 0.18)
		lens.mesh = mesh
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.02, 0.09, 0.55)
		m.roughness = 0.15
		m.emission_enabled = true
		m.emission = Color(0.05, 0.25, 1.0)
		m.emission_energy_multiplier = 0.0
		lens.material_override = m
		lens.position = Vector3(side * 0.29, top + 0.09, 0.10)
		_car.add_child(lens)
		var light := OmniLight3D.new()
		light.light_color = Color(0.15, 0.35, 1.0)
		light.omni_range = 14.0
		light.light_energy = 0.0
		light.visible = false
		light.position = lens.position + Vector3(side * 0.2, 0.25, 0)
		_car.add_child(light)
		_bar_lights.append([m, light])
	_officer = NPC.new()
	add_child(_officer)
	var person := Humanoid.random_look()
	person.merge({"gender": 0, "outfit": 1, "top": 0, "bottom": 1, "hair_style": Humanoid.CAP, "cap": 0, "glasses": 0, "beard": [0, 0, 2].pick_random()}, true)
	_officer.setup(person, NAMES.pick_random())
	_officer.player = main.avatar
	# jumelles de contrôle sur trépied
	_tripod = Node3D.new()
	var tb := MeshBuilder.new()
	for k in 3:
		var a := TAU * k / 3.0
		tb.beam(dark, Vector3(0, 1.28, 0), Vector3(cos(a) * 0.34, 0.0, sin(a) * 0.34), 0.012)
	tb.box(dark, Vector3(0, 1.36, 0), Vector3(0.20, 0.13, 0.26))
	tb.commit(_tripod)
	add_child(_tripod)
	_checks.append({"at": Vector3.ZERO, "dir": Vector3.FORWARD, "half": 4.0, "limit": 90, "last": NAN, "radar": null})


func _place_patrol(i: int) -> void:
	patrol = i
	_moved_at = Time.get_ticks_msec() / 1000.0
	var here := i >= 0
	for node: Node3D in [_car, _officer, _tripod]:
		node.visible = here
	_car.collision_layer = 2 if here else 0
	if not here:
		_car.global_position = Vector3(0, -60, 0)
		_officer.global_position = Vector3(0, -60, 0)
		return
	var s: Array = SPOTS[i]
	var spot := _road_point(s[0], s[1], s[2])
	var at: Vector3 = spot.at + spot.right * (spot.half + 2.7) + spot.dir * 7.0
	at.y = main.world.ground_at(at.x, at.z) + 0.02
	_car.global_transform = Transform3D(main.events._slope(at) * Basis(Vector3.UP, atan2(-spot.dir.x, -spot.dir.z)), at)
	_stand = spot.at + spot.right * (spot.half + 1.5) + spot.dir * 2.4
	_stand.y = main.world.ground_at(_stand.x, _stand.z) + 0.02
	_officer.global_position = _stand
	_officer.rotation.y = atan2(spot.dir.x, spot.dir.z)          # tourné vers ceux qui arrivent
	_officer._rest_angle = _officer.rotation.y
	var tool_: Vector3 = _stand - spot.dir * 0.55
	tool_.y = main.world.ground_at(tool_.x, tool_.z)
	_tripod.global_transform = Transform3D(Basis(Vector3.UP, _officer.rotation.y), tool_)
	var c: Dictionary = _checks[-1]
	c.at = spot.at
	c.dir = spot.dir
	c.half = spot.half
	c.limit = s[3]
	c.last = NAN


# --- Surveillance -------------------------------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if main == null or not main.playing or not main.driving or main.events.active():
		return
	var car: GameCar = main.car
	var p := car.global_position
	for i in _checks.size():
		var c: Dictionary = _checks[i]
		if i == _checks.size() - 1 and patrol < 0:
			continue
		var rel: Vector3 = p - (c.at as Vector3)
		var along := rel.dot(c.dir)
		if absf(along) > 40.0 or absf(rel.dot((c.dir as Vector3).cross(Vector3.UP))) > float(c.half) + 2.0 or absf(rel.y) > 5.0:
			c.last = NAN
			continue
		if not is_nan(c.last) and float(c.last) < 0.0 and along >= 0.0:
			_measure(car, c)
		c.last = along


## Un radar fixe devant la voiture, à moins de 170 m ?
func radar_ahead(car: GameCar) -> bool:
	for c in _checks:
		if c.radar != null:
			var along := (car.global_position - (c.at as Vector3)).dot(c.dir)
			if along < -20.0 and car.global_position.distance_to(c.at) < 170.0 and car.linear_velocity.dot(c.dir) > 3.0:
				return true
	return false


func _measure(car: GameCar, c: Dictionary) -> void:
	var kmh: float = car.linear_velocity.dot(c.dir) * 3.6
	var kept := kmh - (5.0 if kmh < 100.0 else kmh * 0.05)      # marge en faveur du conducteur
	var limit := int(c.limit)
	if c.radar != null:
		if kept >= limit + 1.0:
			_lamp.global_position = c.radar
			_flash_time = 0.22
			Son.play("flash", -4.0)
			_sanction(kmh, kept, limit, false)
	elif _call.is_empty():
		var blind: bool = main.world.night > 0.5 and not car.lights_on
		if kept >= limit + 1.0 or blind:
			_call = {"time": STOP_TIME, "speed": kmh, "kept": kept, "limit": limit, "reason": "vitesse" if kept >= limit + 1.0 else "phares"}
			_still = 0.0
			Son.play_at("sifflet", _officer.global_position, 0.0)
			_officer.body.wave()
			main.hud.toast("Contrôle de gendarmerie ! On te fait signe : arrête-toi sur le côté.")


static func fine_for(kept: float, limit: int) -> Array:
	var over := kept - limit
	if over < 20.0:
		return [90, 1 if limit <= 50 else 0]
	if over < 30.0:
		return [135, 2]
	if over < 40.0:
		return [135, 3]
	if over < 50.0:
		return [135, 4]
	return [300, 6]


func _sanction(kmh: float, kept: float, limit: int, fled: bool) -> void:
	var cost := fine_for(kept, limit)
	if fled:
		cost = [cost[0] * 2, maxi(cost[1], 1) + 2]
	var text := "%d km/h, retenu %d au lieu de %d." % [roundi(kmh), floori(kept), limit]
	main.hud.toast(("Flash ! " if not fled else "Tu as filé, mais ils ont ta plaque. ") + text + " " + _charge(cost[0], cost[1]))


## Prend l'argent et les points ; renvoie la phrase à afficher.
func _charge(money: int, points: int) -> String:
	var paid := mini(money, State.money)
	State.add_money(-paid, "Amendes")
	State.points -= points
	var text := "Amende : %d €" % money
	if paid < money:
		text += ", tu n'avais que %d €" % paid
	if points > 0:
		text += ", %d point%s en moins" % [points, "s" if points > 1 else ""]
	if State.points <= 0:
		var course := mini(State.money, 200)
		State.add_money(-course, "Stage de récupération de points")
		State.points = 6
		text += ". Plus de points ! Stage de conduite (%d €), et tu repars avec 6 points" % course
	elif points > 0:
		text += " (il t'en reste %d)" % State.points
	main._save()
	return text + "."


# --- Le contrôle --------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if main == null:
		return
	if _flash_time > 0.0:
		_flash_time -= delta
		var k := clampf(_flash_time / 0.22, 0.0, 1.0)
		_flash.color.a = 0.55 * k * k
		_lamp.visible = _flash_time > 0.0
		_lamp.light_energy = 14.0 * k
	_blink()
	if not main.playing:
		return
	if patrol >= 0:
		_keep_safe()
	var hour: float = main.world.weather.hour
	if _last_hour >= 0.0 and hour < _last_hour - 12.0 and State.points < 12:
		State.points += 1                                 # une journée sans histoire de plus
	_last_hour = hour
	if not _call.is_empty():
		_follow_call(delta)
	elif Time.get_ticks_msec() / 1000.0 - _moved_at > 420.0 and (patrol < 0 or main._player_position().distance_to(_car.global_position) > 350.0):
		_place_patrol([-1, 0, 1, 2, 3].pick_random())


## Le gendarme saute de côté si on lui fonce dessus, et reprend sa place quand on est loin.
func _keep_safe() -> void:
	var car: GameCar = main.car
	var rel := _officer.global_position - car.global_position
	var v := car.linear_velocity
	var ahead := rel.dot(v) / maxf(v.length_squared(), 1.0)
	_officer.cars = [car] if v.length() > 4.0 and ahead > 0.0 and ahead < 0.9 and (rel - v * ahead).length() < 1.5 else []
	if rel.length() > 90.0 and _officer.global_position.distance_to(_stand) > 0.3:
		_officer.global_position = _stand


func _blink() -> void:
	var on := not _call.is_empty()
	var beat := fmod(Time.get_ticks_msec() * 0.001, 0.5) < 0.25
	for i in 2:
		var lit: bool = on and beat == (i == 0)
		_bar_lights[i][0].emission_energy_multiplier = 9.0 if lit else 0.0
		_bar_lights[i][1].visible = lit
		_bar_lights[i][1].light_energy = 5.0 if lit else 0.0


## Personne ne me fait signe de m'arrêter ?
func calm() -> bool:
	return _call.is_empty()


func _follow_call(delta: float) -> void:
	if main.modal != null:
		return
	var car: GameCar = main.car
	_call.time -= delta
	_still = _still + delta if car.linear_velocity.length() < 1.0 else 0.0
	if _still > 0.6 and car.global_position.distance_to(_officer.global_position) < 170.0:
		_talk()
	elif _call.time <= 0.0:
		var c := _call
		_call = {}
		if c.reason == "vitesse":
			_sanction(c.speed, c.kept, c.limit, true)
		else:
			main.hud.toast("Tu as filé, mais ils ont ta plaque. " + _charge(90, 1))


## Ce qui ne va pas sur la voiture, dit comme un gendarme.
func faults(car: GameCar) -> Array:
	var out: Array = []
	for slot in ["headlight_l", "headlight_r", "taillight_l", "taillight_r"]:
		if not car.model.lamp_works(slot):
			out.append(Data.PARTS[slot]["name"].to_lower() + " hors service")
	if not car.has_part("bumper_f") or not car.has_part("bumper_r"):
		out.append("pare-chocs manquant")
	if car.cond("tires") < 0.3:
		out.append("pneus lisses")
	return out


func _talk() -> void:
	var c := _call
	var car: GameCar = main.car
	var m := Modal.new("Contrôle de gendarmerie", "", 560.0, 250.0)
	var cost: Array = fine_for(c.kept, c.limit) if c.reason == "vitesse" else [45, 0]
	if c.reason == "vitesse":
		m.add_text("« Bonjour. %d km/h retenus, au lieu de %d. Vous étiez pressé ? »" % [floori(c.kept), c.limit], UIKit.TEXT)
	else:
		m.add_text("« Bonjour. En pleine nuit sans phares, on ne vous voit pas arriver. Allumez-les. »", UIKit.TEXT)
	var list := faults(car)
	if not list.is_empty():
		m.add_text("« Et je vois : %s. Remettez-moi ça en état, je ferme les yeux pour aujourd'hui. »" % ", ".join(list))
	m.add_text("Permis : %d points sur 12." % State.points)
	m.add_button("Payer l'amende (%d €%s)" % [cost[0], ", %d point%s" % [cost[1], "s" if cost[1] > 1 else ""] if cost[1] > 0 else ""],
		func(): main.hud.toast(_charge(cost[0], cost[1])); m.close())
	m.add_button("S'excuser poliment", func():
		# un conducteur sans histoire, à peine trop rapide, s'en tire parfois
		if State.points >= 11 and float(c.kept) < float(c.limit) + 20.0 and randf() < 0.5:
			main.hud.toast("« Bon… Casier vierge. Ça ira pour cette fois, levez le pied. »")
			Son.play("ui_succes", -8.0, 1.0, "Interface")
		else:
			main.hud.toast("« Les excuses, c'est bien. Le chèque aussi. » " + _charge(cost[0], cost[1]))
		m.close())
	m.closed.connect(func(): _call = {})
	main._open_modal(m)
	_officer.converse(4.0, "serieux")
