extends CanvasLayer
## Écran d'attente, affiché avant que le monde se construise : pendant ce temps, le jeu ne répond pas.


func _ready() -> void:
	var back := ColorRect.new()
	back.color = Color(0.045, 0.055, 0.075)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	var lines := ["ROUILLE & GOMME", "Chargement du monde…"]
	if Depart.first_time:
		lines = ["ROUILLE & GOMME", "Premier lancement : ton ordinateur prépare les images.",
			"Compte deux ou trois minutes. C'est normal si la fenêtre semble figée ; ce sera rapide ensuite."]
	elif Depart.fresh:
		lines = ["ROUILLE & GOMME", "Version %s installée." % Depart.version, "Ce premier chargement peut durer un peu plus longtemps."]
	for i in lines.size():
		var label := UIKit.label(lines[i], [52, 22, 17][i], [UIKit.ORANGE, Color.WHITE, UIKit.MUTED][i])
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(label)
	for i in 4:
		await get_tree().process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
	get_tree().change_scene_to_file("res://main.tscn")
