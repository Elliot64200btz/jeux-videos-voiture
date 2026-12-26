class_name Retouche
extends RefCounted
## Adapte les écrans du jeu à un doigt, à un petit écran ou à une télévision, sans que chaque écran ait à s'en occuper :
## Plateforme passe ici chaque élément d'interface au moment où il apparaît. Sur un ordinateur au clavier, rien n'est touché.

static var _knob: ImageTexture


static func adapt(on: Control) -> void:
	var smallest := Plateforme.profile.smallest
	if smallest > 0:
		for key in ["font_size", "normal_font_size"]:
			if on.has_theme_font_size_override(key) and on.get_theme_font_size(key) < smallest:
				on.add_theme_font_size_override(key, smallest)
	if on is ScrollContainer:
		(on as ScrollContainer).follow_focus = Plateforme.input != Profil.DOIGT      # à la manette, la page suit le bouton choisi
		(on as ScrollContainer).scroll_deadzone = 14      # un doigt qui tremble appuie, il ne fait pas défiler
	elif on is LineEdit and not Plateforme.profile.system_keyboard:
		(on as LineEdit).gui_input.connect(_on_line_input.bind(on))
	elif on is Button and Plateforme.input == Profil.MANETTE and on.has_theme_stylebox_override("focus"):
		_mark(on as Button)
	if on is BaseButton:
		_chain(on)
	var finger := Plateforme.finger
	if finger <= 0.0:
		return
	if on is BaseButton:
		on.custom_minimum_size = on.custom_minimum_size.max(Vector2(finger, finger))
		if _scrolls(on):
			on.mouse_filter = Control.MOUSE_FILTER_PASS   # la page défile aussi quand le doigt part d'un bouton
	elif on is LineEdit:
		on.custom_minimum_size.y = maxf(on.custom_minimum_size.y, finger)
	elif on is Slider:
		on.custom_minimum_size.y = maxf(on.custom_minimum_size.y, finger * 0.8)
		for state in ["grabber", "grabber_highlight", "grabber_disabled"]:
			on.add_theme_icon_override(state, _round_knob())
	elif on is GridContainer and (on as GridContainer).columns > 5:
		(on as GridContainer).columns = 5


## Dans une rangée, la croix va au bouton d'à côté, et non au réglage du dessous quand il est plus proche.
static func _chain(on: Control) -> void:
	var row := on.get_parent()
	var at := on.get_index()
	if at == 0 or not (row is HBoxContainer or row is GridContainer or row is HFlowContainer):
		return
	if row is GridContainer and at % (row as GridContainer).columns == 0:
		return
	var before := row.get_child(at - 1) as BaseButton
	if before != null:
		before.focus_neighbor_right = before.get_path_to(on)
		on.focus_neighbor_left = on.get_path_to(before)


## À la manette, valider une ligne à remplir ouvre le clavier à l'écran.
static func _on_line_input(event: InputEvent, line: LineEdit) -> void:
	if event is InputEventJoypadButton and event.is_action_pressed("ui_accept"):
		line.accept_event()
		Plateforme.open_keyboard(line)


## Le bouton choisi se voit de loin : fond orangé et cadre épais.
static func _mark(on: Button) -> void:
	var ring := on.get_theme_stylebox("focus")
	if ring is StyleBoxFlat and not (ring as StyleBoxFlat).draw_center:
		var bold := ring.duplicate() as StyleBoxFlat
		bold.draw_center = true
		bold.bg_color = Color(1.0, 0.62, 0.15, 0.30)
		bold.set_border_width_all(4)
		on.add_theme_stylebox_override("focus", bold)


static func _scrolls(on: Control) -> bool:
	var up := on.get_parent()
	while up is Control:
		if up is ScrollContainer:
			return true
		up = up.get_parent()
	return false


## Gros bouton de curseur, qu'un doigt attrape sans viser.
static func _round_knob() -> ImageTexture:
	if _knob == null:
		var side := 96
		var image := Image.create(side, side, false, Image.FORMAT_RGBA8)
		for y in side:
			for x in side:
				var d := Vector2(x - side * 0.5 + 0.5, y - side * 0.5 + 0.5).length()
				var c := UIKit.ORANGE if d < side * 0.36 else Color.WHITE
				image.set_pixel(x, y, Color(c, clampf(side * 0.48 - d, 0.0, 1.0)))
		image.generate_mipmaps()
		_knob = ImageTexture.create_from_image(image)
		_knob.set_size_override(Vector2i(30, 30))
	return _knob


