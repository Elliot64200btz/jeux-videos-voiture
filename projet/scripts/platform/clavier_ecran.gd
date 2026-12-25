class_name ClavierEcran
extends CanvasLayer
## Clavier affiché par le jeu quand on joue à la manette : nom du joueur, code des amis, messages, texte des autocollants.
## La croix choisit une lettre, le bouton du bas la tape ; les boutons de tranche effacent et mettent une espace.

const ROWS := ["1234567890", "azertyuiop", "qsdfghjklm", "wxcvbn'-?!", "éèàçùêîôâï"]
const CODE_ROWS := ["ABCDEFGH", "JKLMNPQR", "STUVWXYZ"]          # les seules lettres d'un code : ni I ni O

var line: LineEdit

var _shown: Label
var _keys: Array[Button] = []
var _upper := false
var _code := false
var _done := false


func _init(target: LineEdit) -> void:
	line = target
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_code = target.placeholder_text.contains("code")


func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var root := CenterContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	Retouche.inside(root)
	var panel := UIKit.panel(Color(0.055, 0.065, 0.085, 0.98), 20)
	root.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	box.add_child(UIKit.label(line.placeholder_text if line.placeholder_text != "" else "Écris ici", 16, UIKit.MUTED))
	_shown = UIKit.label("", 30, UIKit.ORANGE)
	_shown.custom_minimum_size.x = 640
	_shown.clip_text = true
	box.add_child(_shown)
	_upper = line.text == ""
	for row: String in (CODE_ROWS if _code else ROWS):
		var keys := HBoxContainer.new()
		keys.alignment = BoxContainer.ALIGNMENT_CENTER
		keys.add_theme_constant_override("separation", 6)
		box.add_child(keys)
		for letter in row:
			var b := UIKit.button(letter, Callable(), true, 24)
			b.custom_minimum_size = Vector2(60, 50)
			b.set_meta("lettre", letter)
			b.pressed.connect(_type.bind(b))
			keys.add_child(b)
			_keys.append(b)
	var tools := HBoxContainer.new()
	tools.alignment = BoxContainer.ALIGNMENT_CENTER
	tools.add_theme_constant_override("separation", 8)
	box.add_child(tools)
	if not _code:
		tools.add_child(UIKit.button("%s  Majuscule" % Dessins.icon("majuscule"), _shift, true, 18))
		tools.add_child(UIKit.button("%s  Espace" % Plateforme.label("camera"), _space, true, 18))
	tools.add_child(UIKit.button("%s  Effacer" % Plateforme.label("enter"), _rub, true, 18))
	tools.add_child(UIKit.button("%s  C'est bon" % Plateforme.label("pause"), finish, true, 18))
	_write()
	_keys[_keys.size() / 2 if _code else 10].grab_focus.call_deferred()


func _type(key: Button) -> void:
	if line.max_length > 0 and line.text.length() >= line.max_length:
		return
	line.text += key.text
	line.text_changed.emit(line.text)
	if _upper and not _code:
		_upper = false
	_write()


func _space() -> void:
	if line.max_length == 0 or line.text.length() < line.max_length:
		line.text += " "
		line.text_changed.emit(line.text)
		_write()


func _rub() -> void:
	line.text = line.text.left(-1)
	line.text_changed.emit(line.text)
	_write()


func _shift() -> void:
	_upper = not _upper
	_write()


func _write() -> void:
	if _code and line.text.length() == 4:                 # le tiret du milieu se met tout seul
		line.text += "-"
		line.text_changed.emit(line.text)
	_shown.text = line.text + "|"
	for b in _keys:
		var letter: String = b.get_meta("lettre")
		b.text = letter.to_upper() if _upper else letter


func finish() -> void:
	_leave(true)


func _leave(send: bool) -> void:
	if _done:
		return
	_done = true
	queue_free()
	if not is_instance_valid(line):
		return
	line.grab_focus()
	if send:
		line.text_submitted.emit(line.text)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("camera"):
		_space()
	elif event.is_action_pressed("enter"):
		_rub()
	elif event.is_action_pressed("pause"):
		_leave(true)
	elif event.is_action_pressed("ui_cancel"):
		_leave(false)
	else:
		return
	get_viewport().set_input_as_handled()
