extends Node
## Vidéo de présentation, tournée par morceaux (variable PUB) puis assemblée avec ffmpeg :
## epave, atelier, peinture, tetes, route, amis, boulots, fin. Voir outils/dev/pub.sh.

const BAR := 60.0 / 126.0 * 4.0
const Carton := preload("res://tests/_carton.gd")
const PubFilm := preload("res://tests/_pub_film.gd")

var main: Node
var stage: SubViewport                   # l'image en 3D : celle du jeu, ou celle du studio (_pub2.gd)
var card: CanvasLayer
var clock := -1.0
var length := 0.0
var steps: Array = []                    # [seconde, action]
var each: Callable                       # appelée à chaque image, avec la seconde
var cam: Camera3D
var skip := 1                            # variable SAUTE : aperçu, la 3D n'est redessinée qu'une image sur tant
var _drawn := 0
var _first := [0, 0]                      # images comptées et images dessinées au « moteur ! »


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	skip = maxi(1, int(OS.get_environment("SAUTE")))
	RenderingServer.render_loop_enabled = false
	await _open()
	stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
	Son.radio_on = false
	card = Carton.new()
	add_child(card)
	var part := OS.get_environment("PUB")
	if has_method("_" + part):
		await call("_" + part)
		await _roll()
	else:
		await _film(part)
	# une fenêtre cachée n'est plus dessinée : la vidéo serait figée sans le dire
	var missed: int = (Engine.get_process_frames() - _first[0]) - (Engine.get_frames_drawn() - _first[1])
	print("extrait : %d images non dessinées" % maxi(0, missed))
	print("extrait : fin à l'image %d" % Engine.get_process_frames())
	get_tree().quit()


## Le vrai jeu, au complet.
func _open() -> void:
	State.save_path = "user://pub.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	if main.process_mode == Node.PROCESS_MODE_INHERIT:
		main.process_mode = Node.PROCESS_MODE_PAUSABLE      # sinon les forces s'empilent pendant settle() et la voiture bondit
	add_child(main)
	for i in 3:
		await get_tree().process_frame
	var level := OS.get_environment("QUALITE")
	Graphics.apply(int(level) if level != "" else Graphics.BALANCED, main.view, main.world.environment, main.world.sun)
	main.view.sub.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	main.view.sub.mesh_lod_threshold = 0.0      # au cinéma, les modèles gardent tous leurs points
	var fine := float(OS.get_environment("FINESSE"))      # 1.5 : image calculée une fois et demie plus fine (avec une vraie carte graphique)
	main.view.sub.scaling_3d_scale = fine if fine > 0.0 else 1.0
	main.view.sub.msaa_3d = Viewport.MSAA_2X         # bords lissés deux fois à peu de frais : le quadruple coûte trop cher sans carte graphique
	main.view.sub.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
	# Sans image du tout, le moteur empile en mémoire ce qu'il aurait envoyé à la carte graphique : on laisse passer
	# des images vides (la vue 3D est arrêtée) jusqu'au « moteur ! »
	RenderingServer.render_loop_enabled = true
	await settle(16)                       # ciel et capteurs de reflets se calculent avec la vue allumée
	stage = main.view.sub


## Des images calculées pour rien, le monde arrêté : brume, reflets et exposition ont besoin de quelques images.
func settle(images: int) -> void:
	get_tree().paused = true
	for i in images:
		if DisplayServer.get_name() == "headless":
			await get_tree().process_frame      # sans écran, aucune image n'est jamais dessinée
		else:
			await RenderingServer.frame_post_draw
	get_tree().paused = false


