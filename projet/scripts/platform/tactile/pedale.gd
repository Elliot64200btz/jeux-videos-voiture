class_name Pedale
extends Touche
## Pédale d'accélérateur ou de frein : en haut on appuie à fond, plus bas on dose.

var force := 0.0


func _init(of_action: String) -> void:
	super(of_action)
	square = 22.0


func _down(at: Vector2) -> void:
	_move(at)


func _move(at: Vector2) -> void:
	force = clampf(remap(at.y, size.y * 0.55, size.y, 1.0, 0.35), 0.35, 1.0)
	Input.action_press(action, force)
	queue_redraw()


func release(inside := false) -> void:
	force = 0.0
	super(inside)


func _draw() -> void:
	super()
	if force > 0.0:
		var tall := (size.y - 16.0) * force
		draw_rect(Rect2(8.0, size.y - 8.0 - tall, 6.0, tall), Color(1, 1, 1, 0.85))
