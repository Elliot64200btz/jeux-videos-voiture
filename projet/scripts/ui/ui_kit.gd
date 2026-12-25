class_name UIKit
extends RefCounted
## Petits éléments d'interface communs.

const ORANGE := Color(1.0, 0.70, 0.22)
const TEXT := Color(0.95, 0.95, 0.93)
const MUTED := Color(0.70, 0.73, 0.78)


static func style(color: Color, radius := 12, pad := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	return s


static func panel(color := Color(0.05, 0.06, 0.08, 0.84), pad := 14) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", style(color, 12, pad))
	return p


static func label(text: String, size := 18, color := TEXT) -> Label:
	var l := Label.new()
	Plateforme.write(l, text)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func wrapped(text: String, size := 16, color := MUTED) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func button(text: String, callback: Callable, enabled := true, size := 17) -> Button:
	var b := Button.new()
	Plateforme.write(b, text)
	b.disabled = not enabled
	b.add_theme_font_size_override("font_size", size)
	b.add_theme_stylebox_override("normal", style(Color(0.17, 0.19, 0.23, 0.96), 8, 7))
	b.add_theme_stylebox_override("hover", style(Color(0.80, 0.42, 0.07, 0.96), 8, 7))
	b.add_theme_stylebox_override("pressed", style(Color(0.62, 0.31, 0.04, 1.0), 8, 7))
	b.add_theme_stylebox_override("disabled", style(Color(0.11, 0.12, 0.14, 0.75), 8, 7))
	var ring := style(Color(0, 0, 0, 0), 8, 0)
	ring.draw_center = false
	ring.set_border_width_all(2)
	ring.border_color = Color(1.0, 0.72, 0.30, 0.9)
	b.add_theme_stylebox_override("focus", ring)
	if callback.is_valid():
		b.pressed.connect(callback)
	return b
