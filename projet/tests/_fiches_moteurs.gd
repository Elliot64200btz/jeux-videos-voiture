extends Node
## Range les fiches des moteurs dans un fichier lisible par outils/moteurs_pieces.py : godot … _fiches_moteurs.tscn -- <fichier.json>

const Specs := preload("res://scripts/motor/motor_specs.gd")


func _ready() -> void:
	var out := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	out.store_string(JSON.stringify({"moteurs": Specs.ENGINES, "ordre": Specs.ORDER}, " "))
	out.close()
	print("%d fiches" % Specs.ENGINES.size())
	get_tree().quit()
