extends "iphone.gd"
## iPad tenu en largeur. Écran de référence pour les essais : 2360 × 1640, soit 1180 × 820 points Apple.


func _init() -> void:
	super()
	id = "ipad"
	title = "iPad"
	quality = Graphics.LIGHT
	pixels = 2.0e6
	shadow_map = 2048
	shadow_reach = 60.0
	far_detail = 900.0
	memory = 2200
	texture_side = 2048
	density = 2.0
	smallest = 14
	margins = Vector4(0.0, 24.0 / 820.0, 0.0, 20.0 / 820.0)
	screen = Vector2i(2360, 1640)
