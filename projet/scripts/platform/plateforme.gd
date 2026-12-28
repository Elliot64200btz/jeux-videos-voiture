extends Node
## Reconnaît la machine, choisit son profil (dossier « profils ») et rassemble tout ce qui change d'une machine à l'autre :
## clavier, manette ou doigt, dessins des boutons, bords de l'écran, veille, sauvegardes, succès.
## Essais : la variable RG_PLATEFORME=ps5 (iphone, ipad, switch, steam_deck…) fait passer cet ordinateur pour une autre machine.

signal input_changed(kind: String)       # Profil.SOURIS, MANETTE ou DOIGT
signal resized                           # la place libre à l'écran a changé
signal slept                             # la machine se met en veille : tout enregistrer maintenant
signal woke
signal pinched(factor: float)            # deux doigts s'écartent (moins de 1) ou se rapprochent

const FOLDER := "res://scripts/platform/profils/%s.gd"
const IDS := ["mac", "windows", "linux", "steam_deck", "iphone", "ipad", "android", "android_tablette", "ps4", "ps5", "xbox_one", "xbox_series",
	"switch", "switch2"]
const POINT := 0.70                      # sur un téléphone, un point d'interface vaut au moins 0,7 point Apple
const FINGER := 44.0                     # plus petite cible pour un doigt, en points Apple

var profile: Profil
var input := Profil.SOURIS
var pad := 0                             # la dernière manette utilisée
var service: Service
var trophies: Succes
var game: Node                           # la partie en cours (main.gd)
var touch: Tactile                       # ses commandes à l'écran, sur un appareil tactile
var asleep := false
var finger := 0.0                        # hauteur minimale d'un bouton, en points d'interface

var _brand := "xbox"
var _swapped := false
var _fingers := {}                       # doigts posés -> position
var _spread := 0.0
var _started := false
var _plain := true                       # ordinateur au clavier : rien à adapter
var _hide_cursor := false
var _lifted: CanvasLayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for path in ["res://assets/polices/boutons.ttf", "res://assets/polices/symboles.ttf"]:
		var font := ThemeDB.fallback_font
		font.fallbacks = font.fallbacks + [load(path) as Font]
	add_to_group("qualite")
	trophies = Succes.new()
	add_child(trophies)
	Input.joy_connection_changed.connect(_on_pad_plugged)
	get_window().size_changed.connect(_measure)
	get_tree().node_added.connect(_on_node_added)
	choose(recognise())
	_started = true


# --- Reconnaître la machine ---------------------------------------------------------------------------

## Nom du profil. Les préréglages d'export de console portent une balise « profil_ps5 », « profil_switch »… : elle passe devant tout,
## car le nom que le portage donne à la machine dépend de la société qui le fabrique.
static func recognise() -> String:
	var asked := OS.get_environment("RG_PLATEFORME").strip_edges().to_lower()
	if asked in IDS:
		return asked
	for id: String in IDS:
		if OS.has_feature("profil_" + id):
			return id
	if OS.has_feature("profil_xbox_series_s"):
		return "xbox_series"
	return from_system(OS.get_name(), OS.get_model_name(), is_steam_deck(), _screen_inches())


## Le même choix à partir de ce que dit le système. inches : diagonale de l'écran.
static func from_system(system: String, model: String, deck: bool, inches: float) -> String:
	if deck:
		return "steam_deck"
	match system:
		"macOS":
			return "mac"
		"Windows", "UWP":
			return "windows"
		"iOS":
			return "ipad" if model.begins_with("iPad") else "iphone"
		"Android":
			return "android_tablette" if inches >= 7.0 else "android"
		"Linux", "FreeBSD", "NetBSD", "OpenBSD", "BSD", "":
			return "linux"
	var low := (system + " " + model).to_lower().replace(" ", "").replace("_", "")
	for pair: Array in [["switch2", "switch2"], ["switch", "switch"], ["playstation5", "ps5"], ["ps5", "ps5"], ["playstation4", "ps4"], ["ps4", "ps4"],
			["xboxone", "xbox_one"], ["xbox", "xbox_series"]]:
		if low.contains(pair[0]):
			return pair[1]
	return "linux"


