extends Node3D


## Déplace la voiture après le calcul de la fumée, comme le film et les voitures d'amis.
class Mover extends Node:
	func _ready() -> void:
		process_priority = 100
	func _process(delta: float) -> void:
		(get_parent() as Node3D).position.z -= 9.0 * delta


## D'où vient la fumée noire ? Quatre fumées traitées comme le film traite ses voitures. On lit les couleurs envoyées à la carte graphique.

func _ready() -> void:
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(4, 1.4, 6), Vector3(1.0, 0.5, 0))
	var names := ["témoin", "cachée puis montrée", "qualité changée", "voiture éteinte puis rallumée", "deux glissades"]
	var cars: Array = []
	for i in names.size():
		var car := Node3D.new()
		add_child(car)
		car.position = Vector3(i * 4.0, 0, 0)
		var puff := TireSmoke.new()
		if OS.get_environment("ORDRE") != "":
			puff.draw_order = int(OS.get_environment("ORDRE")) as CPUParticles3D.DrawOrder
		car.add_child(puff)
		car.add_child(Mover.new())
		cars.append([car, puff])
	for f in 170:
		for i in names.size():
			var car: Node3D = cars[i][0]
			var puff: TireSmoke = cars[i][1]
			if f == 30:
				match i:
					1: car.visible = false
					2: puff.set_quality(3)
					3:
						car.visible = false
						car.process_mode = Node.PROCESS_MODE_DISABLED
			if f == 45:
				match i:
					1: car.visible = true
					3:
						car.visible = true
						car.process_mode = Node.PROCESS_MODE_INHERIT
			if car.process_mode != Node.PROCESS_MODE_DISABLED:
				var slides := f < 70 if i < 4 else f % 50 < 25
				puff.smoke(1.0 if slides else 0.0, Vector3(4, 0, 0), 1.0 / 30.0)
		await get_tree().process_frame
		if f in [20, 50, 68, 90, 110, 160]:
			for i in names.size():
				_tell(cars[i][1], "%3d %s" % [f, names[i]])
	print("fini")
	OS.kill(OS.get_process_id())


func _tell(p: CPUParticles3D, what: String) -> void:
	var data := RenderingServer.multimesh_get_buffer(p.get_base())
	var out := PackedStringArray()
	var black := 0
	var alive := 0
	for i in p.amount:
		var o := i * 20
		if Vector3(data[o], data[o + 4], data[o + 8]).length() > 0.001:
			alive += 1
			if data[o + 12] < 0.5:
				black += 1
			if out.size() < 2:
				out.append("(%.2f %.2f %.2f %.2f)" % [data[o + 12], data[o + 13], data[o + 14], data[o + 15]])
	print(what, " émet ", p.emitting, " visibles ", RenderingServer.multimesh_get_visible_instances(p.get_base()), " vivantes ", alive, " NOIRES ", black, " ", ", ".join(out))
