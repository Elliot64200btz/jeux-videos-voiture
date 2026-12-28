extends Node
## Captures d'écran du jeu (pour vérifier le rendu). Sortie : dossier donné après "--".

var main: Node
var out := "user://"


func wait(seconds: float) -> void:
	for i in int(seconds * 120.0):
		await get_tree().physics_frame


func shot(name_: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/" + name_ + ".png")
	RenderingServer.render_loop_enabled = false
	print("capture ", name_)


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		out = arg
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://test_shots.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await wait(1.5)
	await shot("01_accueil")

	main._on_new_game("citadine", {"skin": 1, "hair": 2, "hair_style": 0, "top": 1, "bottom": 0})
	await wait(2.0)
	main.camera.yaw = 0.75
	main.camera.pitch = -0.22
	await wait(0.3)
	await shot("02_a_pied")

	# Vue rapprochée de l'épave
	var close := Camera3D.new()
	add_child(close)
	close.fov = 45.0
	close.global_position = Vector3(-70.5, 1.5, 62.5)
	close.look_at(Vector3(-75, 0.7, 58))
	close.current = true
	main.hud.visible = false
	await wait(0.2)
	await shot("02b_epave")
	main.car.look["paint"] = Data.PAINT_COLORS["Bleu électrique"]
	main.car.look["rust"] = 0.0
	main.car.look["dirt"] = 0.0
	main.car.refresh_look()
	await wait(0.2)
	await shot("02c_repeinte")
	close.queue_free()
	main.camera.cam.current = true
	main.hud.visible = true

	main._set_driving(true)
	main.car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-75, 0.1, 92)))
	await wait(0.3)
	Input.action_press("throttle")
	await wait(3.0)
	main.camera.snap()
	await shot("03_conduite")
	Input.action_release("throttle")
	main.camera.car_view = 3
	await wait(0.4)
	await shot("04_habitacle")
	main.camera.car_view = 0

	main.car.teleport(Transform3D(Basis(Vector3.UP, PI), Vector3(84, 0.4, 268)))
	await wait(0.5)
	main._set_driving(false)
	main.avatar.global_position = Vector3(88, 0.4, 272)
	main.camera.yaw = 0.3
	main.camera.pitch = -0.3
	await wait(0.6)
	await shot("05_casse")

	main._set_driving(false)
	main.car.teleport(Transform3D(Basis(Vector3.UP, PI * 0.85), Vector3(-78, 0.1, 37)))
	await wait(0.5)
	main.avatar.global_position = Vector3(-75.5, 0.1, 40.5)
	main.camera.yaw = 0.55
	main.camera.pitch = -0.2
	await wait(0.4)
	await shot("06_garage")
	main._open_workshop()
	await wait(1.0)
	await shot("07_atelier")
	main.modal.close()

	main._set_driving(true)
	main.car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-40, 0.1, 93)))
	await wait(0.5)
	main.events.launch("course")
	await wait(1.6)
	main.camera.snap()
	await shot("08_depart_course")
	main.events.abandon()

	main.car.teleport(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(-38, 0.1, 13.8)))
	await wait(0.6)
	main.camera.snap()
	await shot("09_village")

	# Vue aérienne pour vérifier le plan du quartier
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 60.0
	cam.far = 900.0
	cam.global_position = Vector3(20, 170, 190)
	cam.look_at(Vector3(0, 0, 10))
	cam.current = true
	main.hud.visible = false
	await wait(0.3)
	await shot("10_vue_aerienne")
	DirAccess.remove_absolute(State.save_path)
	get_tree().quit()
