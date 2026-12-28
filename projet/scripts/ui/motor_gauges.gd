extends Control
## Le tableau du banc : compte-tours, puissance du moment, et ce que disent les sondes.

const Run := preload("res://scripts/motor/motor_run.gd")
const TRACK := Color(1, 1, 1, 0.13)
const INK := Color(0.80, 0.83, 0.88)
const FAIR := Color(0.96, 0.82, 0.30)
const BAD := Color(1.0, 0.45, 0.34)

var run: Run


func _init() -> void:
	custom_minimum_size = Vector2(330, 208 if Plateforme.tight() else 236)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if run == null:
		return
	var font := ThemeDB.fallback_font
	var e := run.e
	var limit := float(e["limit"])
	var full := ceilf((limit + 600.0) / 1000.0) * 1000.0
	var tall := size.y - 118.0
	var c := Vector2(tall * 0.62 + 12.0, tall * 0.66)
	var r := tall * 0.62
	var at := func(rpm: float) -> float: return deg_to_rad(-215.0 + 250.0 * clampf(rpm / full, 0.0, 1.0))
	draw_arc(c, r, at.call(0.0), at.call(limit), 48, TRACK, 7.0, true)
	draw_arc(c, r, at.call(limit), at.call(full), 14, BAD, 7.0, true)
	for i in int(full / 1000.0) + 1:
		var d := Vector2.from_angle(at.call(i * 1000.0))
		draw_line(c + d * (r - 11.0), c + d * (r - 5.0), Color(1, 1, 1, 0.75), 2.0, true)
		if full < 10500.0 or i % 2 == 0:
			draw_string(font, c + d * (r - 21.0) + Vector2(-10, 4), str(i), HORIZONTAL_ALIGNMENT_CENTER, 20, 12, INK)
	var hand := Vector2.from_angle(at.call(run.rpm))
	draw_line(c, c + hand * (r - 6.0), UIKit.ORANGE, 3.0, true)
	draw_circle(c, 5.0, UIKit.ORANGE)
	var now := run.now
	var x := c.x + r + 30.0
	var nm := maxf(0.0, float(now.get("nm", 0.0)))
	draw_string(font, Vector2(x, 30), Shops.spaced(roundi(run.rpm / 10.0) * 10), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, UIKit.TEXT)
	draw_string(font, Vector2(x, 47), "tr/min", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UIKit.MUTED)
	draw_string(font, Vector2(x, 78), "%d ch" % roundi(nm * run.rpm * TAU / 60.0 / 735.5), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, UIKit.TEXT)
	draw_string(font, Vector2(x, 100), "%d Nm" % roundi(nm), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UIKit.TEXT)
	# sondes : nom, texte, remplissage, alerte
	var lam := float(now.get("lam", 0.0))
	var egt := float(now.get("egt", 0.0))
	var hot := float(e["egt_max"])
	var rich := 0 if now.is_empty() or run.gas < 0.8 or e["oil"] else (2 if lam > 1.0 else (1 if lam < 0.75 else 0))
	var all := [["Eau", "%d °C" % roundi(run.water), run.water / 130.0, 2 if run.water > 112.0 else (1 if run.water > 103.0 else 0)],
		["Huile", "%d °C" % roundi(run.oil), run.oil / 150.0, 2 if run.oil > 135.0 else 0],
		["Échappement", "—" if now.is_empty() else "%d °C" % roundi(egt), egt / 1100.0, 2 if egt > hot else (1 if egt > hot - 40.0 else 0)],
		["Mélange", "—" if now.is_empty() else ("%.2f" % minf(lam, 9.99)).replace(".", ","), clampf((lam - 0.6) / 0.8, 0.0, 1.0) if not now.is_empty() else 0.0, rich],
		["Cliquetis", "aucun" if run.knock < 0.4 else ("léger" if run.knock < 2.5 else "fort"), run.knock / 8.0, 0 if run.knock < 0.4 else (1 if run.knock < 2.5 else 2)]]
	if not (e["turbo"] as Dictionary).is_empty():
		all.append(["Turbo", ("%.2f bar" % run.puff).replace(".", ","), run.puff / maxf(0.5, float(e["gate"]) if float(e["gate"]) < 2.5 else 2.5), 0])
	var wide := (size.x - 16.0) * 0.5
	for i in all.size():
		var p := Vector2((i % 2) * (wide + 16.0), size.y - 100.0 + (i / 2) * 34.0)
		var ink: Color = [INK, FAIR, BAD][all[i][3]]
		draw_string(font, p + Vector2(0, 12), all[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIKit.MUTED)
		draw_string(font, p + Vector2(0, 12), all[i][1], HORIZONTAL_ALIGNMENT_RIGHT, wide, 13, UIKit.TEXT if all[i][3] == 0 else ink)
		draw_rect(Rect2(p + Vector2(0, 18), Vector2(wide, 5)), TRACK)
		draw_rect(Rect2(p + Vector2(0, 18), Vector2(wide * clampf(all[i][2], 0.0, 1.0), 5)), ink)
