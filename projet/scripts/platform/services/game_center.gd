extends Service
## Game Center d'Apple, par le module officiel « GameCenter » des godot-ios-plugins (à compiler sur un Mac : voir outils/plateformes/iphone.md).
## Sans lui, le jeu compte les succès lui-même.

var _center: Object
var _open := false


func available() -> bool:
	if not Engine.has_singleton("GameCenter"):
		return false
	_center = Engine.get_singleton("GameCenter")
	return true


func _ready() -> void:
	_center.call("authenticate")


func title() -> String:
	return "Game Center"


## Le module répond par une file de messages, relevée une fois par image.
func _process(_delta: float) -> void:
	while int(_center.call("get_pending_event_count")) > 0:
		var event: Dictionary = _center.call("pop_pending_event")
		if event.get("type", "") == "authentication":
			_open = event.get("result", "") == "ok"
			account_changed.emit()


func unlock(id: String) -> void:
	progress(id, 1, 1)


func progress(id: String, value: int, goal: int) -> void:
	if _open:
		_center.call("award_achievement", {"name": id, "progress": 100.0 * value / maxi(1, goal), "show_completion_banner": true})
