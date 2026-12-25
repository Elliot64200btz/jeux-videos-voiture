extends Node
var main: Node
func _ready() -> void:
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://test_shots.json"
	DirAccess.remove_absolute(State.save_path)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait(1.0)
	main._on_new_game("coupe", {"gender": 1, "skin": 1, "eyes": 1, "hair": 2, "hair_style": 2, "outfit": 2, "top": 1, "bottom": 0})
	await _wait(1.0)
	main._set_driving(false)
	main.car.teleport(Transform3D(Basis(Vector3.UP, PI * 0.85), Vector3(-78, 0.1, 37)))
	await _wait(0.5)
	main.avatar.global_position = Vector3(-75.5, 0.1, 40.5)
	main.camera.yaw = 0.55
	main.camera.pitch = -0.2
	await _wait(0.4)
	await _shot("garage")
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 50.0
	cam.global_position = Vector3(-75, 1.6, 45.5)
	cam.look_at(Vector3(-80, 1.0, 32))
	cam.current = true
	main.hud.visible = false
	await _wait(0.2)
	await _shot("garage2")
	get_tree().quit()

func _wait(s: float) -> void:
	for i in int(s * 120.0):
		await get_tree().physics_frame

func _shot(n: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[0] + "/" + n + ".png")
	RenderingServer.render_loop_enabled = false
