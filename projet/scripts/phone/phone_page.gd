extends RefCounted
## Une appli du téléphone : elle remplit la page, et on la redemande quand quelque chose change.

const Kit := preload("res://scripts/phone/phone_kit.gd")
const PhoneBook := preload("res://scripts/phone/phone_book.gd")

var phone: Modal
var game: Node
var lively := false                      # se redessine chaque seconde


func build(_page: VBoxContainer, _topic: Variant) -> void:
	pass


## « à 240 m », « à 1,3 km ».
func far(at: Vector2) -> String:
	var me: Vector3 = game._player_position()
	var d := Vector2(me.x, me.z).distance_to(at)
	return "%d m" % (int(d / 10.0) * 10) if d < 950.0 else ("%.1f km" % (d / 1000.0)).replace(".", ",")


func guide_to(title: String, at: Vector2) -> void:
	phone.close()
	game._on_place_chosen([title, at])
