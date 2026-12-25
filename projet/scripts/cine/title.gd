class_name CineTitle
extends Control
## Le titre du jeu, en lettres de tôle rouillée, avec une trace de pneu dessous et des braises qui montent.

const TEXT := "ROUILLE & GOMME"
const UNDER := "Construis-la. Conduis-la. Casse-la. Recommence."
const HIGH := 0.27                       # dans le ciel, au-dessus de la voiture en feu

var _t := -1.0
var _font: Font
var _small: Font
var _mat: ShaderMaterial
var _letters: Control
var _embers: Array = []


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_font = load("res://assets/polices/course.ttf")
	_small = load("res://assets/polices/large.ttf")
	_letters = Control.new()
	_letters.set_anchors_preset(Control.PRESET_FULL_RECT)
	_letters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = _iron()
	_letters.material = _mat
	_letters.draw.connect(_draw_letters)
	add_child(_letters)
	seed(5)
	for i in 90:
		_embers.append([randf(), randf() * 1.4, randf_range(0.05, 0.16), randf_range(0.6, 2.2), randf() * TAU])


static func _iron() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/titre.gdshader")
	m.set_shader_parameter("rust_texture", load("res://assets/textures/" + CarModel.IMAGES["car_paint"]["rust_texture"]))
	return m


## Le même titre, immobile, pour l'accueil et l'écran d'attente.
static func plate(wide: float) -> Label:
	var l := Label.new()
	l.text = TEXT
	var font: Font = load("res://assets/polices/course.ttf")
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", int(wide * 0.97 / font.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x * 100.0))
	var m := _iron()
	m.set_shader_parameter("grain", 1460.0 / wide)
	l.material = m
	return l


## Hauteur des lettres : le titre prend les trois quarts de la largeur, sur un écran large comme sur un téléphone ou un iPad.
func _tall() -> float:
	return size.x * 0.76 / _font.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x * 100.0


## Secondes depuis l'arrivée du titre.
func play_at(t: float) -> void:
	_t = t
	visible = t > -0.05
	_mat.set_shader_parameter("heat", exp(-maxf(t, 0.0) * 1.1))
	_mat.set_shader_parameter("shown", clampf(t / 0.10, 0.0, 1.0))
	_letters.queue_redraw()
	queue_redraw()


func _draw_letters() -> void:
	if _t < 0.0:
		return
	var h := _tall()
	# il arrive de très près, claque en place, puis avance imperceptiblement
	var zoom := 1.0 + 0.9 * pow(1.0 - clampf(_t / 0.16, 0.0, 1.0), 2.0) + _t * 0.006
	var jolt := exp(-_t * 9.0) * size.y * 0.012
	var shift := Vector2(sin(_t * 90.0), cos(_t * 77.0)) * jolt
	var wide := _font.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h))
	_letters.draw_set_transform(size * Vector2(0.5, HIGH) + shift, 0.0, Vector2.ONE * zoom)
	_letters.draw_string(_font, Vector2(-wide.x * 0.5, h * 0.36), TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h), Color.WHITE)


func _draw() -> void:
	if _t < 0.0:
		return
	var h := _tall()
	var wide := _font.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h)).x
	# ombre portée, pour détacher le titre du feu
	for k in 4:
		draw_string(_font, Vector2(size.x * 0.5 - wide * 0.5 + 2 + k * 2, size.y * HIGH + h * 0.36 + 3 + k * 2), TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, int(h), Color(0, 0, 0, 0.30))
	# trace de pneu
	var grow := clampf((_t - 0.35) / 0.5, 0.0, 1.0)
	if grow > 0.0:
		var y := size.y * HIGH + h * 0.56
		var x0 := size.x * 0.5 - wide * 0.52
		var x1 := x0 + wide * 1.04 * grow
		var step := h * 0.075
		var x := x0
		while x < x1:
			var a := 0.85 * (0.7 + 0.3 * sin(x * 3.7))
			for row in 3:
				var top := y + row * h * 0.052 + sin(x * 0.011) * h * 0.02
				draw_colored_polygon(PackedVector2Array([Vector2(x, top), Vector2(x + step * 0.62, top), Vector2(x + step * 0.42, top + h * 0.038), Vector2(x - step * 0.20, top + h * 0.038)]), Color(0.015, 0.015, 0.016, a))
			x += step
	var under := smoothstep(0.9, 1.7, _t)
	if under > 0.0:
		var s := int(h * 0.235)
		var w := _small.get_string_size(UNDER, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
		var at := Vector2(size.x * 0.5 - w * 0.5, size.y * HIGH + h * 1.10)
		draw_string(_small, at + Vector2(2, 2), UNDER, HORIZONTAL_ALIGNMENT_LEFT, -1, s, Color(0, 0, 0, 0.7 * under))
		draw_string(_small, at, UNDER, HORIZONTAL_ALIGNMENT_LEFT, -1, s, Color(0.95, 0.90, 0.84, under))
	for e: Array in _embers:
		var life := fposmod(_t * float(e[2]) * 2.2 + float(e[1]), 1.4) / 1.4
		var p := Vector2((float(e[0]) + sin(_t * 1.3 + float(e[4])) * 0.012) * size.x, (1.05 - life * 1.1) * size.y)
		var glow := sin(life * PI) * (0.6 + 0.4 * sin(_t * 9.0 + float(e[4])))
		draw_circle(p, float(e[3]) * size.y / 900.0, Color(1.0, 0.45 + 0.3 * glow, 0.12, glow * minf(1.0, _t * 1.5)))
