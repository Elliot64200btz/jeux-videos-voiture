class_name CarFire
extends Node3D
## Le feu d'une voiture, du premier filet de fumée sous le capot à l'embrasement : flammes, fumée, escarbilles,
## lumière, air qui ondule et bruits. Il se suffit à lui-même (voiture conduite, voiture d'un ami, cinématique) :
##     var fire := CarFire.new();  voiture.add_child(fire);  fire.setup(modele);  fire.level = 0.7
## level : 0 rien · 0,15 fumée sombre sous le capot · 0,35 premières flammes au bord du capot
##         0,7 l'avant brûle et l'habitacle s'enfume · 1 embrasement complet
## Si « chars » est vrai, la tôle noircit, les vitres et les pneus éclatent au fil du feu.

signal popped(what: String, index: int)  # « vitre » (numéro de CarModel.WINDOWS) ou « pneu » (0 à 3)

const SPARK := Color(1.0, 0.62, 0.22)
## Bouffées et escarbilles selon la qualité de l'image, de « Ultra » à « Mobile ».
const PUFFS := [54, 40, 26, 18, 14]
const WISPS := [34, 27, 20, 13, 9]
const EMBERS := [90, 64, 40, 24, 16]
const FULL_BURN := 34.0                  # secondes d'embrasement complet pour ne laisser que la tôle

## Vent du moment, dans le monde (m/s) : la météo le met à jour, la cinématique peut le choisir.
static var breeze := Vector3(0.8, 0.0, 0.35)
## Clarté du jour, de 0 (nuit) à 1 (plein soleil) : la lueur du feu sur la route s'y perd.
static var day := 0.0

var level := 0.0:
	set(value):
		level = clampf(value, 0.0, 1.0)
		if level > 0.0 and is_inside_tree():
			_wake()
var chars := true
var quiet := false                       # sans bruit (voitures lointaines, menus)
var model: CarModel

var _shown := 0.0                        # feu affiché : il rejoint « level » sans à-coup
var _time := 0.0
var _flames: MeshInstance3D
var _flame: ShaderMaterial
var _air: MeshInstance3D
var _wisps: CPUParticles3D
var _column: CPUParticles3D
var _wisp_ink: ShaderMaterial
var _column_ink: ShaderMaterial
var _embers: CPUParticles3D
var _light: OmniLight3D
var _roar: AudioStreamPlayer3D
var _was := Vector3.ZERO
var _speed := Vector3.ZERO
var _hood := Vector3.ZERO                # milieu du capot
var _todo: Array = []                    # vitres et pneus encore entiers : [niveau, genre, numéro]
var _pop_wait := 0.0
var _burnt := 0.0

static var _shared := {}


## À appeler une fois, quand le nœud est accroché à la voiture (ou au même endroit qu'elle).
func setup(car_model: CarModel) -> void:
	model = car_model
	var info := model.info
	var cowl := Vector3(0, float(info["cowl"][0]), float(info["cowl"][1]))
	var nose := -float(info["half_length"])
	_hood = Vector3(0, lerpf(float(info["headlight"].y) + 0.14, cowl.y, 0.5), lerpf(nose, cowl.z, 0.55))
	_burnt = float(model.look.get("burnt", 0.0))
	add_to_group("qualite")
	_build(Graphics.level)
	_list_windows()
	visible = false
	set_process(false)
	if level > 0.0:
		_wake()


## Prépare les images du feu sans rien montrer : le premier incendie démarre sans à-coup.
static func warm_up() -> void:
	for path in ["feu_grand.png", "feu_frange.png", "feu_fumee_a.png", "feu_fumee_b.png"]:
		ResourceLoader.load_threaded_request("res://assets/textures/" + path)


func set_quality(quality: int) -> void:
	for node: Node in [_flames, _air, _wisps, _column, _embers, _light, _roar]:
		if node != null:
			node.queue_free()
	_build(quality)


# --- Construction ----------------------------------------------------------------------------

static func _texture(name_: String) -> Texture2D:
	if not _shared.has(name_):
		_shared[name_] = load("res://assets/textures/" + name_)
	return _shared[name_]


