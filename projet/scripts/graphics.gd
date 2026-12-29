class_name Graphics
extends RefCounted
## Réglages d'image, du plus beau au plus léger. « Équilibrée » est pensé pour un MacBook Air ; « Ultra » pour un gros PC,
## une PS5, une Xbox Series et les vidéos ; « Mobile » pour un téléphone, une tablette ou une Switch.

const NAMES := ["Ultra", "Élevée", "Équilibrée", "Légère", "Mobile"]
enum { ULTRA, HIGH, BALANCED, LIGHT, MOBILE }
const DEFAULT := BALANCED

## Niveau en cours, lisible de partout. Pour être prévenu d'un changement : entrer dans le groupe « qualite »
## et avoir une méthode set_quality(level).
static var level := DEFAULT

## Finesse rendue aux personnages quand le reste se simplifie (téléphones, qualités basses) : sans elle, la peau traverse les vêtements.
static var halo := 0.4                      # force du halo des lumières, voulue par l'ambiance (mood.gd)
static var people_detail := 1.0


## Rang 0 à 2 (élevé, équilibré, léger) pour les tableaux à trois valeurs.
static func tier(l := level) -> int:
	return clampi(l - 1, 0, 2)


## Voitures et personnages bougent : ils vont sur le calque 2, ignoré par les reflets figés.
static func set_moving(node: Node) -> void:
	for child in node.find_children("*", "VisualInstance3D", true, false):
		child.layers = INSIDE if child.has_meta("dedans") else 2


## Calque de l'habitacle et de ses occupants : le toit les protège des lampadaires et des phares.
const INSIDE := 4
const STREET_LIGHT := 0xFFFFF & ~INSIDE


static func set_inside(node: Node) -> void:
	for child in node.find_children("*", "VisualInstance3D", true, false):
		child.set_meta("dedans", true)
		child.layers = INSIDE


## Enlève les ombres de tout un objet. Les coques qui ne servent qu'à l'ombre (carrosserie, cheveux) se cachent, sinon on les verrait.
static func drop_shadows(root: Node) -> void:
	for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			g.visible = false
		else:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static var _under: Array = []


## Ombre douce sous la caisse, par tous les temps : elle pose la voiture sur la route.
static func under_shadow(width: float, length: float) -> Decal:
	if _under.is_empty():
		var shade := Image.create(48, 96, false, Image.FORMAT_RGBA8)
		var rough := Image.create(48, 96, false, Image.FORMAT_RGBA8)
		for y in 96:
			for x in 48:
				# distance au bord d'un rectangle arrondi, en mètres environ
				var p := Vector2((x + 0.5) / 48.0 - 0.5, (y + 0.5) / 96.0 - 0.5) * Vector2(2.5, 5.0)
				var q := p.abs() - Vector2(0.80 - 0.30, 2.0 - 0.30)
				var d := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - 0.30
				var a := smoothstep(0.42, -0.45, d)
				shade.set_pixel(x, y, Color(0.004, 0.004, 0.005, a * 0.88))
				rough.set_pixel(x, y, Color(0.15, 1.0, 0.0, a))
		for image in [shade, rough]:
			image.generate_mipmaps()
			_under.append(ImageTexture.create_from_image(image))
	var decal := Decal.new()
	decal.texture_albedo = _under[0]
	decal.texture_orm = _under[1]
	decal.size = Vector3(width / 1.6 * 2.5, 1.1, length / 4.0 * 5.0)
	decal.position.y = 0.05
	decal.cull_mask = 1
	decal.normal_fade = 0.4
	decal.upper_fade = 0.6
	decal.lower_fade = 0.6
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 70.0
	decal.distance_fade_length = 20.0
	return decal


static var _spill: Array = []
static var _puddles: Array = []


