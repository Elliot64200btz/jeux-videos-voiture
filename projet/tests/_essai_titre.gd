extends Control
## Le titre du film, seul, sur une photo de la dernière scène. Arguments : dossier, photo.

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var back := TextureRect.new()
	back.texture = ImageTexture.create_from_image(Image.load_from_file(args[1]))
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var title := CineTitle.new()
	add_child(title)
	for t: float in [0.2, 1.3, 4.0]:
		title.play_at(t)
		for i in 4:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s/titre_%d.jpg" % [args[0], int(t * 10)], 0.92)
	title.visible = false
	var panel := UIKit.panel(Color(0.045, 0.055, 0.075, 0.9), 24)
	panel.position = Vector2(28, 24)
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 420
	panel.add_child(box)
	box.add_child(CineTitle.plate(420))
	box.add_child(UIKit.label("Version %s · titre provisoire" % Depart.version, 14, UIKit.MUTED))
	box.add_child(UIKit.button("▶  Continuer ma partie", func(): pass, true, 22))
	for i in 4:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s/titre_accueil.jpg" % args[0], 0.92)
	OS.kill(OS.get_process_id())
