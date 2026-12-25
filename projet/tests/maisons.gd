extends Node
## Maisons : les portes des livraisons et le stationnement n'ont pas bougé, deux voisines diffèrent, les maillages restent légers.
const PARKING := [Vector2(-109.42, 5.2), Vector2(-86.13, 5.2), Vector2(-49.86, 5.2), Vector2(-38.41, 5.2), Vector2(-24.81, 5.2)]
var _bad := 0


func check(good: bool, what: String) -> void:
	print("ok     " if good else "ECHEC  ", what)
	_bad += int(not good)


func _ready() -> void:
	var w := World.new()
	add_child(w)
	w.build()
	check(w.doors.size() == 33, "33 portes (%d)" % w.doors.size())
	var same := w.parking.size() == PARKING.size()
	for k in mini(w.parking.size(), PARKING.size()):
		same = same and w.parking[k].distance_to(PARKING[k]) < 0.02
	check(same, "places de stationnement inchangées")
	var on_wall := 0
	for d: Array in w.doors:
		var out := Basis(Vector3.UP, d[1]) * Vector3.BACK
		var q := PhysicsRayQueryParameters3D.create(d[0] + out * 1.0 + Vector3(0, 1.0, 0), d[0] - out * 0.4 + Vector3(0, 1.0, 0), 1)
		await get_tree().physics_frame
		on_wall += int(not w.get_world_3d().direct_space_state.intersect_ray(q).is_empty())
	check(on_wall == w.doors.size(), "chaque porte est sur le mur de sa maison (%d)" % on_wall)
	var most := 0
	var simple := 0
	var twins := 0
	for k in w.houses._near.size():
		most = maxi(most, w.houses._near[k].mesh.surface_get_array_index_len(0) / 3)
		simple = maxi(simple, w.houses._far[k].mesh.surface_get_array_index_len(0) / 3)
	for k in range(1, w.houses.styles.size()):
		var a: Dictionary = w.houses.styles[k - 1]
		var b: Dictionary = w.houses.styles[k]
		twins += int(a["roof"] == b["roof"] and a["layer"] == b["layer"] and a["leaf"] == b["leaf"] and a["tint"] == b["tint"])
	check(most < 4500, "maison de près : %d triangles au plus" % most)
	check(simple < 420, "maison de loin : %d triangles au plus" % simple)
	check(w.houses._shades.size() == 2, "ombres simplifiées du village et du hameau")
	check(twins == 0, "deux voisines ne se ressemblent pas (%d paires)" % twins)
	print("--- %d échec(s) ---" % _bad)
	OS.kill(OS.get_process_id())
