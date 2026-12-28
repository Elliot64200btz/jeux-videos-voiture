extends Node
## Chaque machine, simulée ici : profil, boutons, bords, sauvegarde, veille, écran tactile qui conduit et qui marche, manette seule.
## godot --headless --fixed-fps 60 --path . res://tests/plateformes.tscn -- [machines] [doigt] [manette]      (sans rien : tout)

const SAVE := "user://test_plateformes.json"

var main: Node
var failures := 0


func check(label: String, ok: bool, detail := "") -> void:
	if not ok:
		failures += 1
	print("%s  %s  %s" % ["OK  " if ok else "ECHEC", label, detail])


func wait(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await get_tree().process_frame


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	State.save_path = SAVE
	Plateforme.service.erase(SAVE)
	Plateforme.trophies.path = "user://test_succes.json"
	DirAccess.remove_absolute(Plateforme.trophies.path)
	Plateforme.trophies.load_file()
	_run.call_deferred()


func _run() -> void:
	var asked := OS.get_cmdline_user_args()
	get_tree().current_scene = null
	if asked.is_empty() or "machines" in asked:
		_machines()
		_saves()
	if asked.is_empty() or "doigt" in asked:
		await _finger()
	if asked.is_empty() or "manette" in asked:
		await _pad()
	print("--- %d échec(s) ---" % failures)
	get_tree().quit(1 if failures > 0 else 0)


## Prend l'identité d'une machine, avec la taille de son écran.
func become(id: String) -> void:
	Plateforme.choose(id)
	get_window().size = Plateforme.profile.screen
	Plateforme._measure()
	await wait(0.1)


func start() -> void:
	get_tree().change_scene_to_file("res://main.tscn")
	await wait(1.0)
	main = get_tree().current_scene


# --- Machines ---------------------------------------------------------------------------------------------

func _machines() -> void:
	for line: Array in [["macOS", "Mac", false, 0.0, "mac"], ["Windows", "", false, 0.0, "windows"], ["Windows", "", true, 0.0, "steam_deck"], ["Linux", "", false, 0.0, "linux"],
			["iOS", "iPhone13,2", false, 0.0, "iphone"], ["iOS", "iPad14,3", false, 0.0, "ipad"], ["Android", "Pixel", false, 6.1, "android"],
			["Android", "Tab", false, 11.0, "android_tablette"], ["Nintendo Switch", "", false, 0.0, "switch"], ["Nintendo Switch 2", "", false, 0.0, "switch2"],
			["PlayStation 4", "", false, 0.0, "ps4"], ["PS5", "", false, 0.0, "ps5"], ["Xbox One", "", false, 0.0, "xbox_one"], ["Xbox Series X", "", false, 0.0, "xbox_series"]]:
		var found: String = Plateforme.from_system(line[0], line[1], line[2], line[3])
		check("%s %s est reconnu" % [line[0], line[1]], found == line[4], found)
	for line: Array in [["Xbox Series Controller", 0, "xbox"], ["DualSense Wireless Controller", 1356, "playstation"], ["Nintendo Switch Pro Controller", 1406, "nintendo"],
			["Steam Deck Controller", 10462, "deck"], ["Manette sans marque", 0, "xbox"], ["", 1356, "playstation"]]:
		check("manette « %s »" % line[0], Manettes.brand_of(line[1 - 1], line[1]) == line[2], Manettes.brand_of(line[0], line[1]))
	var brands := {"steam_deck": "deck", "ps4": "playstation", "ps5": "playstation", "xbox_one": "xbox", "xbox_series": "xbox", "switch": "nintendo", "switch2": "nintendo"}
	for id: String in Plateforme.IDS:
		Plateforme.choose(id)
		Plateforme._swap()
		get_window().size = Plateforme.profile.screen
		Plateforme._measure()
		var p: Profil = Plateforme.profile
		var room := Plateforme.room()
		check("%s : profil chargé" % id, p.id == id and p.quality in p.qualities and p.fps in p.fps_choices, "%s, %d images/s, place %d × %d" % [Graphics.NAMES[p.quality], p.fps, room.x, room.y])
		var word := Controls.label("interact")
		if brands.has(id):
			var key := "b" if p.swap else "a"
			check("%s : dessin du bouton qui valide" % id, word == Dessins.button(brands[id], key))
			check("%s : se joue sans clavier ni souris" % id, Plateforme.input == Profil.MANETTE and (p.pad_only or id == "steam_deck"))
		elif p.touch:
			check("%s : pictogramme de l'écran tactile" % id, word == Dessins.icon("agir"))
			check("%s : un bouton fait 44 points ou plus" % id, Plateforme.finger * _points_per_unit() >= 43.9, "%.1f points" % (Plateforme.finger * _points_per_unit()))
		else:
			check("%s : touches du clavier" % id, word == "E" and Plateforme.input == Profil.SOURIS, word)
			check("%s : interface inchangée" % id, is_equal_approx(get_window().content_scale_factor, 1.0) and Plateforme.borders() == Vector4.ZERO)
		check("%s : bouton Quitter" % id, p.can_quit == (p.family == "ordinateur"))
		check("%s : service local en secours" % id, Plateforme.service.title() == "cette machine")
	# sur une Switch, valider est à droite et annuler en bas ; ailleurs c'est l'inverse
	for line: Array in [["switch", JOY_BUTTON_B, JOY_BUTTON_A], ["ps5", JOY_BUTTON_A, JOY_BUTTON_B]]:
		Plateforme.choose(line[0])
		Plateforme._swap()
		check("%s : boutons valider et annuler" % line[0], _pad_button("ui_accept") == line[1] and _pad_button("ui_cancel") == line[2] and _pad_button("interact") == line[1])
	check("incliner l'appareil tourne le volant", Tactile.tilt(Vector3(0, -9.8, 0)) == 0.0 and Tactile.tilt(Vector3(4, -9, 0)) > 0.9 and Tactile.tilt(Vector3(-2, -9.6, 0)) < -0.4
		and Tactile.tilt(Vector3(0, 0, -9.8)) == 0.0)
	Plateforme.choose("mac")
	Plateforme._swap()


func _points_per_unit() -> float:
	return get_window().get_final_transform().x.length() / Plateforme.profile.density


func _pad_button(action: String) -> int:
	for event in InputMap.action_get_events(action):
		if event is InputEventJoypadButton:
			return (event as InputEventJoypadButton).button_index
	return -1


# --- Sauvegarde et succès -----------------------------------------------------------------------------------

func _saves() -> void:
	State.new_game("citadine", State.character)
	State.money = 777
	State.save_game()
	State.money = 778
	State.save_game()
	State.money = 0
	check("sauvegarde relue", State.has_save() and State.load_game() and State.money == 778, "%d €" % State.money)
	var cut := FileAccess.open(SAVE, FileAccess.WRITE)      # coupure de courant au milieu d'un enregistrement
	cut.store_string("{\"money\": 9")
	cut.close()
	check("enregistrement coupé net : la partie d'avant revient", State.load_game() and State.money == 777, "%d €" % State.money)
	Plateforme.service.erase(SAVE)
	check("partie effacée", not State.has_save())
	check("au moins 25 succès, tous avec un titre et une explication", Succes.LIST.size() >= 25 and Succes.LIST.values().all(func(l: Array) -> bool: return l[0] != "" and l[1] != "" and l[3] > 0),
		str(Succes.LIST.size()))
	var t := Plateforme.trophies
	t.add("pieces", 1.0)
	t.look_without_game()
	check("succès « première pièce »", t.done.has("premiere_piece") and not t.done.has("mecano"))
	t.load_file()
	check("succès gardés sur le disque", t.done.has("premiere_piece"))


# --- Au doigt -------------------------------------------------------------------------------------------------

func finger(index: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = get_window().get_final_transform() * at
	e.pressed = down
	Input.parse_input_event(e)


func slide(index: int, from: Vector2, to: Vector2, steps := 6) -> void:
	for i in steps:
		var e := InputEventScreenDrag.new()
		e.index = index
		var f := get_window().get_final_transform()
		e.position = f * from.lerp(to, (i + 1.0) / steps)
		e.relative = f.basis_xform((to - from) / steps)
		Input.parse_input_event(e)
		await wait(0.034)


func touch(what: Control) -> void:
	var at := what.get_global_rect().get_center()
	finger(0, at, true)
	await wait(0.12)
	finger(0, at, false)
	await wait(0.25)


## Le film de l'arrivée est passé, l'histoire est là ; la suite de l'essai se joue avec une voiture déjà en marche.
func arrive(id: String, skip: Callable) -> void:
	for i in 80:
		await wait(0.1)
		if main.story != null and main.story.filming:
			break
	await wait(2.0)
	await skip.call()
	await wait(0.6)
	check("%s : le film passe, me voilà à la casse" % id, main.playing and main.story != null and main.story.step() == "choix" and not main.story.filming)
	State.new_game("citadine", State.character)
	await start()


func _finger() -> void:
	for id: String in ["iphone", "ipad"]:
		Plateforme.service.erase(SAVE)
		await become(id)
		await start()
		var first := _button(main._menu, "Nouvelle partie")
		(first.get_parent().get_parent() as ScrollContainer).ensure_control_visible(first) if Plateforme.tight() else null
		await wait(0.1)
		check("%s : « Nouvelle partie » est à l'écran" % id, _on_screen(first))
		await touch(first)
		await wait(0.6)
		var mine := _button(main._modal_layer, "C'est bien moi")
		check("%s : « C'est bien moi » est à l'écran" % id, mine != null and _on_screen(mine))
		await touch(mine)
		await arrive(id, func() -> void:
			finger(0, Vector2(500, 400), true)
			await wait(0.1)
			finger(0, Vector2(500, 400), false))
		await touch(_button(main._menu, "Continuer"))
		await wait(1.5)
		check("%s : la partie commence au doigt" % id, main.playing)
		if not main.playing:
			return
		var t: Tactile = Plateforme.touch
		check("%s : commandes affichées" % id, is_instance_valid(t) and t.visible and t._stick.visible and not t._gas.visible)
		_no_overlap(id + ", à pied", t)
		main.traffic.set_open(false)
		# à pied : la manette virtuelle avance, la main droite tourne la tête
		var avatar: PlayerAvatar = main.avatar
		avatar.global_position = Vector3(-62, 0.1, 62)
		await wait(0.3)
		var from := avatar.global_position
		var thumb := t._stick.position + t._stick.home
		finger(0, thumb, true)
		await slide(0, thumb, thumb + Vector2(0, -t._stick.reach * 0.7))
		await wait(0.8)
		var walked := avatar.global_position.distance_to(from)
		check("%s : le pouce fait marcher" % id, walked > 0.7 and walked < 3.2, "%.1f m" % walked)
		await slide(0, thumb + Vector2(0, -t._stick.reach * 0.7), thumb + Vector2(0, -t._stick.reach * 1.3))
		from = avatar.global_position
		var yaw: float = main.camera.yaw
		var right := Vector2(get_viewport().get_visible_rect().size.x * 0.62, get_viewport().get_visible_rect().size.y * 0.42)
		finger(1, right, true)
		await slide(1, right, right + Vector2(90, 0))
		finger(1, right, false)
		check("%s : l'autre doigt tourne la tête pendant qu'on marche" % id, absf(main.camera.yaw - yaw) > 0.2, "%.2f" % (main.camera.yaw - yaw))
		await wait(0.5)
		check("%s : poussé à fond, on court" % id, Input.is_action_pressed("run") and avatar.global_position.distance_to(from) > 2.0, "%.1f m" % avatar.global_position.distance_to(from))
		finger(0, thumb, false)
		await wait(0.3)
		check("%s : pouce levé, on s'arrête" % id, not Input.is_action_pressed("run") and Input.get_action_strength("move_forward") == 0.0)
		# « sauter » : le bouton apparaît dès que le jeu connaît cette action
		var known := InputMap.has_action("jump")
		if not known:
			InputMap.add_action("jump")
		await wait(0.1)
		var spot := t._jump.get_global_rect().get_center()
		finger(0, spot, true)
		await wait(0.1)
		check("%s : bouton « sauter »" % id, t._jump.visible and _on_screen(t._jump) and Input.is_action_pressed("jump"))
		finger(0, spot, false)
		await wait(0.1)
		if not known:
			InputMap.erase_action("jump")
		await _drive(id, t)
		await _windows(id, t)
		if id == "iphone":
			await _bolt()
		await _asleep(id)
		main.queue_free()
		get_tree().current_scene = null
		get_tree().paused = false
		await wait(0.3)
	Plateforme.choose("mac")
	Plateforme._swap()
	Plateforme._measure()


func _drive(id: String, t: Tactile) -> void:
	var car: GameCar = main.car
	car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-30, 0.1, 93)))
	await wait(0.5)
	main.avatar.global_position = car.global_position + Vector3(0, 0, 1.8)
	await wait(0.3)
	check("%s : la portière s'affiche près de la voiture" % id, t._door.visible)
	await touch(t._door)
	for i in 80:                                 # il marche jusqu'à la portière, l'ouvre et s'installe
		if main.driving and not main._boarding:
			break
		await wait(0.1)
	await wait(0.3)
	check("%s : on monte en touchant la portière" % id, main.driving)
	check("%s : pédales et direction affichées" % id, t._gas.visible and t._brake.visible and t._steer.visible and not t._stick.visible)
	_no_overlap(id + ", au volant", t)
	var from := car.global_position
	var gas := t._gas.get_global_rect()
	finger(0, gas.position + gas.size * Vector2(0.5, 0.25), true)
	await wait(2.5)
	check("%s : l'accélérateur fait avancer" % id, car.global_position.distance_to(from) > 4.0 and car.throttle_input > 0.9, "%.1f m" % car.global_position.distance_to(from))
	var heading := -car.global_basis.z
	var wheel := t._steer.get_global_rect().get_center()
	finger(1, wheel, true)
	await slide(1, wheel, wheel + Vector2(-t._steer.reach, 0))
	await wait(0.9)
	var turned := heading.signed_angle_to(-car.global_basis.z, Vector3.UP)
	check("%s : la glissière tourne à gauche en accélérant" % id, turned > 0.15 and Input.get_action_strength("throttle") > 0.9, "%.2f rad" % turned)
	finger(1, wheel, false)
	finger(0, gas.get_center(), false)
	await wait(0.6)
	check("%s : direction relâchée" % id, absf(car.steering_input) < 0.05 and car.throttle_input < 0.05)
	finger(0, t._hand.get_global_rect().get_center(), true)
	await wait(0.2)
	check("%s : frein à main" % id, car.handbrake_input > 0.9)
	finger(0, t._hand.get_global_rect().get_center(), false)
	finger(0, t._brake.get_global_rect().get_center() - Vector2(0, 20), true)
	await wait(2.0)
	finger(0, t._brake.get_global_rect().get_center(), false)
	var view: int = main.camera.car_view
	await touch(t._view)
	check("%s : changement de vue" % id, main.camera.car_view != view)
	for i in 3:
		await touch(t._view)
	await touch(t._others)
	var lamp: Touche = t._more.filter(func(x: Touche) -> bool: return x.get_meta("action") == "lights")[0]
	var lit := car.lights_on
	check("%s : les autres commandes s'ouvrent" % id, lamp.visible)
	await touch(lamp)
	check("%s : les phares s'allument" % id, car.lights_on != lit)
	await touch(t._others)
	t.next_way()
	check("%s : volant à tourner" % id, t._steer.wheel)
	var c := t._steer.get_global_rect()
	var grip := c.get_center() + Vector2(0, -c.size.y * 0.4)
	finger(0, grip, true)
	await slide(0, grip, c.get_center() + Vector2(c.size.x * 0.4, 0), 10)
	check("%s : le volant tourné à droite braque à droite" % id, car.steering_input < -0.6, "%.2f" % car.steering_input)
	finger(0, grip, false)
	t.next_way()
	t.next_way()
	check("%s : retour à la glissière" % id, t.way == "glissiere")


