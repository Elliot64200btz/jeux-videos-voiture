class_name RoadMap
extends Control
## Carte routière : petite (centrée sur le joueur, cap vers le haut) ou grande (toute la région, nord en haut).

const RED := Color(0.86, 0.22, 0.16)
const YELLOW := Color(0.96, 0.78, 0.25)
const WHITE := Color(0.90, 0.90, 0.88)
const EARTH := Color(0.62, 0.50, 0.34)


class Ground extends Node2D:
	var roads: Array = []                # [points, largeur, couleur]
	var areas: Array = []                # [points, couleur]
	var relief: Texture2D                # fond ombré, sur la grande carte
	var relief_box := Rect2()
	var pen := 1.0                       # épaisseur minimale, en mètres

	func _draw() -> void:
		if relief != null:
			draw_texture_rect(relief, relief_box, false)
		for a in areas:
			draw_colored_polygon(a[0], a[1])
		for r in roads:
			draw_polyline(r[0], Color(0.10, 0.11, 0.12), maxf(r[1], pen) + pen * 0.55)
		for r in roads:
			draw_polyline(r[0], r[2], maxf(r[1], pen))


var markers: Array = []                  # [position, couleur, nom, lettre]
var player := Vector2.ZERO
var heading := 0.0
var others: Array = []
var route := PackedVector2Array():
	set(value):
		if value.size() != route.size():
			route = value
			_route.points = value
			_route.visible = not value.is_empty()
var goal := Vector2.INF
var big := false
var zoom := 0.62                         # pixels par mètre
var center := Vector2.ZERO

static var _shade: ImageTexture         # relief, calculé une fois pour toutes

var _ground := Ground.new()
var _route := Line2D.new()
var _over: Control


func _init(large := false) -> void:
	big = large
	clip_contents = true
	add_child(_ground)
	_route.default_color = Color(1.0, 0.45, 0.10, 0.95)
	_route.width = 9.0
	_route.joint_mode = Line2D.LINE_JOINT_ROUND
	_ground.add_child(_route)
	_over = Control.new()
	_over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_over)
	add_child(_over)


## Allège un tracé : un point tous les "step" mètres.
static func thin(points: PackedVector3Array, step := 9.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var last := Vector2.INF
	for i in points.size():
		var p := Vector2(points[i].x, points[i].z)
		if last == Vector2.INF or p.distance_to(last) >= step or i == points.size() - 1:
			out.append(p)
			last = p
	return out


func load_world(world: World) -> void:
	_ground.roads.clear()
	for road in world.minimap_roads:
		_ground.roads.append([road[0], road[1], WHITE])
	for id in world.region.roads:
		var r: Dictionary = world.region.roads[id]
		var color: Color = {"nationale": RED, "col": YELLOW, "zone": YELLOW, "sud": YELLOW, "piste": EARTH, "carriere": EARTH}.get(id, WHITE)
		_ground.roads.append([thin(r.points), float(r.width), color])
	var ring := PackedVector2Array()
	for p in world.race_path:
		ring.append(Vector2(p.x, p.z))
	_ground.areas = [[ring, Color(0.30, 0.27, 0.24, 0.9)],
		[PackedVector2Array([Vector2(632, -548), Vector2(888, -548), Vector2(888, -332), Vector2(632, -332)]), Color(0.30, 0.29, 0.31, 0.9)],
		[PackedVector2Array([Vector2(274, 404), Vector2(366, 404), Vector2(366, 456), Vector2(274, 456)]), Color(0.30, 0.29, 0.31, 0.9)]]
	if big:
		_ground.relief_box = Rect2(-1024, -1024, 2048, 2048)
		_ground.relief = _hills(world)
	_ground.pen = 5.0 if not big else 9.0
	_route.width = 9.0 if not big else 13.0
	_ground.queue_redraw()


## Relief vu du ciel : vert en plaine, brun puis gris en montagne, avec les ombres d'un soleil au nord-ouest.
static func _hills(world: World) -> ImageTexture:
	if _shade != null:
		return _shade
	var side := 160
	var step := 2048.0 / side
	var h := PackedFloat32Array()
	h.resize((side + 1) * (side + 1))
	for j in side + 1:
		for i in side + 1:
			h[j * (side + 1) + i] = world.region.height(-1024.0 + i * step, -1024.0 + j * step)
	var img := Image.create_empty(side, side, false, Image.FORMAT_RGB8)
	for j in side:
		for i in side:
			var a := h[j * (side + 1) + i]
			var slope := Vector2(h[j * (side + 1) + i + 1] - a, h[(j + 1) * (side + 1) + i] - a) / step
			var light := clampf(0.80 + (slope.x + slope.y) * 1.1, 0.42, 1.35)
			var c := Color(0.17, 0.23, 0.15).lerp(Color(0.24, 0.23, 0.16), smoothstep(12.0, 70.0, a)).lerp(Color(0.36, 0.35, 0.33), smoothstep(80.0, 190.0, a))
			img.set_pixel(i, j, Color(c.r * light, c.g * light, c.b * light))
	_shade = ImageTexture.create_from_image(img)
	return _shade


func to_map(p: Vector2) -> Vector2:
	return _ground.transform * p


## Grande carte : cadre toutes les routes.
func fit() -> void:
	var box := Rect2(_ground.roads[0][0][0], Vector2.ZERO)
	for r in _ground.roads:
		for p in r[0]:
			box = box.expand(p)
	box = box.grow(90.0)
	zoom = minf(size.x / box.size.x, size.y / box.size.y)
	center = box.get_center()


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var turn := 0.0 if big else heading
	var at := center if big else player
	var middle := size * (Vector2(0.5, 0.5) if big else Vector2(0.5, 0.62))
	_ground.transform = Transform2D(turn, Vector2.ONE * zoom, 0.0, Vector2.ZERO)
	_ground.position = middle - _ground.transform.basis_xform(at)
	queue_redraw()
	_over.queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.13, 0.17, 0.13, 0.94) if big else Color(0.09, 0.115, 0.095, 0.86))


