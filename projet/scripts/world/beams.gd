extends MultiMeshInstance3D
## Cônes de lumière et halos des lampadaires : tous dessinés en une seule fois (instancing), seulement quand ils sont allumés.
## En « Élevée » et « Ultra », la vraie brume éclairée les remplace ; le halo reste.

const SEG := 24

var _ink: ShaderMaterial
var amount := 0.1


func setup(world: World) -> void:
	add_to_group("qualite")
	var heads: Array = world.lamp_heads.duplicate()
	heads.append_array(world.places.lamps)
	_ink = ShaderMaterial.new()
	_ink.shader = load("res://scripts/world/lamp_beam.gdshader")
	_ink.set_shader_parameter("noise", world.scenery.noise())
	custom_aabb = AABB(Vector3(-2000, -200, -2000), Vector3(4000, 800, 4000))      # les reflets bougent avec l'œil
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _shape()
	mm.instance_count = heads.size()
	for i in heads.size():
		var p: Vector3 = heads[i][0]
		var high := clampf(p.y - world.ground_at(p.x, p.z), 2.5, 14.0)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(high * 0.62, high, high * 0.62)), p))
	multimesh = mm
	material_override = _ink
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layers = 2                               # les reflets figés ne les voient pas
	visible = false


## Un cône ouvert vers le bas, haut et large d'un mètre, puis le carré du halo (UV2.y = 1) et celui du reflet au sol (UV2.y = 2).
static func _shape() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in SEG:
		var a := Vector3(cos(TAU * k / SEG), 0, sin(TAU * k / SEG))
		var b := Vector3(cos(TAU * (k + 1) / SEG), 0, sin(TAU * (k + 1) / SEG))
		for q: Array in [[a, 0.0], [b, 0.0], [b, 1.0], [a, 0.0], [b, 1.0], [a, 1.0]]:
			var out: Vector3 = q[0]
			var down: float = q[1]
			st.set_normal(out)
			st.set_uv(Vector2(0, down))
			st.set_uv2(Vector2.ZERO)
			st.add_vertex(out * down + Vector3(0, -down, 0))
	for what in [1, 2]:
		for c: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_normal(Vector3.UP)
			st.set_uv(c)
			st.set_uv2(Vector2(0, what))
			st.add_vertex(Vector3.ZERO)
	return st.commit()


## Part de brume, d'eau ou de poussière que la lumière éclaire.
func air(share: float) -> void:
	amount = share
	_show()


func light(on: float) -> void:
	visible = on > 0.02
	_ink.set_shader_parameter("power", on)


## L'œil est-il sous un toit ? Le sol y est sec : pas de reflet de lampe tout près de lui.
func roofed(share: float) -> void:
	_ink.set_shader_parameter("indoors", share)
	CarModel._halo_material().set_shader_parameter("indoors", share)


func set_quality(_level: int) -> void:
	_show()


func _show() -> void:
	var real := Graphics.level <= Graphics.HIGH
	_ink.set_shader_parameter("air", 0.0 if real else amount)
	CarModel._halo_material().set_shader_parameter("air", 0.0 if real else amount)
	# en « Élevée », l'écran se reflète déjà en partie dans les flaques
	_ink.set_shader_parameter("mirror", 0.55 if real else 1.0)
	CarModel._halo_material().set_shader_parameter("mirror", 0.55 if real else 1.0)