## Pause, carte, réglages : tout s'ouvre, se lit et se ferme au doigt.
func _windows(id: String, t: Tactile) -> void:
	await touch(t._pause)
	check("%s : pause" % id, main.modal != null and get_tree().paused and not t.visible)
	_fits(id + " : pause", main.modal)
	check("%s : pas de bouton Quitter" % id, _button(main.modal, "Sauvegarder et quitter") == null)
	var list := main.modal._scroll as ScrollContainer
	var box := list.get_global_rect()
	finger(0, box.get_center() + Vector2(0, 40), true)
	await slide(0, box.get_center() + Vector2(0, 40), box.get_center() - Vector2(0, 90))
	finger(0, box.get_center() - Vector2(0, 90), false)
	await wait(0.3)
	check("%s : la liste défile au doigt" % id, list.scroll_vertical > 20 or list.get_v_scroll_bar().max_value <= list.size.y, str(list.scroll_vertical))
	await touch(main.modal.way_out)
	check("%s : pause fermée" % id, main.modal == null and not get_tree().paused)
	await touch(t._map)
	check("%s : la petite carte ouvre la grande" % id, main.modal is BigMap)
	if main.modal is BigMap:
		_fits(id + " : carte", main.modal)
		var there: Vector2 = main.modal.map.to_map(main.modal.map.markers[1][0])         # la casse : assez loin pour ne pas y être déjà
		finger(0, main.modal.map.global_position + there, true)
		await wait(0.1)
		finger(0, main.modal.map.global_position + there, false)
		await wait(0.3)
		check("%s : toucher un lieu règle le GPS" % id, main.modal == null and not main._destination.is_empty(), "%s, joueur en %s, doigt en %s" % [main._destination, main._player_position(), there])


