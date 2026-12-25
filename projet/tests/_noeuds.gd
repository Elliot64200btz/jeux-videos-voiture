extends Node
func _ready() -> void:
	for id in ["citadine", "kompakt"]:
		var m := CarModel.new()
		add_child(m)
		var slots := {}
		for s in Data.car_slots(id):
			slots[s] = State.make_part(s, "std", 0.9)
		m.setup(id, slots, State.entry_look(State.used_car(id, 0.95)), [])
		m.add_static_wheels()
		for n in m.nodes:
			var mi: MeshInstance3D = m.nodes[n]
			var names := []
			for i in mi.mesh.get_surface_count():
				names.append(mi.mesh.surface_get_material(i).resource_name if mi.mesh.surface_get_material(i) != null else "?")
			print(id, " ", n, " pos ", mi.position, " vis ", mi.visible, " surf ", names, " faces ", mi.mesh.get_faces().size() / 3, " boite ", mi.mesh.get_aabb(), " fin ", mi.visibility_range_end, " debut ", mi.visibility_range_begin)
	get_tree().quit()
