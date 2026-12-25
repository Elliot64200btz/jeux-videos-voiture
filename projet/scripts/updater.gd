class_name Updater
extends Node
## Mises à jour : regarde sur Internet s'il en existe une, la télécharge, la vérifie et la range ; Depart l'ouvre au lancement suivant.
## Les petites s'installent toutes seules, sauf si le joueur préfère qu'on lui demande (menu pause). Rien de lui n'est envoyé : ce ne
## sont que des téléchargements.
##   maj.json             les mises à jour publiées pour un programme donné, de la plus ancienne à la plus récente ;
##   maj-<version>.pck    ce qui a changé depuis la précédente.
## Fabrication et envoi : outils/dev/maj.py.

signal changed                           # l'état ou l'avancement a changé

enum {NOTHING, OFFER, LOADING, READY, FAILED, TOO_BIG}

const PLACE := "https://raw.githubusercontent.com/Elliot64200btz/jeux-videos-voiture/main/mises_a_jour/"
const PAGE := "https://github.com/Elliot64200btz/jeux-videos-voiture"
const BIGGEST := 100 * 1048576           # l'hébergeur refuse les fichiers plus gros
const SMALL := 30 * 1048576              # au-delà, on demande toujours : le joueur est peut-être sur la connexion de son téléphone
const PAUSES: Array[float] = [0.0, 20.0, 120.0]      # secondes avant chaque demande de la liste, tant que personne ne répond

var state := NOTHING
var latest := ""                         # version proposée
var news := PackedStringArray()          # ce qu'elle apporte, avec les mises à jour sautées
var weight := 0                          # octets à télécharger
var trouble := ""                        # pourquoi ça n'a pas marché, en français
var alone := false                       # installe les petites sans demander (réglage du joueur)
var heard := false                       # la liste est arrivée, ou on a renoncé jusqu'au prochain lancement

var _place := PLACE
var _wanted: Array[Dictionary] = []      # la liste complète une fois à jour
var _todo: Array[Dictionary] = []        # ce qu'il reste à télécharger : {"version", "sha256", "size"}
var _done := 0
var _request: HTTPRequest
var _shown := -1


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


## Y a-t-il du nouveau ? Sans Internet, il ne se passe rien. RG_MAJ : une autre adresse, pour les essais.
func check() -> void:
	var other := OS.get_environment("RG_MAJ")
	if other != "":
		_place = other
	elif FileAccess.file_exists("res://project.godot") or not Plateforme.profile.updates or Plateforme.service.updates():
		return
	_ask()


## Demande la liste. Au lancement, le monde se construit pendant la première image : elle peut durer plus que tout le délai accordé à
## la réponse, et la question ne partirait jamais. On attend donc que le jeu soit fluide ; et si personne ne répond (le Wi-Fi se
## réveille), on redemande un peu plus tard.
func _ask() -> void:
	for pause in PAUSES:
		if pause > 0.0:
			await get_tree().create_timer(pause).timeout
		await _calm()
		var ask := HTTPRequest.new()
		ask.timeout = 12.0
		ask.body_size_limit = 262144
		add_child(ask)
		var answer: Array = [HTTPRequest.RESULT_CANT_CONNECT]
		if ask.request(_place + "maj.json") == OK:
			answer = await ask.request_completed
		ask.queue_free()
		if answer[0] == HTTPRequest.RESULT_SUCCESS:
			var text := JSON.new()
			if answer[1] == 200 and text.parse((answer[3] as PackedByteArray).get_string_from_utf8()) == OK:
				read(text.data)
			break
	heard = true


## Dix images de suite de moins d'une demi-seconde, ou quarante images sur un ordinateur très lent.
func _calm() -> void:
	var quick := 0
	for i in 40:
		var before := Time.get_ticks_msec()
		await get_tree().process_frame
		quick = quick + 1 if Time.get_ticks_msec() - before < 500 else 0
		if quick >= 10:
			return


## Compare la liste publiée à ce qui est installé.
func read(list: Variant) -> void:
	if not list is Dictionary:
		return
	var target := str(list.get("base", ""))
	if target != Depart.base:
		if Depart.newer(target, Depart.base):
			latest = target
			_go(TOO_BIG)
		return
	# un programme refait depuis contient déjà les premières
	var rows: Array = (list["paquets"] as Array).filter(func(row: Variant) -> bool: return row is Dictionary and Depart.newer(str(row.get("version")), Depart.own)) if list.get("paquets") is Array else []
	_wanted = Depart.tidy(rows)
	var same := 0
	while same < mini(_wanted.size(), Depart.packs.size()) and _wanted[same]["sha256"] == Depart.packs[same]["sha256"]:
		same += 1
	if same == _wanted.size():
		if Depart.packs.size() > same:       # la dernière avait un défaut et a été retirée : on revient en arrière au prochain lancement
			_store()
		return
	var last: Dictionary = _wanted.back()
	if last["sha256"] == _refused():
		return
	latest = last["version"]
	for i in range(same, _wanted.size()):
		var row: Dictionary = rows[i]
		var size := clampi(int(str(row.get("taille", 0))), 0, BIGGEST)
		_todo.append({"version": _wanted[i]["version"], "sha256": _wanted[i]["sha256"], "size": size})
		weight += size
		if row.get("nouveau") is Array:
			for line: Variant in row["nouveau"]:
				if news.size() < 30:
					news.append(str(line).left(200))
	if alone and weight <= SMALL:
		state = OFFER
		install()
	else:
		_go(OFFER)