## Garder le doigt sur une vis la dévisse.
func _bolt() -> void:
	main._set_driving(false)
	await wait(0.2)
	main._open_workshop("Électricité")
	await wait(1.0)
	var shop: Workshop = main.modal
	shop._select("headlight_l")
	await wait(1.2)
	var take := _button(shop, "Démonter")
	check("atelier au doigt : « Démonter » est à l'écran", take != null and _on_screen(take))
	await touch(take)
	await wait(1.6)
	check("atelier au doigt : les panneaux laissent la place", not shop._panel.visible)
	for i in shop._job.get("bolts", []).size():
		if shop._job.is_empty():
			break
		var b: Dictionary = shop._job.bolts[i]
		var at := shop.rig.cam.unproject_position(b.node.global_position)
		finger(0, at, true)
		await wait(1.5)
		finger(0, at, false)
		await wait(0.1)
	await wait(1.2)
	check("atelier au doigt : la pièce est démontée", State.slots.get("headlight_l") == null)
	var turn: float = shop.rig._want.x
	var mid := get_viewport().get_visible_rect().size * Vector2(0.55, 0.4)
	finger(0, mid, true)
	await slide(0, mid, mid + Vector2(80, 0))
	finger(0, mid, false)
	check("atelier au doigt : glisser tourne la voiture", absf(shop.rig._want.x - turn) > 0.3)
	var far: float = shop.rig._want.z
	finger(0, mid, true)
	finger(1, mid + Vector2(60, 0), true)
	await slide(1, mid + Vector2(60, 0), mid + Vector2(140, 0))
	finger(1, mid, false)
	finger(0, mid, false)
	check("atelier au doigt : pincer rapproche", shop.rig._want.z < far * 0.95, "%.2f puis %.2f m" % [far, shop.rig._want.z])
	shop.close()
	await wait(0.3)


