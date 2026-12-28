class_name Tactile
extends CanvasLayer
## Commandes à l'écran, pour iPhone, iPad et Android. Plateforme les crée quand la machine a un écran tactile ;
## elles s'effacent dès qu'une manette est branchée, et pendant qu'une fenêtre est ouverte.

const FILE := "user://tactile.cfg"
const WAYS := ["glissiere", "volant", "incliner"]
const WAY_NAMES := {"glissiere": "glissière sous le pouce", "volant": "volant à tourner", "incliner": "incliner l'appareil"}
const TILT := deg_to_rad(24.0)           # inclinaison pour braquer à fond
## Les commandes moins fréquentes, sous le bouton « … ». Celles que le jeu n'a pas ne s'affichent pas.
const MORE := ["phone", "lights", "horn", "radio", "blink_left", "blink_right", "gearbox", "reset", "chat"]

var game: Node
var way := "glissiere"
var smart := 58.0                        # côté d'un bouton rond
var low := 216.0                         # hauteur prise par les commandes de gauche

var _root: Control
var _look: Regard
var _steer: Direction
var _stick: Manche
var _gas: Pedale
var _brake: Pedale
var _hand: Touche
var _door: Touche
var _act: Touche
var _jump: Touche
var _run: Touche
var _view: Touche
var _pause: Touche
var _others: Touche
var _up: Touche
var _down: Touche
var _map: Control
var _more: Array[Touche] = []
var _asks: HBoxContainer                 # ce que l'on peut faire ici : des phrases à toucher
var _asked := "?"
var _flat := 0.0                         # tenue de l'appareil au repos


func _init(what: Node) -> void:
	game = what
	layer = 2
	process_mode = Node.PROCESS_MODE_ALWAYS          # pour s'effacer aussi pendant la pause
	var cfg := ConfigFile.new()
	if cfg.load(FILE) == OK and cfg.get_value("tactile", "direction", "") in WAYS:
		way = cfg.get_value("tactile", "direction")


func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_look = Regard.new()
	_look.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_look.rig = game.camera
	_root.add_child(_look)
	_stick = Manche.new()
	_steer = Direction.new()
	_gas = Pedale.new("throttle")
	_brake = Pedale.new("brake")
	_hand = Touche.new("handbrake")
	_door = Touche.new("enter", "", false)
	_act = Touche.new("interact")
	_jump = Touche.new("jump")
	_run = Touche.new("", "courir")
	_run.sticky = true
	_view = Touche.new("camera", "", false)
	_pause = Touche.new("pause", "", false)
	_others = Touche.new("", "autres")
	_others.sticky = true
	_up = Touche.new("shift_up")
	_down = Touche.new("shift_down")
	_map = Control.new()                         # la petite carte s'ouvre en grand quand on la touche
	_map.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventScreenTouch and not event.is_pressed():
			Plateforme.tap("map"))
	for one: Control in [_stick, _steer, _gas, _brake, _hand, _door, _act, _jump, _run, _view, _pause, _others, _up, _down, _map]:
		_root.add_child(one)
	for action: String in MORE:
		if InputMap.has_action(action):
			var t := Touche.new(action, "", action in ["horn"])
			t.set_meta("action", action)
			_more.append(t)
			_root.add_child(t)
	_asks = HBoxContainer.new()
	_asks.alignment = BoxContainer.ALIGNMENT_CENTER
	_asks.add_theme_constant_override("separation", 12)
	_asks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_asks)
	Plateforme.resized.connect(arrange)
	Plateforme.input_changed.connect(func(_kind: String) -> void: arrange())
	arrange()


func _put(what: Control, x: float, y: float, w: float, h := 0.0) -> void:
	what.position = Vector2(x, y)
	what.size = Vector2(w, h if h > 0.0 else w)
	what.queue_redraw()


