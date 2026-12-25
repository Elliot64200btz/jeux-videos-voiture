class_name JobPanel
extends PanelContainer
## Feuille de travail, à droite de l'écran, pendant les boulots où l'on marche : tâches, temps, jauge.

var _title := UIKit.label("", 18, UIKit.ORANGE)
var _time := UIKit.label("", 18, UIKit.TEXT)
var _rows := VBoxContainer.new()
var _note := UIKit.wrapped("", 14, UIKit.MUTED)
var _bar := ProgressBar.new()
var _bar_name := UIKit.label("", 14, UIKit.MUTED)
var _bar_box := VBoxContainer.new()
var _fill := UIKit.style(UIKit.ORANGE, 5, 0)
var _shown: Array = []


func _init() -> void:
	add_theme_stylebox_override("panel", UIKit.style(Color(0.05, 0.06, 0.08, 0.86), 12, 14))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	offset_left = -318
	offset_right = -18
	offset_top = 16
	custom_minimum_size.x = 300
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	head.add_child(_title)
	head.add_child(_time)
	_rows.add_theme_constant_override("separation", 3)
	box.add_child(_rows)
	_bar_box.add_theme_constant_override("separation", 2)
	_bar_box.add_child(_bar_name)
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.custom_minimum_size.y = 12
	_bar.add_theme_stylebox_override("background", UIKit.style(Color(0.16, 0.18, 0.21), 5, 0))
	_bar.add_theme_stylebox_override("fill", _fill)
	_bar_box.add_child(_bar)
	box.add_child(_bar_box)
	box.add_child(_note)
	for node in find_children("*", "Control", true, false):
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func show_job(job: Job) -> void:
	visible = true
	_title.text = JobBook.JOBS[job.id]["title"]
	var left := job.limit - job.seconds
	_time.visible = job.limit > 0.0
	if job.limit > 0.0:
		_time.text = "%d:%02d" % [int(maxf(left, 0.0)) / 60, int(maxf(left, 0.0)) % 60]
		_time.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35) if left < 30.0 else UIKit.TEXT)
	var rows := job.tasks()
	if rows != _shown:
		_shown = rows.duplicate(true)
		for c in _rows.get_children():
			_rows.remove_child(c)
			c.queue_free()
		for row in rows:
			_rows.add_child(line(row[0], row[1]))
	var words := job.note()
	_note.visible = words != ""
	if _note.text != words:
		_note.text = words
	var g := job.gauge()
	_bar_box.visible = not g.is_empty()
	if not g.is_empty():
		_bar_name.text = g[0]
		_bar.value = g[1]
		_fill.bg_color = g[2]


## Une ligne de la feuille : à faire, en cours ou faite.
static func line(text: String, state: int, size := 15) -> Label:
	var l := UIKit.wrapped(["·  ", "▸  ", "✓  "][state] + text, size, [UIKit.MUTED, UIKit.TEXT, Color(0.52, 0.86, 0.50)][state])
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
