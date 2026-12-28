extends Job
## Base des boulots en voiture : trajets, chocs, douceur de conduite et paiement au kilomètre. On travaille avec sa propre
## voiture : si elle tombe en panne, le boulot attend, l'heure tourne.

const PACE := 13.5                        # m/s, allure tranquille pour calculer l'heure promise
const ROUND := 1.3                        # la route n'est jamais droite

var calm := 1.0                           # ce que pense le passager, ou l'état du chargement : 1 parfait, 0 désastre
var watch := false                        # compte-t-on les secousses en ce moment ?
var said := ""
var _before := Vector3.ZERO
var _pull := 0.0
var _car: GameCar


func begin() -> void:
	wheels = true
	reach = 0.0
	_listen()


func _listen() -> void:
	if _car == game.car:
		return
	if is_instance_valid(_car) and _car.impact.is_connected(_on_impact):
		_car.impact.disconnect(_on_impact)
	_car = game.car
	_car.impact.connect(_on_impact)
	_before = _car.linear_velocity


func tick(delta: float) -> void:
	_listen()
	var now := _car.linear_velocity
	var push := (now - _before) / maxf(delta, 0.004)
	_before = now
	push.y *= 0.4
	_pull = lerpf(_pull, minf(push.length(), 30.0), minf(1.0, delta * 6.0))
	if watch and game.driving and _pull > 5.0:
		calm = maxf(0.0, calm - (_pull - 5.0) * 0.022 * delta)
		if _pull > 7.5:
			jolted()


func _on_impact(_kind: String, strength: float) -> void:
	if watch and strength > 1.5:
		calm = maxf(0.0, calm - clampf(strength * 0.03, 0.05, 0.4))
		bumped()


## Un virage ou un freinage trop fort ; un choc.
func jolted() -> void:
	pass


func bumped() -> void:
	pass


func car_stopped_near(at: Vector3, distance: float) -> bool:
	return game.driving and game.car.linear_velocity.length() < 0.7 and _flat(game.car.global_position, at) < distance


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


static func road_length(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length() * ROUND


func guide(title: String, at: Vector3) -> void:
	game._on_place_chosen([title, Vector2(at.x, at.z)])


func note() -> String:
	return said


func tidy() -> void:
	if is_instance_valid(_car) and _car.impact.is_connected(_on_impact):
		_car.impact.disconnect(_on_impact)
	super()