## Panneaux de flammes : [place, taille en mètres, niveau où il naît, niveau où il est entier, planche, importance].
## Planche : 0 grand feu, 1 frange ; + 2 : image retournée. Importance 0 : gardé même en qualité « Mobile ».
func _cards() -> Array:
	var info := model.info
	var w: float = float(info["width"]) * 0.5
	var half: float = info["half_length"]
	var cowl_y: float = info["cowl"][0]
	var cowl_z: float = info["cowl"][1]
	var belt: float = info["belt"]
	var axle: float = info["front_axle"]
	var rear: float = float(info["wheelbase"]) - axle
	var lamp: float = info["headlight"].y
	return [
		[Vector3(0.12, cowl_y - 0.05, cowl_z - 0.10), Vector2(1.55, 0.85), 0.24, 0.50, 1, 0],
		[Vector3(-0.10, lamp + 0.08, -half + 0.16), Vector2(1.45, 0.95), 0.31, 0.58, 3, 0],
		[Vector3(-w + 0.06, lamp + 0.05, -axle - 0.05), Vector2(1.10, 0.85), 0.38, 0.62, 1, 1],
		[Vector3(w - 0.06, lamp + 0.05, -axle + 0.10), Vector2(1.10, 0.90), 0.42, 0.66, 3, 1],
		[_hood + Vector3(0.08, -0.12, 0.18), Vector2(2.45, 3.45), 0.42, 0.80, 0, 0],
		[_hood + Vector3(-0.20, -0.16, -0.22), Vector2(2.10, 2.75), 0.50, 0.84, 2, 1],
		[Vector3(0.25, 0.03, -half + 0.35), Vector2(1.70, 0.66), 0.60, 0.82, 1, 2],
		[Vector3(-0.28, belt - 0.22, cowl_z + 0.95), Vector2(2.15, 2.90), 0.68, 0.94, 2, 0],
		[Vector3(0.24, belt - 0.20, cowl_z + 1.65), Vector2(2.35, 3.25), 0.76, 0.99, 0, 0],
		[Vector3(-w * 0.92, belt - 0.02, cowl_z + 1.05), Vector2(1.60, 1.45), 0.74, 0.96, 3, 1],
		[Vector3(w * 0.92, belt - 0.02, cowl_z + 1.20), Vector2(1.65, 1.50), 0.78, 0.98, 1, 1],
		[Vector3(-w * 0.96, 0.10, -axle), Vector2(0.85, 0.95), 0.74, 0.95, 1, 2],
		[Vector3(w * 0.96, 0.10, -axle), Vector2(0.85, 0.95), 0.76, 0.96, 3, 2],
		[Vector3(-w * 0.96, 0.10, rear), Vector2(0.85, 0.90), 0.86, 1.0, 3, 2],
		[Vector3(w * 0.96, 0.10, rear), Vector2(0.85, 0.90), 0.88, 1.0, 1, 2],
		[Vector3(0.0, belt - 0.12, half - 0.45), Vector2(2.05, 2.70), 0.84, 1.0, 2, 1],
	]


