class_name Meet
extends Node3D
## Rassemblement du soir au Relais 107 : belles autos et passionnés, garage ouvert à tous,
## bourse aux pièces et concours de la plus belle voiture.

const OPEN := 18.0
const CLOSE := 23.8
const CENTER := Vector3(350, 0.55, 420)
const TENT := Vector3(354.5, 0.55, 440.5)
const HOST := Vector3(348.4, 0.55, 435.6)
## Places : position et cap (degrés). L'allée passe au milieu.
const SPOTS := [[Vector3(343.4, 0, 411.2), 176.0], [Vector3(348.4, 0, 411.0), 184.0], [Vector3(353.5, 0, 411.3), 178.0],
	[Vector3(358.6, 0, 411.0), 187.0], [Vector3(346.2, 0, 428.6), -4.0], [Vector3(351.6, 0, 428.9), 3.0]]
const NAMES := ["Yanis", "Clara", "Mehdi", "Sarah", "Antoine", "Léa", "Kenji", "Maude", "Rémi", "Inaya", "Lucas", "Élodie", "Omar", "Pauline"]
const PRIZES := [450, 220, 120, 40]
const LINES := [
	"Trois hivers dans le garage de mon père. Le plus dur, c'était de trouver le bouclier arrière.",
	"Tout le monde me demande le prix de la peinture. Je préfère ne pas y penser.",
	"Je l'ai eue pour 700 euros, dans une grange. Le moteur était bloqué !",
	"Moi, je roule tous les jours avec. Une voiture, c'est fait pour rouler.",
	"Les jantes, je les ai cherchées un an. Et je les ai trouvées à deux rues de chez moi.",
	"Écoute-la tourner… un vrai métronome. Vidange tous les 5 000, c'est tout le secret.",
	"Au début, j'y connaissais rien. J'ai commencé par changer les bougies, comme tout le monde.",
	"Elle a un défaut, je te dirai pas lequel. Cherche !",
]

var main: Node
var opened := false
var evening := 0                         # numéro de la soirée : entre amis, celui de l'hôte, pour voir les mêmes voitures
var level := 0                           # exigence du concours ce soir-là
var _shown := 0                          # soirée pour laquelle les participants ont été choisis
var _late := false
var _guests: Array = []                  # visiteurs : [apparence, orientation]
var _built: Array = []                   # voitures et gens
var _stage: Node3D
var _crew: Array = []                    # [fiche, look, prénom, phrase, note]
var _parts: Array = []                   # bourse : [pièce, prix]
var _judged := false
var _nina: NPC
var _owners: Array = []
var _lights: Array = []
var _music: AudioStreamPlayer3D
var _busy := false


func setup(game: Node) -> void:
	main = game


func hour_open() -> bool:
	var h: float = main.world.weather.hour
	return h >= OPEN and h < CLOSE


func _process(_delta: float) -> void:
	if main == null or not main.playing or _busy:
		return
	var wanted: bool = hour_open() and not main.events.active() and main.race.state == "idle"
	if _late and not hour_open() and not main.online.guest():
		evening = 0                                # fini pour ce soir : demain, d'autres voitures
	_late = hour_open()
	if evening == 0 and not main.online.guest():
		evening = randi_range(1, 0x7ffffff)
		level = int(State.records.get("concours", {}).get("wins", 0))
	if evening != _shown and not _crew.is_empty():
		_leave()                                   # je rejoins des amis : leur soirée devient la mienne
		_crew.clear()
		_judged = false
	if not wanted:
		if not _built.is_empty() or _stage != null:
			_leave()
		if not hour_open():
			_crew.clear()
			_judged = false
		opened = wanted
		return
	if not opened:
		opened = true
	var me: Vector3 = main.car.global_position if main.driving else main.avatar.global_position
	var far := Vector2(me.x - CENTER.x, me.z - CENTER.z).length()
	if _stage == null and far < 330.0:
		_arrive()
	elif _stage != null and far > 430.0:
		_leave()
	var dark: float = main.world.weather.night
	for l in _lights:
		l.visible = dark > 0.05
		l.light_energy = dark * 2.6


# --- Mise en place, une voiture par image pour ne jamais faire d'à-coup ---------------------------------

