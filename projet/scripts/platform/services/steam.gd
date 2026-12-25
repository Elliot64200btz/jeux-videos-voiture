extends Service
## Steam, par la bibliothèque libre GodotSteam (elle n'est pas livrée avec le jeu : voir outils/plateformes/steam/LISEZMOI.md).
## Sans elle, ou sans Steam lancé, le jeu garde sa version locale : rien d'autre ne change.

const SETTING := "rouille/steam/identifiant"   # numéro donné par Steam, à écrire dans project.godot

var _steam: Object


func available() -> bool:
	if not Engine.has_singleton("Steam"):
		return false
	_steam = Engine.get_singleton("Steam")
	var id := int(ProjectSettings.get_setting(SETTING, 0))
	if id == 0:
		return false
	var answer: Dictionary = _steam.call("steamInitEx", id, true)
	return int(answer.get("status", 1)) == 0


func _ready() -> void:
	if _steam.has_signal("join_requested"):
		_steam.connect("join_requested", _on_join_requested)


func title() -> String:
	return "Steam"


func updates() -> bool:
	return true


func player_name() -> String:
	return str(_steam.call("getPersonaName"))


func unlock(id: String) -> void:
	_steam.call("setAchievement", id)
	_steam.call("storeStats")


func progress(id: String, value: int, goal: int) -> void:
	if value > 0 and value < goal and value % maxi(1, goal / 4) == 0:
		_steam.call("indicateAchievementProgress", id, value, goal)


func can_invite() -> bool:
	return true


## Ouvre la liste d'amis de Steam ; l'invitation porte le code de la partie.
func invite(code: String) -> void:
	_steam.call("setRichPresence", "connect", "+rejoindre " + code)
	_steam.call("activateGameOverlayInviteDialogConnectString", "+rejoindre " + code)


func _on_join_requested(_friend: int, connect_string: String) -> void:
	invited.emit(connect_string.trim_prefix("+rejoindre ").strip_edges())


func presence(text: String) -> void:
	_steam.call("setRichPresence", "status", text)


## Clavier flottant de Steam, sur le Steam Deck : il tape dans la ligne choisie, comme un vrai clavier.
func ask_text(_title: String, _text: String, _most: int, _done: Callable) -> bool:
	return false