## Garde un élément plein écran à l'intérieur des bords : encoche, barre du bas, télévision qui rogne l'image.
static func inside(on: Control) -> void:
	var b := Plateforme.borders()
	on.offset_left = b.x
	on.offset_top = b.y
	on.offset_right = -b.z
	on.offset_bottom = -b.w
	on.add_to_group("bords")


## Taille d'une fenêtre : celle prévue, ou ce que l'écran peut montrer. chrome : hauteur prise par le titre et les boutons fixes.
static func fit(width: float, height: float, chrome := 170.0) -> Vector2:
	var room := Plateforme.room()
	return Vector2(minf(width, room.x - 84.0), minf(height, room.y - chrome - maxf(0.0, Plateforme.finger - 36.0)))


## Coin d'un panneau posé en haut à gauche, hors de l'encoche.
static func corner(x: float, y: float) -> Vector2:
	var b := Plateforme.borders()
	return Vector2(maxf(x, b.x + 8.0), maxf(y, b.y + 8.0))


## Colonne d'un panneau posé sur le côté ; elle défile quand l'écran est trop petit. foot : hauteur gardée sous elle, pour un bouton fixe.
static func column(panel: Container, width: float, foot := 0.0) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = width
	if not Plateforme.tight():
		panel.add_child(box)
		return box
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	panel.add_child(outer)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(width + 10.0, Plateforme.room().y - 72.0 - foot)
	outer.add_child(scroll)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	return box


## Panneau dont le contenu défile quand il dépasse l'écran.
static func rolling(panel: Container, box: Control) -> void:
	if not Plateforme.tight():
		panel.add_child(box)
		return
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	box.minimum_size_changed.connect(func() -> void:
		scroll.custom_minimum_size.y = minf(box.get_combined_minimum_size().y, Plateforme.room().y - 56.0))


## Onglets : une seule rangée qui défile sur le côté quand la hauteur manque.
static func strip(tabs: GridContainer, into: Container) -> void:
	if not Plateforme.tight():
		into.add_child(tabs)
		return
	tabs.columns = 40
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	into.add_child(scroll)
	scroll.add_child(tabs)


## Liste posée à côté d'une carte : sur un petit écran, elle défile seule et la carte reste en place.
static func side_list(list: Control, row: Container, tall: float) -> void:
	if not Plateforme.tight():
		row.add_child(list)
		return
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = tall - 6.0
	row.add_child(scroll)
	scroll.add_child(list)


## Ligne choisie dans une liste : [numéro du bouton, début de son texte], ou rien.
static func row_of(list: Container) -> Array:
	if Plateforme.input == Profil.SOURIS or not list.is_inside_tree():
		return []
	var chosen := list.get_viewport().gui_get_focus_owner()
	if not chosen is Button or not list.is_ancestor_of(chosen):
		return []
	return [list.find_children("*", "Button", true, false).find(chosen), (chosen as Button).text.left(9)]


## À la manette, régler une ligne ne ramène pas en haut de la page : on retrouve la même ligne si elle existe encore.
static func focus_again(list: Container, chosen: Array) -> bool:
	if chosen.is_empty():
		return false
	var buttons := list.find_children("*", "Button", true, false)
	var at: int = chosen[0]
	if at < 0 or at >= buttons.size() or not (buttons[at] as Button).text.begins_with(chosen[1]) or (buttons[at] as Button).disabled:
		return false
	(buttons[at] as Button).grab_focus()
	return true


## Le premier bouton utilisable de l'écran posé devant les autres.
static func first_button(root: Node) -> Control:
	var best: Control = null
	var best_layer := -1000
	for on: Node in root.find_children("*", "BaseButton", true, false):
		var b := on as BaseButton
		if b.disabled or b.focus_mode == Control.FOCUS_NONE or not b.is_visible_in_tree():
			continue
		var layer := _layer_of(b)
		if layer > best_layer:
			best = b
			best_layer = layer
	return best


static func _layer_of(on: Node) -> int:
	var up := on.get_parent()
	while up != null:
		if up is CanvasLayer:
			return (up as CanvasLayer).layer
		up = up.get_parent()
	return 0