func _arrive() -> void:
	_busy = true
	if _crew.is_empty():
		_invite()
	_stage = Node3D.new()
	add_child(_stage)
	_decor()
	await get_tree().process_frame
	for k in _crew.size():
		if _stage == null:
			break
		var c: Array = _crew[k]
		var car := ParkedCar.new()
		_stage.add_child(car)
		car.setup(c[0].car_id, c[0].slots, c[1])
		var at: Vector3 = SPOTS[k][0]
		car.global_transform = Transform3D(Basis(Vector3.UP, deg_to_rad(SPOTS[k][1])), Vector3(at.x, main.world.ground_at(at.x, at.z) + 0.01, at.z))
		if k in [1, 4]:
			car.model.opening["hood"] = 1.0
		if k == 3:
			car.model.opening["trunk"] = 1.0
			_play_music(car)
		_built.append(car)
		await get_tree().process_frame
		var face := 1.0 if at.z < CENTER.z else -1.0
		var owner_ := _person(c[2], c[5], Vector3(at.x + 1.45, 0, at.z + face * (float(car.info["half_length"]) + 0.5)), 0.0 if face < 0.0 else PI)
		_owners.append(owner_)
		await get_tree().process_frame
	if _stage != null:
		_nina = _person("Nina", Humanoid.known("Nina"), HOST, 0.3)
		for k in 3:                                  # visiteurs qui font le tour
			var visitor := _person("", _guests[k][0], Vector3(344 + k * 5.0, 0, 419 + (k % 2) * 2.0), _guests[k][1])
			var ring := PackedVector3Array()
			for j in 8:
				var a := TAU * (j + k * 2.6) / 8.0
				var p := Vector3(351 + cos(a) * 8.2, 0, 419.8 + sin(a) * 2.6)
				ring.append(Vector3(p.x, main.world.ground_at(p.x, p.z) + 0.02, p.z))
			visitor.path = ring
			visitor.start_at(0)
			visitor.walk_speed = randf_range(0.7, 1.0)
			await get_tree().process_frame
	_busy = false


func _leave() -> void:
	if _stage != null:
		_stage.queue_free()
	_stage = null
	_built.clear()
	_owners.clear()
	_lights.clear()
	_nina = null
	_music = null


func _person(title: String, look: Dictionary, at: Vector3, turn: float) -> NPC:
	var n := NPC.new()
	n.position = Vector3(at.x, main.world.ground_at(at.x, at.z) + 0.02, at.z)
	n.rotation.y = turn
	_stage.add_child(n)
	n.setup(look, title)
	n.player = main.avatar
	n.cars = [main.car]
	_built.append(n)
	return n


func _play_music(car: ParkedCar) -> void:
	_music = AudioStreamPlayer3D.new()
	_music.stream = load("res://assets/musique/%s.ogg" % ["fauve", "tole", "nationale"].pick_random())
	_music.unit_size = 7.0
	_music.max_distance = 75.0
	_music.volume_db = -5.0
	_music.bus = "Radio"
	_music.position = Vector3(0, 0.8, float(car.info["half_length"]) - 0.4)
	_music.finished.connect(_music.play)
	car.add_child(_music)
	_music.play()


## Participants : des autos soignées, chacune à son goût. Tirés d'après le numéro de la soirée, donc les mêmes chez tous.
func _invite() -> void:
	_shown = evening
	seed(evening)
	_choose()
	randomize()