func wait(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await get_tree().physics_frame


## Moteur : on ne garde que ces images-là (le début, sans image, est coupé au montage).
func _go() -> void:
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	await settle(8)
	_first = [Engine.get_process_frames(), Engine.get_frames_drawn()]
	print("extrait : départ à l'image %d" % Engine.get_process_frames())


func _cast(part: String) -> CineFilm:
	var film: Opening = PubFilm.new()
	film.pick(part)
	film.card = card
	add_child(film)
	film.setup(main.world)
	await film.load_cast()
	await film.prepare(main)
	return film


func _film(part: String) -> void:
	main._menu.visible = false
	main._preview.visible = false
	main._preview_person.visible = false
	main.camera.set_process(false)
	var film := await _cast(part)
	film.play(0)
	await _go()
	film.cues.clear()
	film.play(0)
	while film.running:
		_thin()
		await get_tree().process_frame
	# les repères servent à caler la musique sur les plans et les chocs
	var marks := {"plans": [], "chocs": film.cues, "duree": 0.0}
	var t := 0.0
	for s: Dictionary in film.shots:
		marks["plans"].append([t, s["name"]])
		t += float(s["for"])
	marks["duree"] = t
	var out := FileAccess.open(OS.get_environment("REPERES"), FileAccess.WRITE)
	if out != null:
		out.store_string(JSON.stringify(marks))


func _thin() -> void:
	if skip > 1:
		stage.render_target_update_mode = SubViewport.UPDATE_ONCE if _drawn % skip == 0 else SubViewport.UPDATE_DISABLED
	_drawn += 1


func _roll() -> void:
	if each.is_valid():
		each.call(0.0)                     # la caméra est en place avant les images de réglage
	await _go()
	clock = 0.0
	while clock < length:
		_thin()
		while not steps.is_empty() and steps[0][0] <= clock:
			(steps.pop_front()[1] as Callable).call()
		if each.is_valid():
			each.call(clock)
		card.play_at(clock)
		await get_tree().process_frame
		clock += get_process_delta_time()


func at(bar: float, what: Callable) -> void:
	steps.append([bar * BAR, what])


func _own_camera(fov: float) -> void:
	cam = Camera3D.new()
	cam.fov = fov
	cam.far = 4000.0
	add_child(cam)
	cam.make_current()
	main.camera.set_process(false)
	main.world.weather.camera = cam


func _new_game(id: String, person: Dictionary, hour: float) -> void:
	main._on_new_game(id, person)
	main.world.weather.running = false
	main.world.weather.set_hour(hour)
	main.world.weather.choose("clair", true)
	await wait(0.4)


# --- Réparer : l'épave au garage, on dévisse, on revisse -----------------------------------------------

func _atelier() -> void:
	await _new_game("coupe", Humanoid.known("Kévin"), 16.5)
	State.money = 640
	for t: Array in [["spark_plugs", "sport"], ["headlight_r", "std"], ["tires", "sport"], ["battery", "std"], ["air_filter", "sport"]]:
		State.add_to_inventory(State.make_part(t[0], t[1], 1.0))
	main.car.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(-80, 0.1, 38)))
	await wait(1.0)
	main._open_workshop()
	await wait(1.0)
	var w: Workshop = main.modal
	var find := func(type: String) -> int: return State.inventory.find_custom(func(p: Dictionary) -> bool: return p["type"] == type)
	for box: Control in [w._panel, w._right_panel, w._say_label]:      # on ne voit que le travail
		box.modulate.a = 0.0
	w._panel.offset_right = 0.0
	w._begin("spark_plugs", find.call("spark_plugs"))
	await wait(1.6)
	length = 3.5 * BAR
	card.say(0.15, 1.9 * BAR, "Répare-la", "Pièce par pièce, avec tes outils")
	at(0.0, func() -> void: Input.action_press("interact"))
	at(2.0, func() -> void:
		w._cancel_job()
		w.refresh()
		w._begin("headlight_r", find.call("headlight_r")))


# --- Personnaliser : la même voiture, transformée sur chaque temps ---------------------------------------

