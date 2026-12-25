class_name Dash
extends Control
## Combiné de bord : compte-tours à aiguille, vitesse, rapport, essence, température et voyants.

const START := 2.2689                    # 130°
const SWEEP := 4.8869                    # 280°
const AMBER := Color(1.0, 0.70, 0.22)
const RED := Color(0.95, 0.20, 0.13)
const GREEN := Color(0.35, 0.90, 0.45)
const BLUE := Color(0.35, 0.60, 1.0)
const DIM := Color(1, 1, 1, 0.10)

var speed := 0.0
var gear := "N"
var rpm := 0.0
var max_rpm := 6500.0
var temp := 20.0
var fuel := 1.0
var fuel_text := ""
var manual := false
var lamps := {}                          # nom -> allumé
var blink := 0                           # -1 gauche, 1 droite, 2 détresse
var blink_on := false

var _needle := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(262, 268)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_needle = lerpf(_needle, rpm, 1.0 - exp(-delta * 18.0))
	queue_redraw()


func _dir(share: float) -> Vector2:
	return Vector2.from_angle(START + SWEEP * share)


func _text(at: Vector2, text: String, px: int, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(font, at + Vector2(-w * 0.5, px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func _draw() -> void:
	var c := Vector2(size.x * 0.5, size.y - 128.0)
	var full := ceilf(max_rpm / 1000.0) * 1000.0
	draw_circle(c, 124.0, Color(0.025, 0.03, 0.04, 0.80))
	draw_arc(c, 123.0, 0.0, TAU, 64, Color(1, 1, 1, 0.14), 1.5, true)
	draw_arc(c, 106.0, START, START + SWEEP, 64, DIM, 7.0, true)
	draw_arc(c, 106.0, START + SWEEP * max_rpm * 0.90 / full, START + SWEEP, 16, Color(RED, 0.75), 7.0, true)
	var hot := _needle > max_rpm * 0.90
	draw_arc(c, 106.0, START, START + SWEEP * clampf(_needle / full, 0.0, 1.0), 48, RED if hot else AMBER, 7.0, true)
	var steps := int(full / 1000.0)
	for k in steps * 2 + 1:
		var d := _dir(float(k) / (steps * 2))
		var whole := k % 2 == 0
		draw_line(c + d * (90.0 if whole else 95.0), c + d * 100.0, Color(1, 1, 1, 0.75 if whole else 0.35), 2.0 if whole else 1.0, true)
		if whole:
			_text(c + d * 79.0, str(k / 2), 14, RED if k * 500.0 >= max_rpm * 0.90 else Color(1, 1, 1, 0.72))
	var n := _dir(clampf(_needle / full, 0.0, 1.0))
	var side := Vector2(-n.y, n.x)
	draw_colored_polygon(PackedVector2Array([c + n * 103.0, c + n * 62.0 + side * 2.6, c + n * 62.0 - side * 2.6]), Color(1.0, 0.36, 0.16))

	_text(c + Vector2(0, -8), str(int(roundf(speed))), 52, Color.WHITE)
	_text(c + Vector2(0, 24), "km/h", 13, Color(1, 1, 1, 0.55))
	var box := Rect2(c + Vector2(-17, -66), Vector2(34, 28))
	draw_rect(box, Color(1.0, 0.70, 0.22, 0.16))
	_text(box.get_center(), gear, 22, AMBER)
	if manual:
		_text(c + Vector2(34, -52), "M", 13, Color(1, 1, 1, 0.55))

	# essence et température, dans l'ouverture du bas
	_bar(c + Vector2(-46, 52), 92.0, fuel, RED if fuel < 0.13 else GREEN)
	_text(c + Vector2(0, 66), fuel_text, 12, Color(1, 1, 1, 0.70))
	var heat := clampf((temp - 20.0) / 105.0, 0.0, 1.0)
	_bar(c + Vector2(-34, 86), 68.0, heat, RED if temp > 106.0 else (BLUE if temp < 55.0 else Color(0.85, 0.87, 0.9)))
	_text(c + Vector2(0, 99), "%d °C" % int(temp), 12, Color(1, 1, 1, 0.55))

	# clignotants
	for s in [-1, 1]:
		var on: bool = blink_on and (blink == s or blink == 2)
		var p := c + Vector2(s * 62.0, -8.0) + Vector2(0, 38)
		draw_colored_polygon(PackedVector2Array([p + Vector2(s * 11, 0), p + Vector2(0, -9), p + Vector2(0, 9)]), GREEN if on else DIM)

	# voyants, au-dessus du cadran
	var shown: Array = ["moteur", "temperature", "batterie", "essence", "frein", "feux"]
	for k in shown.size():
		var at := Vector2(size.x * 0.5 + (k - 2.5) * 32.0, 14.0)
		var name_: String = shown[k]
		var on: bool = lamps.get(name_, false)
		if on:
			var color: Color = {"feux": GREEN, "essence": AMBER, "moteur": AMBER}.get(name_, RED)
			draw_circle(at, 14.0, Color(0.02, 0.025, 0.03, 0.85))
			_icon(name_, at, color)


func _bar(at: Vector2, length: float, share: float, color: Color) -> void:
	draw_line(at, at + Vector2(length, 0), Color(1, 1, 1, 0.13), 5.0)
	if share > 0.005:
		draw_line(at, at + Vector2(length * clampf(share, 0.0, 1.0), 0), color, 5.0)


func _icon(name_: String, p: Vector2, c: Color) -> void:
	match name_:
		"moteur":
			draw_polyline(PackedVector2Array([p + Vector2(-8, 2), p + Vector2(-8, -2), p + Vector2(-5, -2), p + Vector2(-3, -5), p + Vector2(4, -5),
				p + Vector2(4, -2), p + Vector2(7, -2), p + Vector2(7, 5), p + Vector2(4, 5), p + Vector2(2, 7), p + Vector2(-4, 7), p + Vector2(-6, 4), p + Vector2(-8, 2)]), c, 1.8, true)
			draw_line(p + Vector2(-2, -8), p + Vector2(3, -8), c, 1.8)
			draw_line(p + Vector2(0.5, -8), p + Vector2(0.5, -5), c, 1.8)
		"temperature":
			draw_line(p + Vector2(0, -8), p + Vector2(0, 3), c, 3.0)
			draw_circle(p + Vector2(0, 4), 3.4, c)
			for s in [-1, 1]:
				draw_arc(p + Vector2(s * 6.5, 7), 2.2, PI, TAU, 8, c, 1.5)
			draw_line(p + Vector2(1, -5), p + Vector2(5, -5), c, 1.5)
			draw_line(p + Vector2(1, -2), p + Vector2(5, -2), c, 1.5)
		"batterie":
			draw_rect(Rect2(p + Vector2(-8, -4), Vector2(16, 10)), c, false, 1.8)
			draw_line(p + Vector2(-6, -6), p + Vector2(-3, -6), c, 2.4)
			draw_line(p + Vector2(3, -6), p + Vector2(6, -6), c, 2.4)
			draw_line(p + Vector2(-6, 1), p + Vector2(-2, 1), c, 1.5)
			draw_line(p + Vector2(2, 1), p + Vector2(6, 1), c, 1.5)
			draw_line(p + Vector2(4, -1), p + Vector2(4, 3), c, 1.5)
		"essence":
			draw_rect(Rect2(p + Vector2(-6, -7), Vector2(8, 14)), c, false, 1.8)
			draw_rect(Rect2(p + Vector2(-4, -5), Vector2(4, 4)), c)
			draw_polyline(PackedVector2Array([p + Vector2(2, 1), p + Vector2(5, 1), p + Vector2(5, 5), p + Vector2(7.5, 5), p + Vector2(7.5, -3), p + Vector2(4, -7)]), c, 1.6, true)
		"frein":
			draw_arc(p, 6.0, 0.0, TAU, 20, c, 1.8, true)
			draw_line(p + Vector2(0, -3.4), p + Vector2(0, 1.0), c, 2.0)
			draw_circle(p + Vector2(0, 3.2), 1.2, c)
			draw_arc(p, 9.6, 2.4, 3.88, 10, c, 1.6, true)
			draw_arc(p, 9.6, -0.74, 0.74, 10, c, 1.6, true)
		"feux":
			draw_arc(p + Vector2(1, 0), 6.0, -PI / 2, PI / 2, 12, c, 1.8, true)
			draw_line(p + Vector2(1, -6), p + Vector2(1, 6), c, 1.8)
			for k in 3:
				draw_line(p + Vector2(-2, -4 + k * 4), p + Vector2(-8, -2 + k * 4), c, 1.6)
