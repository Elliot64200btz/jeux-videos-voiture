class_name Modal
extends Control
## Fenêtre centrale (boutique, atelier, pause…).

signal closed

var content: VBoxContainer
var subtitle_label: Label
var way_out: Button                      # « Fermer », tout en bas
var _center: CenterContainer
var _scroll: ScrollContainer
var _height := 0.0
var _chosen := []                        # ligne choisie avant un changement de page : [numéro, début du texte]


func _init(title: String, subtitle := "", width := 560.0, height := 430.0) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_center = center
	var panel := UIKit.panel(Color(0.055, 0.065, 0.085, 0.96), 22)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = Retouche.fit(width, height).x
	box.add_theme_constant_override("separation", 9)
	panel.add_child(box)
	box.add_child(UIKit.label(title, 28, UIKit.ORANGE))
	subtitle_label = UIKit.wrapped(subtitle)
	subtitle_label.visible = subtitle != ""
	box.add_child(subtitle_label)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = height
	_scroll = scroll
	_height = height
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 6)
	scroll.add_child(content)
	way_out = UIKit.button("Fermer  (Échap)", close)
	box.add_child(way_out)


func _ready() -> void:
	if is_instance_valid(_center):
		Retouche.inside(_center)
		squeeze.call_deferred()
		Plateforme.resized.connect(squeeze)
	_focus_first.call_deferred()


## Petit écran : la liste raccourcit pour que le titre et « Fermer » restent visibles.
func squeeze() -> void:
	if is_instance_valid(_center):
		_scroll.custom_minimum_size.y = _height
		var over := _center.get_combined_minimum_size().y - Plateforme.room().y
		_scroll.custom_minimum_size.y = maxf(90.0, _height - maxf(0.0, over))


## Permet de naviguer au clavier ou à la manette.
func _focus_first() -> void:
	if Retouche.focus_again(content, _chosen):
		return
	for b in find_children("*", "Button", true, false):
		if not b.disabled:
			b.grab_focus()
			return


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func set_subtitle(text: String) -> void:
	Plateforme.write(subtitle_label, text)
	subtitle_label.visible = text != ""
	squeeze.call_deferred()


func clear() -> void:
	_chosen = Retouche.row_of(content)
	for c in content.get_children():
		content.remove_child(c)
		c.queue_free()
	# Garde la navigation au clavier et à la manette d'un écran à l'autre
	if is_inside_tree():
		_focus_first.call_deferred()


func add_button(text: String, callback: Callable, enabled := true) -> void:
	content.add_child(UIKit.button(text, callback, enabled))


func add_text(text: String, color := UIKit.MUTED) -> void:
	content.add_child(UIKit.wrapped(text, 17, color))


func close() -> void:
	closed.emit()
	queue_free()
