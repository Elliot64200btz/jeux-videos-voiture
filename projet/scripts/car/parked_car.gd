class_name ParkedCar
extends StaticBody3D
## Voiture garée : celle d'un organisateur, d'un habitant, ou une occasion à vendre.

var car_id := ""
var info := {}
var model: CarModel


func setup(id: String, slots: Dictionary, look: Dictionary, dents := [], steer := 0.0) -> void:
	add_to_group("roulants")
	car_id = id
	info = Data.CARS[id]
	collision_layer = 2
	collision_mask = 0
	add_to_group("Road")
	model = CarModel.new()
	add_child(model)
	model.setup(id, slots, look, dents)
	model.add_static_wheels(steer)
	var box: Vector3 = info["box"]
	var belt: float = info["belt"]
	var roof: float = float(info["height"]) - belt
	_hull(box, Vector3(0, 0.27 + box.y * 0.5, 0))
	_hull(Vector3(box.x * 0.76, roof, box.z * 0.42), Vector3(0, belt + roof * 0.5 - 0.02, float(info["cowl"][1]) + box.z * 0.30))
	add_child(Graphics.under_shadow(float(info["width"]), float(info["length"])))
	Graphics.set_moving(self)


## Change ses pièces et son apparence sans la refabriquer (essais de peinture à la concession).
func dress(slots: Dictionary, look: Dictionary) -> void:
	model.slots = slots
	model.look = look
	model.refresh_look()
	model.refresh_parts()
	model.refresh_wheels(model.static_wheels())


func _hull(size: Vector3, at: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = at
	add_child(cs)