## L'appareil s'endort : la partie est enregistrée, le son coupé ; au réveil, tout reprend.
func _asleep(id: String) -> void:
	Plateforme.service.erase(SAVE)
	Plateforme.notification(NOTIFICATION_APPLICATION_PAUSED)
	check("%s : partie enregistrée avant la veille" % id, State.has_save() and Plateforme.asleep and AudioServer.is_bus_mute(0))
	Plateforme.notification(NOTIFICATION_APPLICATION_RESUMED)
	check("%s : réveil" % id, not Plateforme.asleep and not AudioServer.is_bus_mute(0))
	Plateforme._on_pad_plugged(0, true)
	check("%s : une manette arrive, l'écran se dégage" % id, Plateforme.input == Profil.MANETTE or not Input.is_joy_known(0))
	Plateforme._use(Profil.MANETTE)
	await wait(0.1)
	check("%s : commandes tactiles effacées avec une manette" % id, not Plateforme.touch.visible)
	Plateforme._use(Profil.DOIGT)
	await wait(0.1)


func _button(root: Node, text: String) -> Button:
	for b: Button in root.find_children("*", "Button", true, false):
		if b.text.contains(text):
			return b
	return null


## À l'intérieur des bords (encoche, barre du bas) ?
func _on_screen(what: Control) -> bool:
	var b := Plateforme.borders()
	var view := get_viewport().get_visible_rect().size
	return Rect2(b.x - 1.0, b.y - 1.0, view.x - b.x - b.z + 2.0, view.y - b.y - b.w + 2.0).encloses(what.get_global_rect())


