class_name StartMenu
extends CanvasLayer
## Écran d'accueil : ma partie, ou une nouvelle, qui commence par la création du personnage.

signal selection_changed(car_id: String, look: Dictionary)      # car_id vide : la voiture de ma partie
signal new_game(look: Dictionary)
signal resume_game
signal with_friends(look: Dictionary)
signal other_game
signal quit_game
signal edit_person(look: Dictionary)
signal person_changed(look: Dictionary)  # le personnage de ma partie, à enregistrer
signal watch_film

var updater: Updater
var mine := false                        # une partie est chargée : l'accueil montre ma voiture et mon personnage
var car_id := "citadine"                 # épave montrée quand il n'y a pas encore de partie
var look := {"gender": 0, "skin": 1, "eyes": 0, "hair": 1, "hair_style": 0, "outfit": 0, "top": 0, "bottom": 0,
	"brows": 0, "beard": 0, "glasses": 0, "shapes": {}}

var _panel: PanelContainer
var _desc: Label
var _first: Button
var _new_button: Button
var _confirm := false
var _card: UpdateCard


func _ready() -> void:
	_panel = UIKit.panel(Color(0.045, 0.055, 0.075, 0.9), 24)
	_panel.position = Retouche.corner(28, 24)
	add_child(_panel)
	var box := Retouche.column(_panel, 420)
	box.add_theme_constant_override("separation", 8)
	box.add_child(CineTitle.plate(420))
	box.add_child(UIKit.label("Version %s · titre provisoire" % Depart.version, 14, UIKit.MUTED))
	if RenderingServer.get_current_rendering_method() == "gl_compatibility" and DisplayServer.get_name() != "headless":
		box.add_child(UIKit.wrapped("Cette carte graphique, ou son pilote, est trop ancienne pour le jeu : l'image sera incomplète. Essaie d'abord de mettre à jour le pilote.", 15, UIKit.ORANGE))

	if mine:
		look = State.character.duplicate(true)
		_first = UIKit.button("▶  Continuer ma partie", func(): resume_game.emit(), true, 22)
		box.add_child(_first)
		box.add_child(UIKit.button("Jouer avec des amis", func(): with_friends.emit(look), true, 18))
		box.add_child(UIKit.label("Ma voiture : %s" % Data.CARS[State.car_id]["name"], 16, UIKit.MUTED))
		box.add_child(UIKit.button("Mon personnage : visage, silhouette, tenue", _edit, true, 16))
		box.add_child(HSeparator.new())
	_desc = UIKit.wrapped("")
	var other := State.other_game() if mine else {}
	if not other.is_empty():
		box.add_child(UIKit.button("Changer de partie : %s, %d €" % [other["car"], other["money"]], func(): other_game.emit(), true, 16))
	_desc.text = ("Ta partie actuelle sera gardée de côté." if other.is_empty() else "Elle remplacera la partie mise de côté (%s, %d €)." % [other["car"], other["money"]]) if mine else \
		"Tu arrives en taxi avec 800 € en poche et les clés de la maison de ta grand-mère. Il te faut une voiture… et le taxi connaît une casse."
	if not mine:
		box.add_child(_desc)
	_new_button = UIKit.button("Nouvelle partie" if mine else "▶  Nouvelle partie : créer mon personnage", _new_pressed, true, 18 if mine else 22)
	box.add_child(_new_button)
	if mine:
		box.add_child(_desc)
	else:
		box.add_child(UIKit.button("Commencer avec des amis", func(): _away(); with_friends.emit(look), true, 18))
	if _first == null:
		_first = _new_button
	_first.grab_focus.call_deferred()
	box.add_child(UIKit.button("Revoir le film d'ouverture", func(): watch_film.emit(), true, 15))
	if Plateforme.profile.can_quit:
		box.add_child(UIKit.button("Quitter", func(): quit_game.emit(), true, 15))
	selection_changed.emit("" if mine else car_id, look)
	if updater != null:
		_card = UpdateCard.new(updater)
		add_child(_card)
		var buttons: Array[Button] = []
		for b: Button in box.find_children("*", "Button", true, false):
			buttons.append(b)
		_card.reach_from(buttons, _first)


func _edit() -> void:
	_away()
	edit_person.emit(look)


## Retour de l'éditeur de personnage.
func set_look(edited: Dictionary) -> void:
	look = edited
	_panel.visible = true
	if _card != null:
		_card.away = false
	_first.grab_focus.call_deferred()
	if mine:
		person_changed.emit(look)
	selection_changed.emit("" if mine else car_id, look)


func _new_pressed() -> void:
	if State.has_save() and not _confirm:
		_confirm = true
		Plateforme.write(_new_button, "Recommencer une partie ? Clique encore")
		return
	_away()
	new_game.emit(look)


## Laisse la place à l'éditeur de personnage.
func _away() -> void:
	_panel.visible = false
	if _card != null:
		_card.away = true
