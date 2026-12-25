extends Node
## Garage de Marcel : le bazar tient en un maillage et une matière, et ne bloque ni les voitures, ni Marcel, ni le joueur, ni la caméra.
## « -- piege » pose exprès un fût sur la place de la voiture et coupe le maillage en deux : l'essai doit alors échouer.
const Decor := preload("res://scripts/world/garage_decor.gd")
const CAR := Vector3(2.1, 1.3, 5.0)
const BODY := Vector3(0.7, 1.7, 0.7)
var _bad := 0
var _space: PhysicsDirectSpaceState3D


func check(good: bool, what: String) -> void:
	print("ok     " if good else "ECHEC  ", what)
	_bad += int(not good)


func _clear(at: Vector3, size: Vector3, yaw := 0.0) -> bool:
	var shape := BoxShape3D.new()
	shape.size = size
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, 0.12 + size.y * 0.5, at.z))
	q.collision_mask = 1
	return _space.intersect_shape(q, 1).is_empty()


## Quelqu'un marche tout droit de "a" à "b".
func _walk(a: Vector3, b: Vector3) -> bool:
	var steps := int(a.distance_to(b) / 0.3) + 1
	for i in steps + 1:
		if not _clear(a.lerp(b, float(i) / steps), BODY):
			print("       bloqué en ", a.lerp(b, float(i) / steps))
			return false
	return true


func _ready() -> void:
	var trap := OS.get_cmdline_user_args().has("piege")
	var w := World.new()
	add_child(w)
	w.build()
	if trap:
		w._solid_box(Vector3(-80.4, 0.5, 39.0), Vector3(0.6, 1.0, 0.6))
		w.add_child(Decor.new())
	for i in 3:
		await get_tree().physics_frame
	_space = w.get_world_3d().direct_space_state

	var found: Array = w.get_children().filter(func(n: Node) -> bool: return n.get_script() == Decor)
	check(found.size() == 1, "un seul maillage (%d)" % found.size())
	var decor: MeshInstance3D = found[0]
	check(decor.mesh.get_surface_count() == 1 and decor.material_override != null and decor.get_child_count() == 0, "une seule matière")
	var count := (decor.mesh as ArrayMesh).surface_get_array_index_len(0) / 3
	check(count < 6000, "%d triangles, 6000 au plus" % count)
	check(decor.visibility_range_end > 0.0 and decor.visibility_range_end <= 60.0, "caché au-delà de %d m" % int(decor.visibility_range_end))
	var room := AABB(Vector3(-95.77, 0.04, 26.03), Vector3(31.54, 4.5, 20.0))
	var out_of_room := 0
	for p: Vector3 in decor.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		out_of_room += int(p.y > 0.0495 and not room.has_point(p))      # le sol, lui, passe sous les murs
	var arrays := (decor.mesh as ArrayMesh).surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var inside_out := 0
	for k in range(0, order.size(), 3):
		var face := (points[order[k + 2]] - points[order[k]]).cross(points[order[k + 1]] - points[order[k]])
		if face.dot(normals[order[k]] + normals[order[k + 1]] + normals[order[k + 2]]) < -1e-7:
			inside_out += 1
			print("       à l'envers en ", points[order[k]])
	check(inside_out == 0, "aucune face à l'envers (%d)" % inside_out)
	check(out_of_room == 0, "rien ne traverse les murs (%d points)" % out_of_room)

	check(_clear(Vector3(-80, 0, 40), CAR), "la place où Marcel ramène la voiture")
	check(_clear(Vector3(-80, 0, 38), CAR), "la place de l'atelier")
	check(_clear(Jobs.LIFT, CAR), "la place du pont")
	check(_clear(Vector3(-88.7, 0, 34.5), CAR), "la cabine de peinture")
	for x: float in [-92.0, -88.0, -84.0, -76.5, -72.9, -68.0]:
		check(_clear(Vector3(x, 0, 45.6), Vector3(2.1, 1.3, 7.0)), "l'entrée en x = %.1f" % x)
	check(_walk(Vector3(-76.5, 0, 41), Vector3(-69, 0, 31.2)) or _walk(Vector3(-76.5, 0, 41), Vector3(-77.2, 0, 32)), "du dépannage vers Marcel")
	check(_clear(Vector3(-69, 0, 30.2), BODY), "la place de Marcel")
	check(_walk(Vector3(-72.9, 0, 31.5), Vector3(-67, 0, 31.5)), "autour de Marcel")
	check(_walk(Vector3(-74.5, 0, 28.6), Vector3(-66.3, 0, 28.6)), "tout le long de l'établi")
	check(_walk(Vector3(-67.8, 0, 28.8), Vector3(-67.8, 0, 45)), "le passage entre le pont et le mur")
	check(_walk(Vector3(-83.5, 0, 27.4), Vector3(-75.5, 0, 27.4)), "devant les étagères")
	check(_walk(Jobs.LIFT * Vector3(1, 0, 1) + Vector3(-1.55, 0, -2.6), Jobs.LIFT * Vector3(1, 0, 1) + Vector3(-1.55, 0, 2.6)), "autour de la voiture sur le pont")

	# la caméra de l'atelier tourne autour de la voiture : rien de plus haut qu'elle à moins de 5,9 m, hors murs, poteaux et pont
	var seen := true
	for turn in 24:
		var out := Basis(Vector3.UP, TAU * turn / 24.0) * Vector3(0, 0, 5.9)
		var from := Vector3(-80, 0.9, 38)
		var q := PhysicsRayQueryParameters3D.create(from, from + out + Vector3(0, 0.9, 0), 1)
		var hit := _space.intersect_ray(q)
		if not hit.is_empty():
			for solid: Array in Decor.SOLIDS:
				var box := AABB((solid[0] as Vector3) - (solid[1] as Vector3) * 0.5, solid[1]).grow(0.02)
				seen = seen and not box.has_point(hit["position"])
	check(seen, "la caméra de l'atelier tourne librement")
	for solid: Array in Decor.SOLIDS:
		check(not _clear(solid[0], (solid[1] as Vector3) * 0.5), "on ne traverse pas l'objet en %s" % solid[0])

	# une partie enregistrée avant le bazar, la voiture garée là où il est maintenant : elle se couchait sur les fûts
	var game: Node = load("res://scripts/main.gd").new()
	for spot: Array in [[-65.1, 0.05, 41.5, 0.0], [-66.4, 0.05, 36.6, -PI / 2], [-80.0, 0.05, 26.9, PI / 2], [-88.7, 0.05, 34.5, 0.0], [-67.2, 0.05, 41.0, 0.0]]:
		State.car_transform = spot
		var where: Transform3D = game._saved_transform()
		check(_clear(where.origin, Vector3(1.6, 1.3, 4.0), where.basis.get_euler().y), "la voiture reprise en %s n'est dans rien" % [spot])
		check(spot[0] > -67.0 or spot[2] < 30.0 or where.origin.distance_to(Vector3(spot[0], 0.15, spot[2])) < 0.01, "bien garée, elle ne bouge pas")
	State.car_transform = []
	game.free()

	# les surfaces à plat ne portent pas d'ombre, sauf si on la verrait : les tables du café, à hauteur de taille
	for mesh: MeshInstance3D in w.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D):
		if mesh.material_override == w.material("trim"):
			check(mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "les tables du café gardent leur ombre")
		elif mesh.material_override == w.material("grass"):
			check(mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "l'herbe ne calcule pas d'ombre")
	print("--- %d échec(s) ---" % _bad)
	OS.kill(OS.get_process_id())
