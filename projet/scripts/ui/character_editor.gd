class_name CharacterEditor
extends Control
## Éditeur de personnage : visage, yeux, nez, bouche, silhouette et tenue.
## La caméra s'approche du visage ou recule selon l'onglet ; on la tourne à la souris.

signal changed(look: Dictionary)
signal done(look: Dictionary)

const TABS := ["Visage", "Yeux, nez, bouche", "Silhouette", "Style"]
const WIDTH := 452.0
const LENS := 27.0

var look := {}
var body: Humanoid
var rig: CameraRig
var tab := "Visage"

var _rows: VBoxContainer
var _tabs := {}
var _start := {}
var _drag := false
var _lamp: SpotLight3D
var _feet := Vector3.ZERO
var _front := 0.0
var _before := {}
var _kept := []                          # ligne choisie à la manette


## `person` est le personnage affiché ; `camera` la caméra du jeu, rendue telle quelle à la fermeture.
func _init(start: Dictionary, person: Humanoid, camera: CameraRig) -> void:
	look = start.duplicate(true)
	if not look.has("shapes"):
		look["shapes"] = {}
	_start = look.duplicate(true)
	body = person
	rig = camera
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	var panel := UIKit.panel(Color(0.045, 0.055, 0.075, 0.92), 20)
	panel.position = Retouche.corner(28, 24)
	var small := Plateforme.tight()          # téléphone : titre et aide laissent la place aux réglages
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(WIDTH, 0)
	box.add_theme_constant_override("separation", 9)
	panel.add_child(box)
	if not small:
		box.add_child(UIKit.label("Ton personnage", 28, UIKit.ORANGE))
	var bar := GridContainer.new()
	bar.columns = 2
	bar.add_theme_constant_override("h_separation", 6)
	bar.add_theme_constant_override("v_separation", 6)
	Retouche.strip(bar, box)
	for t in TABS:
		var b := UIKit.button(t, _go.bind(t), true, 16)
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 0.0 if small else (WIDTH - 6.0) * 0.5
		bar.add_child(b)
		_tabs[t] = b
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = Retouche.fit(WIDTH, 430.0, 238.0 if small else 330.0).y
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	box.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 5)
	scroll.add_child(_rows)
	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 6)
	box.add_child(tools)
	for entry in [["Au hasard", _random], ["Annuler" if small else "Annuler mes changements", _restore]]:
		var b := UIKit.button(entry[0], entry[1], true, 15)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tools.add_child(b)
	(tools if small else box).add_child(UIKit.button("C'est bien moi", _finish, true, 20))
	if not small:
		box.add_child(UIKit.label("Souris : tourner autour · molette : zoom", 13, UIKit.MUTED))
	Plateforme.pinched.connect(func(factor: float) -> void: rig.zoom_orbit(factor))

	_before = {"mode": rig.mode, "shift": rig.shift, "lens": rig.lens, "clear": rig.keep_clear, "always": rig.process_mode, "body": body.process_mode}
	rig.process_mode = Node.PROCESS_MODE_ALWAYS
	body.process_mode = Node.PROCESS_MODE_ALWAYS
	rig.keep_clear = AABB()
	_feet = body.global_position
	_front = body.global_rotation.y + PI
	rig.start_orbit(_eyes())
	rig.mode = "atelier"
	rig.lens = LENS
	rig.shift = 0.40
	# petite lumière de studio, pour bien voir le visage à l'ombre ou la nuit
	_lamp = SpotLight3D.new()
	_lamp.light_color = Color(1.0, 0.95, 0.88)
	_lamp.spot_range = 7.0
	_lamp.spot_angle = 34.0
	_lamp.light_energy = 1.6
	_lamp.light_specular = 0.35
	body.get_parent().add_child(_lamp)
	body.build(look)
	body.stand_still()
	_go(tab)


func _exit_tree() -> void:
	if is_instance_valid(_lamp):
		_lamp.queue_free()
	if is_instance_valid(rig):
		rig.mode = _before["mode"]
		rig.shift = _before["shift"]
		rig.lens = _before["lens"]
		rig.keep_clear = _before["clear"]
		rig.process_mode = _before["always"]
	if is_instance_valid(body):
		body.process_mode = _before["body"]


