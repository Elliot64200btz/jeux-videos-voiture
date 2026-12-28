extends HSlider
## Curseur qui montre en vert la zone conseillée.

var zone := Vector2.ZERO                 # valeurs, du début à la fin de la zone ; Vector2.ZERO : rien


func _draw() -> void:
	if zone == Vector2.ZERO:
		return
	var knob := float(get_theme_icon("grabber").get_width())
	var room := size.x - knob
	var at := func(v: float) -> float: return knob * 0.5 + room * clampf((v - min_value) / (max_value - min_value), 0.0, 1.0)
	var from: float = at.call(zone.x)
	draw_rect(Rect2(from, size.y * 0.5 - 3.0, float(at.call(zone.y)) - from, 6.0), Color(0.35, 0.85, 0.40, 0.55))
