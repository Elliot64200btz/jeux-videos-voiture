class_name JobScreen
extends Modal
## Travail de près : la caméra tourne autour de l'ouvrage et un repère suit la souris, le doigt ou le stick droit.
## Maintenir (clic, doigt ou touche d'action) fait travailler l'outil. Tout se fait aussi sans souris.

const PANEL := 344.0                     # largeur de la feuille de gauche
const PACE := 640.0                      # vitesse du repère au stick, en points par seconde

var job: Job
var rig: CameraRig
var spot := Vector2(720, 400)            # repère à l'écran
var held := false                        # l'outil travaille
var tapped := false                      # vient d'appuyer
var moved := Vector2.ZERO                # déplacement du repère pendant cette image
var hub := Vector2.INF                   # centre autour duquel on tourne une clé
var turned := 0.0                        # tour donné autour de lui (radians, positif : vers la droite)
var key_turn := 3.0                      # vitesse du tour donné aux touches gauche et droite
var orbit_keys := false                  # gauche et droite tournent autour de l'ouvrage
var busy := 0.0                          # petite animation en cours : on attend

var _old_mode := ""
var _mouse_down := false
var _looking := false
var _armed := false                      # la touche qui a ouvert l'écran doit d'abord être relâchée
var _before := false
var _mouse_moved := Vector2.ZERO
var _stick_before := Vector2.ZERO
var _spot_before := Vector2(720, 400)
var _overlay := Control.new()
var _steps := VBoxContainer.new()
var _steps_shown: Array = []
var _say := UIKit.wrapped("", 16, UIKit.TEXT)
var _who := UIKit.wrapped("", 15, UIKit.MUTED)
var _hint := UIKit.wrapped("", 18, UIKit.TEXT)
var _hint_panel: PanelContainer
var _tools := HBoxContainer.new()
var _tool_buttons := {}
var _loop := AudioStreamPlayer.new()
var _loop_name := ""
var _loop_on := false


func _init(for_job: Job) -> void:
	super("", "", 100.0, 100.0)
	for child in get_children():
		remove_child(child)
		child.queue_free()
	job = for_job
	rig = job.game.camera
	mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_all)
	add_child(_overlay)
	var panel := UIKit.panel(Color(0.045, 0.055, 0.075, 0.90), 16)
	panel.position = Vector2(16, 16)
	panel.custom_minimum_size.x = PANEL - 16.0
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	panel.add_child(box)
	box.add_child(UIKit.label(JobBook.JOBS[job.id]["title"], 22, UIKit.ORANGE))
	_who.custom_minimum_size.x = PANEL - 52.0
	box.add_child(_who)
	box.add_child(HSeparator.new())
	_steps.add_theme_constant_override("separation", 4)
	box.add_child(_steps)
	box.add_child(HSeparator.new())
	box.add_child(_say)
	_hint_panel = UIKit.panel(Color(0.045, 0.055, 0.075, 0.90), 14)
	_hint_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_hint_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_panel.offset_left = PANEL + 24.0
	_hint_panel.offset_right = -16
	_hint_panel.offset_top = -16
	_hint_panel.offset_bottom = -16
	add_child(_hint_panel)
	var low := VBoxContainer.new()
	low.add_theme_constant_override("separation", 10)
	_hint_panel.add_child(low)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	low.add_child(_hint)
	_tools.alignment = BoxContainer.ALIGNMENT_CENTER
	_tools.add_theme_constant_override("separation", 10)
	low.add_child(_tools)
	var out := big_button("Arrêter  (%s)" % Controls.label("pause"), close, 168.0)
	out.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	out.offset_left = -184
	out.offset_right = -16
	out.offset_top = 16
	out.offset_bottom = 66
	add_child(out)
	_loop.bus = "Bruitages"
	add_child(_loop)


func _ready() -> void:
	_old_mode = rig.mode
	rig.mode = "atelier"
	rig.keep_clear = AABB()
	rig.shift = (PANEL + 8.0) / maxf(1.0, size.x)
	rig.lens = 48.0
	spot = Vector2(PANEL + (size.x - PANEL) * 0.5, size.y * 0.45)
	_spot_before = spot
	open()
	rig.snap()                            # pas de traversée des murs entre la vue à pied et l'ouvrage


## À remplir par chaque boulot : mise en place, puis travail à chaque image.
func open() -> void:
	pass


