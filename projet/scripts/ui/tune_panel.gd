class_name TunePanel
extends VBoxContainer
## Onglet « Réglages moteur » de l'atelier : quelques vis, ce qu'elles changent, et l'avis de Marcel.

const Gearbox := preload("res://scripts/car/gearbox.gd")
const WORDS := {
	"mix": ["Essence dans le mélange", "Un rien de plus : il tire mieux et chauffe moins, mais il boit. Trop : fumée noire, bougies noyées. Pas assez : il économise, puis il chauffe, pétarade et casse."],
	"spark": ["Avance à l'allumage", "Le moment où part l'étincelle. Un peu plus tôt : plus de force. Trop tôt : il cliquette, et un moteur qui cliquette se détruit. Trop tard : mou et brûlant."],
	"boost": ["Pression du turbo", "L'air poussé dans le moteur. Plus de pression, plus de force… et de chaleur. Seulement avec un moteur en bonne santé et un peu plus d'essence."],
	"limit": ["Limiteur de régime", "Là où l'on coupe les gaz. Plus haut : il pousse plus longtemps mais s'use vite. Plus bas : il vivra vieux."],
}
const GOOD := Color(0.55, 0.85, 0.50)
const BAD := Color(1.0, 0.42, 0.30)

var car: GameCar
var _changed := Callable()
var _values := {}
var _forecast: Label
var _danger: Label
var _opinion: Label
var _box: VBoxContainer
var _box_buttons: VBoxContainer


func setup(of: GameCar, changed: Callable) -> void:
	car = of
	_changed = changed
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 5)
	_gearbox()
	if not car.has_part("engine"):
		add_child(UIKit.wrapped("Pas de moteur sous le capot : rien à régler.", 15))
		return
	if car.slots["engine"].has("build"):
		add_child(UIKit.wrapped("Ce moteur vient de l'établi : c'est là qu'on le règle, courbe par courbe. Sors-le de la voiture, page « Moteurs ».", 15))
		return
	for key: String in WORDS:
		if key == "boost" and not car.has_part("turbo"):
			continue
		_row(key)
	_forecast = UIKit.wrapped("", 15, UIKit.TEXT)
	add_child(_forecast)
	_danger = UIKit.wrapped("", 15, UIKit.TEXT)
	add_child(_danger)
	_opinion = UIKit.wrapped("", 15, UIKit.ORANGE)
	add_child(_opinion)
	add_child(UIKit.button("Remettre comme à l'usine", _reset, true, 15))
	_show()


## Embrayage et boîte : ce que donne le moteur, ce qu'elle tient, et de quoi la changer.
func _gearbox() -> void:
	_box = VBoxContainer.new()
	add_child(_box)
	_box_buttons = VBoxContainer.new()
	add_child(_box_buttons)
	_show_gearbox()


func _show_gearbox() -> void:
	for c: Node in _box.get_children() + _box_buttons.get_children():
		c.queue_free()
	var lvl := Gearbox.level(car.look)
	var health := Gearbox.cond(car.look)
	_box.add_child(UIKit.label("Embrayage et boîte de vitesses", 15, UIKit.ORANGE))
	_box.add_child(UIKit.wrapped("Boîte %s, %s : elle tient %d Nm. Ton moteur en donne %d." % [Gearbox.LEVELS[lvl][0],
		"cassée" if health <= 0.0 else "%d %%" % ceili(health * 100.0), roundi(Gearbox.holds(car.info, lvl)), roundi(Gearbox.given(car)) if car.has_part("engine") else 0], 15, UIKit.TEXT))
	_box.add_child(UIKit.wrapped("Marcel : « %s »" % Gearbox.opinion(car), 15, UIKit.ORANGE))
	for k in Gearbox.LEVELS.size():
		if k == lvl and health > 0.97:
			continue
		var cost := Gearbox.price(car.info, k)
		_box_buttons.add_child(UIKit.button("Monter une boîte %s (tient %d Nm) : %s €" % [Gearbox.LEVELS[k][0], roundi(Gearbox.holds(car.info, k)), Shops.spaced(cost)],
			_change_gearbox.bind(k, cost), State.money >= cost, 15))


func _change_gearbox(lvl: int, cost: int) -> void:
	if State.money < cost:
		return
	State.add_money(-cost, "Boîte de vitesses %s" % Gearbox.LEVELS[lvl][0])
	Gearbox.fit(car.look, lvl)
	car.retune()
	Son.play("cliquet", -6.0)
	_show_gearbox()
	if _changed.is_valid():
		_changed.call()


func _row(key: String) -> void:
	var line := HBoxContainer.new()
	add_child(line)
	var title := UIKit.label(WORDS[key][0], 15, UIKit.ORANGE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(title)
	_values[key] = UIKit.label("", 15, UIKit.TEXT)
	line.add_child(_values[key])
	var s := HSlider.new()
	s.min_value = EngineWear.RANGE[key][0]
	s.max_value = EngineWear.RANGE[key][1]
	s.step = EngineWear.RANGE[key][2]
	s.value = EngineWear.tune(car.look, key)
	s.custom_minimum_size.y = 24
	s.value_changed.connect(_turn.bind(key))
	s.set_meta("reglage", key)
	add_child(s)
	add_child(UIKit.wrapped(WORDS[key][1], 13))


func _turn(value: float, key: String) -> void:
	var all: Dictionary = (car.look.get("tune", {}) as Dictionary).duplicate()
	all[key] = value
	car.look["tune"] = all
	car.retune()
	_show()


func _reset() -> void:
	car.look["tune"] = {}
	for s: Node in get_children():
		if s is HSlider:
			(s as HSlider).set_value_no_signal(0.0)
	car.retune()
	Son.play("cliquet", -8.0)
	_show()


static func value_text(info: Dictionary, look: Dictionary, key: String) -> String:
	var v := EngineWear.tune(look, key)
	if key == "limit":
		return "%s tr/min" % Shops.spaced(int(EngineWear.rev_limit(info, look)))
	if absf(v) < 0.001:
		return "comme à l'usine"
	match key:
		"mix":
			return "%+d %%" % int(v)
		"spark":
			return "%+d°" % int(v)
	return ("%+.2f bar" % v).replace(".", ",")


func _show() -> void:
	for key: String in _values:
		(_values[key] as Label).text = value_text(car.info, car.look, key)
	var f := EngineWear.forecast(car.info, car.slots, car.look)
	_forecast.text = "Force %+d %%   ·   essence %+d %%   ·   chaleur %+d °C   ·   usure ×%s" % [roundi(f["power"]), roundi(f["thirst"]), roundi(f["heat"]),
		("%.1f" % float(f["wear"])).replace(".", ",")]
	var risk: float = f["risk"]
	_danger.text = "Danger : " + ("aucun" if risk < 0.06 else ("faible" if risk < 0.25 else ("sérieux" if risk < 0.55 else "il va casser ou prendre feu")))
	_danger.add_theme_color_override("font_color", GOOD.lerp(BAD, clampf(risk * 1.7, 0.0, 1.0)))
	_opinion.text = "Marcel : « %s »" % EngineWear.opinion(car.info, car.slots, car.look)
	if _changed.is_valid():
		_changed.call()