func _build(quality: int) -> void:
	quality = clampi(quality, 0, 4)
	_flame = ShaderMaterial.new()
	_flame.shader = load("res://shaders/feu_flamme.gdshader")
	_flame.set_shader_parameter("grand", _texture("feu_grand.png"))
	_flame.set_shader_parameter("frange", _texture("feu_frange.png"))
	_flame.set_shader_parameter("shift", randf())
	_flame.render_priority = 1                               # par-dessus la fumée : elle ne doit pas éteindre les flammes
	_flames = MeshInstance3D.new()
	_flames.mesh = _card_mesh([2, 2, 1, 1, 0][quality])
	_flames.material_override = _flame
	_flames.custom_aabb = AABB(Vector3(-4.0, -5.0, -5.0), Vector3(8, 10, 10))
	add_child(_flames)

	_wisps = _smoke(WISPS[quality], 3.0, Color(0.42, 0.40, 0.38), 1.6)
	_wisps.emission_box_extents = Vector3(float(model.info["width"]) * 0.34, 0.03, 0.42)
	_wisps.initial_velocity_min = 0.5
	_wisps.initial_velocity_max = 1.3
	_wisps.gravity = Vector3(0, 0.45, 0)
	_wisps.scale_amount_min = 0.9
	_wisps.scale_amount_max = 1.7
	_column = _smoke(PUFFS[quality], 9.0, Color(0.050, 0.045, 0.042), 9.0)
	_column.gravity = Vector3.ZERO
	_column.initial_velocity_min = 2.6
	_column.initial_velocity_max = 3.7
	_column.scale_amount_min = 4.6
	_column.scale_amount_max = 7.4

	_wisp_ink = _wisps.mesh.surface_get_material(0)
	_column_ink = _column.mesh.surface_get_material(0)

	_embers = CPUParticles3D.new()
	var quad := QuadMesh.new()
	var spark := ShaderMaterial.new()
	spark.shader = load("res://shaders/feu_etincelle.gdshader")
	spark.render_priority = 2
	quad.material = spark
	_embers.mesh = quad
	_embers.amount = EMBERS[quality]
	_embers.lifetime = 2.3
	_embers.lifetime_randomness = 0.55
	_embers.local_coords = false
	_embers.emitting = false
	Puffs.asleep(_embers)
	_embers.particle_flag_align_y = true
	_embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_embers.direction = Vector3.UP
	_embers.spread = 34.0
	_embers.initial_velocity_min = 0.9
	_embers.initial_velocity_max = 4.4
	_embers.gravity = Vector3(0, 0.9, 0)
	_embers.damping_min = 0.4
	_embers.damping_max = 1.6
	_embers.tangential_accel_min = -2.6
	_embers.tangential_accel_max = 2.6
	_embers.scale_amount_min = 0.5
	_embers.scale_amount_max = 1.6
	var cooling := Gradient.new()
	cooling.offsets = PackedFloat32Array([0.0, 0.08, 0.45, 1.0])
	cooling.colors = PackedColorArray([Color(9.0, 5.2, 1.9, 0.0), Color(9.0, 4.4, 1.2), Color(6.0, 1.7, 0.25), Color(1.6, 0.12, 0.01, 0.0)])
	_embers.color_ramp = cooling
	_embers.layers = 2
	_embers.custom_aabb = AABB(Vector3(-9, -3, -9), Vector3(18, 14, 18))
	add_child(_embers)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.55, 0.25)
	_light.light_energy = 0.0
	_light.light_specular = 0.5
	_light.omni_attenuation = 1.35
	_light.shadow_enabled = quality <= Graphics.HIGH
	_light.shadow_blur = 1.6
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 90.0
	_light.distance_fade_length = 25.0
	_light.distance_fade_shadow = 28.0
	add_child(_light)

	if quality <= Graphics.BALANCED:
		_air = MeshInstance3D.new()
		var pane := QuadMesh.new()
		var haze := ShaderMaterial.new()
		haze.shader = load("res://shaders/feu_air.gdshader")
		haze.set_shader_parameter("noise_texture", CarModel.noise())
		haze.render_priority = -2                            # avant la fumée et les flammes : après, il les effacerait
		pane.material = haze
		_air.mesh = pane
		_air.visibility_range_end = [22.0, 17.0, 12.0][quality]
		_air.custom_aabb = AABB(Vector3(-1.5, -1.0, -1.5), Vector3(3, 3, 3))
		_air.layers = 2
		add_child(_air)
	else:
		_air = null

	_roar = AudioStreamPlayer3D.new()
	_roar.stream = Son.stream("feu_boucle")
	_roar.bus = "Bruitages"
	_roar.unit_size = 5.0
	_roar.max_distance = 110.0
	_roar.volume_db = -80.0
	_roar.position = _hood
	add_child(_roar)
	_flames.layers = 2
	for node: Node3D in [_wisps, _column, _embers, _light, _air]:
		if node != null:
			node.top_level = true                            # toujours debout, même si la voiture est sur le toit


## Tous les panneaux en un seul objet : un seul appel d'affichage, et rien à calculer en GDScript.
func _card_mesh(most: int) -> ArrayMesh:
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var custom := PackedFloat32Array()
	var index := PackedInt32Array()
	for card: Array in _cards():
		if int(card[5]) > most:
			continue
		var first := points.size()
		var phase := fmod(first * 0.0977 + 0.13, 1.0)
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			points.append(card[0])
			uv.append(corner)
			uv2.append(card[1])
			custom.append_array([phase, card[2], card[3], card[4]])
		index.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_CUSTOM0] = custom
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh


func _smoke(count: int, life: float, tint: Color, reach: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/feu_fumee.gdshader")
	m.set_shader_parameter("six_a", _texture("feu_fumee_a.png"))
	m.set_shader_parameter("six_b", _texture("feu_fumee_b.png"))
	m.set_shader_parameter("soot", tint)
	m.set_shader_parameter("reach", reach * 0.28)
	m.render_priority = -1
	quad.material = m
	p.mesh = quad
	p.amount = count
	p.lifetime = life
	p.lifetime_randomness = 0.25
	p.local_coords = false
	p.emitting = false
	Puffs.asleep(p)
	p.draw_order = CPUParticles3D.DRAW_ORDER_INDEX   # jamais par profondeur : si la voiture bouge après ce calcul, le moteur mélange les couleurs des bouffées (noires)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.direction = Vector3.UP
	p.spread = 13.0
	p.angle_min = -26.0
	p.angle_max = 26.0
	p.angular_velocity_min = -9.0
	p.angular_velocity_max = 9.0
	p.anim_offset_max = 1.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.30), 0.0, 1.7)
	grow.add_point(Vector2(0.35, 0.66), 0.8, 0.8)
	grow.add_point(Vector2(1.0, 1.0), 0.45, 0.0)
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.07, 0.45, 1.0])
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.92), Color(1, 1, 1, 0.70), Color(1, 1, 1, 0.0)])
	p.color_ramp = fade
	p.layers = 2
	p.custom_aabb = AABB(Vector3(-24, -4, -24), Vector3(48, 52, 48))
	add_child(p)
	return p


