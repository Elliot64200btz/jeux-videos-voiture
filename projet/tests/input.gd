extends Node
## Rejoue les gestes d'un vrai joueur : boutons de l'accueil et touches du clavier.
## godot --headless --fixed-fps 60 --path . res://tests/input.tscn

var main: Node
var failures := 0


func check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		failures += 1
	print("%s  %s  %s" % ["OK  " if ok else "ECHEC", label, detail])


func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func key(code: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = pressed
	Input.parse_input_event(e)


func tap(code: Key) -> void:
	key(code, true)
	await wait(0.1)
	key(code, false)
	await wait(0.2)


func pad(index: JoyButton) -> void:
	for pressed in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = index
		e.pressed = pressed
		Input.parse_input_event(e)
		await wait(0.15)


func stick(axis: JoyAxis, value: float, seconds: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = value
	Input.parse_input_event(e)
	await wait(seconds)
	var rest := InputEventJoypadMotion.new()
	rest.axis = axis
	Input.parse_input_event(rest)


func hold(code: Key, seconds: float) -> void:
	key(code, true)
	await wait(seconds)
	key(code, false)


func button(root: Node, text: String) -> Button:
	for b in root.find_children("*", "Button", true, false):
		if b.text.contains(text):
			return b
	return null


func press(root: Node, text: String) -> bool:
	var b := button(root, text)
	if b == null or b.disabled:
		return false
	b.pressed.emit()
	await wait(0.3)
	return true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	State.save_path = "user://test_input.json"
	DirAccess.remove_absolute(State.save_path)
	_run.call_deferred()


func _run() -> void:
	get_tree().current_scene = null
	get_tree().change_scene_to_file("res://main.tscn")
	await wait(1.5)
	main = get_tree().current_scene
	check("accueil : un bouton est sélectionné", get_viewport().gui_get_focus_owner() != null)
	check("bouton « Nouvelle partie »", await press(main._menu, "Nouvelle partie"))
	check("puis « C'est bien moi »", await press(main._modal_layer, "C'est bien moi"))
	for i in 60:
		await wait(0.1)
		if main.story != null and main.story.filming and main.find_children("*", "Camera3D", true, false).size() > 1:
			break
	await wait(2.0)
	await tap(KEY_SPACE)
	await wait(0.5)
	check("Espace passe le film : me voilà à la casse", main.playing and main.story.step() == "choix" and not main.story.filming and main.hud.visible)
	await tap(KEY_F)
	check("F n'ouvre aucune voiture avant d'avoir choisi", not main._boarding and not main.driving)
	# la suite se joue avec une voiture déjà en marche
	State.new_game("citadine", State.character)
	get_tree().reload_current_scene()
	await wait(1.5)
	main = get_tree().current_scene
	check("bouton « Continuer ma partie » après une nouvelle partie", await press(main._menu, "Continuer"))
	await wait(1.5)
	check("partie lancée à pied", main.playing and not main.driving)

	# Atelier avec E, fermeture avec Échap (sans rouvrir la pause)
	await tap(KEY_E)
	check("E près de la voiture ouvre l'atelier", main.modal is Workshop)
	check("atelier : un bouton est sélectionné", get_viewport().gui_get_focus_owner() != null)
	await tap(KEY_ESCAPE)
	check("Échap ferme l'atelier sans ouvrir la pause", main.modal == null and not get_tree().paused)

	# Marche, par rapport à la caméra
	var cam: Camera3D = main.camera.cam
	var avatar: PlayerAvatar = main.avatar
	avatar.global_position = Vector3(-62, 0.1, 62)
	await wait(0.5)
	for entry in [[KEY_W, -cam.global_basis.z, "Z avance"], [KEY_A, -cam.global_basis.x, "Q va à gauche"], [KEY_D, cam.global_basis.x, "D va à droite"]]:
		var from := avatar.global_position
		var dir: Vector3 = entry[1]
		dir.y = 0.0
		await hold(entry[0], 0.8)
		var moved := avatar.global_position - from
		moved.y = 0.0
		check("à pied, " + entry[2], moved.length() > 0.5 and moved.normalized().dot(dir.normalized()) > 0.6, "%.1f m" % moved.length())
		await wait(0.4)

	var from_stick := avatar.global_position
	await stick(JOY_AXIS_LEFT_Y, -1.0, 0.8)
	check("à pied, le stick de la manette fait avancer", avatar.global_position.distance_to(from_stick) > 0.5, "%.1f m" % avatar.global_position.distance_to(from_stick))
	await wait(0.4)

	# Sauter
	var ground := avatar.global_position.y
	var top := ground
	await tap(KEY_SPACE)
	for i in 80:
		await get_tree().physics_frame
		top = maxf(top, avatar.global_position.y)
	check("à pied, Espace fait sauter", top - ground > 0.35, "%.2f m" % (top - ground))
	await wait(0.6)
	check("il retombe sur ses pieds", avatar.is_on_floor() and absf(avatar.global_position.y - ground) < 0.1)
	var before_run := avatar.global_position
	avatar.go_to(before_run + Vector3(-3, 0, 0), true)
	await wait(2.0)
	check("un script peut l'envoyer quelque part", avatar.global_position.distance_to(before_run + Vector3(-3, 0, 0)) < 0.5)

	# Monter avec F, conduire (sans circulation : une voiture arrêtée derrière empêcherait de reculer)
	main.traffic.set_open(false)
	var car: GameCar = main.car
	car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-30, 0.1, 93)))
	await wait(0.6)
	avatar.global_position = car.global_position + Vector3(0, 0, 1.8)
	await wait(0.4)
	await tap(KEY_F)
	await wait(0.2)
	check("F l'envoie à la portière", main._boarding and not main.driving)
	for i in 70:
		if main.driving and main.entry == null and car.engine_running:
			break
		await wait(0.1)
	check("F fait monter en voiture, le démarreur lance le moteur", main.driving and car.engine_running and main.entry == null,
		"au volant %s, moteur %s, gestes finis %s" % [main.driving, car.engine_running, main.entry == null])
	check("portière refermée", car.model.opening.get("door_l", 0.0) < 0.01)
	var start := car.global_position
	var forward := -car.global_basis.z
	await hold(KEY_W, 2.5)
	check("Z accélère vers l'avant", (car.global_position - start).dot(forward) > 5.0, "%.0f m" % (car.global_position - start).dot(forward))

	key(KEY_W, true)
	var yaw := car.global_rotation.y
	await hold(KEY_A, 1.0)
	var turn := wrapf(car.global_rotation.y - yaw, -PI, PI)
	check("Q tourne à gauche", turn > 0.1, "%.0f°" % rad_to_deg(turn))
	await wait(0.6)
	yaw = car.global_rotation.y
	await hold(KEY_D, 1.0)
	turn = wrapf(car.global_rotation.y - yaw, -PI, PI)
	check("D tourne à droite", turn < -0.1, "%.0f°" % rad_to_deg(turn))
	key(KEY_W, false)

	await hold(KEY_SPACE, 0.5)
	key(KEY_S, true)
	await wait(7.0)
	check("S freine puis recule", car.current_gear == -1 and car.local_velocity.z > 1.0, "rapport %d, %.1f m/s, contre %s" % [car.current_gear, car.local_velocity.z, car.get_colliding_bodies().map(func(b: Node) -> String: return str(b.name))])
	key(KEY_S, false)
	key(KEY_W, true)
	var waited := 0.0
	while waited < 12.0 and not (car.current_gear > 0 and car.local_velocity.z < -1.0):
		await wait(0.5)
		waited += 0.5
	key(KEY_W, false)
	check("Z freine la marche arrière puis repart en avant", car.current_gear > 0 and car.local_velocity.z < -1.0, "en %.1f s, rapport %d" % [waited, car.current_gear])
	await hold(KEY_SPACE, 3.0)

	# Autres touches
	await tap(KEY_T)
	check("T passe en boîte manuelle", car.manual_gearbox)
	await tap(KEY_T)
	for code in [KEY_C, KEY_C, KEY_C, KEY_C, KEY_L, KEY_H, KEY_R]:
		await tap(code)
	check("caméra, phares, klaxon, remise sur la route", car.lights_on and car.global_basis.y.y > 0.9)

	# R quand une autre voiture occupe la place : on se pose derrière ou devant, jamais dessus
	var usual := car.global_position
	var other: Node3D = main.street.cars[0]
	other.global_transform = Transform3D(car.global_basis, usual)
	car.teleport(Transform3D(car.global_basis, usual + car.global_basis.x * 6.0))
	await wait(0.1)
	await tap(KEY_R)
	var put := car.global_position
	await wait(0.8)
	check("R ne pose pas la voiture sur une autre", put.distance_to(other.global_position) > 5.0 and Vector2(car.global_position.x - put.x, car.global_position.z - put.z).length() < 0.5,
		"à %.1f m de l'autre, puis %.2f m de glissade" % [put.distance_to(other.global_position), Vector2(car.global_position.x - put.x, car.global_position.z - put.z).length()])

	# Pause, accueil, reprise de la partie
	await tap(KEY_ESCAPE)
	check("Échap ouvre la pause", get_tree().paused and main.modal != null)
	check("pause : un bouton est sélectionné", get_viewport().gui_get_focus_owner() != null)
	await tap(KEY_ESCAPE)
	check("Échap referme la pause", not get_tree().paused and main.modal == null)
	await tap(KEY_ESCAPE)
	await pad(JOY_BUTTON_A)
	check("manette : A valide « Reprendre »", not get_tree().paused and main.modal == null)
	await tap(KEY_ESCAPE)
	await pad(JOY_BUTTON_B)
	check("manette : B ferme la fenêtre", not get_tree().paused and main.modal == null)

	await tap(KEY_ESCAPE)
	await press(main.modal, "Voir les commandes")
	await press(main.modal, "Retour")
	await press(main.modal, "Images par seconde")
	await press(main.modal, "Images par seconde")
	check("menu pause : sous-écrans", main.modal != null and Engine.max_fps == 60)
	await tap(KEY_ESCAPE)
	main.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await wait(0.2)
	var quiet: bool = get_tree().paused and main.modal != null and Engine.max_fps == 10
	main.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	check("autre fenêtre devant : pause et ralenti, puis retour à la normale", quiet and Engine.max_fps == 60 and main.modal != null)
	State.money = 1234
	await press(main.modal, "Retour à l'accueil")
	await wait(1.5)
	main = get_tree().current_scene
	check("retour à l'accueil", main != null and not main.playing and main._menu != null)
	State.money = 0
	State.character = {"skin": 0, "hair": 0, "hair_style": 0, "top": 0, "bottom": 0}
	check("bouton « Continuer ma partie »", await press(main._menu, "Continuer"))
	await wait(1.5)
	check("partie reprise", main.playing and State.money == 1234 and int(State.character["skin"]) == 1, "%d €" % State.money)
	await tap(KEY_F)
	await tap(KEY_F)
	check("descendre et remonter après reprise", main.playing)
	for i in 60:
		if not main._boarding:
			break
		await wait(0.1)
	check("les gestes vont au bout", main.entry == null and not main._boarding)
	if not main.driving:
		main._set_driving(true)
		await wait(0.3)
	main.car.engine_running = true
	await main.leave_fast(5.0)
	check("sortie en vitesse", not main.driving and main.avatar.global_position.distance_to(main.car.global_position) > 3.5,
		"%.1f m" % main.avatar.global_position.distance_to(main.car.global_position))

	print("--- %d échec(s) ---" % failures)
	DirAccess.remove_absolute(State.save_path)
	get_tree().quit(1 if failures > 0 else 0)
