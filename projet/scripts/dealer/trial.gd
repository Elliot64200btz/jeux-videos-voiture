extends Node
## Essai d'une voiture qui n'est pas à soi (concession, particulier). La mienne attend au garage de la sauvegarde :
## si le jeu se ferme en plein essai, State.give_back la rend au chargement suivant.

const LONG := 300.0                      # secondes
const EXCESS := 900                      # le plus qu'on fait payer pour la casse

var game: Node
var _left := 0.0
var _title := ""
var _report := Callable()                # reçoit le prix des dégâts
var _worth := 0.0
var _mine: ParkedCar                     # ma voiture, restée garée
var _feet: Transform3D
var _moving := false                     # fondu en cours
var _shown := -1


func setup(owner_: Node) -> void:
	game = owner_


func active() -> bool:
	return not State.trial.is_empty() or _moving


## entry : la voiture prêtée ; where : où elle attend ; feet : où l'on se retrouve à pied au retour.
func begin(entry: Dictionary, title: String, where: Transform3D, feet: Transform3D, report: Callable) -> void:
	if active() or game.driving:
		return
	_moving = true
	_title = title
	_report = report
	_feet = feet
	_left = LONG
	_shown = -1
	_worth = State.car_value(entry)
	game.hands_off()
	await game.taxi.darken()
	var at: Transform3D = game.car.global_transform
	State.trial = {"index": State.garage.size(), "at": [at.origin.x, at.origin.y, at.origin.z, at.basis.get_euler().y]}
	State.garage.append(entry)
	game.change_car(State.garage.size() - 1, where)
	var kept: Dictionary = State.garage[-1]
	_mine = ParkedCar.new()
	add_child(_mine)
	_mine.setup(kept["car_id"], kept["slots"], State.entry_look(kept), kept["impacts"])
	_mine.global_transform = at
	game.hands_on()
	await game.taxi.lighten()
	_moving = false
	game.hud.toast("À toi ! Reviens ici, ou appuie sur %s pour finir l'essai." % Controls.label("enter"))


func _process(delta: float) -> void:
	if State.trial.is_empty() or _moving or get_tree().paused:
		return
	_left -= delta
	var s := maxi(0, int(ceil(_left)))
	if s != _shown:
		_shown = s
		game.hud.set_objective("Essai : %s. Encore %d min %02d." % [_title, s / 60, s % 60])
	if _left <= 0.0:
		finish()


## Ce que propose la touche d'action pendant l'essai.
func offer() -> Array:
	if _moving or game.car.global_position.distance_to(_feet.origin) > 22.0 or game.car.linear_velocity.length() > 2.0:
		return ["", Callable()]
	return ["Rendre la voiture", finish]


func finish() -> void:
	if _moving or State.trial.is_empty():
		return
	_moving = true
	game.hands_off()
	await game.taxi.darken()
	var back: Array = State.trial["at"]
	var index := int(State.trial["index"])
	if is_instance_valid(_mine):
		_mine.queue_free()
	game.change_car(index, Transform3D(Basis(Vector3.UP, float(back[3])), Vector3(back[0], float(back[1]) + 0.05, back[2])))
	var lent: Dictionary = State.garage[index]
	State.garage.remove_at(index)
	State.trial = {}
	game._set_driving(false)
	game.avatar.global_position = _feet.origin
	game.avatar.body.rotation.y = _feet.basis.get_euler().y
	game.camera.yaw = _feet.basis.get_euler().y
	game.camera.snap()
	game._save()
	game._update_objective()
	game.hands_on()
	await game.taxi.lighten()
	_moving = false
	_report.call(damage(_worth, lent))


## Dégâts à payer, à la dizaine : les petites rayures sont offertes.
static func damage(before: float, entry: Dictionary) -> int:
	var hurt := before - State.car_value(entry) + 60.0 * (entry["impacts"] as Array).size()
	return 0 if hurt < 50.0 else mini(EXCESS, int(hurt / 10.0) * 10)
