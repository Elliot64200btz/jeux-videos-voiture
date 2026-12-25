class_name Pallet
extends RefCounted
## Palette en bois de 120 x 80 cm, planche par planche : une seule forme pour toutes les piles de la casse.

const HEIGHT := 0.144

static var _mesh: ArrayMesh
static var _wood: ShaderMaterial


static func mesh() -> ArrayMesh:
	if _mesh == null:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for i in 5:
			_board(st, rng, Vector3(0, 0.133, -0.3275 + i * 0.16375), Vector3(1.2, 0.022, 0.145 if i % 2 == 0 else 0.10), true)
		for x in [-0.5275, 0.0, 0.5275]:
			_board(st, rng, Vector3(x, 0.111, 0), Vector3(0.145, 0.022, 0.8), false)
			for z in [-0.35, 0.0, 0.35]:
				_board(st, rng, Vector3(x, 0.061, z), Vector3(0.145, 0.078, 0.145 if z == 0.0 else 0.10), true)
		for z in [-0.35, 0.0, 0.35]:
			_board(st, rng, Vector3(0, 0.011, z), Vector3(1.2, 0.022, 0.145 if z == 0.0 else 0.10), true)
		_mesh = st.commit()
	return _mesh


static func wood() -> ShaderMaterial:
	if _wood == null:
		_wood = ShaderMaterial.new()
		_wood.shader = load("res://scripts/world/wood.gdshader")
		_wood.set_shader_parameter("noise", load("res://assets/textures/bruit.png"))
	return _wood


## Une planche : la texture suit le fil du bois (en mètres), la couleur porte sa teinte et marque les bouts sciés.
static func _board(st: SurfaceTool, rng: RandomNumberGenerator, center: Vector3, size: Vector3, along_x: bool) -> void:
	plank(st, rng, center, size, 0 if along_x else 2)


## grain : l'axe que suit le fil du bois (0 = x, 1 = y, 2 = z).
static func plank(st: SurfaceTool, rng: RandomNumberGenerator, center: Vector3, size: Vector3, grain: int) -> void:
	var tone := rng.randf()
	var shift := Vector2(rng.randf() * 7.0, rng.randf() * 7.0)
	for axis in 3:
		for side in [-1.0, 1.0]:
			var normal := Vector3.ZERO
			normal[axis] = side
			var u_axis := grain if axis != grain else (axis + 1) % 3
			var v_axis := 3 - axis - u_axis
			var u := Vector3.ZERO
			u[u_axis] = size[u_axis] * 0.5
			var v := Vector3.ZERO
			v[v_axis] = size[v_axis] * 0.5
			if u.cross(v).dot(normal) < 0.0:
				v = -v
			var middle := center + normal * size[axis] * 0.5
			var corners := [middle - u - v, middle + u - v, middle + u + v, middle - u + v]
			for k in [0, 2, 1, 0, 3, 2]:
				var p: Vector3 = corners[k]
				st.set_normal(normal)
				st.set_color(Color(tone, 0.0 if axis == grain else 1.0, 0.0))
				st.set_uv(Vector2(p[u_axis], p[v_axis]) + shift)
				st.add_vertex(p)
