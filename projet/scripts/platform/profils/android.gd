extends "iphone.gd"
## Téléphone Android. Les écrans changent d'une marque à l'autre : la vraie zone libre est lue sur l'appareil.


func _init() -> void:
	super()
	id = "android"
	title = "téléphone"
	pixels = 1.0e6
	memory = 1200
	density = 2.75
	margins = Vector4(0.045, 0.0, 0.045, 0.03)
	store = "local"
	screen = Vector2i(2400, 1080)
