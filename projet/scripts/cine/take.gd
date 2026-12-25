class_name CineTake
extends Resource
## Une cascade enregistrée : la course de plusieurs voitures, calculée une fois avec la vraie physique, puis rejouée à l'identique.
## Une ligne par voiture et par pas de temps (voir ROW), et la liste des événements (chocs, frottements, pneus éclatés).

const ROW := 36
enum { X, Y, Z, QX, QY, QZ, QW, VX, VY, VZ, WX, WY, WZ, STEER, GAS, RPM, BRAKE, HAND, GEAR, SPIN, SLIDE = 23, SPRING = 27, FLAGS = 31,
	CX, CY, CZ, GROUND }
const ENGINE := 1
const LIGHTS := 2
const SCRAPE := 4
const STEAM := 8

@export var hz := 60.0
@export var cars: Array = []                      # pour chaque voiture : id, slots, look, person
@export var rows: Array[PackedFloat32Array] = []  # pour chaque voiture, ses lignes à la suite
@export var events: Array = []                    # [secondes, voiture, sorte, détails…] dans l'ordre


func length() -> float:
	return 0.0 if rows.is_empty() else (rows[0].size() / ROW - 1) / hz


static func write(car: GameCar, into: PackedFloat32Array) -> void:
	var t := car.global_transform
	var q := t.basis.get_rotation_quaternion()
	var v := car.linear_velocity
	var w := car.angular_velocity
	var row := PackedFloat32Array([t.origin.x, t.origin.y, t.origin.z, q.x, q.y, q.z, q.w, v.x, v.y, v.z, w.x, w.y, w.z,
		car.true_steering_amount, car.throttle_amount, car.motor_rpm, car.brake_input, car.handbrake_input, car.current_gear])
	for k in 4:
		row.append(car.wheel_array[k].spin)
	for k in 4:
		row.append((car.wheel_array[k] as GameWheel).sliding)
	for k in 4:
		row.append(car.wheel_array[k].spring_current_length)
	row.append(int(car.engine_running) * ENGINE | int(car.lights_on) * LIGHTS | int(car.scraping()) * SCRAPE | int(car.steaming()) * STEAM)
	row.append_array([car._contact.x, car._contact.y, car._contact.z])
	var ground := 0
	for k in 4:
		ground |= ["Road", "Dirt", "Grass"].find(car.wheel_array[k].surface_type) + 1 << k * 2
	row.append(ground)
	into.append_array(row)


## Cicatrices d'avant la scène : [où, sens, force, largeur, tirage].
static func wound(car: GameCar, list: Array) -> void:
	for w: Array in list:
		seed(int(w[4]))
		car.hit_at(w[0], w[1], w[2], w[3])