## « 4 Mo »
static func megabytes(bytes: int) -> String:
	return "moins de 1 Mo" if bytes < 1048576 else "%d Mo" % ceili(bytes / 1048576.0)


# --- Téléchargement -----------------------------------------------------------------------------------

func install() -> void:
	if state != OFFER and state != FAILED:
		return
	DirAccess.make_dir_recursive_absolute(Depart.UPDATES)
	var disk := DirAccess.open(Depart.UPDATES)
	if disk == null or disk.get_space_left() < weight * 2:
		_fail("Il n'y a plus assez de place sur le disque.")
		return
	_done = 0
	_go(LOADING)
	set_process(true)
	_next()


func _next() -> void:
	if _todo.is_empty():
		set_process(false)
		if _store():
			_go(READY)
		else:
			_fail("Le disque refuse d'enregistrer.")
		return
	if _request != null:
		_request.queue_free()
	_request = HTTPRequest.new()
	_request.use_threads = true
	_request.body_size_limit = BIGGEST
	_request.download_file = _part()
	add_child(_request)
	_request.request_completed.connect(_on_pack, CONNECT_ONE_SHOT)
	if _request.request(_place + "maj-%s.pck" % _todo[0]["version"]) != OK:
		_fail("La connexion ne répond pas.")


func _part() -> String:
	return Depart.UPDATES + "en_cours.part"


func _on_pack(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	var pack: Dictionary = _todo[0]
	_request.download_file = ""
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail("La connexion s'est coupée.")
	elif FileAccess.get_sha256(_part()) != pack["sha256"]:
		_fail("Le fichier est arrivé abîmé.")
	elif DirAccess.rename_absolute(_part(), Depart.UPDATES + Depart.file_of(pack)) != OK:
		_fail("Le disque refuse d'enregistrer.")
	else:
		_done += int(pack["size"])
		_todo.pop_front()
		_next()


func _fail(why: String) -> void:
	set_process(false)
	DirAccess.remove_absolute(_part())
	trouble = why
	weight = 0
	for pack in _todo:                       # ce qui est déjà rangé n'est pas à reprendre
		weight += int(pack["size"])
	_go(FAILED)


## Enregistre la liste que Depart ouvrira au prochain lancement.
func _store() -> bool:
	DirAccess.make_dir_recursive_absolute(Depart.UPDATES)
	var list := ConfigFile.new()
	list.load(Depart.LIST)
	list.set_value("maj", "base", Depart.base)
	list.set_value("maj", "paquets", _wanted)
	list.set_value("maj", "essais", 0)
	list.set_value("maj", "nouveau", {"version": latest, "lignes": news})
	return list.save(Depart.LIST) == OK


## Ce qu'apporte la mise à jour ouverte à ce lancement pour la première fois ; vide les autres fois.
static func fresh_news() -> PackedStringArray:
	var list := ConfigFile.new()
	if not Depart.fresh or list.load(Depart.LIST) != OK:
		return PackedStringArray()
	var kept: Variant = list.get_value("maj", "nouveau", {})
	if not kept is Dictionary or str(kept.get("version")) != Depart.version or not kept.get("lignes") is PackedStringArray:
		return PackedStringArray()
	return kept["lignes"]


## La mise à jour que Depart a écartée : inutile de la proposer de nouveau.
func _refused() -> String:
	var list := ConfigFile.new()
	return str(list.get_value("maj", "ecartee", "")) if list.load(Depart.LIST) == OK else ""


## Avancement, de 0 à 100.
func percent() -> int:
	var now := _done + (_request.get_downloaded_bytes() if _request != null else 0)
	return clampi(int(100.0 * now / maxi(weight, 1)), 0, 100)


func _process(_delta: float) -> void:
	if percent() != _shown:
		_shown = percent()
		changed.emit()


func _go(next: int) -> void:
	state = next
	changed.emit()


## Ferme le jeu et le rouvre, mis à jour.
func restart() -> void:
	OS.set_restart_on_exit(true, OS.get_cmdline_args())
	get_tree().quit()
