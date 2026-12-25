extends "console.gd"
## Nintendo Switch : tenue en main (1280 × 720) ou posée devant la télévision (1920 × 1080). C'est la plus petite machine de la
## liste : image « Mobile » à 30 images par seconde. Le bouton A, à droite, valide ; B, en bas, annule.


func _init() -> void:
	super()
	id = "switch"
	title = "Switch"
	quality = Graphics.MOBILE
	qualities = [Graphics.MOBILE]
	fps = 30
	fps_choices = [30]
	pixels = 0.92e6
	scale = 0.75
	upscale = Viewport.SCALING_3D_MODE_BILINEAR
	msaa = Viewport.MSAA_DISABLED
	shadow_map = 1024
	shadow_reach = 40.0
	far_detail = 640.0
	probes = false
	memory = 2400
	texture_side = 1024
	pad = "nintendo"
	swap = true
	zoom = 1.25                          # la même taille convient à l'écran de la console et à la télévision
	store = "nintendo"
	screen = Vector2i(1280, 720)
