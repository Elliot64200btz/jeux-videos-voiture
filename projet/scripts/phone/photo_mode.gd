extends Modal
## L'appareil photo : on tourne la vue, on zoome, on déclenche. L'image est rangée sans l'affichage du jeu.

const FOLDER := "user://photos"
const MOST := 200                        # au-delà, la plus vieille s'en va

var game: Node
var _flash: ColorRect
var _said: Label
var _lens := 70.0
var _drag := false


func _init(game_: Node) -> void:
	super("", "", 100.0, 100.0)
	for child in get_children():
		remove_child(child)
		child.queue_free()
	game = game_
	mouse_filter = Control.MOUSE_FILTER_STOP
	var frame := ReferenceRect.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 46)
	frame.border_color = Color(1, 1, 1, 0.65)
	frame.border_width = 2.0
	frame.editor_only = false
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 10)
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -122.0
	bar.offset_bottom = -62.0
	add_child(bar)
	bar.add_child(UIKit.button("  Zoom −  ", _zoom.bind(1.15)))
	bar.add_child(UIKit.button("  Prendre la photo  ", _shoot, true, 22))
	bar.add_child(UIKit.button("  Zoom +  ", _zoom.bind(0.87)))
	bar.add_child(UIKit.button("  Vue  ", _view))
	way_out = UIKit.button("  Ranger  ", close)
	bar.add_child(way_out)
	_said = UIKit.label("Glisse pour tourner la vue", 18)
	_said.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_said.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_said.offset_top = 58.0
	_said.add_theme_constant_override("outline_size", 8)
	_said.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	add_child(_said)


func _ready() -> void:
	_lens = game.camera.cam.fov
	game.hud.visible = false
	_focus_first.call_deferred()


func _process(_delta: float) -> void:
	game.camera.cam.fov = _lens


func _view() -> void:
	game.camera.next_view()


func _zoom(by: float) -> void:
	_lens = clampf(_lens * by, 14.0, 85.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		if click.button_index == MOUSE_BUTTON_LEFT:
			_drag = click.pressed
		elif click.pressed and click.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_zoom(0.92 if click.button_index == MOUSE_BUTTON_WHEEL_UP else 1.09)
	elif event is InputEventMouseMotion and _drag:
		game.camera.look_by((event as InputEventMouseMotion).relative * _lens / 70.0)


func _shoot() -> void:
	var picture: Image = game.view.sub.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var list := shots()
	while list.size() >= MOST:
		DirAccess.remove_absolute(list.pop_back())
	var bad := picture == null or picture.save_jpg("%s/%s.jpg" % [FOLDER, Time.get_datetime_string_from_system().replace(":", "-").replace("T", " ")], 0.92) != OK
	Son.play("flash", -8.0, 1.0, "Interface")
	_said.text = "Pas assez de place pour enregistrer la photo." if bad else "Photo enregistrée !"
	_flash.color.a = 0.85
	create_tween().tween_property(_flash, "color:a", 0.0, 0.35)


## Les photos, la plus récente d'abord.
static func shots() -> Array:
	var out: Array = []
	if DirAccess.dir_exists_absolute(FOLDER):
		for f in DirAccess.get_files_at(FOLDER):
			if f.ends_with(".jpg"):
				out.append(FOLDER + "/" + f)
	out.sort()
	out.reverse()
	return out
