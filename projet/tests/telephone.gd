extends "res://tests/boulots.gd"
## Le téléphone : chaque appli s'ouvre, les annonces s'achètent et se vendent, le taxi dépose sur du sol libre,
## les messages et le relevé restent dans la partie, et un ami passe d'un numéro à une conversation.

const Phone := preload("res://scripts/phone/phone.gd")
const PhoneBook := preload("res://scripts/phone/phone_book.gd")
const FriendPost := preload("res://scripts/phone/friend_post.gd")
const PhotoMode := preload("res://scripts/phone/photo_mode.gd")
const Faux := preload("res://tests/faux_courrier.gd")


func _ready() -> void:
	OS.set_environment("RG_RENDEZVOUS", "http://127.0.0.1:8094")
	DirAccess.remove_absolute("user://amis.json")
	DirAccess.remove_absolute("user://amis_lea.json")
	var faux := Faux.new()
	faux.port = 8094
	add_child(faux)
	await begin("user://test_telephone.json")
	main.story = null
	await pages()
	await ads()
	await sales()
	await rides()
	await wheel()
	kept()
	await friends()
	print("--- %d échec(s) ---" % failures)
	OS.kill(OS.get_process_id())


func phone() -> Phone:
	return main.modal as Phone


func press_text(start: String) -> bool:
	for b: Button in main.modal.find_children("*", "Button", true, false):
		if b.disabled:
			continue
		var words := b.text
		for l: Label in b.find_children("*", "Label", true, false):
			words += l.text + " "
		if words.begins_with(start):
			b.pressed.emit()
			await wait(0.2)
			return true
	check("bouton « %s » trouvé" % start, false)
	return false


func open(app: String) -> void:
	main.open_phone(app)
	await wait(0.15)


func pages() -> void:
	main.avatar.global_position = Vector3(-60, 0.2, 48)
	await wait(0.3)
	await tap("phone")
	await wait(0.2)
	check("la touche ouvre le téléphone", phone() != null)
	check("il regarde son téléphone", main.avatar.body.gesture_kind == "telephone", main.avatar.body.gesture_kind)
	check("les amis le savent", main.doing() == "telephone")
	check("le jeu continue", not get_tree().paused)
	for id: String in Phone.APPS:
		phone().go(id)
		await wait(0.1)
		check("appli %s : une page remplie" % id, phone().content.get_child_count() > 0)
	phone().back()
	await wait(0.1)
	check("retour à l'accueil du téléphone", phone().app == "")
	await tap("phone")
	await wait(0.2)
	check("la même touche le range", main.modal == null and main.avatar.enabled and main.avatar.body.gesture_kind == "")


func ads() -> void:
	State.money = 5000
	var list := PhoneBook.ads()
	check("six annonces par jour", list.size() == PhoneBook.ADS, list.size())
	check("les mêmes toute la journée", JSON.stringify(list) == JSON.stringify(PhoneBook.ads()))
	check("moins cher que neuf", list.all(func(a: Dictionary) -> bool: return int(a["price"]) < int(a["new"]) or int(a["price"]) <= 5))
	await open("annonces")
	phone().go("annonces", list[0])
	await wait(0.1)
	await press_text("Je passe la chercher")
	check("l'annonce est réservée", PhoneBook.ads().size() == PhoneBook.ADS - 1 and (PhoneBook.book()["deals"] as Array).size() == 1)
	var ad: Dictionary = PhoneBook.book()["deals"][0]
	main.avatar.global_position = main.deals.door_of(ad)["at"] + Vector3.UP * 0.1
	await wait(0.5)
	var had := State.inventory.size()
	var before := State.money
	await tap("interact")
	await wait(0.3)
	check("payée et rangée dans le coffre", State.inventory.size() == had + 1 and State.money == before - int(ad["price"]), State.money - before)
	check("inscrite au relevé", str(PhoneBook.book()["money"][-1][0]).begins_with("Annonce"))


func sales() -> void:
	var had := State.inventory.size()
	await open("annonces")
	phone().go("annonces", had - 1)
	await wait(0.1)
	await press_text("Prix d'ami")
	check("la pièce quitte le coffre", State.inventory.size() == had - 1)
	var before := State.money
	var sale: Dictionary = PhoneBook.book()["sales"][0]
	sale["at"] = PhoneBook.hour() - 0.1
	await wait(3.6)
	check("vendue, et l'argent arrive", State.money == before + int(sale["price"]) and (PhoneBook.book()["sales"] as Array).is_empty(), State.money - before)
	check("un message prévient", PhoneBook.unread() > 0)
	phone().close()
	await wait(0.2)