func _fits(label: String, m: Modal) -> void:
	var panel := m._center.get_child(0) as Control
	check(label + " tient à l'écran", _on_screen(panel), str(panel.get_global_rect()))


func _no_overlap(label: String, t: Tactile) -> void:
	var shown: Array = t._root.get_children().filter(func(c: Control) -> bool: return c is Touche and c.visible and not c is Manche)
	var bad := []
	for i in shown.size():
		var a: Rect2 = shown[i].get_global_rect()
		if not _on_screen(shown[i]):
			bad.append("hors de l'écran : %s" % a)
		if minf(a.size.x, a.size.y) < Plateforme.finger - 0.5:
			bad.append("trop petit : %s" % a)
		for k in range(i + 1, shown.size()):
			if a.intersects(shown[k].get_global_rect()):
				bad.append("%s et %s" % [a, shown[k].get_global_rect()])
	check(label + " : boutons assez grands, à l'écran et séparés", bad.is_empty(), "%d boutons  %s" % [shown.size(), bad])


# --- À la manette seule ----------------------------------------------------------------------------------------

func pad(index: JoyButton) -> void:
	for down in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = index
		e.pressed = down
		Input.parse_input_event(e)
		await wait(0.1)


## Le bouton choisi, et tous ceux que la croix permet d'atteindre depuis lui.
func _reach(root: Node) -> Array:
	var first := get_viewport().gui_get_focus_owner()
	if first == null or not root.is_ancestor_of(first):
		return [0, _count(root), "aucun bouton choisi"]
	var seen := {first: true}
	var todo: Array = [first]
	while not todo.is_empty():
		var at: Control = todo.pop_back()
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var next := at.find_valid_focus_neighbor(side)
			if next != null and root.is_ancestor_of(next) and not seen.has(next):
				seen[next] = true
				todo.append(next)
	var lost := ""
	for on: Control in _live(root):
		if not seen.has(on):
			lost += " « %s »" % (str(on.get("text")) if on.get("text") != null else on.get_class())
	return [seen.size(), _count(root), lost]


