class_name HUD
extends CanvasLayer
## Affichage en jeu : argent, objectif, compteur, invites, conseils, mini-carte.


var minimap: RoadMap
var prompt := ""                         # ce que l'on peut faire ici, tel qu'il est affiché
var _raw := ""
var _top_left: PanelContainer
var _money: Label
var _objective: Label
var _prompt_panel: PanelContainer
var _prompt: Label
var _tip_panel: PanelContainer
var _tip: Label
var _tip_who: Label
var _tip_time := 0.0
var _tips_wait := false
var _tip_queue: Array = []
var tip_covers := false                   # téléphone : le conseil s'affiche à la place de l'argent, les annonces passent dessous
var _toasts: VBoxContainer
var _center: Label
var _flash: Label
var _race: Label
var _race_panel: PanelContainer
var _dash: Dash
var _warn: Label
var _warn_panel: PanelContainer
var _clock: Label
var _letters: Label
var _unread := 0


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	Retouche.inside(root)

	var top_left := UIKit.panel()
	_top_left = top_left
	top_left.position = Vector2(18, 16)
	root.add_child(top_left)
	var tl := VBoxContainer.new()
	top_left.add_child(tl)
	var first := HBoxContainer.new()
	tl.add_child(first)
	_money = UIKit.label("0 €", 28, UIKit.ORANGE)
	_money.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	first.add_child(_money)
	_clock = UIKit.label("", 16, UIKit.MUTED)
	first.add_child(_clock)
	_letters = UIKit.label("", 16, Color(0.55, 0.85, 1.0))
	first.add_child(_letters)
	_letters.visible = false
	_objective = UIKit.wrapped("", 15, UIKit.TEXT)
	_objective.custom_minimum_size.x = 300
	tl.add_child(_objective)

	_toasts = VBoxContainer.new()
	_toasts.position = Vector2(18, 150)
	root.add_child(_toasts)

	_tip_panel = UIKit.panel(Color(0.08, 0.10, 0.14, 0.93), 16)
	_anchor(_tip_panel, root, Control.PRESET_CENTER_TOP, Vector2(-265, 14), Vector2(560, 0))
	var tip_box := VBoxContainer.new()
	_tip_panel.add_child(tip_box)
	_tip_who = UIKit.label("MARCEL", 14, UIKit.ORANGE)
	tip_box.add_child(_tip_who)
	_tip = UIKit.wrapped("", 18, UIKit.TEXT)
	_tip.custom_minimum_size.x = 526
	tip_box.add_child(_tip)
	_tip_panel.visible = false

	_race_panel = UIKit.panel()
	_anchor(_race_panel, root, Control.PRESET_TOP_RIGHT, Vector2(-238, 16), Vector2(220, 0))
	_race_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_race = UIKit.label("", 22)
	_race_panel.add_child(_race)
	_race_panel.visible = false

	_center = UIKit.label("", 110, UIKit.ORANGE)
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center.add_theme_constant_override("outline_size", 24)
	_center.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_anchor(_center, root, Control.PRESET_CENTER, Vector2(-400, -190), Vector2(800, 150))

	_flash = UIKit.label("", 44, UIKit.TEXT)
	_flash.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_flash.add_theme_constant_override("outline_size", 14)
	_flash.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	_anchor(_flash, root, Control.PRESET_CENTER_TOP, Vector2(-400, 118), Vector2(800, 60))

	_prompt_panel = UIKit.panel(Color(0.04, 0.05, 0.07, 0.88), 12)
	_anchor(_prompt_panel, root, Control.PRESET_CENTER_BOTTOM, Vector2(-250, -118), Vector2(500, 0))
	_prompt = UIKit.label("", 20)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_panel.add_child(_prompt)

	_dash = Dash.new()
	_anchor(_dash, root, Control.PRESET_BOTTOM_RIGHT, Vector2(-280, -286), Vector2(262, 268))
	_warn_panel = UIKit.panel(Color(0.12, 0.03, 0.02, 0.85), 9)
	_anchor(_warn_panel, root, Control.PRESET_BOTTOM_RIGHT, Vector2(-280, -298), Vector2(262, 0))
	_warn_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_warn = UIKit.wrapped("", 14, Color(1.0, 0.62, 0.48))
	_warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warn_panel.add_child(_warn)
	_warn_panel.visible = false

	minimap = RoadMap.new()
	_anchor(minimap, root, Control.PRESET_BOTTOM_LEFT, Vector2(18, -206), Vector2(244, 189))


## Ajoute un élément sous tous les autres panneaux.
func put_behind(what: Control) -> void:
	get_child(0).add_child(what)
	get_child(0).move_child(what, 0)