func work(_delta: float) -> void:
	pass


## Dessins par-dessus l'image (repères, jauges) : on = la feuille où dessiner.
func draw_on(_on: Control) -> void:
	pass


func close() -> void:
	if rig != null:
		rig.mode = _old_mode
		rig.snap()
		rig = null
	super.close()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action_pressed("camera") and _tool_buttons.size() > 1:
		next_tool(1)
	elif event.is_action_pressed("handbrake"):
		second()


## Deuxième action (tremper l'éponge, passer à la suite…).
func second() -> void:
	pass


func next_tool(_way: int) -> void:
	pass


# --- Textes et boutons ------------------------------------------------------------------------------------

static func big_button(text: String, action: Callable, width := 150.0) -> Button:
	var b := UIKit.button(text, action, true, 17)
	b.custom_minimum_size = Vector2(width, 50)
	b.focus_mode = Control.FOCUS_NONE     # la manette tient l'outil : elle ne se promène pas sur les boutons
	return b


func who(text: String) -> void:
	_who.text = text


## Une phrase du patron.
func say(text: String) -> void:
	_say.text = text


func hint(text: String) -> void:
	if _hint.text != text:
		_hint.text = text
	_hint_panel.visible = text != "" or _tools.get_child_count() > 0


func steps(rows: Array) -> void:
	if rows == _steps_shown:
		return
	_steps_shown = rows.duplicate(true)
	for c in _steps.get_children():
		_steps.remove_child(c)
		c.queue_free()
	for row in rows:
		_steps.add_child(JobPanel.line(row[0], row[1]))


## Rangée de gros boutons en bas : [nom, texte].
func set_tools(rows: Array, action: Callable) -> void:
	for c in _tools.get_children():
		_tools.remove_child(c)
		c.queue_free()
	_tool_buttons.clear()
	for row in rows:
		var b := big_button(row[1], action.bind(row[0]), 132.0)
		_tools.add_child(b)
		_tool_buttons[row[0]] = b


func mark_tool(id: String) -> void:
	for k in _tool_buttons:
		_tool_buttons[k].modulate = Color(1.0, 0.76, 0.40) if k == id else Color.WHITE


## Bruit continu d'un outil : à redemander à chaque image, il s'arrête sinon.
func hum(sound: String, volume := -8.0, pitch := 1.0) -> void:
	_loop_on = true
	if _loop_name != sound or not _loop.playing:
		_loop_name = sound
		_loop.stream = Son.stream(sound)
		_loop.play()
	_loop.volume_db = volume
	_loop.pitch_scale = pitch


# --- Caméra ----------------------------------------------------------------------------------------------------

## Vise un point de l'ouvrage. from : direction de la caméra dans le repère de frame.
func aim(frame: Node3D, at: Vector3, from: Vector3, distance: float) -> void:
	var d := (frame.global_basis * from).normalized()
	rig.focus = frame.global_transform * at
	rig.set_orbit(atan2(d.x, d.z), asin(d.y), distance)


func seen(point: Vector3) -> Vector2:
	return rig.cam.unproject_position(point) if not rig.cam.is_position_behind(point) else Vector2.INF


## Où le repère touche le plan passant par "at", de normale "normal".
func on_plane(at: Vector3, normal: Vector3) -> Variant:
	return Plane(normal.normalized(), at).intersects_ray(rig.cam.project_ray_origin(spot), rig.cam.project_ray_normal(spot))


# --- Commandes -----------------------------------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if _looking:
			rig.turn_orbit(-event.relative.x * 0.007, event.relative.y * 0.006)
		else:
			_go(event.position)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_go(event.position)
				_spot_before = spot               # un doigt qui se pose ailleurs ne tourne pas la clé
				_mouse_moved = Vector2.ZERO
			_mouse_down = event.pressed
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_looking = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			rig.zoom_orbit(0.92)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			rig.zoom_orbit(1.08)


func _go(to: Vector2) -> void:
	_mouse_moved += to - spot
	spot = to


static func stick(x: JoyAxis, y: JoyAxis) -> Vector2:
	var v := Vector2(Plateforme.axis(x), Plateforme.axis(y))
	return v if v.length() > 0.22 else Vector2.ZERO


