extends Profil
## iPhone tenu en largeur. Écran de référence pour les essais : 2556 × 1179, soit 852 × 393 points Apple.
## Apple demande des boutons d'au moins 44 points ; l'encoche mange 59 points à gauche ou à droite et la barre du bas 21.


func _init() -> void:
	id = "iphone"
	title = "iPhone"
	family = "mobile"
	quality = Graphics.MOBILE
	qualities = [Graphics.BALANCED, Graphics.LIGHT, Graphics.MOBILE]
	pixels = 1.3e6
	scale = 0.77
	upscale = Viewport.SCALING_3D_MODE_BILINEAR
	msaa = Viewport.MSAA_2X              # presque gratuit sur les puces de téléphone, qui calculent l'image par carreaux
	shadow_map = 1024
	shadow_reach = 45.0
	far_detail = 700.0
	probes = false
	memory = 1400
	texture_side = 1024
	play = DOIGT
	touch = true
	density = 3.0
	smallest = 16
	margins = Vector4(59.0 / 852.0, 0.0, 59.0 / 852.0, 21.0 / 393.0)
	can_quit = false
	music = "fichiers"
	store = "game_center"
	updates = false
	saves_on_sleep = true
	screen = Vector2i(2556, 1179)