func _peinture() -> void:
	await _new_game("coupe", Humanoid.known("Kévin"), 19.6)
	main.hud.visible = false
	main.avatar.visible = false
	main.car.teleport(Transform3D(Basis.IDENTITY, Vector3(-60, 0.1, 160)))
	main.car.visible = false
	var where := Transform3D(Basis.looking_at(Vector3(-0.90, 0, 0.43), Vector3.UP), Opening.WRECK)
	var clean := State.entry_look(State.used_car("coupe", 1.0))
	clean["rust"] = 0.0
	clean["dirt"] = 0.0
	clean["age"] = 0.0
	var looks: Array = [
		[State.wreck_slots("coupe"), State.wreck_look("coupe"), State.wreck_impacts("coupe")],
		[{}, {"paint": Color(0.42, 0.42, 0.41), "finish": "mat"}, []],
		[{}, {"paint": Color(0.02, 0.18, 0.62), "finish": "nacre"}, []],
		[{}, {"paint": Color(0.80, 0.24, 0.01), "finish": "metal", "rim": Color(0.03, 0.03, 0.035)}, []],
		[{}, {"paint": Color(0.01, 0.12, 0.07), "finish": "verni", "rim": Color(0.72, 0.52, 0.16), "stripes": 1, "second": Color(0.72, 0.52, 0.16)}, []],
		[{}, {"paint": Color(0.80, 0.80, 0.78), "finish": "nacre", "stickers": Livery.preset("rallye", 24), "rim": Color(0.82, 0.82, 0.82)}, []],
	]
	var cars: Array = []
	for row: Array in looks:
		var car := GameCar.new()
		var slots: Dictionary = row[0] if not (row[0] as Dictionary).is_empty() else State.stock_slots("coupe", 1.0)
		var look: Dictionary = clean.duplicate(true)
		look.merge(row[1], true)
		car.configure("coupe", slots, look, row[2])
		car.damage_enabled = false
		car.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		car.freeze = true
		main.add_child(car)
		car.set_physics_process(false)
		car.collision_layer = 0
		car.collision_mask = 0
		car.global_transform = where
		for wheel: GameWheel in car.wheel_array:
			wheel.spring_current_length = wheel.spring_length * 0.62
		car.visible = cars.is_empty()
		cars.append(car)
		await get_tree().process_frame
	await wait(0.5)
	_own_camera(36.0)
	length = 4.0 * BAR
	card.say(0.15, 2.4 * BAR, "Fais-la tienne", "Peinture, jantes, bandes, autocollants")
	for i in range(1, cars.size()):
		at([1.0, 1.5, 2.0, 2.5, 3.0][i - 1], func() -> void:
			for k in cars.size():
				cars[k].visible = k == i
			Son.play("peinture" if i == 2 else "cle_choc", -7.0, 0.9 + i * 0.05))
	each = func(t: float) -> void:
		var a := lerpf(0.42, -0.62, t / length)
		var from := where * (Vector3(sin(a) * -5.6, 1.12, cos(a) * -5.6))
		cam.global_position = from
		cam.look_at(where * Vector3(0, 0.52, -0.2), Vector3.UP)


# --- Le personnage ------------------------------------------------------------------------------------------

func _tetes() -> void:
	var first := Humanoid.known("Nina").duplicate(true)
	first["outfit"] = 0
	await _new_game("citadine", first, 17.2)
	main._set_driving(false)
	main.avatar.global_position = Vector3(-73.0, 0.1, 47.5)
	await wait(0.3)
	main._edit_person()
	var editor: CharacterEditor = main._modal_layer.get_child(main._modal_layer.get_child_count() - 1)
	editor._go("Visage")
	await wait(0.8)
	length = 2.0 * BAR
	card.say(0.10, 1.9 * BAR, "Deviens qui tu veux", "", Vector2(0.475, 0.165))
	var faces := ["Karim", "Sofia", "Momo", "Inès", "Marcel", "Kévin", "Firmin"]
	for i in faces.size():
		at((i + 1) * 0.25, func() -> void:
			editor.look = Humanoid.known(faces[i]).duplicate(true)
			editor._rebuild()
			editor._go("Visage"))


# --- Entre amis : tout le monde se retrouve devant le garage ----------------------------------------------------

