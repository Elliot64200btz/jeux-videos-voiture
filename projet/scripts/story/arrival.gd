extends CanvasLayer
## Le film de l'arrivée : un taxi sur la nationale au petit matin, le village, la casse. Le joueur est à la place du passager,
## avec le visage et les vêtements qu'il vient de choisir. On peut passer à tout moment.

signal over

const Riding := preload("res://scripts/people/riding.gd")
const Said := preload("res://scripts/cine/cinema.gd")
const DROP := Vector3(47.92, 0.25, 267.65)         # où le taxi s'arrête
const CURB := Vector3(56.6, 0.0, 269.8)          # où j'attends, mon sac au pied

var ride: Ride

var _main: Node
var _story: Node
var _music: AudioStreamPlayer
var _veil: ColorRect
var _text: Label
var _hint: Label
var _age := 0.0
var _done := false


func _init(main: Node, story: Node) -> void:
	_main = main
	_story = story
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_veil = ColorRect.new()
	_veil.color = Color.BLACK
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_veil)
	_text = UIKit.label("Le taxi arrive…", 20, UIKit.MUTED)
	_text.set_anchors_preset(Control.PRESET_CENTER)
	_text.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_text)
	_hint = UIKit.label(Said.HELP["clavier"], 16, Color(1, 1, 1, 0.75))
	_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 26)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(_hint)
	_music = AudioStreamPlayer.new()
	_music.stream = load("res://assets/musique/nationale.ogg")
	_music.bus = "Interface"
	_music.volume_db = -15.0
	add_child(_music)
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	_stage(false)
	await get_tree().process_frame
	await get_tree().process_frame
	ride = Ride.new()
	_main.add_child(ride)
	ride.setup(_main.world)
	ride.finished.connect(stop)
	await ride.load_cast()
	if _done:
		return
	ride.prepare(State.character)
	await get_tree().process_frame
	if _done:
		return
	_text.visible = false
	_veil.visible = false
	ride.play()
	_music.play()


## Coupe ou rend le jeu : personne d'autre sur la route pendant le film.
func _stage(on: bool) -> void:
	for on_off: Callable in [_main.set_process, _main.set_physics_process, _main.set_process_unhandled_input, _main.camera.set_process]:
		on_off.call(on)
	_main.hud.visible = on
	_main.avatar.visible = on
	_main.avatar.enabled = on
	for crowd: Node3D in [_main.traffic, _main.police]:
		crowd.visible = on
		crowd.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _process(delta: float) -> void:
	_age += delta
	_hint.modulate.a = 1.0 - smoothstep(6.0, 7.0, _age)
	if not Input.get_connected_joypads().is_empty():
		_hint.text = Said.HELP["manette"]
	elif DisplayServer.is_touchscreen_available():
		_hint.text = Said.HELP["tactile"]


func _input(event: InputEvent) -> void:
	if _done or _age < 0.8:
		return
	var skip: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_SPACE, KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]
	skip = skip or event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_A, JOY_BUTTON_START, JOY_BUTTON_B]
	skip = skip or event is InputEventMouseButton and event.pressed or event is InputEventScreenTouch and event.pressed
	if skip:
		get_viewport().set_input_as_handled()
		stop()


func stop() -> void:
	if _done:
		return
	_done = true
	_music.stop()
	if ride != null:
		ride.stop()
		ride.queue_free()
	_stage(true)
	var w: Weather = _main.world.weather
	w._next_bolt = 8.0
	w.camera = _main.camera.cam
	w.set_hour(State.clock)
	w.choose("clair", true)
	w.running = true
	_main.camera.cam.current = true
	_main.camera.mode = "foot"
	Son.set_scene(0.0, _main.world.night, 0.0)
	_main._capture_mouse()
	over.emit()
	queue_free()


