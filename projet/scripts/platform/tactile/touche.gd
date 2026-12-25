class_name Touche
extends Control
## Bouton rond de l'écran tactile. Chaque doigt est suivi séparément : on peut accélérer, tourner et klaxonner en même temps.

signal tapped

const BACK := Color(0.05, 0.06, 0.08, 0.50)
const EDGE := Color(1, 1, 1, 0.34)

var action := ""                         # action du jeu tenue tant que le doigt appuie
var icon := ""
var sticky := false                      # un appui allume, un autre éteint
var lit := false
var square := 0.0                        # rayon des coins ; 0 : bouton rond

var _finger := -1


func _init(of_action: String, picture := "", hold := true) -> void:
	action = of_action if hold else ""
	icon = Dessins.icon(picture if picture != "" else Plateforme.ON_SCREEN.get(of_action, "agir"))
	if not hold and of_action != "":
		tapped.connect(Plateforme.tap.bind(of_action))


func held() -> bool:
	return _finger >= 0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _finger < 0:
			_finger = t.index
			_down(t.position)
		elif not t.pressed and t.index == _finger:
			release(Rect2(Vector2.ZERO, size).grow(30.0).has_point(t.position))
		accept_event()
	elif event is InputEventScreenDrag:
		if (event as InputEventScreenDrag).index == _finger:
			_move((event as InputEventScreenDrag).position)
		accept_event()


func _down(_at: Vector2) -> void:
	if sticky:
		lit = not lit
	if action != "":
		Input.action_press(action)
	queue_redraw()


func _move(_at: Vector2) -> void:
	pass


## Le doigt se lève (ou les commandes disparaissent sous lui) : inside, il est resté sur le bouton.
func release(inside := false) -> void:
	if _finger < 0:
		return
	_finger = -1
	if action != "":
		Input.action_release(action)
	queue_redraw()
	if inside:
		tapped.emit()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		release()


func _draw() -> void:
	var on := held() or lit
	var fill := Color(UIKit.ORANGE, 0.62) if on else BACK
	if square > 0.0:
		var box := UIKit.style(fill, int(square), 0)
		box.set_border_width_all(2)
		box.border_color = EDGE
		draw_style_box(box, Rect2(Vector2.ZERO, size))
	else:
		draw_circle(size * 0.5, size.x * 0.5, fill)
		draw_arc(size * 0.5, size.x * 0.5 - 1.0, 0.0, TAU, 48, EDGE, 2.0, true)
	picture(icon, size * 0.5, minf(size.x, size.y) * 0.62, Color(1, 1, 1, 0.94))


## Un pictogramme centré sur un point.
func picture(text: String, at: Vector2, tall: float, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var px := int(tall * 0.82)
	if px <= 0:
		return                               # pas encore de taille : l'écran n'est pas rangé
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	draw_string(font, at + Vector2(-wide * 0.5, px * 0.357), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
