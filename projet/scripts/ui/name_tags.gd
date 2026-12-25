class_name NameTags
extends Control
## Le nom de chaque ami au-dessus de lui, écrit à pleine finesse par-dessus l'image du monde.

const REACH := 420.0

var online: Online


func _init(what: Online) -> void:
	online = what
	name = "Noms"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	var eye := get_viewport().get_camera_3d()
	if eye == null or online.players.is_empty():
		return
	var font := get_theme_default_font()
	var rows: Array = []
	for p: RemotePlayer in online.players.values():
		if not p.shown():
			continue
		var at := p.top()
		var far := eye.global_position.distance_to(at)
		if far < REACH and not eye.is_position_behind(at):
			rows.append([far, eye.unproject_position(at), p])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var taken: Array[Rect2] = []
	for row: Array in rows:
		var p: RemotePlayer = row[2]
		var far: float = row[0]
		var note := p.note()
		var big := int(lerpf(21.0, 15.0, clampf(far / 90.0, 0.0, 1.0)))
		var small := big - 5
		var wide := maxf(font.get_string_size(p.title, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x, font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, small).x if note != "" else 0.0)
		var tall := big * 1.25 + (small * 1.35 if note != "" else 0.0)
		var box := Rect2(row[1] - Vector2(wide * 0.5, tall), Vector2(wide, tall))
		if not get_rect().grow(40.0).intersects(box):
			continue
		# deux amis l'un derrière l'autre : le plus lointain monte d'un cran
		for i in 8:
			var clash := taken.find_custom(func(r: Rect2) -> bool: return r.intersects(box))
			if clash < 0:
				break
			box.position.y = taken[clash].position.y - box.size.y - 2.0
		taken.append(box)
		var fade := lerpf(1.0, 0.55, clampf((far - 40.0) / 200.0, 0.0, 1.0))
		_line(font, p.title, Vector2(box.get_center().x, box.position.y + big), big, Color(p.color, fade))
		if note != "":
			_line(font, note, Vector2(box.get_center().x, box.end.y - 3.0), small, Color(0.93, 0.94, 0.96, fade))


func _line(font: Font, text: String, foot: Vector2, size_: int, color: Color) -> void:
	var at := (foot - Vector2(font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x * 0.5, 0.0)).round()
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, 5, Color(0, 0, 0, 0.72 * color.a))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, color)
