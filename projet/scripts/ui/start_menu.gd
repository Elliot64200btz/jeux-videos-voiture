class_name StartMenu
extends CanvasLayer
## Écran d'accueil : ma partie, ou le choix d'une épave pour en commencer une.

signal selection_changed(car_id: String, look: Dictionary)      # car_id vide : la voiture de ma partie
signal new_game(car_id: String, look: Dictionary)
signal resume_game
signal with_friends(car_id: String, look: Dictionary)
signal quit_game
signal edit_person(look: Dictionary)
signal person_changed(look: Dictionary)  # le personnage de ma partie, à enregistrer
signal watch_film

var updater: Updater
var mine := false                        # une partie est chargée : l'accueil montre ma voiture et mon personnage
var car_id := "citadine"                 # épave de la prochaine partie
var look := {"gender": 0, "skin": 1, "eyes": 0, "hair": 1, "hair_style": 0, "outfit": 0, "top": 0, "bottom": 0,
	"brows": 0, "beard": 0, "glasses": 0, "shapes": {}}

var _panel: PanelContainer
var _desc: Label
var _car_buttons := {}
var _mine_button: Button
var _own := false                        # c'est ma voiture qui est montrée, pas une épave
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
		box.add_child(UIKit.button("Jouer avec des amis", func(): with_friends.emit(car_id, look), true, 18))
		_mine_button = UIKit.button("Ma voiture : %s" % Data.CARS[State.car_id]["name"], show_mine, true, 16)
		_mine_button.toggle_mode = true
		box.add_child(_mine_button)
		box.add_child(UIKit.button("Mon personnage : visage, silhouette, tenue", _edit, true, 16))
		box.add_child(HSeparator.new())
	box.add_child(UIKit.label("Recommencer avec une épave" if mine else "Ta première épave", 21))
	for id in Data.CARS:
		if not Data.CARS[id].get("start", false):
			continue
		var b := UIKit.button(Data.CARS[id]["name"], _select_car.bind(id), true, 18)
		b.toggle_mode = true
		box.add_child(b)
		_car_buttons[id] = b
	_desc = UIKit.wrapped("")
	_desc.custom_minimum_size.y = 84
	box.add_child(_desc)
	if not mine:
		box.add_child(UIKit.label("Ton personnage", 21))
		box.add_child(UIKit.button("Créer mon personnage : visage, silhouette, tenue", _edit, true, 17))
		box.add_child(HSeparator.new())
	_new_button = UIKit.button("Nouvelle partie", _new_pressed, true, 22)
	box.add_child(_new_button)
	if not mine:
		box.add_child(UIKit.button("Commencer avec des amis", func(): with_friends.emit(car_id, look), true, 18))
	if _first == null:
		_first = _new_button
	_first.grab_focus.call_deferred()
	box.add_child(UIKit.button("Revoir le film d'ouverture", func(): watch_film.emit(), true, 15))
	if Plateforme.profile.can_quit:
		box.add_child(UIKit.button("Quitter", func(): quit_game.emit(), true, 15))
	if mine:
		show_mine()
	else:
		_select_car(car_id)
	if updater != null:
		_card = UpdateCard.new(updater)
		add_child(_card)
		var buttons: Array[Button] = []
		for b: Button in box.find_children("*", "Button", true, false):
			buttons.append(b)
		_card.reach_from(buttons, _first)


func _edit() -> void:
	_panel.visible = false
	if _card != null:
		_card.away = true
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
	selection_changed.emit("" if _own else car_id, look)


## Ma voiture, telle que je l'ai laissée.
func show_mine() -> void:
	_own = true
	_press("")
	_confirm = false
	Plateforme.write(_new_button, "Nouvelle partie")
	_desc.text = "Choisis une épave pour la voir.\nTon personnage te suit ; ton argent, tes pièces et tes voitures repartent de zéro."
	selection_changed.emit("", look)


func _press(id: String) -> void:
	for other in _car_buttons:
		_car_buttons[other].set_pressed_no_signal(other == id)
	if _mine_button != null:
		_mine_button.set_pressed_no_signal(id == "")


func _select_car(id: String) -> void:
	car_id = id
	_own = false
	_press(id)
	var info: Dictionary = Data.CARS[id]
	_desc.text = "%s · %d ch neuve\nChiffres repris de la %s.\n%s" % [info["kind"], info["power"], info["from"], info["desc"]]
	selection_changed.emit(car_id, look)


func _new_pressed() -> void:
	if State.has_save() and not _confirm:
		_confirm = true
		if _own:                             # montrer ce qu'on s'apprête à prendre
			_select_car(car_id)
		Plateforme.write(_new_button, "Effacer l'ancienne partie ? Clique encore")
		return
	new_game.emit(car_id, look)
