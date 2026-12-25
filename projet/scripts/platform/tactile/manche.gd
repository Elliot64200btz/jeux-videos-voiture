class_name Manche
extends Touche
## Manette virtuelle, à pied : elle se place sous le pouce, où qu'il se pose sur la moitié gauche. Poussée à fond, on court.

var way := Vector2.ZERO                  # direction demandée ; longueur 1 : au bout de la course
var home := Vector2.ZERO                 # place au repos
var reach := 70.0
var running := false

var _center := Vector2.ZERO


func _init() -> void:
	super("run")
	action = ""


func _down(at: Vector2) -> void:
	_center = at.clamp(Vector2(reach, reach), size - Vector2(reach, reach) * 0.6)
	_move(at)


func _move(at: Vector2) -> void:
	var pull := (at - _center) / reach
	if pull.length() > 1.35:                 # le pouce s'éloigne : la manette le suit
		_center = at - pull.normalized() * reach * 1.35
	way = pull.limit_length(1.0)
	running = pull.length() > 1.12
	queue_redraw()


func release(inside := false) -> void:
	way = Vector2.ZERO
	running = false
	super(inside)


func _draw() -> void:
	var c := _center if held() else home
	draw_circle(c, reach * 1.12, Color(BACK, 0.42 if held() else 0.28))
	draw_arc(c, reach * 1.12, 0.0, TAU, 56, Color(UIKit.ORANGE, 0.8) if running else EDGE, 3.0 if running else 2.0, true)
	draw_circle(c + way * reach * 0.75, reach * 0.46, Color(UIKit.ORANGE, 0.75) if held() else Color(1, 1, 1, 0.30))
	if not held() or running:
		picture(icon, c + way * reach * 0.75, reach * 0.62, Color(1, 1, 1, 0.92))
