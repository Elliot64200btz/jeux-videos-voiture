extends Node
## Ce que coûte vraiment chaque famille d'objets : on la cache, on recompte. Arguments : dossier inutilisé, puis x,z,cap,heure …
var main: Node


func measure() -> Vector2i:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	var out := Vector2i(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	RenderingServer.render_loop_enabled = false
	return out


func _groups() -> Dictionary:
	var region: Region = main.world.region
	var out := {"relief": region._tiles.duplicate(), "arbres près": [], "arbres moyens": [], "arbres loin": [], "routes": []}
	for key: int in region._near:
		(out["arbres près" if key < 100000 else "arbres moyens"] as Array).append_array(region._near[key])
	for child in region.get_children():
		if child is MultiMeshInstance3D and not child.has_meta("mesh"):
			(out["arbres loin"] as Array).append(child)
		elif child is MeshInstance3D and not child in region._tiles:
			(out["routes"] as Array).append(child)
	var village: Array = []
	for child: Node in main.world.get_children():
		if child is MeshInstance3D:
			village.append(child)
	out["village"] = village
	for name_: String in ["scenery", "houses", "streets", "homes", "city", "places"]:
		out[name_] = [main.world.get(name_)]
	out["casse"] = main.world.find_children("*", "Scrapyard", true, false)
	out["ma voiture"] = [main.car]
	out["circulation"] = main.traffic.cars.duplicate()
	var rest: Array = []
	for child: Node in main.get_children():
		if child is Node3D and child != main.world and child != main.car and child != main.traffic:
			rest.append(child)
	out["le reste"] = rest
	return out


func _ready() -> void:
	seed(7)
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://familles.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 4:
		await get_tree().process_frame
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):
		probe.visible = false
	main._on_new_game("citadine", Humanoid.random_look())
	main.world.weather.running = false
	for arg in OS.get_cmdline_user_args().slice(1):
		var a: PackedStringArray = arg.split(",")
		main.world.weather.set_hour(float(a[3]))
		main.world.weather.choose("clair", true)
		var x := float(a[0])
		var z := float(a[1])
		main.car.teleport(Transform3D(Basis(Vector3.UP, deg_to_rad(float(a[2]))), Vector3(x, main.world.ground_at(x, z) + 0.15, z)))
		main._set_driving(true)
		main.camera.snap()
		for i in 90:
			await get_tree().physics_frame
		var all: Vector2i = await measure()
		print("VUE %s : %d appels, %.2f M triangles" % [arg, all.x, all.y / 1e6])
		var groups := _groups()
		for key: String in groups:
			var hidden: Array = []
			for node: Variant in groups[key]:
				if is_instance_valid(node) and node is Node3D and (node as Node3D).visible:
					(node as Node3D).visible = false
					hidden.append(node)
			var less: Vector2i = await measure()
			for node: Node3D in hidden:
				node.visible = true
			if all.x - less.x > 3 or all.y - less.y > 5000:
				print("VUE    %-14s %5d appels  %.2f M" % [key, all.x - less.x, (all.y - less.y) / 1e6])
	OS.kill(OS.get_process_id())
