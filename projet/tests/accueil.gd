extends "res://tests/input.gd"
## L'accueil montre la voiture et le personnage de ma partie ; regarder une épave ou se changer n'abîme pas la partie.
## godot --headless --fixed-fps 60 --path . res://tests/accueil.tscn

const SAVE := "user://essai_accueil.json"
const GREEN := Color("1f7a3c")


func saved() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(SAVE))


func words() -> String:
	return str(main._menu._new_button.text)


## Clique sur le bouton de l'accueil dont le texte contient ces mots.
func click(text: String) -> void:
	for b: Button in main._menu.find_children("*", "Button", true, false):
		if text in b.text:
			b.pressed.emit()
			await wait(0.3)
			return
	check("bouton « %s »" % text, false)


func open() -> void:
	get_tree().change_scene_to_file("res://main.tscn")
	await wait(1.0)
	main = get_tree().current_scene


## La voiture verte sans capot et Inès, bien reconnaissables.
func is_mine(label: String) -> void:
	var c: GameCar = main._preview
	check(label + " : ma voiture", c.car_id == "kompakt" and (c.look["paint"] as Color).is_equal_approx(GREEN) and c.slots["hood"] == null and c.slots["trunk"] != null,
		"%s %s" % [c.car_id, (c.look["paint"] as Color).to_html(false)])
	check(label + " : mon personnage", main._preview_person.body._gender == "female" and int(main._menu.look["hair_style"]) == 7)


func is_wreck(label: String, id: String) -> void:
	check(label, main._preview.car_id == id and main._preview.slots["headlight_r"] == null and not (main._preview.look["paint"] as Color).is_equal_approx(GREEN), main._preview.car_id)


func _run() -> void:
	get_tree().current_scene = null
	State.save_path = SAVE
	Plateforme.service.erase(SAVE)
	print("--- sans partie")
	await open()
	is_wreck("une épave à choisir", "citadine")
	check("aucune partie annoncée", not main._menu.mine and main._menu._mine_button == null)

	print("--- avec une partie")
	State.new_game("citadine", Humanoid.known("Inès"))
	var car := State.used_car("kompakt", 0.9)
	car["slots"]["hood"] = null
	State.unpack_car(car)
	State.paint = GREEN
	State.money = 4321
	State.garage = [State.used_car("fourgon", 0.6)]
	State.save_game()
	State.car_id = "berline"                 # comme au lancement du jeu : rien n'est encore chargé
	State.character = {"gender": 0}
	State.garage = []
	var before := FileAccess.get_file_as_string(SAVE)
	await open()
	is_mine("en arrivant")
	await click("Castel Régence")
	is_wreck("l'épave cliquée apparaît", "berline")
	await click("Ma voiture")
	is_mine("en revenant")
	await click("Nouvelle partie")
	check("« Nouvelle partie » montre l'épave et demande confirmation", main._preview.car_id == "berline" and "Effacer" in words(), words())
	await click("Ma voiture")
	check("revenir à ma voiture annule la demande", "Nouvelle partie" in words(), words())
	check("la partie n'a pas bougé d'un octet", FileAccess.get_file_as_string(SAVE) == before)

	print("--- changer de tenue à l'accueil")
	await click("Mon personnage")
	var editor: CharacterEditor = main._modal_layer.get_child(-1)
	editor.look["top"] = 3
	editor._finish()
	await wait(0.3)
	is_mine("après l'éditeur")
	var d := saved()
	check("la nouvelle tenue est enregistrée, le reste est intact", int(d["character"]["top"]) == 3 and int(d["money"]) == 4321 and d["car"]["car_id"] == "kompakt"
		and d["car"]["slots"]["hood"] == null and (d["garage"] as Array).size() == 1)

	print("--- jouer, puis revenir à l'accueil")
	await click("Continuer")
	check("la partie reprend avec elle", main.playing and main.car.car_id == "kompakt" and State.money == 4321 and int(State.character["top"]) == 3 and State.garage.size() == 1)
	check("l'aperçu a disparu", main._preview == null and main._preview_person == null)
	State.car_transform = []
	main._back_to_menu()
	await wait(2.0)
	main = get_tree().current_scene
	check("l'accueil est revenu", main._menu != null and not main.playing)
	is_mine("au retour")

	print("--- recommencer")
	await click("Castel Régence")
	await click("Nouvelle partie")
	await click("Effacer")
	check("la nouvelle partie part de l'épave", main.playing and main.car.car_id == "berline" and State.money == 300 and State.garage.is_empty() and State.slots["headlight_r"] == null)
	check("avec mon personnage", int(State.character["gender"]) == 1 and int(State.character["top"]) == 3)
	Plateforme.service.erase(SAVE)
	print("--- %d échec(s) ---" % failures)
	OS.kill(OS.get_process_id())
