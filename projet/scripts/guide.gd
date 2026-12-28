class_name Guide
extends RefCounted
## GPS : le chemin le plus court par les routes, d'un point à un autre de la carte.

const STEP := 8.0

var _star := AStar2D.new()


func _init(world: World) -> void:
	var cells := {}
	var next := 0
	for r in world.minimap_roads.size():
		var line: PackedVector2Array = world.minimap_roads[r][0]
		var points := PackedVector2Array([line[0]])
		var left := STEP
		for i in line.size() - 1:
			var d := line[i].distance_to(line[i + 1])
			var at := 0.0
			while d - at >= left:
				at += left
				points.append(line[i].lerp(line[i + 1], at / d))
				left = STEP
			left -= d - at
		if points[-1].distance_to(line[-1]) > 1.0:
			points.append(line[-1])
		var before := -1
		for p in points:
			var id := next
			next += 1
			_star.add_point(id, p)
			if before >= 0:
				_star.connect_points(before, id)
			before = id
			# carrefours : on relie les points proches de deux routes différentes
			var cell := Vector2i((p / 10.0).floor())
			for x in range(-1, 2):
				for y in range(-1, 2):
					for other in cells.get(cell + Vector2i(x, y), []):
						if other[1] != r and p.distance_to(other[2]) < 8.5:
							_star.connect_points(id, other[0])
			if not cells.has(cell):
				cells[cell] = []
			cells[cell].append([id, r, p])
	_yard(next)


## Les allées de la casse, entre les tas, reliées à l'avenue par le portail.
func _yard(next: int) -> void:
	var gate := Vector2(Scrapyard.GATE.x, Scrapyard.GATE.z)
	var road := _star.get_closest_point(gate - Vector2(17, 0))
	var corner := gate - Vector2(8, 72)       # cases de 2 m
	var size := Vector2i(94, 72)
	var open := {}
	for x in size.x:
		for z in size.y:
			var p := corner + Vector2(x, z) * 2.0
			if Scrapyard.open_at(p.x, p.y, 1.25):
				open[Vector2i(x, z)] = p
	# on part du portail et on ne garde que ce qu'on peut atteindre
	var start := Vector2i(4, 36)
	var ids := {start: next}
	_star.add_point(next, corner + Vector2(start) * 2.0, 1.6)      # un peu plus « long » : on ne traverse pas la casse pour rien
	_star.connect_points(next, road)
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var here: Vector2i = queue.pop_front()
		for by: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
			var there := here + by
			if not open.has(there) or by.x * by.y != 0 and not (open.has(here + Vector2i(by.x, 0)) and open.has(here + Vector2i(0, by.y))):
				continue
			if not ids.has(there):
				next += 1
				ids[there] = next
				_star.add_point(next, open[there], 1.6)
				queue.append(there)
			_star.connect_points(ids[here], ids[there])


func way(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := _star.get_closest_point(from)
	var b := _star.get_closest_point(to)
	if a < 0 or b < 0:
		return PackedVector2Array()
	var out := _star.get_point_path(a, b)
	# le premier point est souvent derrière la voiture
	if out.size() > 1 and from.distance_to(out[1]) < out[0].distance_to(out[1]):
		out.remove_at(0)
	out.insert(0, from)
	out.append(to)
	return out


static func length(path: PackedVector2Array) -> float:
	var sum := 0.0
	for i in range(1, path.size()):
		sum += path[i].distance_to(path[i - 1])
	return sum
