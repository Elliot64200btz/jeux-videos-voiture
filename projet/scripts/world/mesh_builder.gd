class_name MeshBuilder
extends RefCounted
## Regroupe la géométrie par matériau pour limiter le nombre d'objets à dessiner.
## Les faces sont données dans le sens inverse des aiguilles d'une montre vues de face.

var ground := -INF                         # le dessous d'une boîte posée plus bas que ça ne se voit jamais : on ne le dessine pas.
                                           # Dès qu'il est donné, ce qui est à plat au sol ou au plafond ne porte pas d'ombre non plus

var _surfaces := {}


func _st(mat: Material) -> SurfaceTool:
	if not _surfaces.has(mat):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_surfaces[mat] = st
	return _surfaces[mat]


func tri(mat: Material, a: Vector3, b: Vector3, c: Vector3, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
	var st := _st(mat)
	var n := (b - a).cross(c - a).normalized()
	for pair in [[a, ua], [c, uc], [b, ub]]:
		st.set_normal(n)
		st.set_uv(pair[1])
		st.add_vertex(pair[0])


func quad(mat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	tri(mat, a, b, c, Vector2(0, 1), Vector2(1, 1), Vector2(1, 0))
	tri(mat, a, c, d, Vector2(0, 1), Vector2(1, 0), Vector2(0, 0))


func box(mat: Material, center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var h := size * 0.5
	var p := func(x: float, y: float, z: float) -> Vector3:
		return center + basis * Vector3(x * h.x, y * h.y, z * h.z)
	quad(mat, p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1))
	quad(mat, p.call(1, -1, -1), p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(1, 1, -1))
	quad(mat, p.call(1, -1, 1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1))
	quad(mat, p.call(-1, -1, -1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1))
	quad(mat, p.call(-1, 1, 1), p.call(1, 1, 1), p.call(1, 1, -1), p.call(-1, 1, -1))
	if center.y - h.y > ground:
		quad(mat, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), p.call(-1, -1, 1))


## Toit à deux pentes : "base" est le centre au niveau du haut des murs.
func gable_roof(roof: Material, gable: Material, base: Vector3, width: float, depth: float, height: float, yaw := 0.0) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var w := width * 0.5
	var d := depth * 0.5
	var at := func(x: float, y: float, z: float) -> Vector3:
		return base + basis * Vector3(x, y, z)
	var ov := 0.35
	var drop := height * ov / d
	var w2 := w + 0.2
	quad(roof, at.call(-w2, -drop, d + ov), at.call(w2, -drop, d + ov), at.call(w2, height, 0), at.call(-w2, height, 0))
	quad(roof, at.call(w2, -drop, -d - ov), at.call(-w2, -drop, -d - ov), at.call(-w2, height, 0), at.call(w2, height, 0))
	tri(gable, at.call(w, 0, d), at.call(w, 0, -d), at.call(w, height, 0))
	tri(gable, at.call(-w, 0, -d), at.call(-w, 0, d), at.call(-w, height, 0))


func cylinder(mat: Material, base: Vector3, radius: float, height: float, segments := 12) -> void:
	var up := Vector3(0, height, 0)
	for i in segments:
		var a0 := TAU * i / segments
		var a1 := TAU * (i + 1) / segments
		var p0 := base + Vector3(cos(a0) * radius, 0, sin(a0) * radius)
		var p1 := base + Vector3(cos(a1) * radius, 0, sin(a1) * radius)
		quad(mat, p1, p0, p0 + up, p1 + up)
		tri(mat, base + up, p1 + up, p0 + up)


## Petite boule (ampoules de guirlande).
func ball(mat: Material, center: Vector3, r: float) -> void:
	var at := func(i: int, j: int) -> Vector3:
		var a := TAU * i / 7.0
		var b := PI * j / 4.0
		return center + Vector3(cos(a) * sin(b), cos(b) * 1.15, sin(a) * sin(b)) * r
	for i in 7:
		tri(mat, at.call(0, 0), at.call(i, 1), at.call(i + 1, 1))
		tri(mat, at.call(0, 4), at.call(i + 1, 3), at.call(i, 3))
		for j in [1, 2]:
			quad(mat, at.call(i, j + 1), at.call(i + 1, j + 1), at.call(i + 1, j), at.call(i, j))


## Poutre droite entre deux points (fils, gouttières...).
func beam(mat: Material, a: Vector3, b: Vector3, thickness: float) -> void:
	var along := b - a
	var side := along.cross(Vector3.UP)
	if side.length() < 0.001:
		side = Vector3.RIGHT
	side = side.normalized() * thickness * 0.5
	var up := side.cross(along).normalized() * thickness * 0.5
	var at_a := [a - side - up, a + side - up, a + side + up, a - side + up]
	for i in 4:
		var j := (i + 1) % 4
		quad(mat, at_a[j], at_a[i], at_a[i] + along, at_a[j] + along)


func commit(parent: Node3D) -> void:
	for mat in _surfaces:
		var st: SurfaceTool = _surfaces[mat]
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = mat
		var room := mi.mesh.get_aabb()
		# au sol, ou en hauteur sous un toit ou un capot ; entre les deux (tables du café), l'ombre se verrait
		if ground > -INF and room.size.y < 0.07 and (room.end.y < 0.1 or room.position.y > 4.0):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
	_surfaces.clear()