func _live(root: Node) -> Array:
	var out := []
	for c: Control in root.find_children("*", "Control", true, false):
		var off := c is BaseButton and (c as BaseButton).disabled
		if c.focus_mode == Control.FOCUS_ALL and c.is_visible_in_tree() and not off and (c is BaseButton or c is LineEdit or c is Slider):
			out.append(c)
	return out


func _count(root: Node) -> int:
	return _live(root).size()


## Un écran se parcourt entièrement à la croix.
func walk(label: String, root: Node) -> void:
	await wait(0.25)
	var r := _reach(root)
	check(label + " : tout est accessible à la croix", r[0] > 0 and r[2] == "", "%d sur %d%s" % r)


## Ouvre une fenêtre, la parcourt, puis la ferme avec le bouton qui annule.
func visit(label: String, open: Callable) -> void:
	open.call()
	await wait(0.3)
	if main.modal == null:
		check(label + " : la fenêtre s'ouvre", false)
		return
	await walk(label, main.modal)
	await pad(_pad_button("ui_cancel") as JoyButton)
	await wait(0.2)
	check(label + " : se ferme à la manette", main.modal == null)
	if main.modal != null:
		main.modal.close()


func _pad() -> void:
	for id: String in ["ps5", "switch"]:
		Plateforme.service.erase(SAVE)
		await become(id)
		await start()
		Plateforme._swap()
		var yes := _pad_button("ui_accept") as JoyButton
		await walk("%s : accueil" % id, main._menu)
		_button(main._menu, "Nouvelle partie").grab_focus()
		await pad(yes)
		await wait(0.4)
		var editor := main._modal_layer.get_child(main._modal_layer.get_child_count() - 1) as CharacterEditor
		check("%s : éditeur de personnage ouvert" % id, editor != null)
		if editor != null:
			for tab: String in CharacterEditor.TABS:
				await walk("%s : personnage, « %s »" % [id, editor.tab], editor)
				await pad(JOY_BUTTON_RIGHT_SHOULDER)
			await pad(_pad_button("ui_cancel") as JoyButton)
			await wait(0.3)
		await arrive(id, pad.bind(yes))
		Plateforme._swap()
		_button(main._menu, "Continuer").grab_focus()
		await pad(yes)
		await wait(1.5)
		check("%s : partie commencée à la manette" % id, main.playing)
		if not main.playing:
			return
		_marks(id)
		await pad(JOY_BUTTON_START)
		check("%s : pause" % id, main.modal != null and get_tree().paused)
		if main.modal != null:
			await walk("%s : pause" % id, main.modal)
			for page: String in ["Voir les commandes", "Succès"]:
				_button(main.modal, page).grab_focus()
				await pad(yes)
				await walk("%s : pause, « %s »" % [id, page], main.modal)
				_button(main.modal, "← Retour").grab_focus()
				await pad(yes)
				await wait(0.2)
			_button(main.modal, "Volume").grab_focus()
			var before: int = main._volume
			await pad(yes)
			await wait(0.2)
			var at := get_viewport().gui_get_focus_owner() as Button
			check("%s : régler une ligne garde la même ligne" % id, main._volume != before and at != null and at.text.begins_with("Volume"), at.text if at != null else "")
			for i in 5:
				main._next_volume(main.modal)
			await pad(_pad_button("ui_cancel") as JoyButton)
			await wait(0.2)
			check("%s : pause fermée" % id, main.modal == null and not get_tree().paused)
		await pad(JOY_BUTTON_DPAD_LEFT)
		check("%s : carte" % id, main.modal is BigMap)
		if main.modal != null:
			await walk("%s : carte" % id, main.modal)
			_button(main.modal, "Relais 107").grab_focus()
			await pad(yes)
			await wait(0.2)
			check("%s : un lieu choisi à la manette règle le GPS" % id, main.modal == null and not main._destination.is_empty())
		if id == "ps5":
			await _shops()
		await _workshop(id)
		await _keyboard(id)
		main.queue_free()
		get_tree().current_scene = null
		get_tree().paused = false
		await wait(0.3)
	Plateforme.choose("mac")
	Plateforme._swap()


