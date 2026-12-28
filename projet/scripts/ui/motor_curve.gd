extends Control
## Courbe de réglage : huit points, un par régime, qu'on tire vers le haut ou vers le bas.
## Souris ou doigt sur la courbe ; au clavier et à la manette, gauche et droite changent de point, haut et bas le déplacent.

signal moved                             # un point bouge
signal settled                           # on vient de le lâcher

const INK := Color(0.85, 0.54, 0.12)
const GRID := Color(1, 1, 1, 0.10)
const SURFACE := Color(0.045, 0.055, 0.075)

var cols: Array = []                     # régimes
var values: Array = []
var low := 0.0
var high := 1.0
var step := 0.1
var tick := 0.2                          # écart entre deux lignes
var floors: Array = []                   # valeur la plus basse et la plus haute permises, par colonne
var tops: Array = []
var band: Array = []                     # zone conseillée : [[bas…], [haut…]] ; vide : rien
var marks: Array = []                    # cliquetis entendu au dernier passage : [régime…]
var stop := -1.0                         # rupteur
var cursor := -1.0                       # régime du moteur en ce moment
var write := Callable()                  # valeur -> texte
var chosen := 3

var _drag := false


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(300, 190)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _room() -> Rect2:
	return Rect2(46, 24, maxf(10.0, size.x - 64.0), maxf(10.0, size.y - 48.0))


func _x(rpm: float) -> float:
	var r := _room()
	return r.position.x + r.size.x * (rpm - float(cols[0])) / maxf(1.0, float(cols[-1]) - float(cols[0]))


func _y(v: float) -> float:
	var r := _room()
	return r.end.y - r.size.y * clampf((v - low) / (high - low), 0.0, 1.0)


func set_point(k: int, to: float) -> void:
	to = clampf(snappedf(to, step), floors[k] if not floors.is_empty() else low, tops[k] if not tops.is_empty() else high)
	if is_equal_approx(to, float(values[k])):
		return
	values[k] = to
	queue_redraw()
	moved.emit()


func _gui_input(event: InputEvent) -> void:
	if cols.is_empty():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed:
			grab_focus()
			_drag = true
			chosen = _near(event.position.x)
			_pull(event.position.y)
			queue_redraw()
		elif _drag:
			_drag = false
			settled.emit()
	elif event is InputEventMouseMotion and _drag:
		accept_event()
		_pull(event.position.y)
	elif event.is_action_pressed("ui_left", true) and chosen > 0:
		accept_event()
		chosen -= 1
		queue_redraw()
	elif event.is_action_pressed("ui_right", true) and chosen < cols.size() - 1:
		accept_event()
		chosen += 1
		queue_redraw()
	elif event.is_action_pressed("ui_up", true) or event.is_action_pressed("ui_down", true):
		accept_event()
		set_point(chosen, float(values[chosen]) + (step if event.is_action_pressed("ui_up", true) else -step))
		settled.emit()


func _near(x: float) -> int:
	var best := 0
	for k in cols.size():
		if absf(_x(cols[k]) - x) < absf(_x(cols[best]) - x):
			best = k
	return best


func _pull(y: float) -> void:
	var r := _room()
	set_point(chosen, low + (high - low) * (r.end.y - y) / r.size.y)


func _draw() -> void:
	if cols.is_empty():
		return
	var font := ThemeDB.fallback_font
	var r := _room()
	var v := ceilf(low / tick - 0.001) * tick
	while v <= high + tick * 0.01:
		draw_line(Vector2(r.position.x, _y(v)), Vector2(r.end.x, _y(v)), GRID, 1.0)
		draw_string(font, Vector2(0, _y(v) + 4.0), ("%.2f" % v if tick < 0.1 else ("%.1f" % v if tick < 1.0 else "%d" % roundi(v))).replace(".", ",").trim_prefix("-" if absf(v) < 0.001 else "§"), HORIZONTAL_ALIGNMENT_RIGHT, 38, 12, UIKit.MUTED)
		v += tick
	for k in cols.size():
		var text := "%.1f" % (float(cols[k]) / 1000.0)
		draw_string(font, Vector2(_x(cols[k]) - 20.0, size.y - 4.0), text.replace(".", ","), HORIZONTAL_ALIGNMENT_CENTER, 40, 12, UIKit.MUTED)
	if not band.is_empty():
		for k in cols.size() - 1:            # un morceau à la fois : la zone peut se pincer jusqu'à rien
			var a := Vector2(_x(cols[k]), _y(band[1][k]))
			var b := Vector2(_x(cols[k + 1]), _y(band[1][k + 1]))
			var c := Vector2(_x(cols[k + 1]), maxf(_y(band[0][k + 1]), b.y + 2.0))
			var d := Vector2(_x(cols[k]), maxf(_y(band[0][k]), a.y + 2.0))
			draw_colored_polygon(PackedVector2Array([a, b, c, d]), Color(0.35, 0.85, 0.40, 0.20))
	for rpm: float in marks:
		var at := Vector2(clampf(_x(rpm), r.position.x, r.end.x), r.end.y)
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, -11), at + Vector2(-6, 0), at + Vector2(6, 0)]), Color(1.0, 0.36, 0.28))
	if stop > float(cols[0]) and stop < float(cols[-1]):
		var x := _x(stop)
		draw_dashed_line(Vector2(x, r.position.y), Vector2(x, r.end.y), UIKit.MUTED, 1.5, 6.0)
		draw_string(font, Vector2(x + 4.0, r.position.y + 10.0), "rupteur", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, UIKit.MUTED)
	if cursor > 0.0:
		var x := clampf(_x(cursor), r.position.x, r.end.x)
		draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), Color(1, 1, 1, 0.55), 1.5)
	var line := PackedVector2Array()
	for k in cols.size():
		line.append(Vector2(_x(cols[k]), _y(values[k])))
	draw_polyline(line, INK, 2.0, true)
	for k in cols.size():
		draw_circle(line[k], 9.0 if k == chosen else 7.0, SURFACE)
		draw_circle(line[k], 7.0 if k == chosen else 5.0, Color.WHITE if k == chosen else INK)
	var said := "%s tr/min : %s" % [Shops.spaced(roundi(cols[chosen])), write.call(values[chosen]) if write.is_valid() else str(values[chosen])]
	draw_string(font, Vector2(r.position.x, 14.0), said, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UIKit.TEXT)
	if has_focus():
		draw_rect(Rect2(Vector2.ZERO, size), Color(UIKit.ORANGE, 0.6), false, 1.5)
