extends Node
## Photos de l'accueil avec une mise à jour : proposée, en cours, prête, ratée, écartée, puis ce qu'elle a apporté. _accueil.tscn -- <dossier>

const NEWS := ["Le garage de Marcel est enfin rempli : établis, pneus, bidons et vieilles affiches", "Les phares éclairent mieux la route sous la pluie", "La boîte de vitesses ne craque plus en marche arrière"]


func _ready() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var updater := Updater.new()
	add_child(updater)
	var back := ColorRect.new()
	back.color = Color(0.16, 0.19, 0.22)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var menu := StartMenu.new()
	menu.updater = updater
	add_child(menu)
	updater.latest = "0.5.2"
	updater.news = PackedStringArray(NEWS)
	updater.weight = 7340032
	updater.trouble = "La connexion s'est coupée."
	for shot: Array in [["0_rien", Updater.NOTHING], ["1_proposee", Updater.OFFER], ["2_en_cours", Updater.LOADING], ["3_prete", Updater.READY], ["4_ratee", Updater.FAILED], ["5_programme", Updater.TOO_BIG]]:
		updater.state = shot[1]
		updater.changed.emit()
		await _photo(folder, shot[0])
	Depart.dropped = "0.5.2"
	updater.state = Updater.NOTHING
	updater.changed.emit()
	await _photo(folder, "6_ecartee")
	Depart.dropped = ""
	Depart.fresh = true
	DirAccess.make_dir_recursive_absolute(Depart.UPDATES)
	var list := ConfigFile.new()
	list.set_value("maj", "nouveau", {"version": Depart.version, "lignes": PackedStringArray(NEWS)})
	list.save(Depart.LIST)
	updater.changed.emit()
	await _photo(folder, "7_nouveau")
	DirAccess.remove_absolute(Depart.LIST)
	get_tree().quit()


func _photo(folder: String, title: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, title])