## Aucun nom de touche de clavier ne doit rester à l'écran.
func _marks(id: String) -> void:
	var bad := []
	for action: String in Controls.KEYS:
		var word := Controls.label(action)
		if Manettes.key_of(action) != "" and word != " " and word.unicode_at(0) < 0xE000:
			bad.append(action)
	check("%s : un dessin de bouton pour chaque action" % id, bad.is_empty(), str(bad))
	var left := []
	for l: Control in get_tree().root.find_children("*", "Control", true, false):
		var text: String = str(l.get("text")) if l.get("text") != null else ""
		if text.contains("Échap") or text.to_lower().contains("clique") or text.contains("souris"):
			left.append(text.left(40))
	check("%s : ni « Échap » ni « clique » à l'écran" % id, left.is_empty(), str(left))


func _shops() -> void:
	State.money = 4000
	await visit("garage de Marcel", main._open_garage)
	await visit("casse de Gérard", main._open_junk_dealer)
	main._open_garage()
	await wait(0.2)
	for page: Callable in [main._garage_shop, main._garage_tools, main._rest_menu.bind("", main.modal.close)]:
		page.call(main.modal)
		await walk("garage, « %s »" % page.get_method(), main.modal)
	main._sell_menu(main.modal, 0.5, main._garage_home.bind(main.modal))
	await walk("garage, vendre", main.modal)
	main.modal.close()
	for event_id: String in Events.CAST:
		main.events.invite(event_id)
		await wait(0.2)
		if main.modal != null:
			await walk("invitation, « %s »" % event_id, main.modal)
			main.modal.close()
			await wait(0.1)
	await visit("jouer avec des amis", main._open_online)


