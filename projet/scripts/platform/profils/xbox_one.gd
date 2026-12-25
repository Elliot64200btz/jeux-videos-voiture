extends "console.gd"
## Xbox One : même génération que la PS4, un peu moins puissante.


func _init() -> void:
	super()
	id = "xbox_one"
	title = "Xbox"
	quality = Graphics.LIGHT
	qualities = [Graphics.LIGHT, Graphics.MOBILE]
	fps = 30
	fps_choices = [30]
	pixels = 1.44e6
	memory = 3400
	texture_side = 2048
	pad = "xbox"
	store = "xbox"