func _process(delta: float) -> void:
	if not is_instance_valid(body):
		return
	Plateforme.orbit(rig, delta)
	body.look_toward(rig.cam.global_position, delta)
	# le personnage bouge un peu en respirant : la caméra le suit doucement
	rig.focus = rig.focus.lerp(_aim(), minf(1.0, delta * 2.0))
	var side := Basis(Vector3.UP, _front - 0.65) * Vector3(0, 0, 2.6)
	_lamp.global_position = _eyes() + side + Vector3.UP * 0.9
	_lamp.look_at(_eyes() - Vector3.UP * 0.25)


func _eyes() -> Vector3:
	return body.to_global(body.eye_position())


func _go(name_: String) -> void:
	_kept = Retouche.row_of(_rows) if tab == name_ else []
	tab = name_
	for t in _tabs:
		_tabs[t].set_pressed_no_signal(t == name_)
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var gender := _gender()
	match name_:
		"Visage":
			_choice("Morphologie", "gender", Humanoid.GENDER_NAMES, true)
			_swatches("Peau", "skin", [Color("f3d3bd"), Color("e2b394"), Color("b98a67"), Color("845a40"), Color("4c3226"), Color("d9b083")], Humanoid.SKIN_NAMES)
			_sliders(Humanoid.FACE)
			if gender == "male":
				_choice("Barbe", "beard", Humanoid.BEARD_NAMES)
		"Yeux, nez, bouche":
			_swatches("Couleur des yeux", "eyes", [Color("5a3a22"), Color("5f8fb5"), Color("5f7d4c"), Color("8d979c")], Humanoid.EYE_NAMES)
			_choice("Sourcils", "brows", Humanoid.BROW_NAMES[gender])
			_sliders(Humanoid.TRAITS)
		"Silhouette":
			_sliders(Humanoid.BODY)
		"Style":
			_choice("Coiffure", "hair_style", Humanoid.HAIR_STYLES[gender])
			_swatches("Cheveux", "hair", Humanoid.HAIRS, Humanoid.HAIR_NAMES)
			if int(look.get("hair_style", 0)) == Humanoid.CAP:
				if not look.has("cap"):
					look["cap"] = (int(look.get("top", 0)) + 3) % Humanoid.TOPS.size()
				_swatches("Casquette", "cap", Humanoid.TOPS, Humanoid.TOP_NAMES)
			if int(look.get("hair_style", 0)) == Humanoid.HELMET:
				_choice("Visière", "visor", ["Fermée", "Relevée"])
			_choice("Lunettes", "glasses", Humanoid.GLASSES_NAMES)
			_choice("Tenue", "outfit", Humanoid.OUTFIT_NAMES[gender])
			_swatches("Haut", "top", Humanoid.TOPS, Humanoid.TOP_NAMES)
			_swatches("Bas", "bottom", Humanoid.BOTTOMS, Humanoid.BOTTOM_NAMES)
	_frame()
	(func() -> void:
		if not Retouche.focus_again(_rows, _kept):
			_tabs[tab].grab_focus()).call_deferred()


## Place la caméra selon ce qu'on règle.
func _frame() -> void:
	rig.focus = _aim()
	match tab:
		"Visage", "Yeux, nez, bouche":
			rig.set_orbit(_front + (0.42 if tab == "Visage" else 0.22), 0.04, 1.25 if tab == "Visage" else 1.02)
		"Silhouette":
			rig.set_orbit(_front + 0.5, 0.05, 4.9)
		"Style":
			rig.set_orbit(_front + 0.32, 0.05, 4.4)


## Point visé : le visage, ou le milieu du corps.
func _aim() -> Vector3:
	var eyes := _eyes()
	if tab == "Silhouette" or tab == "Style":
		return Vector3(eyes.x, _feet.y + 0.93 * body.tall, eyes.z)
	return eyes - Vector3.UP * 0.045


# --- Réglages ---------------------------------------------------------------------------

func _gender() -> String:
	return Humanoid.GENDERS[clampi(int(look.get("gender", 0)), 0, 1)]


func _title(text: String) -> void:
	_rows.add_child(UIKit.label(text, 15, UIKit.MUTED))


