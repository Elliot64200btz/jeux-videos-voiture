extends Node3D
## Photos de l'établi dans le vrai jeu, au garage de Marcel. -- <dossier>
const Build := preload("res://scripts/motor/motor_build.gd")
const Yard := preload("res://scripts/motor/motor_yard.gd")
var folder := ""


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _shot(n: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [folder, n], 0.9)
	RenderingServer.render_loop_enabled = false
	print("photo ", n, " ", Time.get_ticks_msec())


func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	folder = OS.get_cmdline_user_args()[0]
	State.save_path = "user://etabli_jeu.json"
	DirAccess.remove_absolute(State.save_path)
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait(5)
	for probe in main.world.find_children("*", "ReflectionProbe", true, false):      # trop longs à calculer sans carte graphique
		probe.visible = false
	print("monde prêt, ", Time.get_ticks_msec())
	main._on_new_game("citadine", Humanoid.random_look())
	main.world.weather.running = false
	main.world.weather.set_hour(15.0)
	main.world.weather.choose("clair", true)
	await _wait(30)
	main.avatar.global_position = main.stand.global_position + Vector3(1.9, 0.1, 0.8)
	main.avatar.look_at(main.stand.global_position * Vector3(1, 0, 1) + Vector3(0, main.avatar.global_position.y, 0))
	main.camera.snap()
	await _wait(20)
	await _shot("a_pied")
	main._open_bench()
	await _wait(40)
	await _shot("etabli")
	Yard.add_engine(Build.fresh("rb26", 0.9))
	main.modal.stand.show_engine(Yard.current())
	main.modal.go("Essayer")
	await _wait(40)
	print(main.stand.start_engine())
	await _wait(150)
	await _shot("essai")
	OS.kill(OS.get_process_id())
