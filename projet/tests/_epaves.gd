extends Node
## Compte ce que chaque épave de la casse demande à la carte graphique.
func _ready() -> void:
	State.save_path = "user://epaves.json"
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 3:
		await get_tree().process_frame
	var all := [0, 0, 0]
	for car in main.world.get_children():
		if not car is CarModel:
			continue
		var n := [0, 0, 0]
		for m: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
			if not m.is_visible_in_tree() or m.mesh == null:
				continue
			var s: int = m.mesh.get_surface_count()
			n[0] += s
			if m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				n[1] += s
			for i in s:
				n[2] += m.mesh.surface_get_array_index_len(i) / 3
		for k in 3:
			all[k] += n[k]
		print("%s  %s  surfaces %d, avec ombre %d, triangles %d" % [car.car_id, car.position.round(), n[0], n[1], n[2]])
	print("TOTAL ", all)
	get_tree().quit()
