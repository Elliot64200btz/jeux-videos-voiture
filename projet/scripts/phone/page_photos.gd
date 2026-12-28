extends "res://scripts/phone/phone_page.gd"
## Photo : l'appareil, et les images prises.

const PhotoMode := preload("res://scripts/phone/photo_mode.gd")
const SHOWN := 12

static var _small := {}                  # vignettes déjà chargées


func build(page: VBoxContainer, topic: Variant) -> void:
	if topic != null:
		_one(page, str(topic))
		return
	var why := "Pas en conduisant : descends d'abord." if game.driving else ""
	page.add_child(Kit.action("Prendre une photo", func() -> void: game._open_modal(PhotoMode.new(game)), why == ""))
	if why != "":
		page.add_child(Kit.text(why, 14, Kit.SOFT))
	var list := PhotoMode.shots()
	var grid := GridContainer.new()
	grid.columns = 2
	for path: String in list.slice(0, SHOWN):
		var b := TextureButton.new()
		b.texture_normal = small(path)
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_COVERED
		b.custom_minimum_size = Vector2(162, 102)
		b.pressed.connect(phone.go.bind("photo", path))
		grid.add_child(b)
	page.add_child(grid)
	page.add_child(Kit.text("Tes photos sont rangées sur ton appareil." if not list.is_empty() else "Pas encore de photo. Le coucher de soleil sur la casse vaut le coup.", 14, Kit.SOFT))
	if not list.is_empty() and Plateforme.profile.can_quit:
		page.add_child(Kit.action("Ouvrir le dossier des photos", func() -> void: OS.shell_open(ProjectSettings.globalize_path(PhotoMode.FOLDER)), true, Kit.SOFT))


static func small(path: String) -> Texture2D:
	if not _small.has(path):
		var i := Image.load_from_file(path)
		if i == null:
			return null
		i.resize(330, int(330.0 * i.get_height() / i.get_width()), Image.INTERPOLATE_BILINEAR)
		_small[path] = ImageTexture.create_from_image(i)
	return _small[path]


func _one(page: VBoxContainer, path: String) -> void:
	var t := TextureRect.new()
	t.texture = small(path)
	t.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = Vector2(330, 206)
	page.add_child(t)
	page.add_child(Kit.action("Effacer cette photo", func() -> void:
		DirAccess.remove_absolute(path)
		_small.erase(path)
		phone.go("photo"), true, Kit.RED))
