extends Node
## Mesure la fluidité en conditions réelles : fenêtre visible, voiture en pilote automatique.
## godot --path . res://tests/mac_perf.tscn [-- ville|nuit]   (sans argument : le tour du village)

var main: Node
var pilot: AIDriver


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _physics_process(_delta: float) -> void:
	if pilot != null:
		main.car.controlled = false


func _ready() -> void:
	State.save_path = "user://test_mac.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(2.0)
	main._on_new_game("coupe", {"skin": 1, "hair": 2, "hair_style": 0, "top": 1, "bottom": 0})
	await wait(1.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main._set_driving(true)
	var start: int = main.world.start_index
	var path: PackedVector3Array = main.world.race_path
	var place := "".join(OS.get_cmdline_user_args())
	if place != "":
		var way: Array = []
		var stops := ["g12", "g22", "g23", "g33", "g43", "g42", "g41", "g40", "g30", "g20", "g10", "g11", "g01", "g02"]
		for k in stops.size():
			var a: String = stops[k]
			var b: String = stops[(k + 1) % stops.size()]
			way.append([a + b, true] if main.traffic.edges.has(a + b) else [b + a, false])
		path = main.traffic.circuit(way)
		start = 0
		main.world.weather.choose("clair", true)
		main.world.weather.set_hour(22.2 if place == "nuit" else 15.0)
	var ahead := path[(start + 1) % path.size()] - path[start]
	main.car.teleport(Transform3D(Basis.looking_at(ahead, Vector3.UP), path[start] + Vector3.UP * 0.1))
	pilot = AIDriver.new()
	add_child(pilot)
	pilot.setup(main.car, path, start)
	pilot.max_speed = 20.0 if place == "" else 12.0
	pilot.a_lat = 4.0
	pilot.a_brake = 3.5
	pilot.active = true
	await wait(4.0)

	var frames := 0
	var slow := 0
	var worst := 0.0
	var from: Vector3 = main.car.global_position
	var begin := Time.get_ticks_usec()
	var last := begin
	while Time.get_ticks_usec() - begin < 30000000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		frames += 1
		worst = maxf(worst, ms)
		if ms > 25.0:
			slow += 1
	var seconds := (Time.get_ticks_usec() - begin) / 1000000.0
	print("MESURE : %.1f images/s, %d images lentes sur %d, pire %.0f ms" % [frames / seconds, slow, frames, worst])
	print("MESURE : %s, %d m plus loin, %d voitures autour" % [place, main.car.global_position.distance_to(from), main.traffic.cars.filter(func(t: TrafficCar) -> bool: return t.mode != "off").size()])
	print("MESURE : fenêtre %s, %d appels de dessin, %d triangles, %.0f Mo de mémoire vidéo" % [
		str(get_window().size),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	DirAccess.remove_absolute(State.save_path)
	get_tree().quit()