## Valve annonce sa console aux jeux par la variable SteamDeck, y compris quand c'est la version Windows qui tourne dessus.
static func is_steam_deck() -> bool:
	if OS.get_environment("SteamDeck") == "1":
		return true
	return OS.get_name() == "Linux" and OS.get_processor_name().contains("AMD Custom APU 0")


static func _screen_inches() -> float:
	if DisplayServer.get_name() == "headless":
		return 0.0
	return Vector2(DisplayServer.screen_get_size()).length() / maxf(1.0, DisplayServer.screen_get_dpi())


## Prend le profil d'une machine (au lancement, ou en cours de route pendant les essais).
func choose(id: String) -> void:
	profile = (load(FOLDER % id) as GDScript).new()
	if id == "xbox_series" and (OS.has_feature("profil_xbox_series_s") or OS.get_model_name().ends_with(" S")):
		profile.call("lighter")
	_brand = profile.pad if profile.pad != "" else _brand
	_hide_cursor = profile.play == Profil.MANETTE
	get_window().content_scale_factor = 1.0
	get_tree().quit_on_go_back = profile.family != "mobile"
	# essai d'un téléphone sur un ordinateur : la souris fait office de doigt
	Input.emulate_touch_from_mouse = profile.touch and not DisplayServer.has_feature(DisplayServer.FEATURE_TOUCHSCREEN)
	if service != null:
		service.queue_free()
	service = Service.pick(profile.store)
	add_child(service)
	_measure()
	_swap.call_deferred()
	var now := profile.play
	for device in Input.get_connected_joypads():
		if Manettes.is_known(device) and now == Profil.DOIGT:
			now = Profil.MANETTE
			_take_pad(device)
	_use(now, true)


func is_mobile() -> bool:
	return profile.family == "mobile"


func is_console() -> bool:
	return profile.family == "console"


# --- Clavier, manette ou doigt --------------------------------------------------------------------------

func _use(kind: String, force := false) -> void:
	if kind == input and not force:
		return
	var before := input
	input = kind
	_plain = kind == Profil.SOURIS and profile.family == "ordinateur"
	_rewrite(before)
	if kind == Profil.MANETTE and is_inside_tree():
		for page: ScrollContainer in get_tree().root.find_children("*", "ScrollContainer", true, false):
			page.follow_focus = true         # écrans déjà ouverts : la page suit le bouton choisi
	input_changed.emit(kind)


func _take_pad(device: int) -> void:
	pad = device
	if profile.pad == "":
		_brand = Manettes.brand(device)


func _on_pad_plugged(device: int, plugged: bool) -> void:
	if plugged:
		_take_pad(device)
		if profile.touch and Manettes.is_known(device):
			_use(Profil.MANETTE)
	elif device == pad and input == Profil.MANETTE:
		# manette éteinte ou batterie vide : le jeu ne doit pas continuer tout seul
		if profile.touch and Input.get_connected_joypads().is_empty():
			_use(Profil.DOIGT)
		if is_instance_valid(game) and game.playing and game.modal == null and not game._editing and not game.together():
			game._open_pause()


## Bascule selon ce que le joueur touche, sans jamais consommer l'événement.
func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		if event.device != pad or input != Profil.MANETTE:
			_take_pad(event.device)
		_use(Profil.MANETTE)
		if event.is_pressed():
			_give_focus(event)
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		_track(event)
		if profile.touch and input != Profil.DOIGT and Input.get_connected_joypads().is_empty():
			_use(Profil.DOIGT)
	elif profile.pad_only or profile.touch:
		return                               # ni souris ni clavier sur ces machines ; la souris imitée par le doigt ne compte pas
	elif event is InputEventKey or event is InputEventMouseButton:
		_use(Profil.SOURIS)
	elif event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length() > 3.0:
		_use(Profil.SOURIS)