func _sliders(list: Dictionary) -> void:
	for key in list:
		var info: Array = list[key]
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		var title := UIKit.label(info[0], 15)
		title.custom_minimum_size.x = 168
		line.add_child(title)
		var s := HSlider.new()
		s.min_value = 0.0 if key in Humanoid.ONE_WAY else -1.0
		s.max_value = 1.0
		s.step = 0.05
		s.value = float(look["shapes"].get(key, 0.0))
		s.custom_minimum_size = Vector2(232, 24)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.tooltip_text = "%s  ←→  %s" % [info[1], info[2]]
		s.value_changed.connect(_on_slider.bind(key))
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", -5)
		column.add_child(s)
		var ends := HBoxContainer.new()
		var left := UIKit.label(info[1], 11, UIKit.MUTED)
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ends.add_child(left)
		ends.add_child(UIKit.label(info[2], 11, UIKit.MUTED))
		column.add_child(ends)
		line.add_child(column)
		_rows.add_child(line)


func _on_slider(value: float, key: String) -> void:
	var stage := _stage()
	look["shapes"][key] = value
	if key == "age":
		look.erase("old")
		if _stage() != stage:
			body.build(look)
			body.stand_still()
	body.reshape(look)
	if key == "taille":
		_frame()
	changed.emit(look)


func _stage() -> int:
	var years := Humanoid.age_of(look)
	return 0 if years < 0.34 else (1 if years < 0.67 else 2)


## Pastilles de couleur.
func _swatches(title: String, key: String, colors: Array, names: Array) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 8)
	var t := UIKit.label(title, 15)
	t.custom_minimum_size.x = 140
	line.add_child(t)
	var group := []
	for i in colors.size():
		var b := Button.new()
		b.custom_minimum_size = Vector2(38, 30)
		b.tooltip_text = names[i]
		b.pressed.connect(func() -> void:
			look[key] = i
			for k in group.size():
				_paint_swatch(group[k], colors[k], k == i)
			_rebuild())
		_paint_swatch(b, colors[i], int(look.get(key, 0)) == i)
		group.append(b)
		line.add_child(b)
	_rows.add_child(line)


func _paint_swatch(b: Button, color: Color, on: bool) -> void:
	for state in ["normal", "hover", "pressed", "focus"]:
		var s := UIKit.style(color, 7, 0)
		s.set_border_width_all(3 if on or state == "focus" else 1)
		s.border_color = UIKit.ORANGE if on else (Color.WHITE if state in ["hover", "focus"] else Color(1, 1, 1, 0.25))
		b.add_theme_stylebox_override(state, s)


## Choix qui défile : ◀ nom ▶.
func _choice(title: String, key: String, names: Array, whole := false) -> void:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	var t := UIKit.label(title, 15)
	t.custom_minimum_size.x = 140
	line.add_child(t)
	var shown := UIKit.label(names[clampi(int(look.get(key, 0)), 0, names.size() - 1)], 15)
	shown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shown.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var step := func(by: int) -> void:
		var before := int(look.get(key, 0))
		look[key] = posmod(before + by, names.size())
		shown.text = names[look[key]]
		_rebuild()
		if whole or (key == "hair_style" and (Humanoid.CAP in [before, look[key]] or Humanoid.HELMET in [before, look[key]])):
			_go.call_deferred(tab)
	line.add_child(UIKit.button("◀", step.bind(-1), true, 15))
	line.add_child(shown)
	line.add_child(UIKit.button("▶", step.bind(1), true, 15))
	_rows.add_child(line)


func _rebuild() -> void:
	Son.play("ui_clic", -10.0)
	body.build(look)
	body.close_up()
	body.stand_still()
	changed.emit(look)


func _random() -> void:
	var r := Humanoid.random_look()
	r["gender"] = look["gender"]
	var g := _gender()
	r["hair_style"] = randi() % Humanoid.HAIR_STYLES[g].size()
	r["shapes"] = Humanoid.random_shapes(0.5, randf() * 0.7)
	if g == "female":
		r["beard"] = 0
	look = r
	_rebuild()
	_go(tab)


func _restore() -> void:
	look = _start.duplicate(true)
	_rebuild()
	_go(tab)


func _finish() -> void:
	Son.play("ui_clic", -6.0)
	done.emit(look)
	queue_free()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_drag = event.pressed
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			rig.zoom_orbit(0.92)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			rig.zoom_orbit(1.09)
	elif event is InputEventMouseMotion and _drag and not Plateforme.pinching():
		rig.turn_orbit(-event.relative.x * 0.008, event.relative.y * 0.005)


func _unhandled_input(event: InputEvent) -> void:
	var step := Plateforme.tab_step(event)
	if step != 0:
		get_viewport().set_input_as_handled()
		_go(TABS[posmod(TABS.find(tab) + step, TABS.size())])
	elif event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_finish()