func rides() -> void:
	for stop: Array in main.taxi.stops():
		var price: int = main.taxi.fare(stop[1])
		var before := State.money
		await main.taxi.ride(stop)
		await wait(0.4)
		var at: Vector3 = main.avatar.global_position
		var off := Vector2(at.x - stop[1].x, at.z - stop[1].z).length()
		check("taxi : %s" % stop[0], off < 0.6 and absf(at.y - main.world.ground_at(at.x, at.z)) < 0.3 and State.money == before - price, "%d €, à %.2f m, hauteur %.2f" % [price, off, at.y])
		var from := at
		var touch: Tactile = Plateforme.touch if is_instance_valid(Plateforme.touch) else null
		if touch != null:
			touch._stick.way = Vector2(0, -1)              # au doigt, une touche simulée serait relâchée aussitôt
		hold("move_forward", true)
		await wait(0.7)
		if touch != null:
			touch._stick.way = Vector2.ZERO
		release_all()
		check("on peut marcher en descendant", main.avatar.global_position.distance_to(from) > 0.6, main.avatar.global_position.distance_to(from))
	State.money = 1
	await main.taxi.ride(main.taxi.STOPS[2])
	check("pas de taxi sans argent", State.money == 1)
	State.money = 900


func wheel() -> void:
	main._reset_car()
	main._set_driving(true)
	await wait(0.6)
	main.car.linear_velocity = -main.car.global_basis.z * 9.0
	main.open_phone()
	check("pas de téléphone en roulant", main.modal == null)
	main.car.linear_velocity = Vector3.ZERO
	await wait(0.4)
	main.car.linear_velocity = Vector3.ZERO
	main.open_phone()
	check("à l'arrêt, oui", phone() != null)
	main.modal.close()
	await wait(0.2)
	main._set_driving(false)
	await wait(0.3)
	main._open_modal(PhotoMode.new(main))
	await wait(0.2)
	check("l'appareil photo cache l'affichage", not main.hud.visible)
	main.modal.close()
	await wait(0.2)
	check("puis le rend", main.hud.visible)


func kept() -> void:
	var texts: int = (PhoneBook.book()["texts"] as Array).size()
	var lines: int = (PhoneBook.book()["money"] as Array).size()
	State.save_game()
	State.phone = {}
	State.load_game()
	check("messages et relevé enregistrés avec la partie", (PhoneBook.book()["texts"] as Array).size() == texts and (PhoneBook.book()["money"] as Array).size() == lines and texts > 0 and lines > 0, "%d, %d" % [texts, lines])
	State.phone = {"texts": 4, "money": "x"}
	check("un téléphone abîmé repart à neuf", PhoneBook.ads().size() == PhoneBook.ADS and PhoneBook.threads().is_empty())
	for i in 30:
		State.add_money(-1, "Essence")
	check("le plein tient sur une ligne", (PhoneBook.book()["money"] as Array).size() == 1 and int(PhoneBook.book()["money"][0][1]) == -30)
	JobBook.next_day()
	check("un coup de feu par jour", JobBook.rush() in JobBook.ORDER)


func until(what: Callable, most: float) -> bool:
	var end := Time.get_ticks_msec() + int(most * 1000.0)
	while not what.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	return what.call()


func friends() -> void:
	main.set_player_name("Moi")
	var lea := FriendPost.new()
	lea.file = "user://amis_lea.json"
	lea.pseudo = "Léa"
	lea.watched = true
	add_child(lea)
	lea.wake()
	await open("amis")
	await press_text("Créer mon numéro")
	check("les deux numéros sont prêts", await until(func() -> bool: return main.courier.awake() and lea.awake(), 60.0))
	main.courier.ask(lea.number)
	lea._poll = 0.0
	check("Léa reçoit la demande", await until(func() -> bool: return lea.asks.size() == 1, 30.0))
	if lea.asks.is_empty():
		return
	lea.accept(lea.asks[0].number)
	check("elle apparaît dans ma liste", await until(func() -> bool: return main.courier.friends.size() == 1, 40.0))
	lea.write(main.courier.number, "On roule ce soir ?")
	check("son message arrive", await until(func() -> bool: return main.courier.waiting() == 1, 40.0))
	await open("messages")
	await press_text("Léa")
	await wait(0.3)
	check("lu en l'ouvrant", main.courier.waiting() == 0)
	phone().drafts["a " + lea.number] = "J'arrive !"
	phone().redraw()
	await wait(0.2)
	await press_text("Envoyer")
	check("ma réponse part", await until(func() -> bool: return lea.waiting() == 1, 40.0))
