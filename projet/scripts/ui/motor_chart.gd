extends Control
## La feuille du banc de puissance : chevaux et Nm sur la même échelle, selon le régime. En plus pâle, le meilleur passage de ce moteur.

const POWER := Color("d98a1f")
const TORQUE := Color("3987e5")
const GRID := Color(1, 1, 1, 0.10)
const SURFACE := Color(0.045, 0.055, 0.075)

var rows: Array = []                     # [régime, Nm, ch, …]
var ghost: Array = []
var limit := 7000.0
var done := false                        # passage fini : on marque les sommets

var _at := -1.0                          # souris ou doigt


func _init() -> void:
	custom_minimum_size = Vector2(300, 200)
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_exited.connect(func() -> void:
		_at = -1.0
		queue_redraw())


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_at = event.position.x
		queue_redraw()


static func _nice(most: float) -> float:
	for s: float in [10.0, 20.0, 50.0, 100.0, 200.0, 500.0, 1000.0]:
		if most / s <= 5.0:
			return s
	return 2000.0


func _draw() -> void:
	var font := ThemeDB.fallback_font
	var r := Rect2(44, 26, maxf(10.0, size.x - 60.0), maxf(10.0, size.y - 48.0))
	var most := 100.0
	for list: Array in [rows, ghost]:
		for p: Array in list:
			most = maxf(most, maxf(p[1], p[2]))
	var gap := _nice(most * 1.12)
	var top := ceilf(most * 1.12 / gap) * gap
	var from := 0.0
	var first: Array = rows if not rows.is_empty() else ghost
	if not first.is_empty():
		from = floorf(float(first[0][0]) / 1000.0) * 1000.0
	var to := ceilf((limit + 1.0) / 1000.0) * 1000.0
	var at := func(rpm: float, v: float) -> Vector2:
		return Vector2(r.position.x + r.size.x * (rpm - from) / (to - from), r.end.y - r.size.y * clampf(v / top, 0.0, 1.0))
	var v := 0.0
	while v <= top + 0.1:
		var y: float = at.call(from, v).y
		draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), GRID, 1.0)
		draw_string(font, Vector2(0, y + 4.0), Shops.spaced(roundi(v)), HORIZONTAL_ALIGNMENT_RIGHT, 38, 12, UIKit.MUTED)
		v += gap
	var each := 2000.0 if to - from > 8000.0 and r.size.x < 420.0 else 1000.0
	var rpm := from
	while rpm <= to + 1.0:
		draw_string(font, Vector2(at.call(rpm, 0.0).x - 25.0, size.y - 5.0), Shops.spaced(roundi(rpm)), HORIZONTAL_ALIGNMENT_CENTER, 50, 12, UIKit.MUTED)
		rpm += each
	var red: float = at.call(limit, 0.0).x
	draw_dashed_line(Vector2(red, r.position.y), Vector2(red, r.end.y), UIKit.MUTED, 1.5, 6.0)
	# légende
	var x := r.position.x
	for key: Array in [[POWER, "Puissance, ch"], [TORQUE, "Couple, Nm"]] + ([[Color(1, 1, 1, 0.35), "Meilleur passage"]] if not ghost.is_empty() else []):
		draw_line(Vector2(x, 9), Vector2(x + 16, 9), key[0], 2.0, true)
		draw_string(font, Vector2(x + 21, 13), key[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UIKit.TEXT)
		x += 36.0 + font.get_string_size(key[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	if rows.is_empty() and ghost.is_empty():
		draw_string(font, Vector2(r.position.x, r.get_center().y), "Lance un passage : la courbe s'écrira ici.", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 15, UIKit.MUTED)
		return
	for list: Array in [[ghost, 0.32], [rows, 1.0]]:
		for s: Array in [[1, TORQUE], [2, POWER]]:
			var line := PackedVector2Array()
			for p: Array in list[0]:
				line.append(at.call(p[0], p[s[0]]))
			if line.size() > 1:
				draw_polyline(line, Color(s[1], list[1]), 2.0, true)
	if rows.is_empty():
		return
	for s: Array in [[1, TORQUE, "Nm"], [2, POWER, "ch"]]:
		var best: Array = rows[0]
		for p: Array in rows:
			if float(p[s[0]]) > float(best[s[0]]):
				best = p
		var mark: Vector2 = at.call(best[0], best[s[0]]) if done else at.call(rows[-1][0], rows[-1][s[0]])
		draw_circle(mark, 6.5, SURFACE)
		draw_circle(mark, 4.5, s[1])
		if done and _at < 0.0:
			var text := "%d %s" % [roundi(best[s[0]]), s[2]]
			var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			var pos := Vector2(clampf(mark.x - wide * 0.5, r.position.x, r.end.x - wide), mark.y - 11.0)
			draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 6, SURFACE)
			draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UIKit.TEXT)
	if _at >= 0.0 and done:
		var near: Array = rows[0]
		for p: Array in rows:
			if absf(at.call(p[0], 0.0).x - _at) < absf(at.call(near[0], 0.0).x - _at):
				near = p
		var line: float = at.call(near[0], 0.0).x
		draw_line(Vector2(line, r.position.y), Vector2(line, r.end.y), Color(1, 1, 1, 0.5), 1.0)
		for s: Array in [[1, TORQUE], [2, POWER]]:
			draw_circle(at.call(near[0], near[s[0]]), 6.0, SURFACE)
			draw_circle(at.call(near[0], near[s[0]]), 4.0, s[1])
		var text := "%s tr/min   %d ch   %d Nm" % [Shops.spaced(roundi(near[0])), roundi(near[2]), roundi(near[1])]
		var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var pos := Vector2(clampf(line - wide * 0.5, r.position.x + 6.0, r.end.x - wide - 6.0), r.end.y - 10.0)
		draw_rect(Rect2(pos + Vector2(-6, -15), Vector2(wide + 12, 21)), Color(0.02, 0.025, 0.035, 0.92))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIKit.TEXT)
