class_name Fil
extends RefCounted
## Croquis rapides sans carte graphique : écrit les triangles d'une scène (voiture, personnages pliés par leurs os)
## pour outils/dev/trace.c, qui les dessine en une fraction de seconde. Sert à régler les mouvements.

const TINTS := {"paint": Color(0.55, 0.10, 0.08), "interior": Color(0.35, 0.33, 0.30), "carpet": Color(0.20, 0.17, 0.15), "seat": Color(0.40, 0.30, 0.22),
	"seat_fabric": Color(0.50, 0.42, 0.32), "dash": Color(0.16, 0.16, 0.17), "rubber": Color(0.06, 0.06, 0.06), "black_plastic": Color(0.09, 0.09, 0.10),
	"chrome": Color(0.75, 0.75, 0.78), "door_card": Color(0.38, 0.33, 0.28), "headliner": Color(0.62, 0.60, 0.55), "liner": Color(0.12, 0.12, 0.13)}

var _cars := {}                             # modèle -> [[nœud, sommets, indices, couleur, deux faces]…]
var _people := {}
var plates: Array = []                      # [sommets, indices, couleur] en repère du monde


func add_box(at: Transform3D, size: Vector3, tint: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var a := mesh.surface_get_arrays(0)
	plates.append([at * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array), a[Mesh.ARRAY_INDEX], tint])


func add_car(model: CarModel, skip := []) -> void:
	var out := []
	for n: String in model.nodes:
		if n.begins_with("sous_") or n in ["far", "fond", "bay", "boot", "exhaust"] or n in CarModel.UNDER_HOOD or n in skip or n.begins_with("pousse") or n.begins_with("moss"):
			continue
		_take(model.nodes[n], out)
	for w: Node in model._static_wheels:
		for m: MeshInstance3D in w.find_children("*", "MeshInstance3D", true, false):
			if m.visible:
				_take(m, out)
	_cars[model] = out


func _take(node: MeshInstance3D, out: Array) -> void:
	for s in node.mesh.get_surface_count():
		var source := node.mesh.surface_get_material(s)
		var kind := source.resource_name if source else ""
		if kind in ["glass", "frit", "mousse", "halo"]:
			continue
		var a := node.mesh.surface_get_arrays(s)
		out.append([node, a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_INDEX], TINTS.get(kind, Color(0.35, 0.35, 0.37)), 0.0])


func add_person(h: Humanoid) -> void:
	var out := []
	var s: Skeleton3D = h.find_children("*", "Skeleton3D", true, false)[0]
	for m: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
		var part := str(m.name)
		if part.begins_with("glasses") or part.begins_with("brows") or part == "lashes":
			continue
		for surface in m.mesh.get_surface_count():
			var a := m.mesh.surface_get_arrays(surface)
			var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var shapes := m.mesh.surface_get_blend_shape_arrays(surface)
			var relative: bool = (m.mesh as ArrayMesh).blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
			var moved := points.duplicate()
			for i in shapes.size():
				var w := m.get_blend_shape_value(i)
				if absf(w) > 0.001:
					var other: PackedVector3Array = shapes[i][Mesh.ARRAY_VERTEX]
					for j in points.size():
						moved[j] += (other[j] if relative else other[j] - points[j]) * w
			var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var per: int = bones.size() / points.size()
			var index: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			if part == "body":
				# sous les vêtements, la peau n'est pas dessinée
				var keep := PackedInt32Array()
				var shown := {}
				for i in m.skin.get_bind_count():
					var bone := str(m.skin.get_bind_name(i))
					shown[i] = bone in ["Head", "Neck", "Neck1"] or bone.contains("Hand") or bone.contains("Thumb") or bone.contains("Finger") or bone.contains("ForeArm")
				for t in range(0, index.size(), 3):
					var best := 0
					for k in per:
						if weights[index[t] * per + k] > weights[index[t] * per + best]:
							best = k
					if shown[bones[index[t] * per + best]]:
						keep.append_array(index.slice(t, t + 3))
				index = keep
			var tint := Color(0.78, 0.56, 0.44)
			if part.begins_with("outfit"):
				tint = Color(0.30, 0.42, 0.62) if surface == 0 else Color(0.22, 0.26, 0.36)
				if h.gender() == "male":
					tint = Color(0.72, 0.68, 0.58) if surface == 0 else Color(0.20, 0.27, 0.42)
			elif part.begins_with("shoes"):
				tint = Color(0.30, 0.16, 0.08)
			elif part.begins_with("hair") or part in ["cap", "hat"]:
				tint = Color(0.14, 0.09, 0.06)
			elif part == "eyes":
				tint = Color(0.9, 0.9, 0.9)
			out.append([m, moved, index, tint, bones, weights, per])
	_people[h] = [s, out]


## Peau pliée par les os, comme le fait la carte graphique.
static func bent(s: Skeleton3D, entry: Array, to_world: Transform3D) -> PackedVector3Array:
	var m: MeshInstance3D = entry[0]
	var pull: Array[Transform3D] = []
	for i in m.skin.get_bind_count():
		var name_ := m.skin.get_bind_name(i)
		var bone := s.find_bone(name_) if name_ != &"" else m.skin.get_bind_bone(i)
		pull.append(to_world * s.get_bone_global_pose(bone) * m.skin.get_bind_pose(i))
	var points: PackedVector3Array = entry[1]
	var bones: PackedInt32Array = entry[4]
	var weights: PackedFloat32Array = entry[5]
	var per: int = entry[6]
	var out := PackedVector3Array()
	out.resize(points.size())
	for i in points.size():
		var p := points[i]
		var q := Vector3.ZERO
		var sum := 0.0
		for k in per:
			var w := weights[i * per + k]
			if w > 0.004:
				q += (pull[bones[i * per + k]] * p) * w
				sum += w
		out[i] = q / maxf(sum, 0.001)
	return out


static func place_of(n: Node3D) -> Transform3D:
	var t := n.transform
	var up := n.get_parent()
	while up is Node3D:
		t = (up as Node3D).transform * t
		up = up.get_parent()
	return t


func draw(path: String, from: Vector3, to: Vector3, fov := 40.0, wide := Vector2i(640, 400)) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	var z := (from - to).normalized()
	var x := Vector3.UP.cross(z).normalized()
	var y := z.cross(x)
	for v: Vector3 in [x, y, z, from]:
		for i in 3:
			f.store_float(v[i])
	f.store_float(fov)
	f.store_32(wide.x)
	f.store_32(wide.y)
	var parts := []
	for p: Array in plates:
		parts.append([p[0], p[1], p[2], 0.0])
	for model: CarModel in _cars:
		if model.visible:
			for e: Array in _cars[model]:
				if (e[0] as Node3D).visible:
					parts.append([place_of(e[0]) * (e[1] as PackedVector3Array), e[2], e[3], e[4]])
	for h: Humanoid in _people:
		if h.visible:
			var s: Skeleton3D = _people[h][0]
			for e: Array in _people[h][1]:
				parts.append([bent(s, e, place_of(s)), e[2], e[3], 1.0])
	f.store_32(parts.size())
	for p: Array in parts:
		f.store_32((p[0] as PackedVector3Array).size())
		f.store_32((p[1] as PackedInt32Array).size())
		var c: Color = p[2]
		for v: float in [c.r, c.g, c.b, p[3]]:
			f.store_float(v)
		f.store_buffer((p[0] as PackedVector3Array).to_byte_array())
		f.store_buffer((p[1] as PackedInt32Array).to_byte_array())
	f.close()
