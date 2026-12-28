extends Node
## Photos du début de l'histoire : le joueur devant une voiture de la casse, puis sa fiche. Arguments : dossier, numéro de la voiture.


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var pick := int(args[1])
	RenderingServer.render_loop_enabled = false
	State.save_path = "user://examen.json"
	DirAccess.remove_absolute(State.save_path)
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	for i in 4:
		await get_tree().process_frame
	main._menu._new_pressed()
	await get_tree().process_frame
	main._modal_layer.get_child(main._modal_layer.get_child_count() - 1)._finish()
	for i in 6:
		await get_tree().process_frame
	for n: Node in main.get_children().duplicate():
		if n is CanvasLayer and n.has_signal("over"):
			n.stop()
	for i in 400:
		await get_tree().physics_frame
		if main.hud.visible and main.avatar.visible:
			break
	var place: Transform3D = main.story._place_of(pick)
	main.avatar.global_position = place * Vector3(-2.3, 0.2, 1.4)
	main.avatar.rotation.y = place.basis.get_euler().y - PI / 2
	main.camera.yaw = place.basis.get_euler().y - PI / 2 + 0.5
	main.camera.pitch = -0.12
	for i in 300:
		await get_tree().physics_frame
	print("étape ", main.story.step(), "  ici : ", main._find_interaction()[0])
	await _photo(args[0] + "/devant.jpg")
	main.story._show(pick)
	await _photo(args[0] + "/fiche.jpg")
	get_tree().quit()


func _photo(path: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(path, 0.9)
	RenderingServer.render_loop_enabled = false
	print("PHOTO ", path.get_file())