## Flaque de liquide de refroidissement qui s'étale sous un radiateur percé. at : dans le monde.
static func puddle(parent: Node, at: Vector3) -> Decal:
	if _spill.is_empty():
		var noise := FastNoiseLite.new()
		noise.seed = 11
		noise.frequency = 0.028
		var color := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		var rough := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		for y in 128:
			for x in 128:
				var r := Vector2(x - 63.5, y - 63.5).length() / 64.0
				var a := smoothstep(0.80, 0.70, r + noise.get_noise_2d(x, y) * 0.55)
				color.set_pixel(x, y, Color(0.050, 0.090, 0.060, a * 0.66))
				rough.set_pixel(x, y, Color(1.0, 0.06, 0.0, a))
		for image in [color, rough]:
			image.generate_mipmaps()
			_spill.append(ImageTexture.create_from_image(image))
	var decal := Decal.new()
	decal.texture_albedo = _spill[0]
	decal.texture_orm = _spill[1]
	decal.size = Vector3(0.25, 0.16, 0.25)
	decal.cull_mask = 1
	decal.normal_fade = 0.5
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 45.0
	decal.distance_fade_length = 15.0
	parent.add_child(decal)
	decal.global_position = at
	decal.rotation.y = randf() * TAU
	decal.create_tween().tween_property(decal, "size", Vector3(randf_range(1.2, 1.7), 0.16, randf_range(1.0, 1.5)), 9.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_puddles = _puddles.filter(func(d: Variant) -> bool: return is_instance_valid(d))
	_puddles.append(decal)
	if _puddles.size() > 4:
		(_puddles.pop_front() as Decal).queue_free()
	return decal


static var _soot: Texture2D


## Trace noire et cendres laissées sur la route par une voiture qui a brûlé.
static func scorch(parent: Node, place: Transform3D, info: Dictionary) -> Decal:
	if _soot == null:
		var noise := FastNoiseLite.new()
		noise.seed = 29
		noise.frequency = 0.034
		noise.fractal_octaves = 4
		var image := Image.create(128, 128, false, Image.FORMAT_RGBA8)
		for y in 128:
			for x in 128:
				var r := Vector2(x - 63.5, y - 63.5).length() / 64.0
				var a := smoothstep(1.0, 0.42, r + noise.get_noise_2d(x, y) * 0.55)
				var ash := smoothstep(0.10, 0.40, noise.get_noise_2d(x * 2.3 + 400.0, y * 2.3)) * smoothstep(0.75, 0.30, r)
				image.set_pixel(x, y, Color(Color(0.020, 0.018, 0.017).lerp(Color(0.17, 0.16, 0.15), ash * 0.6), a * 0.90))
		image.generate_mipmaps()
		_soot = ImageTexture.create_from_image(image)
	var decal := Decal.new()
	decal.texture_albedo = _soot
	decal.size = Vector3(float(info["width"]) + 2.0, 0.6, float(info["half_length"]) * 2.0 + 1.6)
	decal.cull_mask = 1
	decal.normal_fade = 0.4
	decal.distance_fade_enabled = true
	decal.distance_fade_begin = 70.0
	decal.distance_fade_length = 20.0
	parent.add_child(decal)
	decal.global_transform = Transform3D(Basis(Vector3.UP, place.basis.get_euler().y), place.origin)
	_puddles = _puddles.filter(func(d: Variant) -> bool: return is_instance_valid(d))
	_puddles.append(decal)
	if _puddles.size() > 4:
		(_puddles.pop_front() as Decal).queue_free()
	return decal


static var _smoke: StandardMaterial3D


## Bouffée de fumée : une des quatre volutes de la planche, toujours face à la caméra.
static func smoke_material() -> StandardMaterial3D:
	if _smoke == null:
		_smoke = StandardMaterial3D.new()
		_smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_smoke.albedo_texture = load("res://assets/textures/fumee.png")
		_smoke.particles_anim_h_frames = 2
		_smoke.particles_anim_v_frames = 2
		_smoke.particles_anim_loop = false
		_smoke.vertex_color_use_as_albedo = true
		_smoke.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_smoke.billboard_keep_scale = true
		_smoke.roughness = 1.0
		_smoke.metallic_specular = 0.0
		_smoke.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	return _smoke


## Finesse de l'image 3D affichée (en points), puis part réellement calculée avant agrandissement.
## Durées mesurées sur un MacBook Air M4 : equipe/CODE.md.
const PIXELS := [8.3e6, 4.0e6, 3.0e6, 2.0e6, 1.5e6]


static func scale_of(l: int) -> float:
	return [1.0, 0.75, 0.67, 0.62, 0.60][clampi(l, 0, 4)]


## Effets calculés sur l'image affichée : recoins, reflets, lumière renvoyée. Rien en « Équilibrée » et en dessous.
static func set_screen_effects(env: Environment, l: int) -> void:
	# L'ombrage des recoins (SSAO) coûte à lui seul un dixième de l'image.
	env.ssao_enabled = l <= HIGH
	# Reflets de ce qui est à l'écran : chaussée mouillée, vitrines, carrosseries. En Ultra, les façades s'éclairent aussi entre elles.
	env.ssr_enabled = l <= HIGH
	env.ssr_max_steps = 96 if l == ULTRA else 48
	env.ssr_fade_out = 6.0
	RenderingServer.environment_set_ssr_half_size(l != ULTRA)
	env.ssil_enabled = l == ULTRA
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.7
	# Brume réellement éclairée : rayons du soleil entre les arbres, faisceaux des phares. En dessous, de simples cônes (beams.gd).
	env.volumetric_fog_enabled = l <= HIGH
	if env.volumetric_fog_enabled:
		RenderingServer.environment_set_volumetric_fog_volume_size(144 if l == ULTRA else 80, 96 if l == ULTRA else 64)


static func apply(new_level: int, view: View3D, env: Environment, sun: DirectionalLight3D) -> void:
	level = clampi(new_level, 0, NAMES.size() - 1)
	var metal := RenderingServer.get_current_rendering_driver_name() == "metal"
	var image := view.sub

	# Image calculée en plus petit puis agrandie ; MetalFX (Mac) lisse aussi les bords.
	view.max_pixels = PIXELS[level]
	view.detail = [2600.0, 1700.0, 1280.0, 1000.0, 800.0][level]
	view.resize()
	image.scaling_3d_scale = scale_of(level)
	if metal:
		image.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
		image.msaa_3d = Viewport.MSAA_DISABLED
	else:
		image.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if level == ULTRA else Viewport.SCALING_3D_MODE_FSR
		image.msaa_3d = [Viewport.MSAA_4X, Viewport.MSAA_4X, Viewport.MSAA_2X, Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED][level]

	set_screen_effects(env, level)
	view.glow = [2, 2, 1, 0, 0][level]
	view.env = env
	view.sun = sun
	RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH if level == ULTRA else RenderingServer.ENV_SSAO_QUALITY_LOW,
		level != ULTRA, 0.5, 2, 50.0, 300.0)

	RenderingServer.directional_shadow_atlas_set_size([8192, 4096, 2048, 1024, 1024][level], true)
	RenderingServer.directional_soft_shadow_filter_set_quality(
		[RenderingServer.SHADOW_QUALITY_SOFT_HIGH, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW][level])
	sun.directional_shadow_max_distance = [160.0, 110.0, 85.0, 60.0, 45.0][level]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if level <= HIGH else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = 0.08 if level <= HIGH else 0.17
	view.get_tree().call_group("qualite", "set_quality", level)
