extends Job
## Tondre une pelouse : on pousse la tondeuse, l'herbe haute se couche derrière elle. Payé à la surface vraiment tondue.

const JobYard := preload("res://scripts/jobs/job_yard.gd")
const STEP := 0.42                        # écart entre deux touffes
const WIDTH := 0.46                       # demi-largeur coupée
const ENOUGH := 0.96

var _lawn := Rect2()
var _grass: MultiMeshInstance3D
var _at := PackedVector2Array()
var _cut := PackedByteArray()
var _done := 0
var _rolling := false
var _machine: Node3D
var _parked := Vector3.ZERO
var _engine: AudioStreamPlayer3D
var _clips: CPUParticles3D
var _said := ""
var _lit := false


static func lesson(_id: String) -> Array:
	return ["Solange : « On a perdu un nain de jardin là-dedans en avril. S'il est toujours vivant, ramène-le. »",
		"Prends la tondeuse avec %s, puis marche : elle coupe devant toi." % Controls.label("interact"),
		"Fais des bandes bien droites, comme un vrai jardinier : repasser deux fois au même endroit fait perdre du temps."]


static func hurdle(j: Jobs) -> String:
	return "L'herbe est trempée : on ne tond pas sous la pluie." if j.game.world.weather.wet > 0.35 else ""


func begin() -> void:
	_lawn = pick(JobYard.LAWNS)
	var middle := _lawn.get_center()
	center = Vector3(middle.x, 0, middle.y)
	reach = 40.0
	limit = _lawn.get_area() * 1.25 + 40.0
	_parked = ground(_lawn.position.x - 0.9, _lawn.position.y + 1.0)
	_machine = JobProps.put(self, "tondeuse", _parked, -PI / 2, 60.0)
	_grow()
	_said = "La tondeuse est au coin de la pelouse."
	game._on_place_chosen(["Tondeuse", Vector2(_parked.x, _parked.z)])


func _grow() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _tuft(game.world.scenery.noise())
	var cols := int(_lawn.size.x / STEP)
	var rows := int(_lawn.size.y / STEP)
	for i in cols:
		for j in rows:
			_at.append(_lawn.position + Vector2((i + 0.5) * STEP + dice.randf_range(-0.12, 0.12), (j + 0.5) * STEP + dice.randf_range(-0.12, 0.12)))
	_cut.resize(_at.size())
	mm.instance_count = _at.size()
	for k in _at.size():
		var size := dice.randf_range(0.8, 1.25)
		var p := ground(_at[k].x, _at[k].y)
		mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, dice.randf() * TAU).scaled(Vector3(size, size * dice.randf_range(0.85, 1.2), size)), p))
		mm.set_instance_color(k, Color(dice.randf(), dice.randf(), 0.0))      # lu par herbe_haute.gdshader
	_grass = MultiMeshInstance3D.new()
	_grass.multimesh = mm
	_grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grass.layers = 2
	_grass.visibility_range_end = 90.0
	add_child(_grass)


## Touffe d'herbe haute : trois plans croisés avec la même image que l'herbe du pays.
static func _tuft(noise: Texture2D) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var turn := PI * k / 3.0
		var r := Vector3(cos(turn), 0, sin(turn)) * 0.27
		var up := Vector3(0, 0.46, 0)
		var corners := [-r, r, r + up, -r + up]
		var uvs := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv(uvs[i])
			st.add_vertex(corners[i])
	st.index()
	var mesh := st.commit()
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/herbe_haute.gdshader")
	m.set_shader_parameter("tuft", load("res://assets/world/grass_tuft.png"))
	m.set_shader_parameter("lawn", load("res://assets/textures/lawn_diff.jpg"))
	m.set_shader_parameter("dry", load("res://assets/textures/grass_diff.jpg"))
	m.set_shader_parameter("noise", noise)
	mesh.surface_set_material(0, m)
	return mesh


func offer(at: Vector3) -> Array:
	if _rolling:
		if share() > ENOUGH:
			return ["Ranger la tondeuse et se faire payer", _finish]
		return ["Lâcher la tondeuse", _let_go]
	if at.distance_to(_parked) < 1.9:
		return ["Lancer la tondeuse", _grab]
	if share() > 0.5 and at.distance_to(JobYard.POSTS[boss][0]) < 2.6:
		return ["Se faire payer", _finish]
	return []


