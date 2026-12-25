extends Service
## Ce que les trois consoles ont en commun. Le portage de Godot livre un module dont le nom et les fonctions ne sont pas publics :
## on écrit la correspondance dans un petit script privé, « pont », qui porte les mêmes noms de fonctions que Service.
## Ce script reste dans le dossier privé du constructeur ; son chemin se règle dans project.godot : rouille/console/pont.

const BRIDGE := "rouille/console/pont"

var module := ""
var _bridge: Object


func available() -> bool:
	var path := str(ProjectSettings.get_setting(BRIDGE, ""))
	if path == "" or not ResourceLoader.exists(path):
		return false
	_bridge = (load(path) as GDScript).new()
	return _bridge != null


func _exit_tree() -> void:
	if _bridge is Node:
		(_bridge as Node).free()


## Le pont fait-il lui-même cette opération ?
func _has(what: String) -> bool:
	return _bridge != null and _bridge.has_method(what)


func player_name() -> String:
	return str(_bridge.call("player_name")) if _has("player_name") else super()


func write(path: String, text: String) -> bool:
	return bool(_bridge.call("write", path, text)) if _has("write") else super(path, text)


func read(path: String) -> String:
	return str(_bridge.call("read", path)) if _has("read") else super(path)


func exists(path: String) -> bool:
	return bool(_bridge.call("exists", path)) if _has("exists") else super(path)


func erase(path: String) -> void:
	if _has("erase"):
		_bridge.call("erase", path)
	else:
		super(path)


func commit(path: String) -> void:
	if _has("commit"):
		_bridge.call("commit", path)


func unlock(id: String) -> void:
	if _has("unlock"):
		_bridge.call("unlock", id)


func progress(id: String, value: int, goal: int) -> void:
	if _has("progress"):
		_bridge.call("progress", id, value, goal)


func can_invite() -> bool:
	return _has("invite")


func invite(code: String) -> void:
	if _has("invite"):
		_bridge.call("invite", code)


func presence(text: String) -> void:
	if _has("presence"):
		_bridge.call("presence", text)


func ask_text(title_: String, text: String, most: int, done: Callable) -> bool:
	return bool(_bridge.call("ask_text", title_, text, most, done)) if _has("ask_text") else false


func sleep() -> void:
	if _has("sleep"):
		_bridge.call("sleep")


func wake() -> void:
	if _has("wake"):
		_bridge.call("wake")