const GANG := [
	["Nina", "tsubame", {"paint": Color(0.55, 0.02, 0.03), "finish": "nacre"}, Vector3(-83.6, 0, 52.4), 0.42, 1.0, "On monte au col ?"],
	["Karim", "zenith", {"paint": Color(0.01, 0.09, 0.42), "finish": "nacre", "rim": Color(0.80, 0.80, 0.78)}, Vector3(-79.0, 0, 50.6), 0.20, -1.0, ""],
	["Lina", "moineau", {"paint": Color(0.86, 0.50, 0.02), "stickers": "rallye"}, Vector3(-71.4, 0, 50.4), -0.12, 1.0, "Trop belle, ta caisse"],
	["Théo", "levant", {"paint": Color(0.80, 0.80, 0.78), "second": Color(0.03, 0.03, 0.035), "stripes": 2}, Vector3(-66.8, 0, 51.6), -0.30, -1.0, ""],
	["Sofia", "sechs", {"paint": Color(0.02, 0.02, 0.022), "finish": "verni"}, Vector3(-62.0, 0, 53.4), -0.46, 1.0, ""],
]
var _gang := {}                          # numéro -> [place de l'auto, orientation, place à pied, orientation à pied]


func _physics_process(_delta: float) -> void:
	if OS.get_environment("SUIVI") != "" and main != null and main.car != null and Engine.get_physics_frames() % 12 == 0:
		var c: GameCar = main.car
		printerr("suivi %.2f  y %.2f  x %.2f z %.2f  penche %.2f  v %.1f %.1f %.1f  gelée %s  dort %s  touche %d" % [clock, c.global_position.y, c.global_position.x, c.global_position.z,
			c.global_basis.y.y, c.linear_velocity.x, c.linear_velocity.y, c.linear_velocity.z, c.freeze, c.sleeping, c.get_contact_count()])
	if _gang.is_empty() or Engine.get_physics_frames() % 4 != 0:
		return
	for id: int in _gang:
		var f: Array = _gang[id]
		var b := CarState.write(main.car, main.online.clock, false, false)
		b[1] = b[1] & ~5                     # moteur et phares coupés : douze phares face à la caméra brûlaient le sol
		for i in 3:
			b.encode_float(8 + i * 4, (f[0] as Vector3)[i])
			b.encode_s16(28 + i * 2, 0)
			b.encode_s16(34 + i * 2, 0)
		var q := Quaternion(Vector3.UP, f[1])
		b.encode_s16(20, 0)
		b.encode_s16(22, roundi(q.y * 32767.0))
		b.encode_s16(24, 0)
		b.encode_s16(26, roundi(q.w * 32767.0))
		main.online._on_state(id, b)
		main.online._on_state(id, RemotePlayer.write_walk(main.online.clock, f[2], f[3], 0.0))


func _on_ground(at: Vector3) -> Vector3:
	return Vector3(at.x, main.world.ground_at(at.x, at.z) + 0.04, at.z)


## Tout l'affichage disparaît, sauf les noms au-dessus des amis.
func _only_names() -> void:
	for c: Node in main.hud.get_child(0).get_children():
		if c is CanvasItem and not c is NameTags:
			(c as CanvasItem).visible = false


