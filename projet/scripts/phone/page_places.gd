extends "res://scripts/phone/phone_page.gd"
## Carte et taxi : les lieux utiles, le GPS, et une course quand on est à pied.

func build(page: VBoxContainer, _topic: Variant) -> void:
	page.add_child(Kit.action("Ouvrir la grande carte", game._open_map))
	if not game._destination.is_empty():
		page.add_child(Kit.row("GPS : " + str(game._destination[0]), "Touche pour l'arrêter", "", func() -> void:
			game._destination = []
			phone.redraw()))
	var why: String = game.taxi.refusal()
	page.add_child(Kit.title("Où aller ?"))
	if why != "":
		page.add_child(Kit.text("Taxi : " + why, 14, Kit.SOFT))
	for stop: Array in game.taxi.stops():
		var at := Vector2(stop[1].x, stop[1].z)
		var line := HBoxContainer.new()
		var go_ := Kit.row(stop[0], "GPS, à " + far(at), "", guide_to.bind(stop[0], at))
		go_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(go_)
		if why == "":
			var fare: int = game.taxi.fare(stop[1])
			var ride := Kit.action("Taxi\n%d €" % fare, func() -> void:
				phone.close()
				game.taxi.ride(stop), State.money >= fare, Color(0.70, 0.50, 0.02))
			ride.custom_minimum_size.x = 82
			line.add_child(ride)
		page.add_child(line)