# --- Vie du feu ------------------------------------------------------------------------------

func _ready() -> void:
	if level > 0.0 and model != null:
		_wake()


func _wake() -> void:
	if model == null or is_processing():
		return
	visible = true
	_was = global_position
	set_process(true)


## Montre tout de suite le niveau demandé, avec une colonne de fumée déjà formée (photos, cinématique, ami qui arrive).
func snap() -> void:
	_shown = level
	_show()                                                  # d'abord la place et le vent : la colonne se forme avec
	for p: CPUParticles3D in [_wisps, _column, _embers]:
		if p.emitting:
			p.preprocess = p.lifetime
			p.restart()
			p.preprocess = 0.0


func _process(delta: float) -> void:
	_time += delta
	var here := global_position
	if delta > 0.0:
		_speed = _speed.lerp(((here - _was) / delta).limit_length(70.0), minf(1.0, delta * 6.0))
	_was = here
	_shown = move_toward(_shown, level, delta * (0.55 if level > _shown else 0.28))
	_show()
	if chars and level > 0.0:
		_char(delta)
	if _shown <= 0.0 and level <= 0.0:
		_wisps.emitting = false
		_column.emitting = false
		_embers.emitting = false
		if _time > 12.0 and _column.get_meta("fin", 0.0) < _time:      # les dernières bouffées ont fini de monter
			visible = false
			set_process(false)
	else:
		_column.set_meta("fin", _time + _column.lifetime)


## Place d'un point de la voiture dans le monde, dans un repère tourné comme elle mais toujours debout :
## qu'elle soit sur ses roues, sur le flanc ou sur le toit, le feu et la fumée montent vers le ciel.
func _stand(local: Vector3, higher := 0.0) -> Transform3D:
	var here := global_transform
	var ahead := -here.basis.z if absf(here.basis.z.y) < 0.95 else here.basis.y
	ahead.y = 0.0
	var at := here * local
	at.y = maxf(at.y, here.origin.y) + higher
	return Transform3D(Basis.looking_at(ahead.normalized(), Vector3.UP), at)


func _tint(ink: ShaderMaterial, density: float, hearth: Vector3, glow: Vector3) -> void:
	ink.set_shader_parameter("density", density)
	ink.set_shader_parameter("hearth", hearth)
	ink.set_shader_parameter("glow", glow)


