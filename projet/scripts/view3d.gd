class_name View3D
extends CanvasLayer
## L'image du monde, calculée à part puis posée sous l'interface.
## Un écran de portable affiche souvent moins de points que la fenêtre n'en demande : au-delà d'une
## certaine finesse, calculer plus ne se voit pas mais fait chauffer. L'interface reste à pleine finesse.

var sub: SubViewport
var max_pixels := 4.0e6                     # points de l'image 3D, une fois agrandie
var detail := 1280.0                        # les formes lointaines se simplifient à cette fraction de la largeur
var glow := 2                               # halo : 0 jamais, 1 quand la lumière baisse ou face au soleil, 2 toujours
var env: Environment
var sun: DirectionalLight3D

var _picture: TextureRect
var _camera: Camera3D
var _root: Viewport


func _ready() -> void:
	layer = -100
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000
	_root = get_viewport()
	sub = SubViewport.new()
	sub.handle_input_locally = false
	sub.gui_disable_input = true
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for property in ["positional_shadow_atlas_size", "positional_shadow_atlas_16_bits", "positional_shadow_atlas_quad_0",
			"positional_shadow_atlas_quad_1", "positional_shadow_atlas_quad_2", "positional_shadow_atlas_quad_3",
			"use_debanding", "use_occlusion_culling", "mesh_lod_threshold", "anisotropic_filtering_level",
			"texture_mipmap_bias", "fsr_sharpness", "msaa_3d", "scaling_3d_mode", "scaling_3d_scale"]:
		sub.set(property, _root.get(property))
	add_child(sub)
	_picture = TextureRect.new()
	_picture.texture = sub.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_SCALE
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_picture)
	_root.disable_3d = true
	_root.size_changed.connect(resize)
	resize()


func _exit_tree() -> void:
	if _root != null:
		_root.disable_3d = false


## Taille de l'image 3D : celle de la fenêtre, plafonnée.
func resize() -> void:
	var full := Vector2(get_window().size)
	var ratio := minf(1.0, sqrt(max_pixels / maxf(1.0, full.x * full.y)))
	sub.size = Vector2i((full * ratio).round()).max(Vector2i(16, 16))
	sub.mesh_lod_threshold = clampf(sub.size.x / detail, 1.0, 3.0)
	Graphics.people_detail = maxf(1.0, 1280.0 / detail)      # jamais moins fins qu'en « Équilibrée »


## La même caméra filme pour la fenêtre (visée, clics) et pour l'image 3D.
func _process(_delta: float) -> void:
	var cam := _root.get_camera_3d()
	if cam != _camera:
		_camera = cam
		RenderingServer.viewport_attach_camera(sub.get_viewport_rid(), cam.get_camera_rid() if cam != null else RID())
	if env != null:
		# en plein soleil, le halo des phares et des lampes ne se voit pas ; celui du soleil, si, quand on le regarde
		var force := 1.0 if glow == 2 or glow == 1 and sun.light_energy < 0.9 else 0.0
		if glow == 1 and force == 0.0 and cam != null:
			force = smoothstep(0.62, 0.82, cam.global_basis.z.dot(-sun.global_basis.z))
		if env.glow_enabled != (force > 0.0):
			env.glow_enabled = force > 0.0
		env.glow_intensity = Graphics.halo * force