func _amis() -> void:
	await _new_game("coupe", Humanoid.known("Kévin"), 20.45)
	main._set_driving(false)
	main.traffic.set_open(false)
	main.online.link.mode = "host"
	main.online.link.me = 1
	main.online.link.cards = {1: {"nom": "Lucas"}}
	main.online._on_opened()
	var hub := Vector3(-74.6, 0, 56.5)
	seed(23)
	for k in GANG.size():
		var g: Array = GANG[k]
		var id := k + 2
		var look: Dictionary = (g[2] as Dictionary).duplicate(true)
		if look.get("stickers") is String:
			look["stickers"] = Livery.preset(look["stickers"], 7)
		var person := Humanoid.known(g[0]) if Humanoid.KNOWN.has(g[0]) else Humanoid.random_look()
		if g[0] in ["Lina", "Sofia"]:
			while int(person["gender"]) != 1 or Humanoid.age_of(person) > 0.5:
				person = Humanoid.random_look()
		elif g[0] == "Théo":
			while int(person["gender"]) != 0 or Humanoid.age_of(person) > 0.4:
				person = Humanoid.random_look()
		main.online.link.cards[id] = {"nom": g[0]}
		main.online._on_player_in(id)
		var p: RemotePlayer = main.online.players[id]
		p.dress(person)
		var full := State.entry_look(State.used_car(g[1], 1.0))
		full.merge({"rust": 0.0, "dirt": 0.0, "age": 0.0}, true)
		full.merge(look, true)
		p.describe({"id": g[1], "slots": State.stock_slots(g[1], 0.98, 0.0), "look": full, "impacts": []})
		var yaw: float = PI + float(g[4])
		var at := _on_ground(g[3])
		var beside := _on_ground(at + Basis(Vector3.UP, yaw) * Vector3(float(g[5]) * 1.45, 0, -1.7))
		var to := hub - beside
		_gang[id] = [at, yaw, beside, atan2(-to.x, -to.z)]
		await get_tree().process_frame
	main.car.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(-75.2, 0.1, 49.8)))
	main.avatar.global_position = _on_ground(Vector3(-75.0, 0, 54.0))
	main.avatar.body.rotation.y = 0.35
	main.car.lights_on = true
	await wait(2.2)
	_only_names()
	_own_camera(38.0)
	length = 2.0 * BAR
	card.say(0.15, 1.95 * BAR, "À huit, entre amis", "En ligne, sans abonnement")
	for k in GANG.size():
		if GANG[k][6] != "":
			at(0.30 + 0.55 * k * 0.5, func() -> void: main.online.players[k + 2].say(GANG[k][6]))
	at(0.85, func() -> void: main.avatar.body.wave())
	each = func(t: float) -> void:
		_only_names()
		var u := smoothstep(-0.25, 1.25, t / length)
		cam.global_position = Vector3(lerpf(-82.0, -70.5, u), 1.72, lerpf(62.2, 61.0, u))
		cam.look_at(Vector3(lerpf(-76.4, -73.2, u), 1.05, 51.0), Vector3.UP)


# --- Gagner sa vie sans conduire : la clé au garage, puis la tournée de pain --------------------------------------

func _boulots() -> void:
	await _new_game("citadine", Humanoid.known("Kévin"), 15.4)
	State.money = 640
	main._set_driving(false)
	main.avatar.global_position = Vector3(-72, 0.1, 42)
	var hands: Node = load("res://tests/_pub_boulots.gd").new()
	hands.main = main
	hands.jobs = main.jobs
	add_child(hands)
	hands.find_day(["plaquettes"])
	main.jobs.start("garage")
	var s: GarageScreen = await hands.advance("Dévisser l'étrier")
	for c in s.get_children():              # on ne garde que le geste : pas de liste ni de consignes
		if c is Control and c != s._overlay:
			c.modulate.a = 0.0
	length = BAR
	card.say(0.15, BAR + 1.0, "Gagne ta vie à pied", "Garage, livraisons, tri à la casse")
	var nut: JobNut = s.nuts[0]
	hands.point(s.seen(nut.global_position))
	await wait(0.2)
	hands.hold("interact", true)
	hands.hold("left", true)
	each = func(_t: float) -> void:
		if is_instance_valid(nut) and is_instance_valid(s):
			hands.point(s.seen(nut.global_position))


func _livraison() -> void:
	await _new_game("citadine", Humanoid.known("Kévin"), 9.2)
	State.money = 640
	main._set_driving(false)
	main.jobs.start("bread")
	main.hud.visible = false
	main.avatar.global_position = _on_ground(Vector3(-8, 0, 47))
	main.avatar.go_along([_on_ground(Vector3(-40, 0, 47))] as Array[Vector3], false, 30.0)
	await wait(2.0)
	_own_camera(34.0)
	length = BAR
	card.say(-0.4, 0.9 * BAR, "Gagne ta vie à pied", "Garage, livraisons, tri à la casse")
	each = func(t: float) -> void:
		var me: Vector3 = main.avatar.global_position
		cam.global_position = me + Vector3(-2.9 + t * 0.25, 1.38, 1.35 - t * 0.15)
		cam.look_at(me + Vector3(0.1, 1.12, 0), Vector3.UP)
