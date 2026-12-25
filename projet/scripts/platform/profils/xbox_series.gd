extends "console.gd"
## Xbox Series X et Series S. La S a moins de mémoire et de puissance : elle part d'un cran plus bas (voir « small »).

var small := false                       # Series S


func _init() -> void:
	super()
	id = "xbox_series"
	title = "Xbox"
	quality = Graphics.ULTRA
	qualities = [Graphics.ULTRA, Graphics.HIGH, Graphics.BALANCED]
	memory = 7000
	pad = "xbox"
	store = "xbox"


## La Series S se reconnaît à son nom de modèle, ou à la balise « profil_xbox_series_s » du préréglage d'export.
func lighter() -> void:
	small = true
	quality = Graphics.BALANCED
	qualities = [Graphics.HIGH, Graphics.BALANCED]
	memory = 5000
	texture_side = 2048