func _choose() -> void:
	var ids: Array = Data.CARS.keys()
	ids.shuffle()
	var names := NAMES.duplicate()
	names.shuffle()
	var lines := LINES.duplicate()
	lines.shuffle()
	for k in SPOTS.size():
		var entry := State.used_car(ids[k], randf_range(0.85, 1.0))
		entry["impacts"] = []
		for slot in entry.slots:
			if entry.slots[slot] == null and not slot in ["turbo", "spoiler"]:
				entry.slots[slot] = State.make_part(slot, "std", 0.95)
		if randf() < 0.4:
			entry.slots["spoiler"] = State.make_part("spoiler", "std", 1.0)
		if randf() < 0.5:
			entry.slots["brakes"] = State.make_part("brakes", "sport", 1.0)
		var look := State.entry_look(entry)
		look["paint"] = Data.PAINT_COLORS.values().pick_random() if randf() < 0.55 else Color.from_hsv(randf(), randf_range(0.55, 0.95), randf_range(0.12, 0.75))
		look["second"] = [Color(0.82, 0.82, 0.8), Color(0.02, 0.02, 0.022), Color(0.7, 0.5, 0.12)].pick_random()
		look["finish"] = Data.FINISHES.keys().pick_random()
		look["stripes"] = [0, 0, 0, 1, 2, 3, 4, 5].pick_random()
		look["stickers"] = Livery.preset(["course", "rallye", "drift", "flammes", "", ""].pick_random())
		look["rim_style"] = ["batons", "cinq", "etoile", "nid", "turbine"].pick_random()
		look["rim"] = Data.RIM_COLORS.values().pick_random()
		look["tint"] = Data.TINTS.values().pick_random()
		look["seat"] = Data.SEAT_COLORS.values().pick_random()
		look["rust"] = 0.0
		look["dirt"] = 0.02
		look["age"] = 0.0
		_crew.append([entry, look, names[k], lines[k], clampi(44 + level * 5 + randi_range(0, 24), 40, 92), Humanoid.random_look()])
	_guests = range(3).map(func(_k: int) -> Array: return [Humanoid.random_look(), randf() * TAU])
	_parts.clear()
	var types := ["exhaust", "air_filter", "radiator", "brakes", "suspension", "tires", "spark_plugs", "turbo", "spoiler", "engine", "battery"]
	types.shuffle()
	for t in types.slice(0, 6):
		var tier := "sport" if Data.PARTS[t].has("sport") and randf() < 0.7 else "std"
		var part := State.make_part(t, tier, snappedf(randf_range(0.6, 1.0), 0.05))
		_parts.append([part, maxi(5, int(Data.part_price(t, tier, part["cond"]) * randf_range(0.62, 0.8) / 5.0) * 5)])


# --- Décor : barnum, établi, guirlandes ---------------------------------------------------------------------

func _decor() -> void:
	var mb := MeshBuilder.new()
	var white := Race._paint(Color(0.86, 0.86, 0.84))
	var red := Race._paint(Color(0.62, 0.03, 0.02))
	var steel := Race._paint(Color(0.30, 0.31, 0.33))
	var wood := Race._paint(Color(0.36, 0.22, 0.11))
	var bulb := Race._paint(Color(1.0, 0.72, 0.36), 3.0)
	var hx := 4.6
	var hz := 3.7
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			mb.box(steel, TENT + Vector3(sx * hx, 1.35, sz * hz), Vector3(0.09, 2.7, 0.09))
	# toile à quatre pans, avec lambrequin
	var top := TENT + Vector3(0, 3.75, 0)
	var corners := [TENT + Vector3(-hx, 2.7, -hz), TENT + Vector3(hx, 2.7, -hz), TENT + Vector3(hx, 2.7, hz), TENT + Vector3(-hx, 2.7, hz)]
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		mb.tri(white if i % 2 == 0 else red, a, top, b)
		mb.tri(white if i % 2 == 0 else red, a, b, top)
	for sz in [-1.0, 1.0]:
		mb.box(red, TENT + Vector3(0, 2.58, sz * hz), Vector3(hx * 2.0, 0.26, 0.03))
	for sx in [-1.0, 1.0]:
		mb.box(red, TENT + Vector3(sx * hx, 2.58, 0), Vector3(0.03, 0.26, hz * 2.0))
	# établi et servante
	mb.box(wood, TENT + Vector3(-hx + 0.5, 0.86, 0.6), Vector3(0.7, 0.06, 3.0))
	for p in [Vector3(-hx + 0.25, 0.42, -0.75), Vector3(-hx + 0.75, 0.42, -0.75), Vector3(-hx + 0.25, 0.42, 1.95), Vector3(-hx + 0.75, 0.42, 1.95)]:
		mb.box(steel, TENT + p, Vector3(0.05, 0.84, 0.05))
	mb.box(red, TENT + Vector3(-hx + 0.5, 1.02, 0.1), Vector3(0.36, 0.26, 0.55))
	mb.box(steel, TENT + Vector3(-hx + 0.5, 0.95, 1.2), Vector3(0.30, 0.12, 0.42))
	mb.box(red, TENT + Vector3(hx - 0.55, 0.48, 2.7), Vector3(0.7, 0.92, 0.46))
	for k in 4:
		mb.box(steel, TENT + Vector3(hx - 0.55, 0.2 + k * 0.2, 2.465), Vector3(0.6, 0.02, 0.02))
	# bourse aux pièces : deux tréteaux et des caisses
	var stall := Vector3(341.6, 0.55, 421.6)
	mb.box(wood, stall + Vector3(0, 0.78, 0), Vector3(0.8, 0.05, 3.4))
	for p in [Vector3(-0.3, 0.38, -1.4), Vector3(0.3, 0.38, -1.4), Vector3(-0.3, 0.38, 1.4), Vector3(0.3, 0.38, 1.4)]:
		mb.box(steel, stall + p, Vector3(0.05, 0.76, 0.05))
	# guirlandes entre quatre mâts
	var masts := [Vector3(340.2, 0.55, 416), Vector3(362, 0.55, 416), Vector3(362, 0.55, 424.2), Vector3(340.2, 0.55, 424.2)]
	for m in masts:
		mb.cylinder(steel, m, 0.04, 4.3, 8)
	for i in 4:
		var a: Vector3 = masts[i] + Vector3(0, 4.25, 0)
		var b: Vector3 = masts[(i + 1) % 4] + Vector3(0, 4.25, 0)
		var n := int(a.distance_to(b) / 1.1)
		var before := a
		for k in range(1, n + 1):
			var t := float(k) / n
			var p := a.lerp(b, t) - Vector3(0, sin(t * PI) * 0.75, 0)
			mb.beam(steel, before, p, 0.014)
			if k < n:
				mb.ball(bulb, p - Vector3(0, 0.08, 0), 0.052)
			before = p
	mb.commit(_stage)
	for m in masts:
		_solid(m + Vector3(0, 1, 0), Vector3(0.15, 2, 0.15))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_solid(TENT + Vector3(sx * hx, 1, sz * hz), Vector3(0.15, 2, 0.15))
	_solid(TENT + Vector3(-hx + 0.5, 0.5, 0.6), Vector3(0.8, 1.0, 3.1))
	_solid(TENT + Vector3(hx - 0.55, 0.5, 2.7), Vector3(0.8, 1.0, 0.6))
	_solid(stall + Vector3(0, 0.4, 0), Vector3(0.9, 0.8, 3.5))
	for i in _parts.size():
		var thing: Node3D = main._part_visual(_parts[i][0], _parts[i][1], 1.15)
		_stage.add_child(thing)
		thing.position = stall + Vector3(0, 0.80, -1.4 + i * 0.56)
	var sign_ := Label3D.new()
	sign_.text = "GARAGE OUVERT"
	sign_.font_size = 96
	sign_.pixel_size = 0.0052
	sign_.outline_size = 16
	sign_.modulate = Color(1.0, 0.95, 0.85)
	sign_.double_sided = false
	sign_.rotation.y = PI
	sign_.position = TENT + Vector3(0, 2.95, -hz - 0.03)
	_stage.add_child(sign_)
	for at in [Vector3(346, 4.2, 420), Vector3(356.5, 4.2, 420), TENT + Vector3(0, 2.5, 0)]:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.78, 0.50)
		l.omni_range = 11.0
		l.omni_attenuation = 1.2
		l.position = at
		l.visible = false
		_stage.add_child(l)
		_lights.append(l)


