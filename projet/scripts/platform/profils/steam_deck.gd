extends Profil
## Steam Deck : écran de 1280 × 800 tenu à 40 cm, manette intégrée, puce à 15 W partagée entre le processeur et l'image.
## Valve demande des textes d'au moins 9 points de haut et en conseille 12 : « smallest » y veille.


func _init() -> void:
	id = "steam_deck"
	title = "Steam Deck"
	quality = Graphics.LIGHT
	qualities = [Graphics.HIGH, Graphics.BALANCED, Graphics.LIGHT, Graphics.MOBILE]
	fps_choices = [60, 40, 30]
	pixels = 1.03e6                      # la définition exacte de son écran
	scale = 0.77
	play = MANETTE
	pad = "deck"
	system_keyboard = false
	smallest = 15
	store = "steam"
	saves_on_sleep = true