func _anchor(node: Control, root: Control, preset: int, offset: Vector2, size: Vector2) -> void:
	root.add_child(node)
	node.set_anchors_preset(preset)
	node.offset_left = offset.x
	node.offset_top = offset.y
	node.offset_right = offset.x + size.x
	node.offset_bottom = offset.y + size.y
	node.custom_minimum_size = size
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_money(amount: int) -> void:
	_money.text = "%d €" % amount


## Messages à lire sur le téléphone.
func set_letters(count: int) -> void:
	if count != _unread:
		_unread = count
		_letters.text = "  %s %d" % [Dessins.icon("telephone"), count]
		_letters.visible = count > 0


func set_objective(text: String) -> void:
	_objective.text = text


func set_prompt(text: String) -> void:
	if text != _raw:
		_raw = text
		prompt = Plateforme.bare(text)
		_prompt.text = prompt
	_prompt_panel.visible = text != "" and not Plateforme.covers(prompt)


## Panneaux de l'affichage, pour les écrans qui les rangent autrement (voir platform/tactile/disposition.gd).
func panels() -> Dictionary:
	return {"argent": _top_left, "annonces": _toasts, "conseil": _tip_panel, "conseil_texte": _tip, "epreuve": _race_panel, "invite": _prompt_panel,
		"cadran": _dash, "alerte": _warn_panel, "carte": minimap}


func set_center(text: String) -> void:
	_center.text = text


## Grand texte sous le haut de l'écran : série de drift.
func set_flash(text: String, color := UIKit.TEXT) -> void:
	_flash.text = text
	_flash.add_theme_color_override("font_color", color)


## Jauge d'essence : part du réservoir, et litres restants.
func set_fuel(share: float, liters := -1.0) -> void:
	_dash.fuel = share
	_dash.fuel_text = "%d %%" % int(ceil(share * 100.0)) if liters < 0.0 else "%d L" % int(ceil(liters))


func set_clock(text: String) -> void:
	_clock.text = text


func set_race(text: String) -> void:
	_race.text = text
	_race_panel.visible = text != ""


## Tableau de bord d'une voiture ; "warnings" : ce qui ne va pas, en toutes lettres.
func set_dash(car: GameCar, warnings := "") -> void:
	_dash.visible = car != null
	_warn_panel.visible = car != null and warnings != ""
	if car == null:
		return
	_dash.speed = car.linear_velocity.length() * 3.6
	_dash.gear = "R" if car.current_gear == -1 else ("N" if car.current_gear == 0 else str(car.current_gear))
	_dash.rpm = car.motor_rpm if car.engine_running else 0.0
	_dash.max_rpm = car.max_rpm
	_dash.temp = car.temperature
	_dash.manual = car.manual_gearbox
	_dash.blink = car.model.blinker
	_dash.blink_on = fmod(Time.get_ticks_msec() / 1000.0, 0.72) < 0.38
	_dash.lamps = {"moteur": car.cond("engine") < 0.35 or not car.engine_running or car.wear.knock > 0.10 or car.wear.smoulder > 0.15, "temperature": car.temperature > 106.0,
		"batterie": car.cond("battery") < 0.2 or car.cond("alternator") < 0.25 or not car.engine_running, "essence": _dash.fuel < 0.13,
		"frein": car.handbrake_input > 0.3 or car.cond("brakes") < 0.4, "feux": car.lights_on}
	_warn.text = warnings


func tip(text: String, who := "Marcel") -> void:
	_tip_queue.append([text, who])


func toast(text: String) -> void:
	var p := UIKit.panel(Color(0.05, 0.06, 0.08, 0.86), 9)
	var l := UIKit.wrapped(text, 16, UIKit.TEXT)
	l.custom_minimum_size.x = 340
	p.add_child(l)
	_toasts.add_child(p)
	if _toasts.get_child_count() > 4:
		_toasts.get_child(0).queue_free()
	var t := p.create_tween()
	t.tween_interval(4.5)
	t.tween_property(p, "modulate:a", 0.0, 0.5)
	t.tween_callback(p.queue_free)


## Le téléphone passe devant les conseils : ils attendent qu'on le range.
func hold_tips(on: bool) -> void:
	_tips_wait = on
	_tip_panel.visible = not on and _tip_time > 0.0


func _process(delta: float) -> void:
	if _tips_wait:
		pass
	elif _tip_time > 0.0:
		_tip_time -= delta
		if _tip_time <= 0.0:
			_tip_panel.visible = false
	elif not _tip_queue.is_empty():
		var next: Array = _tip_queue.pop_front()
		_tip.text = next[0]
		_tip_who.text = (next[1] as String).to_upper()
		_tip_panel.visible = true
		_tip_time = 4.0 + _tip.text.length() * 0.05
	var covered := tip_covers and _tip_panel.visible
	_top_left.visible = not covered
	if tip_covers:
		_toasts.position.y = _top_left.position.y + maxf(130.0, _tip_panel.size.y + 8.0 if covered else 0.0)
