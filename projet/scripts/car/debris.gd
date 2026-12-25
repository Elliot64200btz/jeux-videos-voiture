class_name Debris
extends Node3D
## Éclats semés par les chocs : dés de verre trempé, plastique des feux, écailles de peinture.
## Ils rebondissent, puis restent sur la route. Un seul appel de dessin pour tous.

const CAPACITY := 720
## Taille mini et maxi (m), épaisseur relative, couleur (blanc : celle demandée).
const KINDS := {
	"verre": [0.006, 0.013, 0.75, Color(0.66, 0.78, 0.76)], "phare": [0.010, 0.032, 0.25, Color(0.70, 0.75, 0.76)],
	"rouge": [0.012, 0.042, 0.20, Color(0.42, 0.010, 0.010)], "orange": [0.010, 0.034, 0.20, Color(0.80, 0.26, 0.015)],
	"noir": [0.018, 0.075, 0.18, Color(0.022, 0.022, 0.024)], "peinture": [0.007, 0.024, 0.06, Color.WHITE],
	"rouille": [0.006, 0.022, 0.30, Color(0.16, 0.055, 0.020)]}

static var _here: Debris

var _chips: MultiMesh
var _next := 0
var _flying: Array = []


## Projette des éclats. at et velocity : dans le monde.
static func burst(parent: Node, at: Vector3, velocity: Vector3, kind: String, count: int, tint := Color.WHITE) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	if not is_instance_valid(_here) or not _here.is_inside_tree():
		_here = Debris.new()
		parent.add_child(_here)
	_here._throw(at, velocity, kind, count, tint)


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	_chips = MultiMesh.new()
	_chips.transform_format = MultiMesh.TRANSFORM_3D
	_chips.use_colors = true
	_chips.mesh = _shard()
	_chips.instance_count = CAPACITY
	_chips.visible_instance_count = 0
	var show_ := MultiMeshInstance3D.new()
	show_.multimesh = _chips
	show_.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	show_.custom_aabb = AABB(Vector3(-4000, -400, -4000), Vector3(8000, 1200, 8000))
	add_child(show_)


## Petit éclat anguleux : un prisme à base irrégulière, d'un mètre de côté avant mise à l'échelle.
func _shard() -> ArrayMesh:
	var base: Array = [Vector3(-0.5, 0, -0.36), Vector3(0.42, 0, -0.5), Vector3(0.5, 0, 0.22), Vector3(-0.12, 0, 0.5)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var up := Vector3(0, 0.5, 0)
	for i in range(1, 3):
		for p in [base[0] + up, base[i] + up, base[i + 1] + up, base[0] - up, base[i + 1] - up, base[i] - up]:
			st.add_vertex(p)
	for i in 4:
		var a: Vector3 = base[i]
		var b: Vector3 = base[(i + 1) % 4]
		for p in [a + up, a - up, b + up, b + up, a - up, b - up]:
			st.add_vertex(p)
	st.generate_normals()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.22
	m.metallic_specular = 0.7
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	return st.commit()


func _throw(at: Vector3, velocity: Vector3, kind: String, count: int, tint: Color) -> void:
	var k: Array = KINDS[kind]
	var ground := _ground(at)
	for i in count:
		var color: Color = k[3] if kind != "peinture" else tint
		color = color.lightened(randf_range(0.0, 0.18)) if randf() < 0.5 else color.darkened(randf_range(0.0, 0.25))
		var size: float = lerpf(k[0], k[1], randf() * randf())
		_chips.set_instance_color(_next, color)
		var chip := Chip.new()
		chip.index = _next
		chip.at = at + Vector3(randf_range(-0.16, 0.16), randf_range(-0.10, 0.14), randf_range(-0.16, 0.16))
		chip.speed = velocity * randf_range(0.35, 1.0) + Vector3(randfn(0.0, 1.1), randf_range(0.2, 2.6), randfn(0.0, 1.1))
		chip.turn = Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU))
		chip.axis = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5).normalized()
		chip.spin = randf_range(6.0, 24.0)
		chip.size = Vector3(size, size * float(k[2]), size * randf_range(0.6, 1.0))
		chip.ground = ground
		_flying.append(chip)
		_next = (_next + 1) % CAPACITY
		_chips.visible_instance_count = maxi(_chips.visible_instance_count, _next if _next > 0 else CAPACITY)
	set_physics_process(true)


func _ground(at: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.8, at + Vector3.DOWN * 6.0, 1)
	var found := get_world_3d().direct_space_state.intersect_ray(ray)
	return found["position"].y if not found.is_empty() else at.y - 0.6


func _physics_process(delta: float) -> void:
	for i in range(_flying.size() - 1, -1, -1):
		var c: Chip = _flying[i]
		c.speed.y -= 9.8 * delta
		c.speed *= 1.0 - 0.6 * delta
		c.at += c.speed * delta
		c.turn = Basis(c.axis, c.spin * delta) * c.turn
		var rest := c.ground + c.size.y * 0.5 + 0.002
		if c.at.y < rest and c.speed.y < 0.0:
			if c.hits == 0:
				c.ground = _ground(c.at)
				rest = c.ground + c.size.y * 0.5 + 0.002
			c.hits += 1
			c.at.y = rest
			c.speed = Vector3(c.speed.x * 0.5, -c.speed.y * 0.26, c.speed.z * 0.5)
			c.spin *= 0.5
			if c.speed.length() < 0.55 or c.hits > 5:
				c.turn = Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.RIGHT, randf_range(-0.12, 0.12))
				_flying.remove_at(i)
		_chips.set_instance_transform(c.index, Transform3D(c.turn.orthonormalized().scaled_local(c.size), c.at))
	if _flying.is_empty():
		set_physics_process(false)


class Chip:
	var index := 0
	var at := Vector3.ZERO
	var speed := Vector3.ZERO
	var turn := Basis.IDENTITY
	var axis := Vector3.UP
	var spin := 0.0
	var size := Vector3.ONE
	var ground := 0.0
	var hits := 0