func _process(delta: float) -> void:
	if rig == null:
		return
	var press := _mouse_down or Input.is_action_pressed("interact")
	if not press:
		_armed = true
	held = press and _armed
	tapped = held and not _before
	_before = held
	var right := stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	var left := stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	var keys := Vector2.ZERO
	if left == Vector2.ZERO:
		keys = Vector2(Input.get_axis("left", "right"), Input.get_axis("move_forward", "move_back"))
	turned = 0.0
	var on_hub := held and hub != Vector2.INF
	if on_hub:
		# un tour de clé : le stick, la souris ou le doigt tournent autour de la vis ; aux touches, gauche ou droite
		var s := right if right.length() > left.length() else left
		if s.length() > 0.55:
			if _stick_before.length() > 0.55:
				turned = _stick_before.angle_to(s)
			_stick_before = s
		else:
			_stick_before = Vector2.ZERO
			if absf(keys.x) > 0.2:
				turned = keys.x * key_turn * delta
			elif _mouse_down:
				var a := _spot_before - hub
				var b := spot - hub
				if a.length() > 9.0 and b.length() > 9.0:
					turned = a.angle_to(b)
	else:
		_stick_before = Vector2.ZERO
		var push := right
		if orbit_keys:
			var side := left.x if left != Vector2.ZERO else keys.x
			var rise := left.y if left != Vector2.ZERO else keys.y
			rig.turn_orbit(side * delta * 1.7, -rise * delta * 0.9)
		else:
			push += left + keys * 0.8
		if push != Vector2.ZERO:
			_go(spot + push * minf(push.length(), 1.0) * PACE * delta)
	spot = spot.clamp(Vector2(PANEL + 10.0, 20.0), size - Vector2(20.0, 20.0))
	moved = spot - _spot_before
	_spot_before = spot
	_mouse_moved = Vector2.ZERO
	busy = maxf(0.0, busy - delta)
	_loop_on = false
	work(delta)
	if not _loop_on and _loop.playing:
		_loop.stop()
	_overlay.queue_redraw()


func _draw_all() -> void:
	if rig != null:
		draw_on(_overlay)


# --- Dessins communs -----------------------------------------------------------------------------------------------

## Jauge ronde autour d'un point : value et zone de 0 à 1 sur les trois quarts d'un cercle.
static func dial(on: Control, at: Vector2, r: float, value: float, zone := Vector2.ZERO, color := UIKit.ORANGE) -> void:
	var a0 := PI * 0.75
	var span := PI * 1.5
	on.draw_arc(at, r, a0, a0 + span, 48, Color(0, 0, 0, 0.62), 15.0, true)
	on.draw_arc(at, r, a0, a0 + span, 48, Color(1, 1, 1, 0.16), 9.0, true)
	if zone != Vector2.ZERO:
		on.draw_arc(at, r, a0 + span * zone.x, a0 + span * zone.y, 20, Color(0.36, 0.85, 0.42, 0.95), 9.0, true)
	if value > 0.004:
		on.draw_arc(at, r, a0, a0 + span * clampf(value, 0.0, 1.0), 48, color, 5.0, true)
	var d := Vector2.from_angle(a0 + span * clampf(value, 0.0, 1.0))
	on.draw_line(at + d * (r - 13.0), at + d * (r + 11.0), Color.WHITE, 4.0, true)


static func words(on: Control, at: Vector2, text: String, px := 17, color := UIKit.TEXT) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	on.draw_string_outline(font, at - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 7, Color(0, 0, 0, 0.82))
	on.draw_string(font, at - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


## Barre droite avec sa bonne zone.
static func bar(on: Control, box: Rect2, value: float, zone := Vector2.ZERO, color := UIKit.ORANGE) -> void:
	on.draw_rect(box.grow(4.0), Color(0, 0, 0, 0.62))
	on.draw_rect(box, Color(1, 1, 1, 0.14))
	if zone != Vector2.ZERO:
		on.draw_rect(Rect2(box.position + Vector2(box.size.x * zone.x, 0), Vector2(box.size.x * (zone.y - zone.x), box.size.y)), Color(0.36, 0.85, 0.42, 0.75))
	on.draw_rect(Rect2(box.position + Vector2(0, box.size.y * 0.3), Vector2(box.size.x * clampf(value, 0.0, 1.0), box.size.y * 0.4)), color)
	var x := box.position.x + box.size.x * clampf(value, 0.0, 1.0)
	on.draw_line(Vector2(x, box.position.y - 5.0), Vector2(x, box.end.y + 5.0), Color.WHITE, 3.0)
