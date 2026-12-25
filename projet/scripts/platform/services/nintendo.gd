extends "console.gd"
## Nintendo (Switch et Switch 2) : point de branchement.
## Les fonctions du constructeur sont couvertes par son accord de confidentialité : elles ne sont pas écrites ici. Le portage de Godot
## les fournit sous la forme d'un module ; on relie chacune à la nôtre dans « pont » (voir outils/plateformes/consoles.md).


func _init() -> void:
	module = "Nintendo"


func title() -> String:
	return "le compte Nintendo"
