class_name Chat
extends CanvasLayer
## Messages entre amis : une ligne à écrire, six phrases toutes prêtes, et les derniers messages en bas à gauche.

const PHRASES := ["Salut !", "On fait une course ?", "Rejoins-moi !", "Attends-moi !", "Désolé !", "Bien joué !"]
const LONGEST := 120
const STAY := 10.0                       # secondes à l'écran
const LINES := 6

var online: Online
var game: Node
var writing := false

var _stack: VBoxContainer
var _log: VBoxContainer
var _box: PanelContainer
var _line: LineEdit
var _first: Button


func _init(what: Online) -> void:
	online = what
	game = what.game
	name = "Messages"
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	Retouche.inside(root)
	var stack := VBoxContainer.new()
	_stack = stack
	root.add_child(stack)
	stack.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stack.grow_vertical = Control.GROW_DIRECTION_BEGIN
	stack.offset_left = 18.0
	stack.offset_right = 458.0
	stack.offset_top = -216.0
	stack.offset_bottom = -216.0                   # juste au-dessus de la mini-carte
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log = VBoxContainer.new()
	_log.add_theme_constant_override("separation", 3)
	_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(_log)
	_box = UIKit.panel(Color(0.05, 0.07, 0.11, 0.95), 10)
	stack.add_child(_box)
	var inside := VBoxContainer.new()
	_box.add_child(inside)
	var grid := GridContainer.new()
	grid.columns = 3
	inside.add_child(grid)
	for text: String in PHRASES:
		var b := UIKit.button(text, send.bind(text), true, 14)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
	_first = grid.get_child(0)
	_line = LineEdit.new()
	_line.placeholder_text = Plateforme.say("Écris à tes amis, puis Entrée")
	_line.max_length = LONGEST
	_line.context_menu_enabled = false
	_line.add_theme_font_size_override("font_size", 17)
	_line.text_submitted.connect(send)
	inside.add_child(_line)
	_box.visible = false
	online.said.connect(add)


func _unhandled_input(event: InputEvent) -> void:
	if writing:
		if event is InputEventKey or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()        # rien de ce qui est tapé ici ne conduit la voiture
		elif event is InputEventMouseButton and event.pressed:
			close()                                      # un clic dans le décor : on reprend le jeu
		return
	if not event.is_action_pressed("chat") or not online.active() or online.players.is_empty() or game.modal != null or game._editing:
		return
	var pad := event is InputEventJoypadButton
	if pad and not online.contest.offers.is_empty():
		return                                           # le même bouton accepte d'abord une invitation
	get_viewport().set_input_as_handled()
	open(pad)


func _input(event: InputEvent) -> void:
	if writing and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close()


func open(by_pad := false) -> void:
	writing = true
	_box.visible = true
	_line.clear()
	game.hands_off()
	(_first if by_pad or Plateforme.input != Profil.SOURIS else _line).grab_focus.call_deferred()


func close() -> void:
	if not writing:
		return
	writing = false
	_box.visible = false
	if game.modal == null:
		game.hands_on()


func send(text: String) -> void:
	online.say(text)
	close()


func add(title: String, color: Color, text: String) -> void:
	var l := RichTextLabel.new()
	l.fit_content = true
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_stylebox_override("normal", UIKit.style(Color(0.03, 0.04, 0.06, 0.72), 8, 6))
	l.add_theme_font_size_override("normal_font_size", 16)
	l.push_color(color)
	l.add_text(title)
	l.pop()
	l.push_color(UIKit.TEXT)
	l.add_text("  " + text)
	l.pop()
	l.set_meta("reste", STAY)
	_log.add_child(l)
	if _log.get_child_count() > LINES:
		var old := _log.get_child(0)
		_log.remove_child(old)
		old.queue_free()


func _process(delta: float) -> void:
	visible = online.active()
	# à gauche d'une fenêtre ouverte, ou à droite du panneau de l'atelier
	var shop: bool = game.modal is Workshop
	_stack.offset_left = 412.0 if shop else 18.0
	_stack.offset_right = _stack.offset_left + (440.0 if shop or game.modal == null else 254.0)
	_stack.offset_bottom = -24.0 if shop else -Plateforme.log_height()
	if writing and not visible:
		close()
	for l: Control in _log.get_children():
		var left: float = l.get_meta("reste") - delta
		l.set_meta("reste", left)
		l.visible = writing or left > 0.0                # en écrivant, on relit les derniers échanges
		l.modulate.a = 1.0 if writing else clampf(left, 0.0, 1.0)
