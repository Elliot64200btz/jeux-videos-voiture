extends Modal
## L'établi des moteurs, chez Marcel : quatre pages autour du moteur posé sur le banc.
## On y monte les pièces une à une, on règle, on essaie au banc de puissance, on choisit un autre moteur.

const Page := preload("res://scripts/ui/motor_page.gd")
const Stand := preload("res://scripts/motor/motor_stand.gd")
const Yard := preload("res://scripts/motor/motor_yard.gd")
const Build := preload("res://scripts/motor/motor_build.gd")
const PAGES := ["Monter", "Régler", "Essayer", "Moteurs"]
const FILES := {"Monter": "motor_mount", "Régler": "motor_tune", "Essayer": "motor_test", "Moteurs": "motor_market"}
const VIEWS := [["", "Entier"], ["eclate", "Éclaté"], ["coupe", "En coupe"], ["face", "De face"]]
const LENS := 36.0

signal kept                              # quelque chose a changé : à enregistrer
signal record                            # meilleur passage au banc battu

var stand: Stand
var rig: CameraRig
var car: GameCar                         # la voiture du joueur, si elle est garée tout près
var page: Page
var tab := ""
var selected := ""                       # pièce choisie

var _pages := {}
var _tabs := {}
var _views := {}
var _panel: PanelContainer
var _left: VBoxContainer
var _right_panel: PanelContainer
var _right_scroll: ScrollContainer
var _right: VBoxContainer
var _foot_panel: PanelContainer
var _foot: VBoxContainer
var _view_bar: HBoxContainer
var _name: Label
var _money: Label
var _say_label: Label
var _say_left := 0.0
var _overlay: Control
var _drag := false
var _taken := false                      # la page garde ce geste
var _travel := 0.0
var _press := false
var _old_mode := ""
var _old_lens := 48.0
var _hover := ""
var _kept_rows := [[], []]


func _init(engine_stand: Stand, camera_rig: CameraRig, first := "Monter") -> void:
	super("", "", 100.0, 100.0)
	for child in get_children():
		remove_child(child)
		child.queue_free()
	stand = engine_stand
	rig = camera_rig
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_panels()
	for n: String in PAGES:
		var p: Page = (load("res://scripts/ui/%s.gd" % FILES[n]) as GDScript).new()
		p.bench = self
		p.stand = stand
		p.name = FILES[n]
		add_child(p)
		_pages[n] = p
	tab = first


func _ready() -> void:
	if rig != null:
		_old_mode = rig.mode
		_old_lens = rig.lens
		rig.mode = "atelier"
		rig.lens = LENS
		rig.clear_of = stand
		rig.keep_clear = AABB(Vector3(-0.85, 0.0, -1.55), Vector3(1.7, 1.7, 2.7))
		rig.start_orbit(middle())
	stand.wake(true)
	stand.by_hand = true
	go(tab)
	_edges()
	Plateforme.resized.connect(_edges)
	Plateforme.pinched.connect(_pinch)


