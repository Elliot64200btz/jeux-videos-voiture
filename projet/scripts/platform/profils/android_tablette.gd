extends "ipad.gd"
## Tablette Android.


func _init() -> void:
	super()
	id = "android_tablette"
	title = "tablette"
	quality = Graphics.MOBILE
	pixels = 1.6e6
	memory = 1600
	texture_side = 1024
	margins = Vector4(0.0, 0.03, 0.0, 0.03)
	store = "local"
	screen = Vector2i(2560, 1600)
