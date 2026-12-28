extends CanvasLayer
## Le taxi appelé du téléphone : quand on est à pied, il dépose devant les lieux utiles contre quelques euros.

const Homes := preload("res://scripts/world/homes.gd")
const TAKE := 5.0                        # prise en charge, puis tant par kilomètre
const PER_KM := 14.0
const PACE := 45.0                       # km/h, pour faire avancer l'horloge
## Où il dépose : [nom, place, cap].
const STOPS := [
	["Garage de Marcel", Vector3(-72.0, 0, 46.0), 0.6],
	["Boulangerie de Paulette", Vector3(-19.8, 0, 43.4), -1.2],
	["Casse de Gérard", Vector3(84.0, 0, 274.0), PI],
	["Relais 107", Vector3(320.0, 0, 431.0), PI],
	["Auto-Pièces 107", Vector3(738.0, 0, -380.0), 0.0],
	["Grandval, place de la République", Vector3(462.0, 0, 211.5), PI],
	["Grandval, tour Horizon", Vector3(476.0, 0, 193.5), 0.0],
	["Grandval, concession automobile", Vector3(647.0, 0, 293.6), PI],
	["Grandval, parc Pasteur", Vector3(560.0, 0, 280.5), PI],
]

var game: Node
var riding := false
var _veil: ColorRect


func setup(owner_: Node) -> void:
	game = owner_
	layer = 40
	_veil = ColorRect.new()
	_veil.color = Color(0, 0, 0, 0)
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)
	_veil.visible = false


func stops() -> Array:
	var out: Array = []
	if game.home() >= 0:
		var plot := Homes.plot(game.home())
		out.append(["Chez toi", Homes.doorstep(game.home()) + plot.basis * Vector3(0, 0, 2.2), plot.basis.get_euler().y + PI])
	return out + STOPS


func fare(to: Vector3) -> int:
	return int(round(TAKE + _km(to) * PER_KM))


func _km(to: Vector3) -> float:
	var me: Vector3 = game.avatar.global_position
	return Vector2(me.x - to.x, me.z - to.z).length() * 1.25 / 1000.0


## Pourquoi il ne vient pas ; vide si tout va bien.
func refusal() -> String:
	if game.driving:
		return "descends d'abord de voiture."
	if game.story != null:
		return "va d'abord au bout de ton arrivée."
	if game.events.active():
		return "pas pendant une épreuve."
	if game.jobs.current != null:
		return "finis d'abord ton boulot."
	return ""


## Le noir entre deux endroits ; l'ascenseur de la tour Horizon s'en sert aussi.
func darken() -> void:
	_veil.visible = true
	await create_tween().tween_property(_veil, "color:a", 1.0, 0.5).finished


func lighten() -> void:
	await create_tween().tween_property(_veil, "color:a", 0.0, 0.6).finished
	_veil.visible = false


func ride(stop: Array) -> void:
	var price := fare(stop[1])
	if riding or refusal() != "" or State.money < price:
		return
	riding = true
	var km := _km(stop[1])
	State.add_money(-price, "Taxi")
	game.hands_off()
	await darken()
	Son.play("porte_ferme", -8.0)
	var at: Vector3 = stop[1]
	game.avatar.global_position = Vector3(at.x, game.world.ground_at(at.x, at.z) + 0.1, at.z)
	game.camera.yaw = stop[2]
	game.camera.snap()
	if not game.online.guest():              # l'heure d'une partie commune appartient à celui qui l'a ouverte
		game.world.weather.set_hour(game.world.weather.hour + km / PACE)
	await get_tree().create_timer(0.7).timeout
	await lighten()
	riding = false
	if game.modal == null:
		game.hands_on()
	game.hud.toast("%s. La course : %d €." % [stop[0], price])
