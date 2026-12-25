class_name Cinema
extends CanvasLayer
## Projette le film d'ouverture dans le jeu : prépare le plateau, lance la musique, laisse passer le film, puis rend la main.

signal over

const HELP := {"clavier": "Espace : passer", "manette": "A : passer", "tactile": "Touche l'écran pour passer"}

var _main: Node
var _film: Opening
var _music: AudioStreamPlayer
var _veil: ColorRect
var _text: Label
var _hint: Label
var _age := 0.0
var _done := false


func _init(main: Node) -> void:
	_main = main
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_veil = ColorRect.new()
	_veil.color = Color.BLACK
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_veil)
	_text = UIKit.label("Le film se prépare…", 20, UIKit.MUTED)
	_text.set_anchors_preset(Control.PRESET_CENTER)
	_text.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(_text)
	_hint = UIKit.label(HELP["clavier"], 16, Color(1, 1, 1, 0.75))
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 26)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_hint)
	_music = AudioStreamPlayer.new()
	_music.stream = load("res://assets/sons/film.ogg")
	_music.bus = "Interface"
	add_child(_music)
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	await get_tree().process_frame
	await get_tree().process_frame
	_film = Opening.new()
	_main.add_child(_film)
	_film.setup(_main.world)
	_film.finished.connect(stop)
	await _film.load_cast()
	if _done:
		return
	await _film.prepare(_main)
	if _done:
		return
	_text.visible = false
	_veil.visible = false
	_film.soundtrack = _music
	_film.play()
	_music.play()


func _process(delta: float) -> void:
	_age += delta
	_hint.modulate.a = 1.0 - smoothstep(6.0, 7.0, _age)
	if not Input.get_connected_joypads().is_empty():
		_hint.text = HELP["manette"]
	elif DisplayServer.is_touchscreen_available():
		_hint.text = HELP["tactile"]


func _input(event: InputEvent) -> void:
	if _done or _age < 0.4:
		return
	var skip: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_SPACE, KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]
	skip = skip or event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_A, JOY_BUTTON_START, JOY_BUTTON_B]
	skip = skip or event is InputEventMouseButton and event.pressed or event is InputEventScreenTouch and event.pressed
	if skip:
		get_viewport().set_input_as_handled()
		stop()


## Fin ou passage du film : on remet le monde comme il était.
func stop() -> void:
	if _done:
		return
	_done = true
	_music.stop()
	_veil.visible = true
	_veil.color = Color.BLACK
	if _film != null:
		_film.stop()
		_film.queue_free()
	if SkidMarks.here != null:
		SkidMarks.here.wipe()
	var w: Weather = _main.world.weather
	w._next_bolt = 8.0
	w.set_hour(16.2)
	w.choose("clair", true)
	Son.set_scene(0.0, _main.world.night, 0.0)
	over.emit()
	queue_free()