## Place les commandes sous les pouces, à l'intérieur des bords, et range l'affichage du jeu autour.
func arrange() -> void:
	var full := get_viewport().get_visible_rect().size
	var b := Plateforme.borders()
	var s := maxf(Plateforme.finger, 58.0)
	smart = s
	var x0 := b.x + 10.0
	var x1 := full.x - b.z - 10.0
	var y0 := b.y + 10.0
	var y1 := full.y - maxf(b.w, 10.0) - (0.0 if Plateforme.tight() else full.y * 0.05)
	_put(_pause, x1 - s, y0, s)
	_put(_view, x1 - s * 2.0 - 8.0, y0, s)
	_put(_others, x1 - s * 3.0 - 16.0, y0, s)
	for i in _more.size():
		_put(_more[i], x1 - s * (i % 4 + 1) - 8.0 * (i % 4), y0 + (s + 8.0) * (1 + i / 4), s)
	# au volant
	var pedal := s * 1.55
	_put(_gas, x1 - pedal, y1 - s * 2.4, pedal, s * 2.4)
	_put(_brake, x1 - pedal * 2.0 - 14.0, y1 - s * 1.9, pedal, s * 1.9)
	_put(_hand, _brake.position.x + (pedal - s * 1.15) * 0.5, _brake.position.y - s * 1.15 - 12.0, s * 1.15)
	_steer.wheel = way == "volant"
	_steer.reach = s * 1.55
	if _steer.wheel:
		_put(_steer, x0, y1 - s * 3.5, s * 3.5)
	else:
		_put(_steer, x0, y1 - s * 1.75, s * 5.2, s * 1.75)
	_put(_up, _steer.position.x + s * 1.2, _steer.position.y - s - 12.0, s)
	_put(_down, _steer.position.x, _steer.position.y - s - 12.0, s)
	# à pied
	_put(_stick, 0.0, y0 + s * 2.0, full.x * 0.45, full.y - y0 - s * 2.0)
	_stick.reach = s * 1.15
	_stick.home = Vector2(x0 + s * 1.5, y1 - s * 1.4) - _stick.position
	_put(_act, x1 - s * 1.5, y1 - s * 1.5, s * 1.5)
	_put(_jump, x1 - s * 2.85 - 12.0, y1 - s * 1.2, s * 1.2)
	_put(_run, x1 - s * 2.6 - 12.0, y1 - s * 2.4 - 12.0, s)
	_asked = "?"
	low = full.y - b.w - _steer.position.y + 14.0
	Disposition.arrange(game.hud, Plateforme.input == Profil.DOIGT, x0, y0, _others.position.x - 10.0, _brake.position.y)
	var mini: Control = game.hud.minimap
	_put(_map, x0, y0, mini.size.x * mini.scale.x, mini.size.y * mini.scale.y)


## Prochaine façon de tourner le volant (menu pause).
func next_way() -> void:
	way = WAYS[(WAYS.find(way) + 1) % WAYS.size()]
	_flat = 0.0
	var cfg := ConfigFile.new()
	cfg.set_value("tactile", "direction", way)
	cfg.save(FILE)
	arrange()


func _process(delta: float) -> void:
	var on: bool = Plateforme.input == Profil.DOIGT and game.playing and game.modal == null and not game._editing and not get_tree().paused \
		and not game.chat.writing and game.hud.visible
	if on != visible:
		visible = on
		if not on:
			_let_go()
			_others.lit = false
	if not on:
		return
	var driving: bool = game.driving and not game.events.watching
	var car: GameCar = game.car
	var slow := car.speed < 3.0
	_stick.visible = not game.driving
	_run.visible = not game.driving
	_jump.visible = not game.driving and InputMap.has_action("jump")
	_act.visible = not game.driving and game._interaction.is_valid()
	_steer.visible = driving and way != "incliner"
	_gas.visible = driving
	_brake.visible = driving
	_hand.visible = driving
	_up.visible = driving and car.manual_gearbox
	_down.visible = _up.visible
	_door.visible = (driving and slow and not game.events.active()) or (not game.driving and _near_car())
	var tall := _gas.position.y if game.driving else _act.position.y
	_put_door(_gas.position.x + (_gas.size.x - smart * 1.15) * 0.5 if game.driving else _act.position.x + smart * 0.175, tall - smart * 1.15 - 12.0)
	for t in _more:
		var action: String = t.get_meta("action")
		t.visible = _others.lit and (game.together() if action == "chat" else (driving or (action == "phone" and not game.driving)))
	if driving:
		_turn(delta)
	elif not game.driving:
		_walk()
	_ask()


