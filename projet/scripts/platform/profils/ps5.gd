extends "console.gd"
## PlayStation 5.


func _init() -> void:
	super()
	id = "ps5"
	title = "PS5"
	quality = Graphics.ULTRA
	qualities = [Graphics.ULTRA, Graphics.HIGH]
	memory = 9000
	pad = "playstation"
	store = "playstation"
