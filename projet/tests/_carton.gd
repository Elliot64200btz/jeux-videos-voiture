extends CanvasLayer
## Les phrases de la vidéo de présentation : grosses lettres, trait orange, entrée et sortie rapides.

var _lines: Array = []                   # [début, fin, texte, petit texte, place choisie (parts de l'écran)]
var _box: Control
var _font: Font
var _small: Font
var _t := 0.0


func _init() -> void:
	layer = 60


func _ready() -> void:
	_font = load("res://assets/polices/enseigne.ttf")
	_small = load("res://assets/polices/bd.ttf")
	_box = Control.new()
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.draw.connect(_paint)
	add_child(_box)


func say(from: float, to: float, text: String, under := "", place := Vector2.ZERO) -> void:
	_lines.append([from, to, text, under, place])


func clear() -> void:
	_lines.clear()
	_box.queue_redraw()


func play_at(t: float) -> void:
	_t = t
	_box.queue_redraw()


## Sur un téléphone tenu debout : phrase centrée, en haut, là où ni le pouce ni les boutons des applications ne la cachent.
func _paint_tall(line: Array, come: float, a: float, age: float) -> void:
	var s := _box.size
	var h := int(s.x * 0.135)
	var wide := _font.get_string_size(line[2], HORIZONTAL_ALIGNMENT_LEFT, -1, h).x
	if wide > s.x * 0.86:
		h = int(h * s.x * 0.86 / wide)
		wide = _font.get_string_size(line[2], HORIZONTAL_ALIGNMENT_LEFT, -1, h).x
	var y := s.y * 0.205
	_box.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), Vector2(s.x, s.y * 0.40), Vector2(0, s.y * 0.40)]),
		PackedColorArray([Color(0, 0, 0, 0.62 * a), Color(0, 0, 0, 0.62 * a), Color(0, 0, 0, 0), Color(0, 0, 0, 0)]))
	var x := (s.x - wide) * 0.5
	_box.draw_set_transform(Vector2(s.x * 0.5, y) * (1.0 - lerpf(1.25, 1.0, come)), 0.0, Vector2.ONE * lerpf(1.25, 1.0, come))
	_box.draw_string(_font, Vector2(x + 4, y + 4), line[2], HORIZONTAL_ALIGNMENT_LEFT, -1, h, Color(0, 0, 0, 0.6 * a))
	_box.draw_string(_font, Vector2(x, y), line[2], HORIZONTAL_ALIGNMENT_LEFT, -1, h, Color(1, 1, 1, a))
	_box.draw_rect(Rect2(s.x * (0.5 - 0.09 * come), y + h * 0.24, s.x * 0.18 * come, h * 0.07), Color(0.95, 0.42, 0.10, a))
	if line[3] != "":
		var small := int(s.x * 0.052)
		var long := _small.get_string_size(line[3], HORIZONTAL_ALIGNMENT_LEFT, -1, small).x
		_box.draw_string(_small, Vector2((s.x - long) * 0.5, y + h * 0.40 + small * 1.1), line[3], HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(1.0, 0.86, 0.72, a * smoothstep(0.1, 0.5, age)))
	_box.draw_set_transform(Vector2.ZERO)


func _paint() -> void:
	var s := _box.size
	for line: Array in _lines:
		if _t < line[0] or _t > line[1]:
			continue
		var age: float = _t - float(line[0])
		var rest: float = float(line[1]) - _t
		var come := 1.0 - pow(1.0 - clampf(age / 0.16, 0.0, 1.0), 3.0)
		var go := 1.0 - pow(1.0 - clampf(rest / 0.14, 0.0, 1.0), 3.0)
		var a := minf(come, go)
		if s.y > s.x:
			_paint_tall(line, come, a, age)
			continue
		var h := int(s.y * 0.098)
		var place: Vector2 = line[4]
		var x := s.x * (place.x if place.x > 0.0 else 0.065) - (1.0 - come) * s.x * 0.06 + age * s.x * 0.004
		var y: float = s.y * (place.y if place.y > 0.0 else 0.84 if line[3] == "" else 0.79)
		var wide := _font.get_string_size(line[2], HORIZONTAL_ALIGNMENT_LEFT, -1, h).x
		# un dégradé sombre dessous : la phrase se lit sur n'importe quelle image
		var shade := PackedVector2Array([Vector2(0, s.y * 0.58), Vector2(s.x, s.y * 0.58), Vector2(s.x, s.y), Vector2(0, s.y)])
		if y > s.y * 0.5:
			_box.draw_polygon(shade, PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.55 * a), Color(0, 0, 0, 0.62 * a)]))
		_box.draw_rect(Rect2(x - s.x * 0.016, y - h * 0.80, s.x * 0.005, h * 0.90 * come), Color(0.95, 0.42, 0.10, a))
		_box.draw_string(_font, Vector2(x + 3, y + 3), line[2], HORIZONTAL_ALIGNMENT_LEFT, -1, h, Color(0, 0, 0, 0.6 * a))
		_box.draw_string(_font, Vector2(x, y), line[2], HORIZONTAL_ALIGNMENT_LEFT, -1, h, Color(1, 1, 1, a))
		if line[3] != "":
			_box.draw_string(_small, Vector2(x + 2, y + h * 0.88), line[3], HORIZONTAL_ALIGNMENT_LEFT, -1, int(h * 0.40), Color(1.0, 0.86, 0.72, a * smoothstep(0.1, 0.5, age)))
