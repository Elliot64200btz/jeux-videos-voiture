class_name Opening
extends CineFilm
## Le film d'ouverture : une épave dans la brume, la course, le drift, la survie, l'accident… et le titre.
## Le montage tombe sur la musique : 126 temps par minute, une mesure dure 1,905 s.

const BAR := 60.0 / 126.0 * 4.0
const WRECK := Vector3(104, Scrapyard.Y + 0.01, 270)
const TITLE := "ROUILLE & GOMME"

var wreck: GameCar
var _set: Node3D
var _crowd: Array = []
var _screen: CanvasLayer
var _black: ColorRect
var _white: ColorRect
var _title: CineTitle
var _fire: Node3D
var _survivor: Humanoid
var _lamp: SpotLight3D


func _init() -> void:
	acts = {
		"eveil": {"hour": 6.72, "sky": "clair", "mist": 0.012},
		"course": {"hour": 7.75, "sky": "clair", "take": "course", "cast": "neuves"},
		"col": {"hour": 8.1, "sky": "clair", "take": "col", "cast": "neuves"},
		"drift": {"hour": 20.97, "sky": "clair", "take": "drift", "cast": "neuves", "exposure": 1.35, "beams": 0.16},
		"survie": {"hour": 22.6, "sky": "orage", "take": "survie", "cast": "abimees", "exposure": 3.0, "beams": 0.32, "rim": [Vector3(-2.5, 5.0, 7.0), 3.0], "fill": [Vector3(3.0, 2.6, -6.0), 1.5]},
		"accident": {"hour": 23.0, "sky": "orage", "take": "accident", "cast": "abimees", "exposure": 3.0, "beams": 0.32, "rim": [Vector3(2.5, 5.0, 6.0), 2.6], "fill": [Vector3(-3.0, 2.6, -5.0), 1.6]},
	}
	shots = [
		# --- Éveil : 6 mesures
		{"act": "eveil", "for": 2.0 * BAR, "cam": "rail", "pos": [WRECK + Vector3(-12.5, 0.64, 5.5), WRECK + Vector3(-9.5, 0.34, 4.0)], "look": [WRECK + Vector3(2, 0.5, -1), WRECK + Vector3(1, 0.15, -0.4)], "fov": [38.0, 34.0], "shake": 0.12, "name": "brume"},
		{"act": "eveil", "for": BAR, "cam": "epave", "pos": [Vector3(-0.95, 1.18, -1.75), Vector3(-0.35, 1.10, -1.95)], "look": [Vector3(0.0, 0.72, -1.15), Vector3(0.55, 0.70, -1.25)], "fov": 40.0, "shake": 0.10, "sharp": 1.6, "name": "rouille"},
		{"act": "eveil", "for": BAR, "cam": "epave", "pos": [Vector3(0.12, 1.02, 0.42), Vector3(0.10, 1.02, 0.34)], "look": Vector3(-0.32, 0.78, -0.75), "fov": 46.0, "shake": 0.10, "name": "tableau", "inside": true},
		{"act": "eveil", "for": BAR, "cam": "epave", "pos": [Vector3(-1.45, 0.62, -2.95), Vector3(-1.25, 0.60, -2.75)], "look": Vector3(-0.50, 0.56, -2.0), "fov": 36.0, "shake": 0.10, "name": "phare"},
		{"act": "eveil", "for": BAR, "cam": "epave", "pos": [Vector3(-2.35, 0.62, -4.3), Vector3(-2.05, 0.58, -3.95)], "look": Vector3(0.0, 0.56, -0.7), "fov": 40.0, "shake": 0.35, "name": "reveil"},
		# --- Course : 10 mesures
		{"act": "course", "at": 0.8, "for": BAR, "cam": "bord", "pos": [Vector3(-2.05, 0.58, -3.95), Vector3(-1.75, 0.55, -3.7)], "look": Vector3(0.0, 0.56, -0.7), "fov": 40.0, "shake": 0.2, "name": "grille"},
		{"act": "course", "at": 1.9, "for": 0.5 * BAR, "cam": "visage", "fov": 36.0, "shake": 0.25, "name": "pilote", "inside": true},
		{"act": "course", "at": 2.95, "for": 0.5 * BAR, "cam": "bord", "pos": Vector3(1.55, 0.24, 2.45), "look": Vector3(0.70, 0.32, 1.15), "fov": 42.0, "shake": 0.5, "name": "roue"},
		{"act": "course", "at": 4.9, "for": BAR, "cam": "trepied", "pos": Vector3(-20.5, 0.34, 95.0), "look": Vector3(0, 0.5, 0), "fov": 46.0, "shake": 0.4, "lead": 0.05, "name": "depart"},
		{"act": "course", "at": 8.6, "for": BAR, "cam": "voisine", "pos": [Vector3(3.7, 0.62, -2.2), Vector3(3.5, 0.70, -0.6)], "look": Vector3(0.1, 0.55, 0.3), "fov": 46.0, "shake": 0.5, "name": "village"},
		{"act": "course", "at": 12.5, "for": BAR, "cam": "trepied", "pos": Vector3(152.5, 0.7, 66.0), "look": Vector3(0, 0.5, 0), "fov": 30.0, "shake": 0.35, "lead": 0.08, "name": "virage"},
		{"act": "course", "at": 14.4, "for": BAR, "on": 1, "cam": "bord", "pos": Vector3(0.10, 1.06, 0.62), "look": Vector3(-0.02, 0.86, -4.0), "fov": 58.0, "shake": 0.5, "near": 0.03, "name": "a bord", "inside": true},
		{"act": "col", "at": 9.4, "for": 1.5 * BAR, "cam": "trepied", "pos": Vector3(-398.5, 6.9, -554.9), "look": Vector3(0, 0.4, 0), "fov": 46.0, "shake": 0.3, "snap": 5.0, "name": "epingle"},
		{"act": "col", "at": 13.4, "for": 0.5 * BAR, "on": 1, "cam": "voisine", "pos": Vector3(1.9, 0.75, -4.6), "look": Vector3(-0.2, 0.55, 2.0), "fov": 44.0, "shake": 0.6, "name": "poursuite"},
		{"act": "col", "at": 22.7, "for": BAR, "cam": "trepied", "pos": Vector3(-601, 0.95, -646), "look": Vector3(0, 0.5, 0), "fov": 48.0, "shake": 0.5, "lead": 0.06, "name": "epingle haute"},
		{"act": "col", "at": 29.6, "for": BAR, "cam": "ciel", "pos": [Vector3(-10, 5.0, 17), Vector3(-16, 7.5, 20)], "look": Vector3(4, 0.0, -2), "fov": 46.0, "shake": 0.25, "name": "corniche"},
		# --- Drift : 8 mesures
		{"act": "drift", "at": 1.55, "for": BAR, "cam": "trepied", "pos": Vector3(708, 0.36, -451.2), "look": Vector3(0, 0.5, 0), "fov": 42.0, "shake": 0.35, "lead": 0.05, "name": "entree"},
		{"act": "drift", "at": 3.9, "for": BAR, "cam": "bord", "pos": Vector3(-1.75, 0.30, 2.9), "look": Vector3(-0.70, 0.34, 1.05), "fov": 46.0, "shake": 0.6, "name": "pneu"},
		{"act": "drift", "at": 5.7, "for": BAR, "cam": "bord", "pos": Vector3(0.36, 1.10, 0.42), "look": Vector3(-0.42, 0.84, -0.80), "fov": 58.0, "shake": 0.4, "near": 0.03, "name": "contre-braquage", "inside": true},
		{"act": "drift", "at": 7.9, "for": 1.5 * BAR, "cam": "ciel", "pos": [Vector3(0.5, 17, 4.0), Vector3(-2.0, 23, 3.0)], "look": Vector3(0, 0, 0), "fov": 46.0, "shake": 0.15, "exposure": 2.6, "name": "du ciel"},
		{"act": "drift", "at": 13.1, "for": 1.5 * BAR, "speed": 0.32, "cam": "trepied", "pos": Vector3(668.5, 0.62, -513.0), "look": Vector3(0, 0.5, 0.2), "fov": 34.0, "shake": 0.2, "lead": 0.02, "name": "ralenti"},
		{"act": "drift", "at": 16.0, "for": 2.0 * BAR, "cam": "voisine", "pos": [Vector3(5.5, 1.0, -6.5), Vector3(2.0, 0.8, 7.0)], "look": Vector3(0, 0.6, 0), "fov": 46.0, "shake": 0.35, "name": "fumee"},
		# --- Survie : 8 mesures
		{"act": "survie", "at": 3.3, "for": 1.5 * BAR, "cam": "voisine", "pos": [Vector3(1.4, 0.75, -11.0), Vector3(0.6, 0.75, -7.5)], "look": Vector3(-0.6, 0.7, 0), "fov": 36.0, "shake": 0.5, "bolts": [0.15], "name": "orage"},
		{"act": "survie", "at": 6.9, "for": BAR, "cam": "voisine", "pos": [Vector3(-1.0, 0.95, -5.4), Vector3(-1.6, 0.85, -4.6)], "look": Vector3(-0.7, 0.55, 0.6), "fov": 44.0, "shake": 0.8, "name": "tole contre tole"},
		{"act": "survie", "at": 8.8, "for": 0.5 * BAR, "cam": "bord", "pos": Vector3(-0.80, 0.50, -3.3), "look": Vector3(-0.82, 0.62, 0.8), "fov": 44.0, "shake": 0.8, "name": "etincelles"},
		{"act": "survie", "at": 9.9, "for": BAR, "cam": "visage", "fov": 40.0, "shake": 0.6, "bolts": [0.5], "fill": [Vector3(-0.30, 0.82, -0.55), 0.85], "name": "regard", "inside": true},
		{"act": "survie", "at": 11.6, "for": 0.5 * BAR, "cam": "bord", "pos": Vector3(-0.14, 0.98, 0.02), "look": Vector3(-0.36, 0.80, -0.75), "fov": 34.0, "shake": 0.5, "near": 0.03, "name": "aiguille", "inside": true, "hot": true},
		{"act": "survie", "at": 12.7, "for": 1.5 * BAR, "cam": "ciel", "pos": [Vector3(26, 13, 12), Vector3(30, 11, 16)], "look": Vector3(0, 0.0, 0), "fov": 40.0, "shake": 0.4, "bolts": [0.7], "name": "helico"},
		{"act": "survie", "at": 16.0, "for": BAR, "cam": "bord", "pos": Vector3(0.55, 1.30, 3.9), "look": Vector3(0.0, 0.85, -6.0), "fov": 58.0, "shake": 0.8, "roll": 0.5, "name": "dans la roue"},
		{"act": "survie", "at": 18.4, "for": BAR, "cam": "trepied", "pos": Vector3(500.5, 0.6, -600.0), "look": Vector3(0, 0.6, 0), "fov": 24.0, "shake": 0.5, "bolts": [1.1], "name": "phares"},
		# --- Accident : 6 mesures de cascade, puis le silence et le titre
		{"act": "accident", "at": 0.25, "for": BAR, "cam": "voisine", "pos": [Vector3(-3.4, 0.85, 4.8), Vector3(-2.9, 0.65, 2.6)], "look": Vector3(0.4, 0.55, -3.0), "fov": 50.0, "shake": 0.8, "name": "a fond"},
		{"act": "accident", "at": 2.02, "for": 0.75 * BAR, "speed": 0.30, "cam": "bord", "pos": Vector3(1.75, 0.30, -2.65), "look": Vector3(0.72, 0.30, -1.10), "fov": 40.0, "shake": 0.6, "name": "le pneu eclate"},
		{"act": "accident", "at": 2.46, "for": 0.5 * BAR, "speed": 0.42, "cam": "visage", "fov": 44.0, "shake": 1.4, "fill": [Vector3(-0.30, 0.82, -0.55), 0.95], "name": "surprise", "inside": true},
		{"act": "accident", "at": 2.74, "for": 1.75 * BAR, "speed": [0.40, 0.26], "cam": "trepied", "pos": Vector3(205, 0.55, 398.2), "look": Vector3(0, 0.7, 0), "fov": [30.0, 40.0], "shake": 0.5, "snap": 9.0, "name": "bascule"},
		{"act": "accident", "at": 3.85, "for": 2.0 * BAR, "speed": 0.34, "cam": "trepied", "pos": Vector3(236, 0.6, 397.4), "look": Vector3(0, 0.3, 0), "fov": 40.0, "shake": 0.4, "snap": 9.0, "name": "en l'air"},
		{"act": "accident", "at": 5.10, "for": 0.5 * BAR, "speed": 0.5, "cam": "bord", "pos": Vector3(0.34, 1.12, 0.55), "look": Vector3(-0.30, 0.86, -0.90), "fov": 62.0, "shake": 1.0, "near": 0.03, "name": "tout tourne", "inside": true},
		{"act": "accident", "at": 5.55, "for": 1.75 * BAR, "speed": [0.42, 0.75], "cam": "trepied", "pos": Vector3(300.0, 0.55, 420.6), "look": Vector3(0, 0.3, 0), "fov": [28.0, 42.0], "shake": 0.6, "snap": 9.0, "name": "vers nous"},
		{"act": "accident", "at": 7.55, "for": 1.25 * BAR, "cam": "trepied", "pos": Vector3(298.5, 0.5, 411.5), "look": Vector3(0, 0.2, 0), "fov": 42.0, "shake": 0.3, "name": "silence"},
		{"act": "accident", "at": 10.0, "for": 2.0 * BAR, "cam": "rail", "sol": false, "pos": [Vector3(300.5, 1.25, 409.6), Vector3(301.3, 1.35, 409.0)], "look": [Vector3(293, 1.0, 417), Vector3(293, 1.3, 417)], "fov": 42.0, "shake": 0.25, "exposure": 1.35, "name": "le feu", "burn": [0.0, 0.6]},
		{"act": "accident", "at": 11.0, "for": 4.5 * BAR, "cam": "rail", "sol": false, "pos": [Vector3(304.5, 1.55, 405.4), Vector3(308.0, 4.6, 401.0)], "look": [Vector3(294.6, 1.4, 418.6), Vector3(294.6, 4.0, 418.6)], "fov": [37.0, 38.0], "shake": 0.2, "exposure": 1.35, "name": "titre", "burn": [0.6, 1.0], "title": true},
	]