func _workshop(id: String) -> void:
	main.avatar.global_position = main.car.global_position + main.car.global_basis.x * 1.6
	await wait(0.3)
	main._open_workshop("Moteur")
	await wait(0.6)
	var shop: Workshop = main.modal
	shop.in_garage = true
	for t: String in Workshop.TABS:
		(shop._tabs[t] as Button).disabled = false
	for i in Workshop.TABS.size():
		check("%s : atelier, onglet « %s »" % [id, shop.tab], shop.tab == Workshop.TABS[i])
		await walk("%s : atelier « %s »" % [id, shop.tab], shop)
		await pad(JOY_BUTTON_RIGHT_SHOULDER)
	shop._go("Électricité")
	await wait(0.2)
	_button(shop, "Batterie").grab_focus()
	await pad(_pad_button("ui_accept") as JoyButton)
	await wait(0.3)
	var chosen := get_viewport().gui_get_focus_owner() as Button
	check("%s : choisir une pièce mène à « Démonter »" % id, chosen != null and chosen.text.contains("Démonter"), chosen.text if chosen != null else "")
	var had: Variant = State.slots.get("battery")
	await pad(_pad_button("ui_accept") as JoyButton)
	await wait(0.8)
	var hold := InputEventJoypadButton.new()
	hold.button_index = _pad_button("interact") as JoyButton
	hold.pressed = true
	Input.parse_input_event(hold)
	await wait(4.5)
	var free := hold.duplicate() as InputEventJoypadButton
	free.pressed = false
	Input.parse_input_event(free)
	await wait(0.6)
	check("%s : une pièce se démonte en gardant le bouton appuyé" % id, had != null and State.slots.get("battery") == null)
	await pad(_pad_button("ui_cancel") as JoyButton)
	await wait(0.3)
	check("%s : atelier fermé à la manette" % id, main.modal == null)


## Nom et code des amis, tapés avec le clavier du jeu.
func _keyboard(id: String) -> void:
	main._open_online()
	await wait(0.4)
	var lines := (main.modal as Node).find_children("*", "LineEdit", true, false)
	var name_line := lines[0] as LineEdit
	name_line.text = ""
	name_line.grab_focus()
	await pad(_pad_button("ui_accept") as JoyButton)
	await wait(0.2)
	var keyboard: ClavierEcran = null
	for c in get_tree().root.get_children():
		if c is ClavierEcran:
			keyboard = c
	check("%s : clavier à l'écran" % id, keyboard != null)
	if keyboard == null:
		main.modal.close()
		return
	await walk("%s : clavier" % id, keyboard)
	for letter in ["m", "a", "x"]:
		for key: Button in keyboard._keys:
			if key.get_meta("lettre") == letter:
				key.grab_focus()
		await pad(_pad_button("ui_accept") as JoyButton)
	check("%s : nom tapé, première lettre en majuscule" % id, name_line.text == "Max", name_line.text)
	await pad(_pad_button("enter") as JoyButton)
	check("%s : effacer" % id, name_line.text == "Ma", name_line.text)
	await pad(JOY_BUTTON_START)
	await wait(0.2)
	check("%s : clavier fermé, la ligne reste choisie" % id, not is_instance_valid(keyboard) and get_viewport().gui_get_focus_owner() == name_line)
	var code_line := lines[1] as LineEdit
	code_line.grab_focus()
	await pad(_pad_button("ui_accept") as JoyButton)
	await wait(0.2)
	for c in get_tree().root.get_children():
		if c is ClavierEcran and c.line == code_line:
			keyboard = c
	check("%s : le code n'a que ses propres lettres" % id, is_instance_valid(keyboard) and keyboard._keys.size() == Rendezvous.LETTERS.length())
	for i in 8:
		await pad(_pad_button("ui_accept") as JoyButton)
	check("%s : code tapé, avec son tiret" % id, code_line.text.length() == 9 and code_line.text[4] == "-", code_line.text)
	await pad(_pad_button("ui_cancel") as JoyButton)
	await wait(0.2)
	main.modal.close()
	await wait(0.2)
