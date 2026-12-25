extends "console.gd"
## PlayStation 4 : une machine de 2013. L'image est allégée et tourne à 30 images par seconde.


func _init() -> void:
	super()
	id = "ps4"
	title = "PS4"
	quality = Graphics.LIGHT
	qualities = [Graphics.BALANCED, Graphics.LIGHT]
	fps = 30
	fps_choices = [30]
	pixels = 2.07e6
	memory = 3600
	texture_side = 2048
	pad = "playstation"
	store = "playstation"
