class_name RoadMesh
extends RefCounted
## Fabrique les routes : chaussée bombée ou relevée dans les virages, accotements, collisions.
## Le marquage au sol, l'usure et l'eau sont peints par road.gdshader.

enum { PLAIN, CENTER, EDGES }          # sans marquage, axe seul, axe et rives

const PIECE := 24                      # tronçons par morceau affiché


## Vecteur vers la droite de la route, à chaque point.
static func rights(points: PackedVector3Array, closed: bool) -> PackedVector3Array:
	var n := points.size()
	var out := PackedVector3Array()
	for i in n:
		var a := points[(i - 1 + n) % n] if closed or i > 0 else points[i]
		var b := points[(i + 1) % n] if closed or i < n - 1 else points[i]
		var d := b - a
		out.append(Vector3(-d.z, 0, d.x).normalized())
	return out


## Pose une route. "extra" : tableaux facultatifs camber, fade et curve (un nombre par point).
static func build(parent: Node3D, points: PackedVector3Array, width: float, style: int, closed: bool, surface: Material,
		verge: Material, faces: PackedVector3Array, verge_faces: PackedVector3Array, extra := {}, lift := 0.0) -> void:
	var n := points.size()
	var half := width * 0.5
	var side := rights(points, closed)
	var camber: PackedFloat32Array = extra.get("camber", PackedFloat32Array())
	var fade: PackedFloat32Array = extra.get("fade", PackedFloat32Array())
	var curve: PackedFloat32Array = extra.get("curve", PackedFloat32Array())
	# profil en travers : la chaussée, puis l'accotement de chaque côté
	var profile := [Vector2(-half - 2.1, -0.29), Vector2(-half - 0.8, -0.035), Vector2(-half, -0.004)]
	var rows: Array = []
	var along := PackedFloat32Array()
	var walked := 0.0
	var count := n + 1 if closed else n
	for k in count:
		var i := k % n
		if k > 0:
			walked += points[i].distance_to(points[(i - 1 + n) % n])
		along.append(walked)
		var bank := camber[i] if camber.size() else 0.0
		var p := points[i] + Vector3(0, lift, 0)
		var tilt := side[i] - Vector3(0, bank, 0)
		var row := PackedVector3Array()
		for q: Vector2 in profile:
			row.append(p + tilt * q.x + Vector3(0, q.y, 0))
		row.append(p - tilt * half)
		row.append(p + tilt * half)
		for j in range(profile.size() - 1, -1, -1):
			row.append(p + tilt * -(profile[j] as Vector2).x + Vector3(0, (profile[j] as Vector2).y, 0))
		rows.append(row)
	var start := 0
	while start < count - 1:
		var stop := mini(start + PIECE, count - 1)
		var mesh := ArrayMesh.new()
		var road := _arrays()
		var ground := _arrays()
		for k in range(start, stop + 1):
			var i := k % n
			var row: PackedVector3Array = rows[k]
			var ahead: Vector3 = (rows[mini(k + 1, count - 1)] as PackedVector3Array)[3] - (rows[maxi(k - 1, 0)] as PackedVector3Array)[3]
			var up := (row[4] - row[3]).cross(ahead).normalized()
			var info := Color(1.0 if curve.size() and curve[i] > 0.0105 else 0.0, half * 0.1, fade[i] if fade.size() else 1.0,
				0.25 if style == CENTER else (0.5 if style == EDGES else 0.0))
			for c in 2:
				road[Mesh.ARRAY_VERTEX].append(row[3 + c])
				road[Mesh.ARRAY_NORMAL].append(up)
				road[Mesh.ARRAY_TEX_UV].append(Vector2(-half + width * c, along[k]))
				road[Mesh.ARRAY_COLOR].append(info)
			for c in 8:
				if c == 3 or c == 4:
					continue
				ground[Mesh.ARRAY_VERTEX].append(row[c])
				ground[Mesh.ARRAY_NORMAL].append((up + side[i] * (-0.12 if c == 0 else (0.12 if c == 7 else 0.0))).normalized())
				ground[Mesh.ARRAY_TEX_UV].append(Vector2([1.0, 0.35, 0.0, 0.0, 0.0, 0.0, 0.35, 1.0][c], along[k]))
				ground[Mesh.ARRAY_COLOR].append(info)
			if k == stop:
				continue
			var a: int = (k - start) * 2
			road[Mesh.ARRAY_INDEX].append_array(PackedInt32Array([a, a + 2, a + 3, a, a + 3, a + 1]))
			var next: PackedVector3Array = rows[k + 1]
			faces.append_array(PackedVector3Array([row[3], next[3], next[4], row[3], next[4], row[4]]))
			var g: int = (k - start) * 6
			for c in [0, 1, 3, 4]:
				ground[Mesh.ARRAY_INDEX].append_array(PackedInt32Array([g + c, g + c + 6, g + c + 7, g + c, g + c + 7, g + c + 1]))
			for c in [0, 1, 5, 6]:
				verge_faces.append_array(PackedVector3Array([row[c], next[c], next[c + 1], row[c], next[c + 1], row[c + 1]]))
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, road)
		mesh.surface_set_material(0, surface)
		if verge:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ground)
			mesh.surface_set_material(1, verge)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 6.0
		parent.add_child(mi)
		start = stop


static func _arrays() -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	a[Mesh.ARRAY_COLOR] = PackedColorArray()
	a[Mesh.ARRAY_INDEX] = PackedInt32Array()
	return a
