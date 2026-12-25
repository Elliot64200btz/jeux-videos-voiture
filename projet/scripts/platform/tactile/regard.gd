class_name Regard
extends Control
## Tout ce qui n'est pas un bouton : le doigt y tourne la tête du personnage, ou la vue autour de la voiture.

var rig: CameraRig
var _finger := -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _finger < 0:
			_finger = t.index
		elif not t.pressed and t.index == _finger:
			_finger = -1
		accept_event()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _finger and rig != null:
			rig.look_by(d.relative * (1.25 if rig.mode == "foot" else 1.0))
		accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_finger = -1
