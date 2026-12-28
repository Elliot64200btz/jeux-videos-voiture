extends Node3D
## Les affaires conclues au téléphone : on sonne chez le vendeur, on paie, la pièce va dans le coffre.
## Surveille aussi ce que le joueur a mis en vente.

const PhoneBook := preload("res://scripts/phone/phone_book.gd")
const Village := preload("res://scripts/jobs/village.gd")
const REACH := 2.2

var game: Node
var _doors: Array = []
var _wait := 0.0


func setup(owner_: Node) -> void:
	game = owner_
	_doors = Village.doors(game.world)


## La porte du vendeur ; personne ne vend depuis une maison où l'on n'ouvre jamais.
func door_of(ad: Dictionary) -> Dictionary:
	var open := _doors.filter(func(d: Dictionary) -> bool: return d["who"][3] != "absent")
	return open[int(ad["door"]) % open.size()]


func address(ad: Dictionary) -> String:
	return Village.address(door_of(ad))


func offer(at: Vector3) -> Array:
	for ad: Dictionary in PhoneBook.book()["deals"]:
		if at.distance_to(door_of(ad)["at"]) < REACH:
			var who: String = door_of(ad)["who"][0]
			if State.money < int(ad["price"]):
				return ["%s attend %d € : il t'en manque %d" % [who, int(ad["price"]), int(ad["price"]) - State.money], _poor]
			return ["Sonner chez %s : %s, %d €" % [who, str(Data.part_label(ad["part"])).to_lower(), int(ad["price"])], _buy.bind(ad)]
	return []


func _poor() -> void:
	Son.play("ui_refus", -6.0, 1.0, "Interface")
	game.hud.toast("Pas assez d'argent. L'annonce t'attend.")


func _buy(ad: Dictionary) -> void:
	(PhoneBook.book()["deals"] as Array).erase(ad)
	State.add_money(-int(ad["price"]), "Annonce : " + str(Data.part_label(ad["part"])))
	State.add_to_inventory(ad["part"])
	Son.play("sonnette", -6.0)
	Son.play("ui_argent", -4.0, 1.0, "Interface")
	game.hud.toast("%s : « Voilà, et bon bricolage ! »  La pièce est dans ton coffre." % door_of(ad)["who"][0])
	game._save()


func markers() -> Array:
	return (PhoneBook.book()["deals"] as Array).map(func(ad: Dictionary) -> Array:
		var at: Vector3 = door_of(ad)["at"]
		return [Vector2(at.x, at.z), Color(0.95, 0.45, 0.58), "Annonce : " + str(Data.part_label(ad["part"])), "€", true])


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or game == null or not game.playing:
		return
	_wait = 3.0
	for s: Dictionary in PhoneBook.settle():
		var part: String = Data.part_label(s["part"])
		game.text_from("Annonces", "Vendu ! %s est parti à %d €." % [part, int(s["price"])] if s["sold"] else
			"Personne n'a voulu de ton annonce à %d € (%s). La pièce est revenue dans ton coffre, essaie moins cher." % [int(s["price"]), part.to_lower()])
