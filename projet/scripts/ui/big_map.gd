class_name BigMap
extends Modal
## Grande carte de la région. Un clic sur un lieu règle le GPS.

signal chosen(place: Array)

var map := RoadMap.new(true)


func _init(world: World, markers: Array, here: Vector2, heading: float, status: String, target: Array, guide: Guide) -> void:
	super("Carte de la région", status, 1130.0, 590.0)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	content.add_child(row)
	var place := Retouche.fit(1130.0, 590.0)
	map.custom_minimum_size = place - Vector2(318, 6)
	row.add_child(map)
	map.load_world(world)
	map.markers = markers
	map.player = here
	map.heading = heading
	if not target.is_empty():
		map.goal = target[1]
		map.route = guide.way(here, target[1])
	map.resized.connect(map.fit)
	if Plateforme.profile.touch:
		map.gui_input.connect(_on_touched)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	Retouche.side_list(list, row, place.y)
	list.add_child(UIKit.label("Où veux-tu aller ?", 19, UIKit.TEXT))
	for m in markers:
		var far := Guide.length(guide.way(here, m[0]))
		var b := UIKit.button("%s   %s   %s" % [m[3] if m[3] != "" else "•", m[2], ("%.1f km" % (far / 1000.0)).replace(".", ",") if far > 950.0 else "%d m" % (int(far / 10.0) * 10)],
			_choose.bind([m[2], m[0]] + (m as Array).slice(5)), true, 15)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.add_theme_color_override("font_color", (m[1] as Color).lightened(0.35))
		list.add_child(b)
	if not target.is_empty():
		list.add_child(UIKit.button("Arrêter le guidage", _choose.bind([]), true, 15))
	list.add_child(UIKit.wrapped("Rouge : nationale. Jaune : départementales. Marron : chemins. ! : une épreuve t'attend. ★ : épreuve gagnée.", 13))


## Au doigt, on touche directement un lieu sur la carte.
func _on_touched(event: InputEvent) -> void:
	if not event is InputEventScreenTouch or event.is_pressed():
		return
	var best: Array = []
	var near := maxf(30.0, Plateforme.finger * 0.6)
	for m: Array in map.markers:
		var d: float = map.to_map(m[0]).distance_to((event as InputEventScreenTouch).position)
		if d < near:
			near = d
			best = m
	if not best.is_empty():
		_choose([best[2], best[0]] + best.slice(5))


func _choose(place: Array) -> void:
	chosen.emit(place)
	close()