## Nom d'un lieu : au-dessus, sinon à droite, à gauche ou dessous, là où rien d'autre n'est écrit.
func _label(at: Vector2, text: String, big_text: bool, taken: Array) -> void:
	var font := ThemeDB.fallback_font
	var px := 14 if big_text else 11
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var gap := 14.0 if big_text else 10.0
	var p := Vector2.INF
	for try_ in [Vector2(-w * 0.5, -gap), Vector2(gap, px * 0.36), Vector2(-w - gap, px * 0.36), Vector2(-w * 0.5, gap + px * 0.75),
			Vector2(gap * 0.6, -gap * 0.7), Vector2(-w - gap * 0.6, -gap * 0.7), Vector2(gap * 0.6, gap + px * 0.4), Vector2(-w - gap * 0.6, gap + px * 0.4)]:
		var box := Rect2(at + try_ + Vector2(-2, -px * 0.85), Vector2(w + 4, px * 1.1))
		if Rect2(Vector2.ZERO, size).encloses(box) and not taken.any(func(r: Rect2): return r.intersects(box)):
			p = at + try_
			taken.append(box)
			break
	if p == Vector2.INF:
		return                               # pas de place : la liste à droite le nomme
	_over.draw_string_outline(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 5, Color(0, 0, 0, 0.75))
	_over.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color.WHITE)


func _draw_over() -> void:
	var font := ThemeDB.fallback_font
	var frame := Rect2(Vector2.ZERO, size).grow(-9.0)
	var taken: Array = []
	for m in markers:
		var spot := to_map(m[0])
		if frame.has_point(spot):
			taken.append(Rect2(spot - Vector2(8, 8), Vector2(16, 16)))
	for m in markers:
		var at := to_map(m[0])
		var inside := frame.has_point(at)
		if not inside:
			if big or not (m.size() > 4 and m[4]):
				continue
			at = at.clamp(frame.position, frame.end)       # lieu important hors cadre : gardé au bord
		var letter: String = m[3] if m.size() > 3 else ""
		var r := (10.0 if big else 7.0) if letter != "" else 5.0
		_over.draw_circle(at, r + 1.5, Color(0, 0, 0, 0.7))
		_over.draw_circle(at, r, m[1])
		if letter != "":
			var px := 14 if big else 10
			var w := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			_over.draw_string(font, at + Vector2(-w * 0.5, px * 0.36), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.05, 0.05, 0.05))
		if big or (inside and at.distance_to(size * Vector2(0.5, 0.62)) < 80.0):
			_label(at, m[2], big, taken)
	for p in others:
		var at := to_map(p)
		if frame.has_point(at):
			_over.draw_circle(at, 5.5, Color(0, 0, 0, 0.7))
			_over.draw_circle(at, 4.2, Color(0.25, 0.62, 1.0))
	if goal != Vector2.INF:
		var at := to_map(goal).clamp(frame.position, frame.end)
		_over.draw_circle(at, 6.0, Color(1.0, 0.45, 0.10))
		_over.draw_circle(at, 3.0, Color.WHITE)
	var c := to_map(player)
	var a := heading if big else 0.0
	var f := Vector2(-sin(a), -cos(a))
	var side := Vector2(-f.y, f.x)
	_over.draw_colored_polygon(PackedVector2Array([c + f * 12.0, c - f * 8.0 + side * 8.0, c - f * 4.0, c - f * 8.0 - side * 8.0]), Color(0, 0, 0, 0.8))
	_over.draw_colored_polygon(PackedVector2Array([c + f * 9.0, c - f * 6.0 + side * 6.0, c - f * 3.0, c - f * 6.0 - side * 6.0]), Color(1.0, 0.85, 0.2))
	if not big:
		# aiguille du nord
		var n := size * Vector2(0.5, 0.62) + Vector2(sin(heading), -cos(heading)) * 200.0
		var edge := n.clamp(frame.position + Vector2(4, 4), frame.end - Vector2(4, 4))
		_over.draw_string_outline(font, edge + Vector2(-4, 5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0, 0, 0, 0.8))
		_over.draw_string(font, edge + Vector2(-4, 5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.5, 0.4))