func _solid(at: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.add_to_group("Road")
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	_stage.add_child(body)
	body.global_position = at


# --- Sur place -----------------------------------------------------------------------------------------------

func has_car() -> bool:
	if _stage == null:
		return false
	var p: Vector3 = main.car.global_position
	return absf(p.x - TENT.x) < 4.4 and absf(p.z - TENT.z) < 4.4


## Ce qu'on peut faire ici : [texte, action] ou [].
func offer(at: Vector3, driving: bool) -> Array:
	if _stage == null or _nina == null:
		return []
	if driving:
		if has_car():
			return ["Garage ouvert : bricoler et personnaliser", main._open_workshop]
		return []
	if at.distance_to(_nina.global_position) < 2.8:
		return ["Parler à Nina, l'organisatrice", _open_host]
	if Vector2(at.x - 341.6, at.z - 421.6).length() < 2.4:
		return ["Fouiller la bourse aux pièces", _open_parts]
	for k in _owners.size():
		if at.distance_to(_owners[k].global_position) < 1.9:
			return ["Discuter avec %s" % _crew[k][2], _open_owner.bind(k)]
	return []


func _open_host() -> void:
	_nina.converse(4.0, "content")
	var m := Modal.new("Rassemblement du Relais", "", 700.0, 360.0)
	main._open_modal(m)
	_host_home(m)


func _host_home(m: Modal) -> void:
	m.clear()
	m.set_subtitle("Nina : « Bienvenue ! Ici, on compare les moteurs et on se prête les clés de 12. »")
	m.add_text("Le barnum est un garage ouvert : gare ta voiture dessous, tous les outils sont là, et la peinture est à moitié prix.", UIKit.TEXT)
	if _judged:
		m.add_text("Le concours est fini pour ce soir. Reviens demain, à partir de 18 h !", UIKit.ORANGE)
	else:
		m.add_button("M'inscrire au concours de la plus belle voiture", _contest.bind(m))
		if main.together():
			m.add_text("Les voitures de tes amis garées ici sont jugées avec la tienne.")
	m.add_button("Voir la bourse aux pièces", _parts_home.bind(m))


func _open_owner(k: int) -> void:
	_owners[k].converse(5.0, "amuse")
	var c: Array = _crew[k]
	var info: Dictionary = Data.CARS[c[0].car_id]
	var m := Modal.new(c[2], info.name, 660.0, 300.0)
	main._open_modal(m)
	m.add_text("« %s »" % c[3], UIKit.TEXT)
	m.add_text("%d ch, %d kg, peinture %s, jantes « %s »." % [info.power, int(info.mass), Data.FINISHES[c[1].finish]["name"].to_lower(), CarModel.RIMS[c[1].rim_style].to_lower()])
	m.add_text("Et sur la tienne : « %s »" % _remark(), UIKit.ORANGE)


## Avis sincère sur la voiture du joueur : utile avant le concours.
func _remark() -> String:
	if not _near_car():
		return "Elle est où, ta voiture ? Gare-la par ici, qu'on la voie !"
	var s := score()
	var car: GameCar = main.car
	if float(car.look.get("growth", 0.0)) > 0.3:
		return "Attends… il y a de l'herbe qui pousse sur ta voiture ? Tu l'as sortie d'un champ ou quoi ?"
	if (car.look.get("windows", []) as Array).any(func(v): return float(v) > 0.5):
		return "Et ta vitre ? Roule pas comme ça sous la pluie, fais-la changer au garage."
	if float(car.look["rust"]) > 0.3:
		return "La rouille, faut t'en occuper. Ça ronge, et ça se voit."
	if not s.missing.is_empty():
		return "Il te manque des morceaux, non ? %s, par exemple." % Data.PARTS[s.missing[0]]["name"]
	if float(car.look["dirt"]) > 0.25:
		return "Un coup d'éponge, et elle sera déjà deux fois plus belle."
	if car.impacts.size() > 1:
		return "Dommage, les bosses. Un peu de marteau et de mastic, et c'est réglé."
	if s.style < 12:
		return "Propre… mais sage. Une peinture à toi, des jantes, et là, on se retourne."
	if s.total > 80:
		return "Franchement ? Chapeau. Va voir Nina, tu as tes chances au concours."
	return "Joli travail. Encore deux ou trois détails, et tu joues la gagne."


func _near_car() -> bool:
	return _parked_here(main.car)


func _parked_here(car: GameCar) -> bool:
	return car != null and car.visible and car.global_position.distance_to(CENTER + Vector3(2, 0, 4)) < 34.0


## Note d'une voiture, sur 100 : celle du joueur, ou celle d'un ami garé là.
func score(car: GameCar = main.car) -> Dictionary:
	var stock: Dictionary = Data.CARS[car.car_id]
	var look: Dictionary = car.look
	var sum := 0.0
	var count := 0
	var missing: Array = []
	for slot in Data.PANELS + ["headlight_l", "headlight_r", "taillight_l", "taillight_r"]:
		if not car.slots.has(slot):
			continue
		count += 1
		if car.slots[slot] == null:
			missing.append(slot)
		else:
			sum += float(car.slots[slot]["cond"])
	var body := maxf(0.0, 30.0 * sum / maxi(1, count) - 4.0 * missing.size() - 1.5 * car.impacts.size())
	var clean := 20.0 * (1.0 - float(look["dirt"])) * (1.0 - float(look["rust"])) * (1.0 - 0.5 * float(look["age"])) * (1.0 - 0.8 * float(look.get("growth", 0.0)))
	clean -= 3.0 * (look.get("windows", []) as Array).filter(func(v): return float(v) > 0.5).size() + 1.0 * (look.get("lost_caps", []) as Array).size()
	clean = maxf(0.0, clean)
	var style := 0.0
	style += 6.0 if not (look["paint"] as Color).is_equal_approx(stock["paint"]) else 0.0
	style += 4.0 if look["finish"] in ["nacre", "mat", "satin"] else 2.0
	style += 5.0 if int(look["stripes"]) > 0 or not (look.get("stickers", []) as Array).is_empty() else 0.0
	style += 6.0 if look["rim_style"] != stock["rim"] else 0.0
	style += 3.0 if (look["rim"] as Color).s > 0.25 or (look["rim"] as Color).v < 0.2 or (look["rim"] as Color).v > 0.75 else 0.0
	style += 2.0 if float(look["tint"]) > 0.4 else 0.0
	style += 2.0 if (look["seat"] as Color).s > 0.3 else 0.0
	style += 3.0 if car.slots.get("spoiler") != null else 0.0
	style += 3.0 if car.is_sport("suspension") else 0.0
	style = minf(30.0, style)
	var tuned := 0.0
	var mech := 0.0
	var parts := ["engine", "air_filter", "exhaust", "spark_plugs", "radiator", "battery", "brakes", "tires", "suspension"]
	for slot in parts:
		if car.slots.get(slot) != null:
			mech += float(car.slots[slot]["cond"]) * 12.0 / parts.size()
			tuned += 1.6 if car.slots[slot]["tier"] == "sport" else 0.0
	mech = minf(20.0, mech + minf(8.0, tuned))
	return {"body": int(round(body)), "clean": int(round(clean)), "style": int(round(style)), "mech": int(round(mech)),
		"total": int(round(body)) + int(round(clean)) + int(round(style)) + int(round(mech)), "missing": missing}


func _contest(m: Modal) -> void:
	if not _near_car():
		main.hud.toast("Nina : « Gare d'abord ta voiture sur le parking, avec les autres ! »")
		return
	_judged = true
	var s := score()
	var rows: Array = [["Toi", s.total, true]]
	for c in _crew:
		rows.append(["%s, %s" % [c[2], Data.CARS[c[0].car_id].name], c[4], false])
	for p: RemotePlayer in main.online.players.values():
		if _parked_here(p.car):
			rows.append(["%s, %s" % [p.title, Data.CARS[p.car.car_id].name], score(p.car).total, false, p.color])
	rows.sort_custom(func(a, b): return a[1] > b[1] or (a[1] == b[1] and a[2]))
	var place := rows.find_custom(func(r): return r[2]) + 1
	var prize: int = PRIZES[mini(place, PRIZES.size()) - 1]
	State.add_money(prize, "Concours du rassemblement")
	var record: Dictionary = State.records.get("concours", {"wins": 0, "best": 99})
	record["best"] = mini(int(record.get("best", 99)), place)
	if place == 1:
		record["wins"] = int(record.get("wins", 0)) + 1
	State.records["concours"] = record
	Son.play("ui_succes" if place <= 3 else "ui_refus", -4.0, 1.0, "Interface")
	m.clear()
	m.set_subtitle("Le jury : carrosserie %d/30, propreté %d/20, personnalité %d/30, mécanique %d/20" % [s.body, s.clean, s.style, s.mech])
	for i in rows.size():
		m.add_text("%d.   %s   %d points" % [i + 1, rows[i][0], rows[i][1]], UIKit.ORANGE if rows[i][2] else (rows[i][3] if rows[i].size() > 3 else UIKit.TEXT))
	m.add_text("%s Tu gagnes %d €." % [["Premier prix ! Tout le monde vient voir ta voiture.", "Deuxième, à un cheveu !", "Troisième : une belle place."][place - 1] if place <= 3 else "Merci d'être venu ! Prix de participation.", prize], UIKit.ORANGE)
	main._save()


func _open_parts() -> void:
	var m := Modal.new("Bourse aux pièces", "", 660.0, 380.0)
	main._open_modal(m)
	_parts_home(m)


func _parts_home(m: Modal) -> void:
	m.clear()
	m.set_subtitle("Des pièces de passionnés, à prix d'ami.      Argent : %s €" % Shops.spaced(State.money))
	if _parts.is_empty():
		m.add_text("Tout est parti !", UIKit.TEXT)
	for row in _parts:
		m.add_button("%s, %s (%d %%) : %d €" % [Data.part_label(row[0]), Data.condition_word(row[0]["cond"]), int(float(row[0]["cond"]) * 100.0), row[1]],
			_buy.bind(m, row), State.money >= int(row[1]))


func _buy(m: Modal, row: Array) -> void:
	if State.money < int(row[1]) or not _parts.has(row):
		return
	State.add_money(-int(row[1]), "Achats au rassemblement")
	State.add_to_inventory(row[0])
	_parts.erase(row)
	Son.play("ui_argent", -4.0, 1.0, "Interface")
	main._save()
	_parts_home(m)
