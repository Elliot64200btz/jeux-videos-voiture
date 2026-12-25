class_name Service
extends Node
## Ce que chaque boutique ou console fait à sa façon : compte, sauvegardes, succès, invitations, clavier, veille.
## Cette version « locale » marche partout, sans compte ni Internet. Les autres fichiers du dossier (Steam, Game Center, PlayStation,
## Xbox, Nintendo) la complètent : ce qu'ils ne savent pas faire retombe ici.

signal invited(code: String)             # un ami a invité le joueur : code de sa partie
signal account_changed

const FILES := {"steam": "res://scripts/platform/services/steam.gd", "game_center": "res://scripts/platform/services/game_center.gd",
	"playstation": "res://scripts/platform/services/playstation.gd", "xbox": "res://scripts/platform/services/xbox.gd",
	"nintendo": "res://scripts/platform/services/nintendo.gd"}


## Le service d'une boutique s'il répond, sinon la version locale.
static func pick(store: String) -> Service:
	if FILES.has(store):
		var wanted: Service = (load(FILES[store]) as GDScript).new()
		if wanted.available():
			return wanted
		wanted.free()
	return Service.new()


## Le service est-il là ? (sa bibliothèque est installée et la boutique est lancée)
func available() -> bool:
	return true


func title() -> String:
	return "cette machine"


## La boutique installe-t-elle elle-même les mises à jour ? Le jeu ne s'en occupe alors pas.
func updates() -> bool:
	return false


# --- Compte ------------------------------------------------------------------------------------------

## Nom du joueur sur son compte, "" s'il n'y en a pas : le jeu garde alors celui qu'il a tapé.
func player_name() -> String:
	return ""


# --- Sauvegardes ---------------------------------------------------------------------------------------

## Écrit la partie sans jamais risquer de la perdre : d'abord un fichier provisoire, puis l'échange ; la précédente est gardée à côté.
func write(path: String, text: String) -> bool:
	var file := FileAccess.open(path + ".neuf", FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	var good := file.get_error() == OK
	file.close()
	if not good:
		return false
	if _whole(path):
		DirAccess.copy_absolute(path, path + ".avant")
	if DirAccess.rename_absolute(path + ".neuf", path) != OK:
		return false
	commit(path)
	return true


## Un enregistrement complet finit par une accolade : une coupure de courant laisse un fichier vide ou tronqué.
func _whole(path: String) -> bool:
	return FileAccess.file_exists(path) and FileAccess.get_file_as_string(path).strip_edges().ends_with("}")


## Relit la partie ; si le dernier enregistrement a été coupé net, on reprend le précédent.
func read(path: String) -> String:
	for one: String in [path, path + ".avant"]:
		if _whole(one):
			return FileAccess.get_file_as_string(one)
	return "{}"


func exists(path: String) -> bool:
	return FileAccess.file_exists(path)


func erase(path: String) -> void:
	for end in ["", ".avant", ".neuf"]:
		if FileAccess.file_exists(path + end):
			DirAccess.remove_absolute(path + end)


## Appelée après chaque enregistrement : une console demande de valider l'écriture, une boutique de l'envoyer en ligne.
func commit(_path: String) -> void:
	pass


# --- Succès ----------------------------------------------------------------------------------------------

## Un succès vient d'être gagné ; le jeu l'a déjà noté chez lui.
func unlock(_id: String) -> void:
	pass


## Avancement d'un succès qui se compte.
func progress(_id: String, _value: int, _goal: int) -> void:
	pass


# --- Amis --------------------------------------------------------------------------------------------------

## La boutique sait-elle envoyer une invitation ? Sinon le jeu montre le code à donner soi-même.
func can_invite() -> bool:
	return false


func invite(_code: String) -> void:
	pass


## Ce que les amis lisent à côté du nom du joueur.
func presence(_text: String) -> void:
	pass


# --- Clavier et veille ----------------------------------------------------------------------------------------

## Clavier de la machine. Renvoie faux s'il n'y en a pas : le jeu affiche le sien. done reçoit le texte tapé.
func ask_text(_title: String, _text: String, _most: int, _done: Callable) -> bool:
	return false


func sleep() -> void:
	pass


func wake() -> void:
	pass
