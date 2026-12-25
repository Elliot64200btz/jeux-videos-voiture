extends Profil
## Ce que toutes les consoles ont en commun : une télévision regardée de loin, une manette et rien d'autre, un compte joueur,
## et une machine qui ferme elle-même le jeu.


func _init() -> void:
	family = "console"
	play = MANETTE
	pad_only = true
	system_keyboard = false
	zoom = 1.2                           # on lit à trois mètres
	smallest = 16
	margins = Vector4(0.035, 0.035, 0.035, 0.035)     # certaines télévisions rognent les bords
	can_quit = false
	music = ""
	lan = false                          # le jeu en réseau d'une console passe par le service du constructeur
	updates = false
	saves_on_sleep = true
	screen = Vector2i(1920, 1080)
