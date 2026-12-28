extends "res://scripts/phone/phone_page.gd"
## Dépannage : Marcel vient chercher la voiture.

func build(page: VBoxContainer, _topic: Variant) -> void:
	page.add_child(Kit.bubble("Panne, tonneau, fossé ? J'arrive avec la dépanneuse et je te ramène au garage. C'est 40 €, ou ce qu'il te reste.", false, "Marcel"))
	var why := ""
	if game.events.active():
		why = "Pas pendant une épreuve."
	elif game.story != null:
		why = "Ta voiture n'est pas encore sur la route."
	page.add_child(Kit.action("Appeler la dépanneuse", func() -> void:
		phone.close()
		game._tow(), why == ""))
	if why != "":
		page.add_child(Kit.text(why, 15, Kit.RED))
	page.add_child(Kit.action("Relire les conseils de Marcel", phone.go.bind("messages", "Marcel"), true, Kit.SOFT))
