class_name Direction
extends Touche
## La direction : une glissière sous le pouce (le point d'appui devient le milieu), ou un volant que l'on tourne.

const LOCK := deg_to_rad(105.0)          # volant tourné à fond

var wheel := false
var steer := 0.0                         # de -1 (gauche) à 1 (droite)
var reach := 105.0                       # course du pouce, en points d'interface

var _from := 0.0
var _before := 0.0


func _init() -> void:
	super("left", "volant")
	action = ""


func _down(at: Vector2) -> void:
	_from = at.x - steer * reach
	_before = _angle(at)


func _move(at: Vector2) -> void:
	if wheel:
		var now := _angle(at)
		steer = clampf(steer + wrapf(now - _before, -PI, PI) / LOCK, -1.0, 1.0)
		_before = now
	else:
		steer = clampf((at.x - _from) / reach, -1.0, 1.0)
		_from = clampf(_from, at.x - reach, at.x + reach)      # au bout de la course, revenir en arrière agit tout de suite
	queue_redraw()


func _angle(at: Vector2) -> float:
	return (at - size * 0.5).angle()


## Le volant revient au milieu quand on le lâche.
func rest(delta: float) -> void:
	if not held() and steer != 0.0:
		steer = move_toward(steer, 0.0, delta * 5.0)
		queue_redraw()


func _draw() -> void:
	if wheel:
		var c := size * 0.5
		var r := size.x * 0.5
		draw_circle(c, r, Color(BACK, 0.34))
		draw_set_transform(c, steer * LOCK)
		draw_arc(Vector2.ZERO, r * 0.86, 0.0, TAU, 64, Color(0.09, 0.10, 0.12, 0.85), r * 0.24, true)
		draw_arc(Vector2.ZERO, r * 0.86, 0.0, TAU, 64, Color(UIKit.ORANGE, 0.55) if held() else EDGE, 3.0, true)
		for a in [0.0, PI, PI * 0.5]:
			draw_line(Vector2.ZERO, Vector2.from_angle(a) * r * 0.76, Color(0.09, 0.10, 0.12, 0.85), r * 0.17, true)
		draw_circle(Vector2.ZERO, r * 0.24, Color(0.09, 0.10, 0.12, 0.92))
		draw_line(Vector2(0, -r * 0.96), Vector2(0, -r * 0.76), UIKit.ORANGE, 6.0)
		draw_set_transform(Vector2.ZERO)
		return
	var box := UIKit.style(BACK, int(size.y * 0.5), 0)
	box.set_border_width_all(2)
	box.border_color = EDGE
	draw_style_box(box, Rect2(Vector2.ZERO, size))
	picture("◀", Vector2(size.y * 0.42, size.y * 0.5), size.y * 0.42, Color(1, 1, 1, 0.35 + 0.6 * maxf(0.0, -steer)))
	picture("▶", Vector2(size.x - size.y * 0.42, size.y * 0.5), size.y * 0.42, Color(1, 1, 1, 0.35 + 0.6 * maxf(0.0, steer)))
	var at := Vector2(size.x * 0.5 + steer * (size.x * 0.5 - size.y * 0.5), size.y * 0.5)
	draw_circle(at, size.y * 0.36, Color(UIKit.ORANGE, 0.80) if held() else Color(1, 1, 1, 0.30))
	picture(icon, at, size.y * 0.50, Color(1, 1, 1, 0.95))