func _grab() -> void:
	_machine.visible = false
	carry("tondeuse", 0.28)
	roll(Vector3(0, -1.02, -0.78), 0.0)
	_rolling = true
	Son.play("demarreur", -10.0, 1.6)
	_engine = AudioStreamPlayer3D.new()
	_engine.stream = Son.stream("pompe")
	_engine.bus = "Bruitages"
	_engine.volume_db = -6.0
	_engine.pitch_scale = 1.9
	arms.add_child(_engine)
	_engine.play()
	_clips = CPUParticles3D.new()
	_clips.emitting = false
	_clips.amount = 24
	_clips.lifetime = 0.5
	_clips.local_coords = false
	_clips.direction = Vector3(1, 0.5, 0)
	_clips.spread = 25.0
	_clips.initial_velocity_min = 1.2
	_clips.initial_velocity_max = 2.4
	var blade := BoxMesh.new()
	blade.size = Vector3(0.006, 0.002, 0.04)
	_clips.mesh = blade
	_clips.material_override = JobProps.paint(Color(0.16, 0.27, 0.06), 0.9)
	_clips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arms.add_child(_clips)
	_clips.position = Vector3(0.28, -0.85, -0.8)
	_said = "Des bandes bien droites !"


func _let_go() -> void:
	var a: PlayerAvatar = game.avatar
	var ahead := a.global_position - a.body.global_basis.z * 1.2
	_parked = ground(ahead.x, ahead.z)
	_rolling = false
	put_down()
	_machine.visible = true
	_machine.global_position = _parked
	_machine.rotation.y = a.body.rotation.y


func tick(delta: float) -> void:
	if _rolling:
		if not _engine.playing:
			_engine.play()
		_mow(delta)
	if seconds > limit * 1.7:
		_said = "La nuit va tomber : on s'arrête là."
		_finish()


func _mow(_delta: float) -> void:
	var body: Node3D = game.avatar.body
	var ahead := body.global_position - body.global_basis.z * 1.2
	var p := Vector2(ahead.x, ahead.z)
	var hit := false
	if _lawn.grow(0.6).has_point(p):
		var mm := _grass.multimesh
		for k in _at.size():
			if _cut[k] == 0 and absf(_at[k].x - p.x) < WIDTH and _at[k].distance_squared_to(p) < WIDTH * WIDTH:
				_cut[k] = 1
				_done += 1
				hit = true
				var t := mm.get_instance_transform(k)
				t.basis = t.basis.scaled(Vector3(0.6, 0.10, 0.6))
				mm.set_instance_transform(k, t)
	_clips.emitting = hit
	if share() > ENOUGH and not _lit:
		_lit = true
		_said = "Impeccable ! Range la tondeuse."
		Son.play("ui_succes", -10.0, 1.0, "Interface")


func share() -> float:
	return float(_done) / maxi(1, _at.size())


func tasks() -> Array:
	return [["Pelouse tondue : %d %%" % int(share() * 100.0), 2 if share() > ENOUGH else 1], ["Ranger la tondeuse", 1 if share() > ENOUGH else 0]]


func note() -> String:
	return _said


func gauge() -> Array:
	return ["Tonte", share(), Color(0.40, 0.88, 0.45) if share() > ENOUGH else UIKit.ORANGE]


func goals() -> Array:
	if not _rolling:
		return [[Vector2(_parked.x, _parked.z), "Tondeuse"]]
	var c := _lawn.get_center()
	return [[c, "Pelouse"]]


func due() -> int:
	return int(_lawn.get_area() * 0.55 * share() * 0.6)


func doing() -> String:
	return "boulot_tonte"


func _finish() -> void:
	var late := clampf((seconds - limit) / limit, 0.0, 0.6) * 0.4
	var q := clampf(share() / ENOUGH - late, 0.0, 1.0)
	var lines: Array = [["%d m² de pelouse" % int(_lawn.get_area() * share()), int(round(_lawn.get_area() * 0.55 * share() * JobBook.raise(boss)))]]
	if q >= 0.95 and seconds < limit * 0.75:
		lines.append(["Prime : bandes bien droites", 8])
	jobs.finish(q, lines, "Solange : « %s »" % ("Un vrai terrain de tennis ! Le nain de jardin te remercie." if q >= 0.8 else "Il reste des touffes. On dirait mon neveu après le coiffeur."))