## À la manette, un écran ouvert a toujours un bouton choisi : sans cela, la croix ne mènerait nulle part.
func _give_focus(event: InputEvent) -> void:
	if not (event.is_action("ui_down") or event.is_action("ui_up") or event.is_action("ui_left") or event.is_action("ui_right") or event.is_action("ui_accept")):
		return
	var chosen := get_viewport().gui_get_focus_owner()
	if chosen != null and chosen.is_visible_in_tree():
		return
	var first := Retouche.first_button(get_tree().root)
	if first != null:
		first.grab_focus()
		get_viewport().set_input_as_handled()


## Deux doigts posés : l'écart entre eux fait le zoom.
func _track(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_fingers[t.index] = t.position
		else:
			_fingers.erase(t.index)
		_spread = 0.0
	else:
		var d := event as InputEventScreenDrag
		_fingers[d.index] = d.position
	if _fingers.size() != 2:
		return
	var two: Array = _fingers.values()
	var now := (two[0] as Vector2).distance_to(two[1])
	if _spread > 1.0 and now > 1.0:
		pinched.emit(clampf(_spread / now, 0.8, 1.25))
	_spread = now


func pinching() -> bool:
	return _fingers.size() > 1


## Manche droit et gâchettes autour d'une voiture ou d'un personnage que l'on regarde (atelier, éditeur).
func orbit(rig: CameraRig, delta: float) -> void:
	var stick := Vector2(axis(JOY_AXIS_RIGHT_X), axis(JOY_AXIS_RIGHT_Y))
	if stick.length() > 0.2:
		rig.turn_orbit(-stick.x * delta * 2.4, stick.y * delta * 1.6)
	var zoom := axis(JOY_AXIS_TRIGGER_LEFT) - axis(JOY_AXIS_TRIGGER_RIGHT)
	if absf(zoom) > 0.15:
		rig.zoom_orbit(1.0 + zoom * delta * 1.1)


## Boutons de tranche : onglet précédent (-1) ou suivant (1) ; 0 pour tout autre événement.
static func tab_step(event: InputEvent) -> int:
	if event is InputEventJoypadButton and event.is_pressed():
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_LEFT_SHOULDER:
				return -1
			JOY_BUTTON_RIGHT_SHOULDER:
				return 1
	return 0


## Position d'un manche ou d'une gâchette de la manette en cours.
func axis(which: JoyAxis) -> float:
	return Input.get_joy_axis(pad, which)


## Sur une Switch, A (à droite) valide et B (en bas) annule : les deux boutons échangent leurs rôles partout.
func _swap() -> void:
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		if not InputMap.action_get_events(pair[0]).any(func(e: InputEvent) -> bool: return e is InputEventJoypadButton):
			return                               # Controls n'a pas encore posé ses touches
	if _swapped == profile.swap:
		return
	_swapped = profile.swap
	for action in InputMap.get_actions():
		for event in InputMap.action_get_events(action):
			if event is InputEventJoypadButton:
				var b := event as InputEventJoypadButton
				if b.button_index == JOY_BUTTON_A:
					b.button_index = JOY_BUTTON_B
				elif b.button_index == JOY_BUTTON_B:
					b.button_index = JOY_BUTTON_A


# --- Ce que le joueur lit -----------------------------------------------------------------------------------

## Actions sans bouton à elles : où les trouver. À la manette, tout passe par le menu pause ; au doigt, par un dessin de l'écran.
const PAD_ELSEWHERE := {"players": "start", "decline": "back"}
const ON_SCREEN := {"interact": "agir", "enter": "portiere", "camera": "vue", "horn": "klaxon", "lights": "phares", "radio": "radio", "map": "carte",
	"pause": "pause", "jump": "sauter", "run": "courir", "reset": "replacer", "chat": "message", "gearbox": "boite", "handbrake": "frein_main",
	"left": "volant", "throttle": "gaz", "brake": "frein", "players": "amis", "phone": "telephone", "blink_left": "cligno_gauche", "blink_right": "cligno_droit",
	"shift_up": "plus", "shift_down": "moins", "accept": "valider", "decline": "fermer", "move_forward": "courir"}


## Dessin du bouton d'une action. "" au clavier : Controls.label écrit alors le nom de la touche.
func label(action: String) -> String:
	if input == Profil.DOIGT:
		return " " if action in ["right", "move_back"] else Dessins.icon(ON_SCREEN.get(action, "agir"))
	if input != Profil.MANETTE:
		return ""
	if action in ["right", "move_back"]:
		return " "                           # le même manche que « gauche » : inutile de le dessiner deux fois
	var key: String = PAD_ELSEWHERE.get(action, Manettes.key_of(action))
	return Dessins.button(brand(), key) if key != "" else ""


func brand() -> String:
	return _brand


## Une phrase du jeu, avec les mots de cette machine.
func say(text: String) -> String:
	if _plain:
		return text
	return Mots.say(text, input, profile, brand())


## Écrit une phrase sur un élément ; elle sera reprise si le joueur passe du clavier à la manette.
func write(on: Control, text: String) -> void:
	on.set("text", say(text))
	if Mots.varies(text):
		on.set_meta("phrase", text)
		on.add_to_group("phrases")


func _rewrite(before: String) -> void:
	if not is_inside_tree():
		return
	for on in get_tree().get_nodes_in_group("phrases"):
		var text: String = on.get_meta("phrase")
		if on.get("text") == Mots.say(text, before, profile, brand()):
			on.set("text", say(text))


## Une invite du jeu, « [E] Parler à Marcel » : les crochets n'entourent que des touches de clavier, pas des dessins.
func bare(text: String) -> String:
	if input == Profil.SOURIS or not text.contains("["):
		return text
	var out := text
	for i in range(text.length() - 2, 0, -1):
		if text[i - 1] == "[" and text[i + 1] == "]" and text.unicode_at(i) >= 0xE000:
			out = out.left(i - 1) + text[i] + out.substr(i + 2)
	return out


## Les commandes de la manette ou de l'écran tactile, pour le menu pause ; vide au clavier.
func help() -> Array:
	var l := func(action: String) -> String: return label(action)
	if input == Profil.MANETTE:
		return [Mots.draw("{L} conduire et marcher      {R} regarder autour de soi", brand(), profile.swap),
			"%s accélérer      %s freiner, puis reculer      %s frein à main (pour drifter)" % [l.call("throttle"), l.call("brake"), l.call("handbrake")],
			"%s monter ou descendre      %s agir, visser      %s changer de vue" % [l.call("enter"), l.call("interact"), l.call("camera")],
			"%s carte et GPS      %s radio      %s phares      %s klaxon" % [l.call("map"), l.call("radio"), l.call("lights"), l.call("horn")],
			"%s boîte manuelle, puis %s et %s      %s remettre sur la route" % [l.call("gearbox"), l.call("shift_up"), l.call("shift_down"), l.call("reset")],
			"%s courir à pied      %s téléphone, à pied      %s écrire à tes amis, ou accepter une invitation" % [l.call("run"), l.call("phone"), l.call("chat")],
			"%s pause" % l.call("pause")]
	if input == Profil.DOIGT:
		return ["Au volant : la direction sous le pouce gauche, %s et %s sous le pouce droit." % [l.call("brake"), l.call("throttle")],
			"%s frein à main (pour drifter)      %s changer de vue      %s pause" % [l.call("handbrake"), l.call("camera"), l.call("pause")],
			"À pied : pose le pouce gauche n'importe où à gauche pour marcher, pousse à fond pour courir. Glisse à droite pour regarder.",
			"%s monter ou descendre      Ce que tu peux faire s'affiche en bas : touche-le." % l.call("enter"),
			"Touche la petite carte pour ouvrir la grande.      %s téléphone, phares, klaxon et le reste" % Dessins.icon("autres")]
	return []


# --- La partie en cours -------------------------------------------------------------------------------------------

## Appelée par main.gd quand la partie commence.
func follow(what: Node) -> void:
	game = what
	trophies.follow(what)
	touch = null
	if profile.touch:
		touch = Tactile.new(what)
		what.add_child(touch)


## Vrai si l'écran tactile montre déjà cette phrase sous forme de bouton.
func covers(text: String) -> bool:
	return is_instance_valid(touch) and touch.covers(text)


## Hauteur gardée libre sous les messages des amis.
func log_height() -> float:
	return touch.low if is_instance_valid(touch) and input == Profil.DOIGT else 216.0


## Lignes du menu pause propres à la machine : musiques, direction tactile, succès.
func fill_pause(m: Modal, back: Callable) -> void:
	if profile.music == "dossier":
		m.add_button("Ajouter mes musiques à la radio (ouvre le dossier)", Son.open_music_folder)
	elif profile.music == "fichiers":
		m.add_button("Ajouter mes musiques à la radio", _music_help.bind(m, back))
	if profile.touch and is_instance_valid(touch):
		m.add_button("Pour tourner : %s (clique pour changer)" % Tactile.WAY_NAMES[touch.way], func() -> void:
			touch.next_way()
			back.call())
	m.add_button("Succès : %d sur %d" % [trophies.done.size(), Succes.LIST.size()], trophies.page.bind(m, back))


func _music_help(m: Modal, back: Callable) -> void:
	DirAccess.make_dir_recursive_absolute(Son.MUSIC_FOLDER)
	m.clear()
	m.add_button("← Retour", back)
	m.add_text("Ouvre l'application Fichiers, puis « Sur mon %s », « Rouille et Gomme » et le dossier « musique ». Déposes-y tes chansons (MP3, OGG ou WAV) : la radio les joue au prochain lancement." % profile.title, UIKit.TEXT)


# --- Écrire ---------------------------------------------------------------------------------------------------------

## Une ligne à remplir vient d'être choisie à la manette : clavier de la machine, sinon celui du jeu.
func open_keyboard(line: LineEdit) -> void:
	if not is_instance_valid(line) or not line.editable or line.has_meta("clavier"):
		return
	var done := func(text: String) -> void:
		if is_instance_valid(line):
			line.text = text.left(line.max_length) if line.max_length > 0 else text
			line.text_changed.emit(line.text)
			line.text_submitted.emit(line.text)
	if service.ask_text(line.placeholder_text, line.text, line.max_length, done):
		return
	line.set_meta("clavier", true)
	var keyboard := ClavierEcran.new(line)
	keyboard.tree_exited.connect(func() -> void:
		if is_instance_valid(line):
			line.remove_meta("clavier"))
	line.get_tree().root.add_child(keyboard)


## Le clavier d'un téléphone couvre le bas de l'écran : la fenêtre remonte pour que la ligne que l'on écrit reste visible.
func _lift() -> void:
	var line := get_viewport().gui_get_focus_owner() as LineEdit
	var layer: CanvasLayer = null
	var up: Node = line
	while up != null and layer == null:
		layer = up as CanvasLayer
		up = up.get_parent()
	if _lifted != null and is_instance_valid(_lifted) and _lifted != layer:
		_lifted.offset.y = 0.0
	_lifted = layer
	if layer == null:
		return
	var view := get_window().get_visible_rect().size
	var tall := DisplayServer.virtual_keyboard_get_height() * view.y / maxf(1.0, get_window().size.y)
	var foot := line.get_global_rect().end.y + 16.0
	layer.offset.y = minf(0.0, view.y - tall - foot) if tall > 0.0 else 0.0


# --- Place à l'écran ------------------------------------------------------------------------------------------

## Taille de l'interface, d'après la finesse de l'écran : un bouton doit faire 44 points Apple, sur un petit téléphone comme sur une grande tablette.
func _measure() -> void:
	var window := get_window()
	var full := Vector2(window.size)
	var base := Vector2(ProjectSettings.get_setting("display/window/size/viewport_width"), ProjectSettings.get_setting("display/window/size/viewport_height"))
	var unit := minf(full.x / base.x, full.y / base.y)          # points de l'écran par point d'interface, avant agrandissement
	var zoom := profile.zoom
	finger = 0.0
	if profile.touch:
		var dense := profile.density
		if OS.get_name() == "iOS":
			dense = DisplayServer.screen_get_scale()
		elif OS.get_name() == "Android":
			dense = DisplayServer.screen_get_dpi() / 160.0
		zoom = clampf(POINT / (unit / maxf(dense, 0.5)), 1.0, 1.7)
		finger = ceilf(FINGER / (unit * zoom / dense))
	if not is_equal_approx(window.content_scale_factor, zoom):
		window.content_scale_factor = zoom
	resized.emit()
	for on: Control in get_tree().get_nodes_in_group("bords"):
		Retouche.inside(on)


## Ce qu'il faut laisser libre au bord de l'écran, en points d'interface : gauche, haut, droite, bas (encoche, barre du bas, télévision).
func borders() -> Vector4:
	var view := get_window().get_visible_rect().size
	var share := profile.margins
	if OS.get_name() in ["iOS", "Android"]:
		var full := Vector2(get_window().size).max(Vector2.ONE)
		var safe := Rect2(DisplayServer.get_display_safe_area())
		share = Vector4(maxf(0.0, safe.position.x / full.x), maxf(0.0, safe.position.y / full.y),
			maxf(0.0, 1.0 - safe.end.x / full.x), maxf(0.0, 1.0 - safe.end.y / full.y))
	return Vector4(share.x * view.x, share.y * view.y, share.z * view.x, share.w * view.y)


## Place vraiment utilisable, bords déduits.
func room() -> Vector2:
	var b := borders()
	return get_window().get_visible_rect().size - Vector2(b.x + b.z, b.y + b.w)


## Trop peu de hauteur pour les écrans prévus pour un ordinateur : téléphone, ou télévision avec de gros textes.
func tight() -> bool:
	return room().y < 700.0


func _on_node_added(node: Node) -> void:
	if not _plain and node is Control:
		Retouche.adapt(node as Control)


# --- Image --------------------------------------------------------------------------------------------------------

## Appelée par Graphics.apply (groupe « qualite ») : la machine a le dernier mot.
func set_quality(_level: int) -> void:
	for view: View3D in get_tree().root.find_children("*", "View3D", true, false):
		if view.sun != null:
			profile.tune(view, view.sun)
	if not profile.probes:
		for probe: ReflectionProbe in get_tree().root.find_children("*", "ReflectionProbe", true, false):
			probe.visible = false


func next_quality(level: int) -> int:
	return profile.qualities[(profile.qualities.find(level) + 1) % profile.qualities.size()]


## Part de l'image vraiment calculée à un niveau donné : celle du profil passe devant celle du niveau.
func scale_of(level: int) -> float:
	return profile.scale if profile.scale > 0.0 else Graphics.scale_of(level)


func allowed_fps(wanted: int) -> int:
	return wanted if wanted in profile.fps_choices else profile.fps


func next_fps(now: int) -> int:
	return profile.fps_choices[(profile.fps_choices.find(now) + 1) % profile.fps_choices.size()]


# --- Veille et reprise ----------------------------------------------------------------------------------------------

func _notification(what: int) -> void:
	if not _started:
		return
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			_sleep()
		NOTIFICATION_APPLICATION_RESUMED:
			_wake()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			if profile.saves_on_sleep:       # la machine peut fermer le jeu sans autre avertissement
				_keep()
		NOTIFICATION_OS_MEMORY_WARNING:
			get_tree().call_group("memoire", "free_memory")
		NOTIFICATION_WM_GO_BACK_REQUEST:     # bouton « Retour » d'Android
			tap("pause")


func _sleep() -> void:
	if asleep:
		return
	asleep = true
	slept.emit()
	_keep()
	service.sleep()
	AudioServer.set_bus_mute(0, true)


## Enregistre la partie tout de suite.
func _keep() -> void:
	trophies.save_file()
	if is_instance_valid(game) and game.playing:
		game._save()


func _wake() -> void:
	if not asleep:
		return
	asleep = false
	AudioServer.set_bus_mute(0, false)
	service.wake()
	_measure()
	woke.emit()


## Appuie sur une action du jeu puis la relâche, comme le ferait une touche.
func tap(action: String) -> void:
	press(action, true)
	press(action, false)


func press(action: String, on: bool, strength := 1.0) -> void:
	if not InputMap.has_action(action):
		return
	var event := InputEventAction.new()
	event.action = action
	event.pressed = on
	event.strength = strength if on else 0.0
	Input.parse_input_event(event)


func _process(_delta: float) -> void:
	if _hide_cursor and input == Profil.MANETTE and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	if profile.touch:
		_lift()