func _build_panels() -> void:
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(func() -> void:
		if page != null:
			page.draw(_overlay))
	add_child(_overlay)

	_panel = UIKit.panel(Color(0.045, 0.055, 0.075, 0.93), 14)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_name = UIKit.label("", 21, UIKit.ORANGE)
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.clip_text = true
	head.add_child(_name)
	_money = UIKit.label("", 19)
	head.add_child(_money)
	var grid := HBoxContainer.new()
	grid.add_theme_constant_override("separation", 5)
	box.add_child(grid)
	for t: String in PAGES:
		var b := UIKit.button(t, go.bind(t), true, 14)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 78
		b.clip_text = true
		grid.add_child(b)
		_tabs[t] = b
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_left = VBoxContainer.new()
	_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left.add_theme_constant_override("separation", 5)
	scroll.add_child(_left)
	way_out = UIKit.button("Terminer  (Échap)", close, true, 16)
	box.add_child(way_out)

	_right_panel = UIKit.panel(Color(0.045, 0.055, 0.075, 0.93), 14)
	_right_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_right_panel.anchor_left = 1.0
	_right_panel.anchor_right = 1.0
	add_child(_right_panel)
	_right_scroll = ScrollContainer.new()
	_right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_right_panel.add_child(_right_scroll)
	_right = VBoxContainer.new()
	_right.custom_minimum_size.x = 300
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right.add_theme_constant_override("separation", 7)
	_right_scroll.add_child(_right)
	_right.minimum_size_changed.connect(_fit)

	_foot_panel = UIKit.panel(Color(0.045, 0.055, 0.075, 0.93), 12)
	_foot_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_foot_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_foot_panel)
	_foot = VBoxContainer.new()
	_foot.add_theme_constant_override("separation", 6)
	_foot_panel.add_child(_foot)

	_view_bar = HBoxContainer.new()
	_view_bar.add_theme_constant_override("separation", 5)
	add_child(_view_bar)
	for v: Array in VIEWS:
		var b := UIKit.button(v[1], look.bind(v[0]), true, 14)
		_view_bar.add_child(b)
		_views[v[0]] = b

	_say_label = UIKit.label("", 18)
	_say_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_say_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_say_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_say_label.add_theme_constant_override("outline_size", 9)
	_say_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_say_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_say_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_say_label)


## Panneaux à l'intérieur des bords : encoche du téléphone, télévision.
func _edges() -> void:
	var b := Plateforme.borders()
	_panel.offset_left = 16.0 + b.x
	_panel.offset_top = 16.0 + b.y
	_panel.offset_right = 396.0 + b.x
	_panel.offset_bottom = -16.0 - b.w
	_right_panel.offset_right = -16.0 - b.z
	_right_panel.offset_left = -344.0 - b.z
	_right_panel.offset_top = 16.0 + b.y
	_fit()


## Le panneau de droite épouse son contenu ; celui du bas prend la place qui reste.
func _fit() -> void:
	if not is_inside_tree():
		return
	var b := Plateforme.borders()
	var room := size.y - 32.0 - b.y - b.w - 28.0
	_right_scroll.custom_minimum_size.y = minf(_right.get_combined_minimum_size().y, room)
	_right_panel.offset_bottom = _right_panel.offset_top + _right_scroll.custom_minimum_size.y + 28.0
	var from := 412.0 + b.x
	var to := -(360.0 if _right_panel.visible else 16.0) - b.z
	_foot_panel.offset_left = from
	_foot_panel.offset_right = to
	_foot_panel.offset_bottom = -16.0 - b.w
	_foot_panel.offset_top = _foot_panel.offset_bottom - _foot_panel.get_combined_minimum_size().y
	var under := _foot_panel.offset_top - 8.0 if _foot_panel.visible else -18.0 - b.w
	_say_label.offset_left = from
	_say_label.offset_right = to
	_say_label.offset_bottom = under
	_say_label.offset_top = under - 60.0
	_view_bar.position = Vector2((from + size.x + to - _view_bar.get_combined_minimum_size().x) * 0.5, 18.0 + b.y)


func close() -> void:
	if page != null:
		page.cancel()
		page.leave()
	stand.show_engine(Yard.current())
	stand.wake(false)
	if rig != null:
		rig.mode = _old_mode
		rig.lens = _old_lens
		rig.clear_of = null
		rig.rise = 0.0
		rig.keep_clear = AABB()
		rig.snap()
	super.close()


# --- Navigation --------------------------------------------------------------------------------------------------

func go(name_: String) -> void:
	if page != null and page.busy():
		return
	if page != null:
		page.leave()
	tab = name_
	page = _pages[name_]
	for t: String in _tabs:
		_tabs[t].modulate = Color(1.0, 0.78, 0.42) if t == tab else Color.WHITE
	page.open()
	refresh()


