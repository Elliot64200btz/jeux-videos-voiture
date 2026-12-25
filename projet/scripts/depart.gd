extends Node
## Ouvre les fichiers de données avant tout le reste du jeu :
##   jeu.pck                  le code et ce qui a changé depuis la dernière grosse livraison (lancé par l'icône) ;
##   donnees.pck              à côté du programme : les images et les modèles déjà installés, qui passent après ;
##   correctif-<version>.pck  facultatif, à côté de donnees.pck : une retouche, pour les essais et la vidéo de présentation ;
##   user://maj/maj-….pck     les mises à jour que le jeu a téléchargées (updater.gd), dans l'ordre, devant tout le monde.
## Sans ces fichiers (dossier du projet), rien ne change.
## Ce script est lu avant les mises à jour, qui ne peuvent donc pas le changer. Il ne doit citer aucun autre script du jeu :
## c'est l'ancienne version de ce script-là qui resterait en mémoire.

const SEEN := "user://pret.txt"
const UPDATES := "user://maj/"
const LIST := UPDATES + "liste.cfg"
const TRIES := 2                         # lancements ratés de suite avant d'écarter la dernière mise à jour

## Programme auquel s'ajoutent les mises à jour légères. Il change quand une mise à jour ne peut plus être légère.
var base: String = ProjectSettings.get_setting("rouille/maj/base", "")
## Version contenue dans le programme installé.
var own: String = ProjectSettings.get_setting("application/config/version")
## Version affichée, mises à jour comprises.
var version := own
## Mises à jour ouvertes, de la plus ancienne à la plus récente : {"version", "sha256"}.
var packs: Array[Dictionary] = []
## Mise à jour écartée à ce lancement : le jeu n'arrivait plus à l'accueil avec elle.
var dropped := ""
## Vrai tant que ce programme n'a jamais affiché le menu sur cet ordinateur.
var first_time := true
## Vrai au premier lancement qui suit une mise à jour légère.
var fresh := false

var _shown := 0


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var folder := OS.get_environment("RG_DOSSIER")
	if folder == "":
		folder = _find()
	if folder != "":
		if FileAccess.file_exists(folder + "/donnees.pck") and not ProjectSettings.load_resource_pack(folder + "/donnees.pck", false):
			push_error("données illisibles : " + folder)
		var fix := folder + "/correctif-%s.pck" % own
		if FileAccess.file_exists(fix) and not ProjectSettings.load_resource_pack(fix, true):
			push_error("correctif illisible : " + fix)
	if not FileAccess.file_exists("res://project.godot"):
		_open_updates()
	version = (load("res://scripts/game_version.gd") as GDScript).get_script_constant_map()["NUMBER"]
	var seen := FileAccess.get_file_as_string(SEEN).strip_edges().split("\n") if FileAccess.file_exists(SEEN) else PackedStringArray([""])
	first_time = seen[0] != own
	fresh = not first_time and version != (seen[1] if seen.size() > 1 else own)


## Dossier du jeu : le premier, en remontant depuis le programme, qui contient les données
## (dans une application Mac d'un seul tenant, elles sont dans Contents/Resources).
func _find() -> String:
	var folder := OS.get_executable_path().get_base_dir()
	for i in 6:
		if FileAccess.file_exists(folder + "/donnees.pck"):
			return folder
		if FileAccess.file_exists(folder + "/Resources/donnees.pck"):
			return folder + "/Resources"
		if folder.get_base_dir() == folder:
			break
		folder = folder.get_base_dir()
	return ""


# --- Mises à jour téléchargées ------------------------------------------------------------------------

## Ouvre les mises à jour. Une mise à jour ratée ne doit jamais empêcher de jouer : si le jeu n'est pas arrivé à l'accueil les
## deux dernières fois, la plus récente est écartée.
func _open_updates() -> void:
	var list := ConfigFile.new()
	if list.load(LIST) != OK:
		return
	var wanted := tidy(list.get_value("maj", "paquets", [])).filter(func(p: Dictionary) -> bool: return newer(p["version"], own))
	var tries := int(str(list.get_value("maj", "essais", 0)))
	if str(list.get_value("maj", "base", "")) != base:
		wanted.clear()                       # un tout nouveau programme est installé : les anciens paquets ne servent plus
		tries = 0
	elif tries >= TRIES and not wanted.is_empty():
		var bad: Dictionary = wanted.pop_back()
		dropped = bad["version"]
		list.set_value("maj", "ecartee", bad["sha256"])
		tries = 0
	for pack in wanted:
		if not ProjectSettings.load_resource_pack(UPDATES + file_of(pack), true):
			push_error("mise à jour illisible : " + file_of(pack))
			break                            # chacune complète la précédente : la suite ne vaut rien sans elle
		packs.append(pack)
	var kept := packs.map(file_of)
	for file in DirAccess.get_files_at(UPDATES):
		if file.begins_with("maj-") and not kept.has(file):
			DirAccess.remove_absolute(UPDATES + file)
	if DisplayServer.get_name() != "headless" and not packs.is_empty():
		tries += 1
	list.set_value("maj", "base", base)
	list.set_value("maj", "paquets", packs)
	list.set_value("maj", "essais", tries)
	list.save(LIST)


## Le nom d'une mise à jour sur le disque. Une partie de l'empreinte en fait partie : deux envois différents ne se marchent pas dessus.
func file_of(pack: Dictionary) -> String:
	return "maj-%s-%s.pck" % [pack["version"], str(pack["sha256"]).left(8)]


## Une liste de mises à jour, relue sans lui faire confiance : elle vient d'un fichier ou d'Internet, et sert à fabriquer des noms de fichiers.
func tidy(raw: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not raw is Array:
		return out
	var number := RegEx.create_from_string("^\\d{1,4}(\\.\\d{1,4}){1,3}$")
	var digest := RegEx.create_from_string("^[0-9a-f]{64}$")
	for item: Variant in raw:
		if not item is Dictionary or number.search(str(item.get("version"))) == null or digest.search(str(item.get("sha256"))) == null:
			break
		out.append({"version": str(item["version"]), "sha256": str(item["sha256"])})
	return out


## Vrai si la version « a » est plus récente que « b ».
func newer(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in maxi(x.size(), y.size()):
		var gap := (int(x[i]) if i < x.size() else 0) - (int(y[i]) if i < y.size() else 0)
		if gap != 0:
			return gap > 0
	return false


## Le menu est à l'écran depuis une seconde : ce lancement est réussi, et le prochain n'aura plus rien à préparer.
func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path != "res://main.tscn" or DisplayServer.get_name() == "headless":
		return
	_shown += 1
	if _shown < 60:
		return
	set_process(false)
	if first_time or fresh:
		var file := FileAccess.open(SEEN, FileAccess.WRITE)
		if file != null:
			file.store_string(own + "\n" + version)
	if not packs.is_empty():
		var list := ConfigFile.new()
		if list.load(LIST) == OK:
			list.set_value("maj", "essais", 0)
			list.save(LIST)
