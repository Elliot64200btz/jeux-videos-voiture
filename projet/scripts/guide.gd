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
