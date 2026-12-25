extends Node
## Mesure la charge du jeu : objets, triangles, mémoire et coût de la physique.

var main: Node


func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func measure(label: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	print("%-10s objets %d, appels de dessin %d, triangles %d, mémoire vidéo %.0f Mo, mémoire %.0f Mo" % [
		label,
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])
	RenderingServer.render_loop_enabled = false


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://test_perf.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(1.0)
	main._on_new_game("coupe", {"skin": 1, "hair": 2, "hair_style": 0, "top": 1, "bottom": 0})
	await wait(1.0)
	await measure("garage")
	main._set_driving(true)
	main.car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-38, 0.1, 13.8)))
	await wait(0.5)
	main.camera.snap()
	await measure("village")
	main.car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-40, 0.1, 93)))
	await wait(0.5)
	main.camera.snap()
	await measure("course")

	# Coût du calcul (hors image) : course avec rival, trafic et passants
	main.events.launch("course")
	await wait(4.0)
	Input.action_press("throttle")
	var total := 0.0
	var worst := 0.0
	var count := 0
	var start := Time.get_ticks_usec()
	for i in 120 * 10:
		await get_tree().physics_frame
		var t: float = Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		total += t
		worst = maxf(worst, t)
		count += 1
	Input.action_release("throttle")
	var real := (Time.get_ticks_usec() - start) / 1000000.0
	print("calcul : 10 s de jeu simulées en %.2f s, pas physique moyen %.2f ms (pire %.2f ms)" % [real, total / count * 1000.0, worst * 1000.0])
	DirAccess.remove_absolute(State.save_path)
	get_tree().quit()