func _show() -> void:
	var l := _shown
	var up := Vector3.UP
	var lean := ((breeze * 0.16 - _speed * 0.085).limit_length(1.5))
	lean -= up * lean.dot(up)
	_flame.set_shader_parameter("level", l)
	_flame.set_shader_parameter("lean", lean)
	_flames.visible = l > 0.20
	# la lueur danse : un battement lent du brasier, et des sursauts plus vifs
	var beat := 0.80 + 0.13 * sin(_time * 8.3) * sin(_time * 3.1 + 1.0) + 0.09 * sin(_time * 17.0 + 2.0) + 0.07 * sin(_time * 29.0) * sin(_time * 5.3)
	var blaze := smoothstep(0.22, 1.0, l)
	_light.visible = l > 0.22
	_light.light_energy = blaze * lerpf(3.6, 1.0, day) * beat
	_light.omni_range = lerpf(4.0, 14.0, blaze)
	# couchée : la couture de ses ombres passe à sa hauteur, pas en travers de la route
	var lamp := _stand(_hood + Vector3(0.10 * sin(_time * 6.1), 0.0, lerpf(-0.35, 0.8, smoothstep(0.75, 1.0, l))), 0.60 + 0.70 * blaze + 0.08 * sin(_time * 9.7))
	_light.global_transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5), lamp.origin)
	# fumée claire d'abord, puis la colonne noire ; elle sort de tout l'habitacle quand il brûle
	var spread := smoothstep(0.65, 1.0, l)
	var length := float(model.info["half_length"])
	var width := float(model.info["width"])
	_wisps.emitting = l > 0.02 and l < 0.80
	_column.emitting = l > 0.26
	# la colonne naît au bout des flammes, pas devant elles
	_column.global_transform = _stand(_hood + Vector3(0, 0, lerpf(0.0, length * 0.55, spread)), lerpf(0.35, 2.10, blaze))
	_wisps.global_transform = _stand(_hood + Vector3(0, 0.02, 0))
	_column.emission_box_extents = Vector3(width * 0.30, 0.10, lerpf(0.30, length * 0.55, spread))
	_column.gravity = breeze * 0.42 + Vector3(0, 0.02, 0)
	_wisps.gravity = breeze * 0.55 + Vector3(0, 0.45, 0)
	var hearth := _stand(_hood + Vector3(0, 0, spread * length * 0.4), 0.8 + 0.5 * blaze).origin
	var glow := Vector3(1.0, 0.30, 0.07) * blaze * beat * 0.7
	_wisp_ink.set_shader_parameter("soot", Color(0.40, 0.385, 0.365).lerp(Color(0.10, 0.092, 0.085), smoothstep(0.0, 0.32, l)))
	_wisp_ink.set_shader_parameter("milk", 1.0 - smoothstep(0.0, 0.25, l))
	_tint(_wisp_ink, smoothstep(0.02, 0.16, l) * (1.0 - 0.6 * smoothstep(0.55, 0.8, l)), hearth, glow)
	_tint(_column_ink, smoothstep(0.26, 0.62, l), hearth, glow)
	_embers.emitting = l > 0.33
	_embers.global_transform = _stand(_hood + Vector3(0, 0, spread * length * 0.4), 0.25)
	_embers.emission_box_extents = Vector3(width * 0.42, 0.18, lerpf(0.35, length * 0.7, spread))
	_embers.gravity = breeze * 0.7 + Vector3(0, 0.9, 0)
	if _air != null:
		var hot := smoothstep(0.12, 0.6, l)
		_air.visible = hot > 0.0
		_air.global_transform = _stand(_hood, 0.10)
		_air.scale = Vector3(1.9, lerpf(1.2, 2.9, hot), 1.0)
		var m: ShaderMaterial = _air.mesh.surface_get_material(0)
		m.set_shader_parameter("strength", hot)
		m.set_shader_parameter("lean", lean)
	var loud := 0.0 if quiet else smoothstep(0.10, 1.0, l)
	if loud > 0.004:
		_roar.volume_db = linear_to_db(0.10 + 1.15 * loud)
		_roar.pitch_scale = lerpf(1.18, 0.92, loud)
		if not _roar.playing:
			_roar.play(randf() * 3.0)
	elif _roar.playing:
		_roar.stop()


# --- Ce que le feu détruit -------------------------------------------------------------------

func _list_windows() -> void:
	_todo.clear()
	for id: int in [6, 5, 1, 4, 3, 2]:
		if id == 1 or (model.has_window(id) and not model.window_broken(id)):
			_todo.append([0.74 + _todo.size() * 0.035, "vitre", id])
	for i in 4:
		_todo.append([0.84 + i * 0.045, "pneu", i])


## Le feu gagne la tôle de l'avant vers l'arrière ; les vitres puis les pneus éclatent l'un après l'autre.
func _char(delta: float) -> void:
	_pop_wait -= delta
	if _pop_wait <= 0.0:
		for row: Array in _todo:
			if _shown >= float(row[0]):
				_todo.erase(row)
				_pop_wait = randf_range(0.7, 2.6)
				_pop(row[1], row[2])
				break
	var most := smoothstep(0.28, 0.98, _shown)
	if most > _burnt:
		_burnt = minf(most, _burnt + delta / FULL_BURN * (0.35 + 0.65 * _shown))
		if absf(_burnt - float(model.look.get("burnt", 0.0))) > 0.006 or _burnt == 1.0:
			model.set_burnt(_burnt)


func _pop(what: String, index: int) -> void:
	if what == "vitre":
		if index > 1:
			model.break_window(index)
		if not quiet:
			Son.play_at("verre_%d" % (randi() % 3), global_transform * Vector3(0, float(model.info["belt"]) + 0.15, 0.2), 2.0, randf_range(0.85, 1.0))
	elif not quiet:
		Son.play_at("pneu_eclate", global_transform * model.wheel_positions()[index], 3.0, randf_range(0.85, 0.98))
	popped.emit(what, index)
