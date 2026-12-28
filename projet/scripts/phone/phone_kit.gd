extends RefCounted
## Pièces de l'écran du téléphone : lignes, bulles, titres. Fond clair, comme une vraie appli.

const INK := Color(0.10, 0.11, 0.13)
const SOFT := Color(0.42, 0.44, 0.48)
const PAPER := Color(0.955, 0.957, 0.965)
const WHITE := Color(1, 1, 1)
const BLUE := Color(0.05, 0.40, 0.86)
const GREEN := Color(0.10, 0.55, 0.27)
const RED := Color(0.80, 0.16, 0.13)
const LINE := Color(0.86, 0.87, 0.89)


static func box(color: Color, radius := 14, x := 14, y := 10) -> StyleBoxFlat:
	var s := UIKit.style(color, radius, x)
	s.content_margin_top = y
	s.content_margin_bottom = y
	s.corner_detail = 6
	return s


static func text(words: String, size := 16, color := INK) -> Label:
	return UIKit.wrapped(words, size, color)


static func title(words: String) -> Label:
	var l := UIKit.label(words, 15, SOFT)
	l.uppercase = true
	return l


static func _dress(b: Button, plain: Color, ink: Color, over: Color) -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		var c: Color = {"normal": plain, "hover": over, "pressed": over.darkened(0.08), "disabled": plain.lerp(PAPER, 0.6)}[state]
		b.add_theme_stylebox_override(state, box(c))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(state, ink)
	b.add_theme_color_override("font_disabled_color", Color(ink, 0.45))
	var ring := box(Color(0, 0, 0, 0), 14)
	ring.draw_center = false
	ring.set_border_width_all(3)
	ring.border_color = UIKit.ORANGE
	b.add_theme_stylebox_override("focus", ring)


## Gros bouton d'action.
static func action(words: String, call: Callable, enabled := true, color := BLUE) -> Button:
	var b := UIKit.button(words, call, enabled, 17)
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dress(b, color, WHITE, color.lightened(0.12))
	return b


## Ligne qu'on touche : titre, détail dessous, et un mot à droite.
static func row(head: String, sub: String, right: String, call: Callable, enabled := true, tone := SOFT) -> Button:
	var b := UIKit.button("", call, enabled)
	_dress(b, WHITE, INK, Color(0.90, 0.94, 1.0))
	b.tooltip_text = ""
	var edge := MarginContainer.new()
	edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		edge.add_theme_constant_override("margin_" + side, 14)
	for side in ["top", "bottom"]:
		edge.add_theme_constant_override("margin_" + side, 9)
	b.add_child(edge)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	edge.add_child(line)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 1)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_child(words)
	words.add_child(text(head, 17, INK if enabled else SOFT))
	if sub != "":
		words.add_child(text(sub, 14, SOFT))
	if right != "":
		var r := UIKit.label(right, 16, tone)
		r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(r)
	for c: Control in b.find_children("*", "Control", true, false):
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fit := func() -> void: b.custom_minimum_size.y = maxf(Plateforme.finger, edge.get_combined_minimum_size().y)
	edge.minimum_size_changed.connect(fit)
	fit.call()
	return b


static func card(color := WHITE) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(color))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	return v


static func bubble(words: String, mine: bool, under := "") -> Control:
	var edge := MarginContainer.new()
	edge.add_theme_constant_override("margin_left", 54 if mine else 0)
	edge.add_theme_constant_override("margin_right", 0 if mine else 54)
	var v := card(BLUE if mine else WHITE)
	v.add_child(text(words, 16, WHITE if mine else INK))
	if under != "":
		var l := UIKit.label(under, 12, Color(1, 1, 1, 0.75) if mine else SOFT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		v.add_child(l)
	edge.add_child(v.get_parent())
	return edge


static func field(hint: String, words: String, most: int) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = hint
	e.text = words
	e.max_length = most
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.add_theme_font_size_override("font_size", 17)
	for state in ["normal", "focus"]:
		var s := box(WHITE, 12, 12, 9)
		s.set_border_width_all(2)
		s.border_color = BLUE if state == "focus" else LINE
		e.add_theme_stylebox_override(state, s)
	e.add_theme_color_override("font_color", INK)
	e.add_theme_color_override("caret_color", BLUE)
	e.add_theme_color_override("font_placeholder_color", Color(SOFT, 0.75))
	return e


static func icon(name_: String, size: int, color := WHITE) -> Label:
	var l := UIKit.label(Dessins.icon(name_), size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l