## Le film lui-même.
class Ride extends CineFilm:
	var person: Humanoid
	var seat: Driving
	var walker: Humanoid
	var _screen: CanvasLayer
	var _black: ColorRect
	var _line: Label
	var _who: Label
	var _sign: Node3D
	var _place: Label

	func _init() -> void:
		acts = {"route": {"hour": 8.05, "sky": "clair", "take": "taxi", "cast": "taxi"}}
		shots = [
			{"act": "route", "at": 2.4, "for": 5.0, "cam": "ciel", "pos": [Vector3(-13, 6.5, 19), Vector3(-10, 4.6, 14)], "look": Vector3(3, 0.6, 0), "fov": 44.0, "shake": 0.15, "name": "nationale"},
			{"act": "route", "at": 7.4, "for": 5.4, "cam": "visage", "fov": 40.0, "shake": 0.22, "name": "passager", "inside": true, "near": 0.03,
				"says": [[0.5, "Le chauffeur", "Alors c'est toi qui reprends la maison de ta grand-mère ?"]]},
			{"act": "route", "at": 12.8, "for": 5.2, "cam": "bord", "pos": [Vector3(0.02, 1.12, 0.62), Vector3(0.02, 1.12, 0.52)], "look": Vector3(0.0, 0.92, -4.0), "fov": 60.0, "shake": 0.25, "name": "pare-brise", "inside": true, "near": 0.03,
				"says": [[0.3, "Toi", "Oui. Mais il me faut une voiture. J'ai 800 euros."]]},
			{"act": "route", "at": 18.0, "for": 4.6, "cam": "chauffeur", "fov": 40.0, "shake": 0.22, "name": "chauffeur", "inside": true, "near": 0.03,
				"says": [[0.3, "Le chauffeur", "800 ? Ha ! Alors je te dépose chez Gérard."]]},
			{"act": "route", "at": 46.0, "for": 5.0, "cam": "ciel", "pos": [Vector3(-6, 3.6, -15), Vector3(-5, 7.5, -13)], "look": Vector3(9, 0.5, 32), "fov": 50.0, "shake": 0.15, "name": "avenue"},
			{"act": "route", "at": 52.4, "for": 5.4, "cam": "trepied", "pos": Vector3(42.0, 1.15, 263.0), "look": Vector3(0, 0.7, 0), "fov": [36.0, 50.0], "shake": 0.2, "lead": 0.05, "name": "arrivee"},
			{"act": "route", "at": 69.6, "for": 8.0, "cam": "rail", "sol": false, "pos": [Vector3(42.6, 1.75, 264.6), Vector3(44.6, 1.65, 265.4)], "look": [Vector3(54.0, 1.2, 268.8), Vector3(60.0, 2.6, 271.0)], "fov": [50.0, 44.0], "shake": 0.2, "name": "trottoir",
				"says": [[0.5, "Le chauffeur", "Bon courage ! Et vérifie les freins avant de partir."]]},
			{"act": "route", "at": 76.0, "for": 6.4, "cam": "rail", "sol": false, "pos": [Vector3(73.0, 2.2, 270.5), Vector3(82.0, 15.0, 268.5)], "look": [Vector3(110.0, 3.0, 266.0), Vector3(140.0, 1.0, 268.0)], "fov": [56.0, 62.0], "shake": 0.12, "name": "casse", "end": true},
		]

	func _outfit(p: Dictionary, _place_: int) -> Dictionary:
		return p

	func prepare(look: Dictionary) -> void:
		var car: GameCar = _roles["route"][0]
		person = Humanoid.new()
		car.add_child(person)
		person.build(look)
		seat = Riding.ride(person, car.model)
		Graphics.set_inside(person)
		_sign = _taxi_sign(car)
		walker = Humanoid.new()
		add_child(walker)
		walker.build(look)
		walker.stand_still()
		walker.position = Vector3(CURB.x, world.ground_at(CURB.x, CURB.z), CURB.z)
		walker.rotation.y = -PI / 2 + 0.12
		walker.visible = false
		_screen = CanvasLayer.new()
		_screen.layer = 30
		add_child(_screen)
		var root := Control.new()
		root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_screen.add_child(root)
		for edge: Array in [[Control.PRESET_TOP_WIDE, 0.0, 0.085], [Control.PRESET_BOTTOM_WIDE, 0.915, 1.0]]:       # bandes de cinéma
			var bar := ColorRect.new()
			bar.color = Color.BLACK
			bar.anchor_left = 0.0
			bar.anchor_right = 1.0
			bar.anchor_top = edge[1]
			bar.anchor_bottom = edge[2]
			root.add_child(bar)
		var talk := VBoxContainer.new()
		talk.anchor_left = 0.12
		talk.anchor_right = 0.88
		talk.anchor_top = 0.80
		talk.anchor_bottom = 0.90
		talk.alignment = BoxContainer.ALIGNMENT_END
		root.add_child(talk)
		_who = _caption(talk, 17, UIKit.ORANGE)
		_line = _caption(talk, 26, Color(0.98, 0.97, 0.94))
		_black = ColorRect.new()
		_black.color = Color.BLACK
		_black.set_anchors_preset(Control.PRESET_FULL_RECT)
		_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(_black)

	func _caption(box: Control, size: int, color: Color) -> Label:
		var l := UIKit.label("", size, color)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_constant_override("outline_size", 7)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
		box.add_child(l)
		return l

	## La lanterne « TAXI » sur le toit.
	func _taxi_sign(car: GameCar) -> Node3D:
		var root := Node3D.new()
		car.add_child(root)
		root.position = Vector3(0, float(car.info["height"]) - 0.035, float(car.info["cowl"][1]) + 1.05)
		var mb := MeshBuilder.new()
		mb.box(JobProps.paint(Color(0.05, 0.05, 0.05), 0.5), Vector3(0, 0.03, 0), Vector3(0.20, 0.06, 0.14))
		mb.box(JobProps.paint(Color(0.95, 0.93, 0.86), 0.35, 0.0, 0.35), Vector3(0, 0.125, 0), Vector3(0.40, 0.14, 0.13))
		mb.commit(root)
		for side: float in [0.0, PI]:
			JobProps.text(root, "TAXI", Vector3(0, 0.125, -0.068 if side == 0.0 else 0.068), side, 0.105, Color(0.08, 0.08, 0.09), 60.0, "large")
		return root

	func _changed(s: Dictionary) -> void:
		var car: GameCar = _roles["route"][0]
		var inside: bool = s.get("inside", false)
		car.model.closer().open_cabin(inside)
		_sign.visible = not inside
		person.visible = not s["name"] in ["trottoir", "casse"]
		walker.visible = s["name"] == "trottoir"
		match s["name"]:
			"trottoir":
				Son.play_at("porte_ferme", DROP + Vector3.UP, 0.0)

	func _extra(s: Dictionary, u: float, real: float) -> void:
		world.region.track(cam.global_position)
		var car: GameCar = _roles["route"][0]
		if s["cam"] in ["visage", "chauffeur"]:
			var who: Humanoid = person if s["cam"] == "visage" else driver_of(0)
			var way := 1.0 if s["cam"] == "visage" else -1.0          # filmé depuis le milieu du tableau de bord
			var head := car.global_transform.affine_inverse() * (who.global_transform * who.eye_position())
			cam.global_position = car.global_transform * (head + Vector3(-0.27 * way, 0.02, -0.60))
			cam.look_at(car.global_transform * (head + Vector3(-0.015 * way, -0.055, 0.0)), car.global_basis.y)
			var c := clock
			cam.global_basis = cam.global_basis * Basis.from_euler(Vector3(_noise.get_noise_2d(c * 1.7, 3.0), _noise.get_noise_2d(c * 1.6, 41.0), 0.0) * 0.035 * float(s.get("shake", 0.2)))
		for smoke: Node in car._tire_smoke:                       # un taxi ne fait pas crisser ses pneus
			smoke.set("visible", false)
		seat.glance = move_toward(seat.glance, 0.75 if s["name"] == "passager" and _shot_time < 3.6 and _shot_time > 0.9 else -0.35, real * 1.6)
		var words := ""
		var speaker := ""
		for line: Array in s.get("says", []):
			if _shot_time >= float(line[0]):
				speaker = line[1]
				words = line[2]
		_who.text = speaker.to_upper()
		_line.text = "« %s »" % words if words != "" else ""
		var black := 0.0
		if index == 0:
			black = 1.0 - smoothstep(0.0, 0.25, u)
		if s.get("end", false):
			black = smoothstep(0.90, 1.0, u)
		if s["name"] == "arrivee":
			black = smoothstep(0.93, 1.0, u)
		elif s["name"] == "trottoir":
			black = 1.0 - smoothstep(0.0, 0.05, u)
		_black.color.a = black
