extends CanvasLayer
## Le banc de puissance de la bande-annonce : grand chiffre, compte-tours, courbes qui se dessinent.

var dyno: RefCounted
var run: RefCounted
var _box: Control
var _font: Font
var _small: Font
var _t := 0.0


func _ready() -> void:
	layer = 55
	_font = load("res://assets/polices/enseigne.ttf")
	_small = load("res://assets/polices/bd.ttf")
	_box = Control.new()
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.draw.connect(_paint)
	add_child(_box)


func play_at(t: float) -> void:
	_t = t
	_box.queue_redraw()


func _paint() -> void:
	var s := _box.size
	var tall := s.y > s.x
	var plot := Rect2(s.x * 0.11, s.y * 0.70, s.x * 0.78, s.y * 0.15) if tall else Rect2(s.x * 0.60, s.y * 0.40, s.x * 0.33, s.y * 0.34)
	var h := s.x * 0.24 if tall else s.y * 0.17
	var rows: Array = dyno.rows
	if rows.is_empty():
		return
	var last: Array = rows[-1]
	var low := float(rows[0][0])
	var limit := float(run.e["limit"])
	var top := 1000.0
	if tall:                               # debout, les chiffres passent devant le banc : un voile sombre les détache
		var dark := Color(0.008, 0.010, 0.016, 0.88)
		var clear := Color(dark, 0.0)
		_box.draw_polygon(PackedVector2Array([Vector2(0, s.y * 0.50), Vector2(s.x, s.y * 0.50), Vector2(s.x, s.y * 0.62), Vector2(0, s.y * 0.62)]), PackedColorArray([clear, clear, dark, dark]))
		_box.draw_rect(Rect2(0, s.y * 0.62, s.x, s.y * 0.38), dark)
	for k in 4:
		var y := plot.end.y - plot.size.y * k / 3.0
		_box.draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), Color(1, 1, 1, 0.13), 1.5, true)
	for column: Array in [[1, Color(0.62, 0.74, 0.95, 0.9), 2.5], [2, Color(1.0, 0.45, 0.10), 5.0]]:       # couple, puis puissance
		var line := PackedVector2Array()
		for r: Array in rows:
			line.append(Vector2(plot.position.x + plot.size.x * (float(r[0]) - low) / (limit - low), plot.end.y - plot.size.y * clampf(float(r[column[0]]) / top, 0.0, 1.0)))
		if line.size() > 1:
			_box.draw_polyline(line, column[1], float(column[2]) * s.y / 1080.0 * (0.8 if tall else 1.0), true)
			_box.draw_circle(line[-1], float(column[2]) * 1.7 * s.y / 1080.0, column[1])
	var ch := str(roundi(dyno.peak["ch"]))
	var at := Vector2(plot.position.x, plot.position.y - h * 0.30)
	_box.draw_string(_font, at + Vector2(4, 4), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h), Color(0, 0, 0, 0.6))
	_box.draw_string(_font, at, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h), Color.WHITE)
	var wide := _font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h)).x
	_box.draw_string(_font, at + Vector2(wide + h * 0.12, 0), "ch", HORIZONTAL_ALIGNMENT_LEFT, -1, int(h * 0.45), Color(1.0, 0.45, 0.10))
	_box.draw_string(_small, Vector2(plot.position.x, plot.end.y + h * 0.36), "%s tr/min" % Shops.spaced(int(last[0])), HORIZONTAL_ALIGNMENT_LEFT, -1, int(h * 0.24), Color(1, 1, 1, 0.85))