func _near_car() -> bool:
	return game.avatar.global_position.distance_to(game.car.global_position) < float(game.car.info["half_length"]) + 1.6


func _put_door(x: float, y: float) -> void:
	if not is_equal_approx(_door.position.x, x) or not is_equal_approx(_door.position.y, y):
		_put(_door, x, y, smart * 1.15)


func _turn(delta: float) -> void:
	var steer := _steer.steer
	if way == "incliner":
		steer = tilt(Input.get_gravity())
	else:
		_steer.rest(delta)
	steer = signf(steer) * pow(absf(steer), 1.25)            # plus fin autour du milieu
	_push("left", -steer)
	_push("right", steer)


## Angle de l'appareil tenu comme un volant, de -1 à 1. Couché sur une table, il ne tourne pas.
static func tilt(gravity: Vector3) -> float:
	var flat := Vector2(gravity.x, gravity.y)
	if flat.length() < 2.5:
		return 0.0
	return clampf(atan2(flat.x, -flat.y) / TILT, -1.0, 1.0)


func _walk() -> void:
	_push("left", -_stick.way.x)
	_push("right", _stick.way.x)
	_push("move_forward", -_stick.way.y)
	_push("move_back", _stick.way.y)
	if (_stick.running or _run.lit) and _stick.held():
		Input.action_press("run")
	elif Input.is_action_pressed("run"):
		Input.action_release("run")


func _push(action: String, force: float) -> void:
	if force > 0.02:
		Input.action_press(action, minf(force, 1.0))
	elif Input.is_action_pressed(action):
		Input.action_release(action)


## Tout lâcher : une fenêtre s'ouvre, une manette arrive ou le jeu se met en veille.
func _let_go() -> void:
	for t: Touche in [_stick, _steer, _gas, _brake, _hand, _act, _jump, _up, _down]:
		t.release()
	_steer.steer = 0.0
	_run.lit = false
	for action in ["left", "right", "move_forward", "move_back", "run"]:
		if Input.is_action_pressed(action):
			Input.action_release(action)


## Ce qu'on peut faire ici, en toutes lettres : chaque phrase est un bouton.
func _ask() -> void:
	var text: String = game.hud.prompt
	if text == _asked:
		return
	_asked = text
	for c in _asks.get_children():
		_asks.remove_child(c)
		c.queue_free()
	for part in text.split("      ", false):
		var action: Variant = null
		for name_: String in Plateforme.ON_SCREEN:
			if part.begins_with(Dessins.icon(Plateforme.ON_SCREEN[name_])):
				action = name_
				break
		if action == null:
			continue
		if action == "enter" and _asks.get_child_count() > 0:
			continue                             # la portière a déjà son bouton
		var b := UIKit.button("  %s  " % part.strip_edges(), Plateforme.tap.bind(action), true, 18)
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = maxf(Plateforme.finger, 50.0)
		_asks.add_child(b)
	_asks.visible = _asks.get_child_count() > 0
	_asks.reset_size()
	var full := get_viewport().get_visible_rect().size
	var want := _asks.get_combined_minimum_size()
	# entre les commandes de gauche et celles de droite
	var left := _steer.position.x + _steer.size.x + 12.0 if game.driving else _stick.home.x + _stick.reach * 1.2
	var right := (_brake.position.x if game.driving else _run.position.x) - 12.0
	var x := clampf(full.x * 0.5 - want.x * 0.5, left, maxf(left, right - want.x))
	var fits := want.x <= right - left
	_asks.position = Vector2(x if fits else full.x * 0.5 - want.x * 0.5, _gas.position.y + _gas.size.y - want.y - (0.0 if fits else _steer.size.y + 12.0))
	_asks.size = want


## L'affichage du jeu montre lui-même les phrases qui ne sont pas des actions.
func covers(text: String) -> bool:
	return visible and Plateforme.ON_SCREEN.values().any(func(name_: String) -> bool: return text.begins_with(Dessins.icon(name_)))
