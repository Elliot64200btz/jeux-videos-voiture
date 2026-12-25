class_name StuntCar
extends GameCar
## Voiture de cascade : une voiture normale qui note tout ce qui l'abîme, pour qu'on puisse la rejouer à l'identique.

var notes: Array = []                    # [secondes, sorte, détails…]
var clock := 0.0


func hit_at(at: Vector3, push: Vector3, strength: float, wide := 0.0) -> void:
	var dice := randi()
	notes.append([clock, "choc", at, push, strength, wide, dice])
	seed(dice)
	super.hit_at(at, push, strength, wide)


func rub(at: Vector3, radius: float, toward: Vector3, much: float, way: Vector3) -> void:
	notes.append([clock, "frotte", at, radius, toward, much, way])
	super.rub(at, radius, toward, much, way)


func blow_tire(i: int) -> void:
	notes.append([clock, "pneu", i])
	pop_tire(self, i)


static func pop_tire(car: GameCar, i: int) -> void:
	if car.burst(i):
		return
	car.look["burst"] = (car.look.get("burst", []) as Array) + [i]
	Son.play_at("pneu_eclate", car._wheels[i].global_position, 2.0, randf_range(0.95, 1.05))
	car._deflate()
	car.model.refresh_wheels(car._wheels)