## Mène à une pièce, ou à un réglage (« map:adv »), depuis un conseil.
func lead_to(where: String) -> void:
	if page != null and page.busy():
		return
	if where.begins_with("map:"):
		_pages["Régler"].call("show_table", where.trim_prefix("map:"))
		go("Régler")
	else:
		go("Monter")
		_pages["Monter"].call("pick", where)


func refresh() -> void:
	if not is_inside_tree() or page == null:
		return
	_kept_rows = [Retouche.row_of(_left), Retouche.row_of(_right)]
	var b := stand.b
	_name.text = "" if b.is_empty() else str(Build.spec(b)["code"])
	_money.text = "%s €" % Shops.spaced(State.money)
	for box: Node in [_left, _right, _foot]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	page.fill(_left, _right, _foot)
	_right_panel.visible = _right.get_child_count() > 0
	_foot_panel.visible = _foot.get_child_count() > 0
	_fit.call_deferred()
	_focus_first.call_deferred()


## Seulement l'argent, sans refaire la page.
func show_money() -> void:
	_money.text = "%s €" % Shops.spaced(State.money)


func _focus_first() -> void:
	if page == null or page.busy() or get_viewport() == null or get_viewport().gui_get_focus_owner() != null:
		return
	if Retouche.focus_again(_right, _kept_rows[1]) or Retouche.focus_again(_left, _kept_rows[0]):
		return
	var first := Retouche.first_button(_right) if _right_panel.visible else null
	if first == null:
		first = Retouche.first_button(_left)
	if first != null:
		first.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	var step := Plateforme.tab_step(event)
	if step != 0:
		get_viewport().set_input_as_handled()
		if not page.busy():
			go(PAGES[posmod(PAGES.find(tab) + step, PAGES.size())])
			(_tabs[tab] as Button).grab_focus()
		return
	if (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")) and page.cancel():
		get_viewport().set_input_as_handled()
		return
	super(event)


func say(text: String, seconds := 7.0) -> void:
	Plateforme.write(_say_label, text)
	_say_left = seconds


func pay(price: int) -> bool:
	if State.money < price:
		say("Il te manque %s €." % Shops.spaced(price - State.money))
		Son.play("ui_clic", -8.0, 0.7, "Interface")
		return false
	if price != 0:
		State.add_money(-price, "Moteur du banc")
		Son.play("ui_argent", -9.0, 1.0, "Interface")
		show_money()
	return true


## Le moteur a changé : le banc le reprend, la partie s'enregistre.
func rebuilt() -> void:
	stand.refresh()
	kept.emit()


## Panneaux cachés pendant un geste, sur un petit écran.
func curtain(open: bool) -> void:
	if Plateforme.tight():
		_panel.visible = open
	_view_bar.visible = open


# --- Caméra ------------------------------------------------------------------------------------------------------

func middle() -> Vector3:
	return stand.global_position + Vector3(0, 0.90, 0.02)


## Change de vue : entier, éclaté, coupe, face.
func look(view: String) -> void:
	stand.look(view)
	for v: String in _views:
		(_views[v] as Button).modulate = Color(1.0, 0.78, 0.42) if v == view else Color.WHITE
	if selected != "":
		stand.rig.mark(selected, 0.0)
	if rig == null:
		return
	rig.focus = middle()
	var shape := stand.rig.shape
	match view:
		"eclate":
			rig.focus = stand.global_position + Vector3(0, 1.02, 0.45 if shape == "R" else 0.05)
			rig.set_orbit(deg_to_rad(50.0), deg_to_rad(16.0), 4.1 if shape == "R" else 3.7)
		"coupe":
			match shape:
				"R":
					rig.set_orbit(deg_to_rad(-80.0), deg_to_rad(6.0), 2.0)
				"V":
					rig.set_orbit(deg_to_rad(75.0), deg_to_rad(-2.0), 2.3)
				"H":
					rig.set_orbit(deg_to_rad(55.0), deg_to_rad(66.0), 2.2)
				_:
					rig.set_orbit(deg_to_rad(82.0), deg_to_rad(8.0), 2.3)
		"face":
			rig.set_orbit(deg_to_rad(12.0), deg_to_rad(6.0), 2.0)
		_:
			rig.set_orbit(deg_to_rad(42.0), deg_to_rad(17.0), 2.75)


## Approche la caméra d'une pièce, du côté par où elle se monte.
func look_at_slot(slot: String) -> void:
	if rig == null or not stand.rig.groups.has(slot):
		return
	var all := AABB()
	for n in stand.rig.pieces(slot):
		var box := (n.global_transform * n.get_aabb()) as AABB
		all = box if all.size == Vector3.ZERO else all.merge(box)
	if all.size == Vector3.ZERO:
		return
	var way := stand.rig.exit(slot).normalized()
	var turn := atan2(way.x, 0.55) if way.z > -0.4 else atan2(0.8, -1.0)
	if absf(way.x) < 0.2 and way.z > -0.4:
		turn = deg_to_rad(38.0)
	if stand.mode == "coupe":
		return
	rig.focus = all.get_center().lerp(middle(), 0.35)
	rig.set_orbit(turn, clampf(asin(way.y) * 0.45 + 0.22, 0.05, 0.75), clampf(all.size.length() * 1.7 + 0.85, 1.5, 2.6))


## Choisit une pièce ; elle s'éclaire.
func select(slot: String) -> void:
	if selected != "":
		stand.rig.mark(selected, 0.0)
	selected = slot
	if slot != "":
		stand.rig.mark(slot, 0.55)


func _pinch(factor: float) -> void:
	if rig != null:
		rig.zoom_orbit(factor)


## Le joueur maintient-il l'appui : souris ou doigt sur la vue, ou touche d'action ?
func holding() -> bool:
	return _press or Input.is_action_pressed("interact")


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_press = event.pressed
			if event.pressed:
				_travel = 0.0
				_taken = page.press(event.position, true)
				_drag = not _taken
			else:
				if _taken:
					page.press(event.position, false)
				elif _drag and _travel < 6.0 and not page.busy():
					page.picked(_pick(event.position))
				_drag = false
				_taken = false
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP and rig != null:
			rig.zoom_orbit(0.90)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN and rig != null:
			rig.zoom_orbit(1.11)
	elif event is InputEventMouseMotion and rig != null:
		if _drag and not Plateforme.pinching():
			_travel += event.relative.length()
			rig.turn_orbit(-event.relative.x * 0.007, event.relative.y * 0.006)
		elif not _press and not page.busy() and tab == "Monter" and not stand.turning():
			var slot := _pick(event.position)
			if slot != _hover:
				if _hover != "" and _hover != selected:
					stand.rig.mark(_hover, 0.0)
				_hover = slot
				if slot != "" and slot != selected:
					stand.rig.mark(slot, 0.28)


func _pick(at: Vector2) -> String:
	if rig == null:
		return ""
	return stand.rig.pick(rig.cam.project_ray_origin(at), rig.cam.project_ray_normal(at))


func _process(delta: float) -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_press = false
	if rig != null:
		var used := _panel.offset_right if _panel.visible else 0.0
		var free := size.x - used + (_right_panel.offset_left if _right_panel.visible else 0.0)
		rig.shift = lerpf(rig.shift, (used + free * 0.5) / maxf(1.0, size.x) * 2.0 - 1.0, minf(1.0, delta * 6.0))
		rig.rise = lerpf(rig.rise, (-_foot_panel.offset_top if _foot_panel.visible else 0.0) / maxf(1.0, size.y), minf(1.0, delta * 6.0))
		if tab != "Essayer":                      # au banc, les gâchettes sont l'accélérateur
			Plateforme.orbit(rig, delta)
	page.tick(delta)
	_overlay.queue_redraw()
	if _say_left > 0.0:
		_say_left -= delta
		_say_label.modulate.a = clampf(_say_left, 0.0, 1.0)
