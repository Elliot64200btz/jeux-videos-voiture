extends "res://scripts/phone/phone_page.gd"
## Météo : maintenant, ensuite, et ce que ça change au volant.

const ROAD := {"clair": "Route sèche : ça accroche.", "voile": "Route sèche : ça accroche.", "couvert": "Route sèche, mais garde un œil au ciel.",
	"pluie": "Route mouillée : freine plus tôt, et doucement en virage.", "orage": "Route très mouillée : ce n'est pas le jour pour un record.",
	"brouillard": "On n'y voit pas loin : allume tes phares et ralentis."}


func build(page: VBoxContainer, _topic: Variant) -> void:
	var sky: Weather = game.world.weather
	var c := Kit.card()
	c.add_child(Kit.text("Maintenant", 14, Kit.SOFT))
	c.add_child(UIKit.label(sky.label(), 30, Kit.INK))
	c.add_child(Kit.text(ROAD.get(sky.kind, ""), 16))
	page.add_child(c.get_parent())
	var next := Kit.card()
	next.add_child(Kit.text("Ensuite", 14, Kit.SOFT))
	if sky.led:
		next.add_child(Kit.text("Le ciel suit celui de l'ami qui a ouvert la partie.", 16))
	else:
		next.add_child(UIKit.label(Weather.KINDS[sky.next]["name"], 24, Kit.INK))
		next.add_child(Kit.text("vers %s. %s" % [JobBook.clock(snappedf(sky.change_hour(), 0.25)), ROAD.get(sky.next, "")], 16))
	page.add_child(next.get_parent())
	var night := Kit.card()
	night.add_child(Kit.text("Il fait nuit : les phares sont obligatoires." if sky.sun_height() < 0.0 else "Il fait jour. Les phares restent utiles sous la pluie et au crépuscule.", 16))
	page.add_child(night.get_parent())
