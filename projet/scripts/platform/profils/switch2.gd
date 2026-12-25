extends "switch.gd"
## Nintendo Switch 2 : les mêmes commandes que la Switch, avec plus de puissance.


func _init() -> void:
	super()
	id = "switch2"
	title = "Switch 2"
	quality = Graphics.LIGHT
	qualities = [Graphics.BALANCED, Graphics.LIGHT, Graphics.MOBILE]
	fps = 60
	fps_choices = [60, 30]
	pixels = 2.07e6
	shadow_map = 2048
	shadow_reach = 60.0
	far_detail = 900.0
	memory = 6000
	texture_side = 2048
	screen = Vector2i(1920, 1080)
