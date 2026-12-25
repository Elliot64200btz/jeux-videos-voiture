class_name TireSmoke
extends CPUParticles3D
## Fumée d'un pneu qui glisse : bouffées denses au ras du sol, emportées par l'élan de la voiture, qui gonflent,
## se mêlent en nuage et se dissipent. Même fumée simulée que le feu, en blanc, éclairée par le soleil.

## Bouffées selon la qualité de l'image, de « Ultra » à « Mobile ».
const PUFFS := [120, 96, 72, 46, 30]
const LIFE := 2.6

static var _ink: ShaderMaterial

var _much := 0.0


func _init() -> void:
	if _ink == null:
		_ink = ShaderMaterial.new()
		_ink.shader = load("res://shaders/feu_fumee.gdshader")
		_ink.set_shader_parameter("six_a", load("res://assets/textures/feu_fumee_a.png"))
		_ink.set_shader_parameter("six_b", load("res://assets/textures/feu_fumee_b.png"))
		_ink.set_shader_parameter("soot", Color(0.86, 0.86, 0.88))
		_ink.set_shader_parameter("density", 0.62)
		_ink.set_shader_parameter("milk", 1.0)
		_ink.set_shader_parameter("carpet", 0.75)
	var quad := QuadMesh.new()
	quad.material = _ink
	mesh = quad
	amount = PUFFS[clampi(Graphics.level, 0, PUFFS.size() - 1)]
	lifetime = LIFE
	lifetime_randomness = 0.35
	local_coords = false
	emitting = false
	draw_order = CPUParticles3D.DRAW_ORDER_INDEX     # jamais par profondeur : si la voiture bouge après ce calcul, le moteur mélange les couleurs des bouffées (noires)
	emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	emission_box_extents = Vector3(0.13, 0.05, 0.20)
	spread = 24.0
	damping_min = 2.6
	damping_max = 4.4
	gravity = Vector3(0, 0.55, 0)
	angle_min = -40.0
	angle_max = 40.0
	angular_velocity_min = -14.0
	angular_velocity_max = 14.0
	anim_offset_max = 1.0
	scale_amount_min = 2.6
	scale_amount_max = 4.6
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.16), 0.0, 2.6)
	grow.add_point(Vector2(0.30, 0.62), 1.0, 1.0)
	grow.add_point(Vector2(1.0, 1.0), 0.35, 0.0)
	scale_amount_curve = grow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.05, 0.35, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.50), Color(1, 1, 1, 0.0)])
	color_ramp = fade
	layers = 2
	custom_aabb = AABB(Vector3(-30, -3, -30), Vector3(60, 16, 60))
	add_to_group("qualite")
	Puffs.asleep(self)


func set_quality(quality: int) -> void:
	amount = PUFFS[clampi(quality, 0, PUFFS.size() - 1)]
	Puffs.asleep(self)


## slide : force du glissement (0 à 1) ; motion : vitesse du pneu dans le monde, qui entraîne la fumée ;
## up et ground : perpendiculaire à la route et point touché par le pneu, pour que la nappe s'y couche sans bord net.
func smoke(slide: float, motion: Vector3, delta: float, up := Vector3.UP, ground := Vector3.INF) -> void:
	_much = move_toward(_much, clampf((slide - 0.35) * 1.6, 0.0, 1.0), delta * (5.0 if slide > 0.35 else 3.0))
	emitting = _much > 0.12
	if not emitting:
		return
	if not up.is_normalized():
		up = Vector3.UP
	if not ground.is_finite():
		ground = global_position - up * 0.1
	set_instance_shader_parameter("road", Vector4(up.x, up.y, up.z, -up.dot(ground)))
	color = Color(1, 1, 1, 0.25 + 0.75 * _much)
	var push := motion * 0.34 + Vector3(0, 0.7, 0)
	var v := push.length()
	direction = global_basis.inverse() * (push / maxf(v, 0.01))
	initial_velocity_min = v * 0.65
	initial_velocity_max = v * 1.25
