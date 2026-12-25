extends Node
## Mesure la fluidité en conditions réelles : fenêtre visible, voiture en pilote automatique.
## godot --path . res://tests/mac_perf.tscn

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
	var ahead := path[(start + 1) % path.size()] - path[start]
	main.car.teleport(Transform3D(Basis.looking_at(ahead, Vector3.UP), path[start] + Vector3.UP * 0.1))
	pilot = AIDriver.new()
	add_child(pilot)
	pilot.setup(main.car, path, start)
	pilot.max_speed = 20.0
	pilot.a_lat = 4.0
	pilot.a_brake = 3.5
	pilot.active = true
	await wait(4.0)

	var frames := 0
	var slow := 0
	var worst := 0.0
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
	print("MESURE : fenêtre %s, %d appels de dessin, %d triangles, %.0f Mo de mémoire vidéo" % [
		str(get_window().size),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	DirAccess.remove_absolute(State.save_path)
	get_tree().quit()