# --- Préparation du plateau -------------------------------------------------------------------

func prepare(_main: Node) -> void:
	_set = Node3D.new()
	add_child(_set)
	wreck = GameCar.new()
	wreck.wear.held = true
	wreck.configure("coupe", State.wreck_slots("coupe"), State.wreck_look("coupe"), State.wreck_impacts("coupe"))
	wreck.damage_enabled = false
	wreck.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	wreck.freeze = true
	add_child(wreck)
	wreck.set_physics_process(false)
	wreck.collision_layer = 0
	wreck.collision_mask = 0
	wreck.global_transform = Transform3D(Basis.looking_at(Vector3(-0.90, 0, 0.43), Vector3.UP), WRECK)
	for w: GameWheel in wreck.wheel_array:
		w.spring_current_length = w.spring_length * 0.62
	await get_tree().process_frame
	_people()
	await get_tree().process_frame
	_screen = CanvasLayer.new()
	_screen.layer = 30
	add_child(_screen)
	_white = _veil(Color(0.80, 0.80, 0.82))
	_black = _veil(Color.BLACK)
	_title = CineTitle.new()
	_screen.add_child(_title)
	_title.visible = false
	for a: String in acts:
		_dress(a, false)


func _veil(color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(color, 0.0)
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(r)
	return r


## Tout le monde court en combinaison et casqué ; le héros garde la visière relevée pour qu'on voie ses yeux.
func _outfit(person: Dictionary, place: int) -> Dictionary:
	var r := Humanoid.racer(person, -1, place == 0)
	if place == 0:                       # noir et blanc cassé : l'orange passerait pour de la peau la nuit
		r["top"] = 4
		r["bottom"] = 0
	return r


## Les curieux au bord de la piste, et le pilote debout devant sa voiture en feu.
func _people() -> void:
	seed(77)
	for spot: Array in [[-41.0, 97.2, 0.1], [-38.6, 97.5, -0.2], [-36.9, 97.1, 0.3], [-33.4, 97.4, 0.0], [-31.6, 97.0, 0.25], [-28.9, 97.6, -0.1], [-35.2, 84.0, PI], [-30.4, 83.8, PI + 0.2], [-26.7, 84.1, PI - 0.2]]:
		var h := Humanoid.new()
		_set.add_child(h)
		h.build(Humanoid.random_look())
		h.position = Vector3(spot[0], world.ground_at(spot[0], spot[1]), spot[1])
		h.rotation.y = spot[2]
		_crowd.append(h)
	_survivor = Humanoid.new()
	_set.add_child(_survivor)
	var hero: Dictionary = (_takes["accident"].cars[0]["person"] as Dictionary if _takes.has("accident") else Humanoid.known("Kévin")).duplicate(true)
	var suit := _outfit(hero, 0)
	for k: String in ["outfit", "top", "bottom"]:            # la même combinaison qu'au volant, tête nue
		hero[k] = suit[k]
	_survivor.build(hero)
	_survivor.position = Vector3(300.2, 0.57, 411.0)
	_survivor.look_at(Vector3(293, 0.57, 417), Vector3.UP)


# --- Mise en scène -----------------------------------------------------------------------------

func _dress(name_: String, on: bool) -> void:
	match name_:
		"eveil":
			wreck.visible = on
			wreck.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
			if on:
				wreck.engine_running = false
				world.environment.fog_density = acts["eveil"]["mist"]
				world.weather.fog = acts["eveil"]["mist"]
		"course":
			for h: Humanoid in _crowd:
				h.visible = on
				h.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
		"accident":
			_survivor.visible = false


func _changed(s: Dictionary) -> void:
	_title.visible = s.get("title", false)
	_survivor.visible = s.get("title", false)
	if s.has("burn") and _fire == null:
		_light_fire()
	if s["act"] in ["survie", "accident"]:       # il est sorti avant que tout brûle : on le retrouve debout au dernier plan
		driver_of(0).visible = not s.has("burn")
	match s["name"]:
		"tableau":                            # la clé tourne : la vieille batterie peine
			Son.play_at("demarreur_faible", WRECK + Vector3(0, 0.7, 0), 0.0, 0.94)
		"phare":
			Son.play_at("demarreur", WRECK + Vector3(0, 0.7, 0), 1.0, 0.98)
		"reveil":
			wreck.engine_running = true
			wreck.set_lights(true)
			wreck.motor_rpm = 900.0
		"grille", "epingle", "entree", "a fond":
			if SkidMarks.here != null:        # chaque acte commence sur une route propre
				SkidMarks.here.wipe()
		"silence":
			Son.play_at("morceau", car_of(0).global_position, 2.0, 0.85)
			get_tree().create_timer(1.1).timeout.connect(func() -> void: Son.play_at("vis_tombe", cam.global_position, -2.0, 0.9))


## Le feu vient de l'équipe « voitures qui brûlent » ; sans elle, une simple lueur.
func _light_fire() -> void:
	var car := car_of(0)
	if ResourceLoader.exists("res://scripts/car/car_fire.gd"):
		_fire = load("res://scripts/car/car_fire.gd").new()
		car.add_child(_fire)
		_fire.call("setup", car.model)
	else:
		_fire = Node3D.new()
		car.add_child(_fire)


func _extra(s: Dictionary, u: float, _real: float) -> void:
	match s["cam"]:
		"epave":                              # comme « bord », mais sur l'épave
			var t := wreck.global_transform
			var k := smoothstep(0.0, 1.0, u)
			cam.global_position = t * (between(s["pos"], k) as Vector3)
			cam.look_at(t * (between(s["look"], k) as Vector3), Vector3.UP)
			_breathe(s)
		"visage":                             # le visage du pilote, filmé depuis le tableau de bord
			var car := car_of(int(s.get("on", 0)))
			var person := driver_of(int(s.get("on", 0)))
			var head := car.global_transform.affine_inverse() * (person.global_transform * person.eye_position())
			cam.global_position = car.global_transform * (head + Vector3(0.20, 0.0, -0.58))
			cam.look_at(car.global_transform * (head + Vector3(0.02, -0.015, 0.0)), car.global_basis.y)
			_breathe(s)
	# fondus : on sort du noir au début, la fumée du drift blanchit l'image, le titre finit dans le noir
	var black := 0.0
	if index == 0:
		black = 1.0 - smoothstep(0.0, 0.45, u)
	elif s.get("title", false):
		black = smoothstep(0.94, 1.0, u)
	_black.color.a = black
	var white := 0.0
	if s["name"] == "fumee":
		white = smoothstep(0.80, 1.0, u) * 0.92
	elif s["name"] == "orage":
		white = (1.0 - smoothstep(0.0, 0.16, u)) * 0.92
	elif s["name"] == "reveil":
		white = smoothstep(0.90, 1.0, u) * 0.5
	elif s["name"] == "grille":
		white = (1.0 - smoothstep(0.0, 0.10, u)) * 0.5
	_white.color.a = white
	if s["name"] == "reveil":
		wreck.motor_rpm = 900.0 + 3600.0 * maxf(0.0, sin(u * 9.0)) * u + randf() * 60.0
		wreck.throttle_amount = maxf(0.0, sin(u * 9.0)) * u
	if s["name"] == "tableau":
		wreck.motor_rpm = 0.0
	if _fire != null and s.has("burn"):
		_fire.set("level", between(s["burn"], u))
	if s.get("title", false):
		_title.play_at(_shot_time - 0.5 * BAR)
	if s.get("hot", false):
		car_of(0).temperature = 121.0


func _breathe(s: Dictionary) -> void:
	var c := clock
	cam.global_basis = cam.global_basis * Basis.from_euler(Vector3(_noise.get_noise_2d(c * 1.7, 3.0), _noise.get_noise_2d(c * 1.6, 41.0), 0.0) * 0.035 * float(s.get("shake", 0.2)))
