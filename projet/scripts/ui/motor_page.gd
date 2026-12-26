extends Node
## Une page de l'établi des moteurs (voir motor_bench.gd) : ce qu'elle affiche à gauche, à droite et en bas, et ce qu'elle fait des gestes du joueur.

const Build := preload("res://scripts/motor/motor_build.gd")
const Parts := preload("res://scripts/motor/motor_parts.gd")
const Specs := preload("res://scripts/motor/motor_specs.gd")
const Yard := preload("res://scripts/motor/motor_yard.gd")
const Stand := preload("res://scripts/motor/motor_stand.gd")

const GOOD := Color(0.45, 0.88, 0.45)
const FAIR := Color(0.96, 0.82, 0.30)
const BAD := Color(1.0, 0.45, 0.34)

var bench: Control                       # l'établi : say(), pay(), refresh(), look_at_slot()…
var stand: Stand


func open() -> void:
	pass


func leave() -> void:
	pass


## Remplit les panneaux. foot reste caché tant qu'on n'y met rien.
func fill(_left: VBoxContainer, _right: VBoxContainer, _foot: VBoxContainer) -> void:
	pass


func tick(_delta: float) -> void:
	pass


## Dessin par-dessus la vue.
func draw(_on: Control) -> void:
	pass


## Appui sur la vue. Vrai : la page garde le geste, la caméra ne tourne pas.
func press(_at: Vector2, _down: bool) -> bool:
	return false


## Pièce touchée dans la vue.
func picked(_slot: String) -> void:
	pass


## Un travail est en cours : on ne change pas de page.
func busy() -> bool:
	return false


## Échap : vrai si la page avait quelque chose à annuler.
func cancel() -> bool:
	return false


# --- Petits éléments communs -------------------------------------------------------------------------------------

static func tint_of(cond: float) -> Color:
	return GOOD if cond >= 0.65 else (FAIR if cond >= 0.4 else BAD)


static func money(price: int) -> String:
	return "gratuit" if price == 0 else "%s €" % Shops.spaced(price)


static func title(box: Node, text: String, size := 15) -> Label:
	var l := UIKit.label(text, size, UIKit.ORANGE)
	box.add_child(l)
	return l


## Bouton de liste : texte à gauche, mention à droite.
static func row(box: Node, text: String, tag: String, color: Color, action: Callable, enabled := true, chosen := false, size := 15) -> Button:
	var b := UIKit.button(text, action, enabled, size)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	if chosen:
		b.add_theme_stylebox_override("normal", UIKit.style(Color(0.50, 0.28, 0.06, 0.96), 8, 7))
	var l := UIKit.label(tag, size - 1, color)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_right = -10
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(l)
	box.add_child(b)
	return b


## Rangée de choix exclusifs : [clé, texte]… ; renvoie les boutons.
static func choices(box: Node, all: Array, now: Variant, change: Callable, size := 14, columns := 0) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns if columns > 0 else all.size()
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	box.add_child(grid)
	for c: Array in all:
		var b := UIKit.button(c[1], change.bind(c[0]), c.size() < 3 or bool(c[2]), size)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.custom_minimum_size.x = 60
		if c[0] == now:
			b.add_theme_stylebox_override("normal", UIKit.style(Color(0.50, 0.28, 0.06, 0.96), 8, 7))
		grid.add_child(b)
	return grid


## Ligne de réglage : nom, valeur, curseur.
static func slider(box: Node, name_: String, low: float, high: float, step: float, value: float, write: Callable, change: Callable) -> HSlider:
	var line := HBoxContainer.new()
	box.add_child(line)
	var l := UIKit.label(name_, 14, UIKit.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(l)
	var v := UIKit.label(write.call(value), 14, UIKit.ORANGE)
	line.add_child(v)
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = step
	s.value = value
	s.custom_minimum_size.y = 22
	s.value_changed.connect(func(to: float) -> void:
		v.text = write.call(to)
		change.call(to))
	box.add_child(s)
	return s
