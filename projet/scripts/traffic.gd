class_name Traffic
extends Node3D
## Circulation de la région : un réseau de routes à deux sens, et des conducteurs qui gardent leurs
## distances, ralentissent avant les virages, cèdent le passage, doublent, s'impatientent.

signal bumped(car: TrafficCar, strength: float)

const Plan := preload("res://scripts/world/city_plan.gd")

const COUNT := 11
const NEAR := 210.0
const FAR := 340.0
const MODELS := {"citadine": 4.0, "berline": 4.0, "kompakt": 3.0, "fourgon": 3.0, "sechs": 1.5, "griffe": 1.2, "tsubame": 0.7, "rallye": 0.4, "coupe": 0.5,
	"moineau": 1.0, "levant": 0.3, "tempesta": 0.25, "pivert": 1.8, "levant2": 0.3, "raiju": 0.25}
const COLORS := [Color(0.80, 0.80, 0.78), Color(0.62, 0.63, 0.65), Color(0.25, 0.27, 0.29), Color(0.012, 0.012, 0.014), Color(0.02, 0.05, 0.18),
	Color(0.45, 0.02, 0.02), Color(0.01, 0.12, 0.07), Color(0.50, 0.42, 0.30), Color(0.16, 0.26, 0.42), Color(0.35, 0.12, 0.05)]

var world: World
var player_car: GameCar
var avatar: Node3D
var walkers: Array = []
var camera: Camera3D
var cars: Array = []
var open := true                        # faux pendant les courses : routes fermées
var lights := false
var wet := 0.0
var edges := {}
var nodes := {}

var _lanes := {}
var _links := {}
var _bodies: Array = []
var parked: Array = []                 # voitures des habitants, à contourner si on les a poussées sur la route
var share: TrafficShare                  # entre amis : qui conduit quoi
var _clock := 0.0
var _spawn_time := 0.0
var _crowd := 0                          # voitures autour de moi au dernier compte
var _beams: Array = []


func setup(owner_world: World) -> void:
	world = owner_world
	_network()
	for i in COUNT:
		add_car(today() * COUNT + i)
	for i in 5:
		var beam := SpotLight3D.new()
		beam.spot_range = 55.0
		beam.spot_angle = 34.0
		beam.light_cull_mask = Graphics.STREET_LIGHT
		beam.spot_angle_attenuation = 0.9
		beam.spot_attenuation = 0.85
		beam.light_color = Color(1.0, 0.91, 0.76)
		beam.light_energy = 36.0
		beam.light_specular = 0.4
		beam.distance_fade_enabled = true
		beam.distance_fade_begin = 90.0
		beam.distance_fade_length = 25.0
		beam.visible = false
		add_child(beam)
		_beams.append(beam)


# --- Réseau ---------------------------------------------------------------------------------

func _node(id: String, at: Vector3) -> void:
	nodes[id] = {"at": at, "edges": [], "rank": 0}


func _edge(id: String, a: String, b: String, points: PackedVector3Array, width: float, limit: float, rank: int, camber := PackedFloat32Array()) -> void:
	var line := PackedVector3Array([nodes[a].at])
	var bank := PackedFloat32Array([0.0])
	for i in points.size():
		if points[i].distance_to(nodes[a].at) > 2.5 and points[i].distance_to(nodes[b].at) > 2.5:
			line.append(points[i])
			bank.append(camber[i] if camber.size() else 0.0)
	line.append(nodes[b].at)
	bank.append(0.0)
	edges[id] = {"a": a, "b": b, "points": line, "camber": bank, "width": width, "limit": limit / 3.6, "rank": rank}
	for end in [a, b]:
		nodes[end].edges.append(id)
		nodes[end].rank = maxi(nodes[end].rank, rank)


func _closest(points: PackedVector3Array, at: Vector3) -> int:
	var best := 0
	for i in points.size():
		if points[i].distance_squared_to(at) < points[best].distance_squared_to(at):
			best = i
	return best


func _slice_ring(from_at: Vector3, to_at: Vector3) -> PackedVector3Array:
	var ring := world.race_path
	var out := PackedVector3Array()
	var i := _closest(ring, from_at)
	var stop := _closest(ring, to_at)
	while i != stop:
		out.append(ring[i])
		i = (i + 1) % ring.size()
	out.append(ring[stop])
	return out


func _network() -> void:
	var r := world.region.roads
	var ring := world.race_path
	var on_ring := {"O": Vector3(-130, 0.03, 12), "E": Vector3(130, 0.03, 12), "S": Vector3(-8, 0.03, 90), "SE": Vector3(58, 0.03, 90),
		"N": Vector3(-8, 0.03, -65), "NO": Vector3(-80, 0.03, -92)}
	for id in on_ring:
		_node(id, ring[_closest(ring, on_ring[id])])
	_node("C", Vector3(-8, 0.03, 12))
	var zone: Dictionary = r["zone"]
	var nat: Dictionary = r["nationale"]
	var col_end: Vector3 = r["col"].points[-1]
	var cut_zone := _closest(zone.points, col_end)
	var cut_nat := _closest(nat.points, r["sud"].points[-1])
	_node("COL", zone.points[cut_zone])
	_node("NAT", nat.points[cut_nat])
	_node("Z1", zone.points[-1])
	_node("Z2", nat.points[0])
	var street := func(a: Vector3, b: Vector3) -> PackedVector3Array:
		var out := PackedVector3Array()
		var count := int(a.distance_to(b) / 4.0)
		for i in count + 1:
			out.append(a.lerp(b, float(i) / count))
		return out
	_edge("rue_o", "O", "C", street.call(nodes["O"].at, nodes["C"].at), 8.0, 45, 3)
	_edge("rue_e", "C", "E", street.call(nodes["C"].at, nodes["E"].at), 8.0, 45, 3)
	_edge("rue_s", "S", "C", street.call(nodes["S"].at, nodes["C"].at), 8.0, 40, 1)
	_edge("rue_n", "C", "N", street.call(nodes["C"].at, nodes["N"].at), 8.0, 40, 1)
	# le tracé de la boucle tourne dans un sens : on relie les carrefours dans cet ordre
	var order := on_ring.keys()
	order.sort_custom(func(a, b): return _closest(ring, on_ring[a]) < _closest(ring, on_ring[b]))
	for i in order.size():
		var a: String = order[i]
		var b: String = order[(i + 1) % order.size()]
		_edge("tour_" + str(i), a, b, _slice_ring(on_ring[a], on_ring[b]), 10.0, 50, 2)
	# les trois portes de Grandval coupent la route de la zone et la nationale
	for gate: Array in [["GN", "zone", "ville_n"], ["GE", "nationale", "ville_e"], ["GS", "nationale", "ville_s"]]:
		var main_road: PackedVector3Array = r[gate[1]].points
		_node(gate[0], main_road[_closest(main_road, r[gate[2]].points[0])])
	_piece("zone_1", "E", "GN", zone, 0, _closest(zone.points, nodes["GN"].at), 70)
	_piece("zone_1b", "GN", "COL", zone, _closest(zone.points, nodes["GN"].at), cut_zone, 70)
	_edge("zone_2", "COL", "Z1", zone.points.slice(cut_zone), zone.width, 60, 4, zone.camber.slice(cut_zone))
	_edge("parc", "Z1", "Z2", PackedVector3Array([Vector3(700, 14.02, -448), Vector3(770, 14.02, -448), Vector3(790, 14.02, -444),
		Vector3(798, 14.02, -434), Vector3(800, 14.02, -410), Vector3(800, 14.02, -370)]), 8.0, 40, 4)
	var east := _closest(nat.points, nodes["GE"].at)
	var south := _closest(nat.points, nodes["GS"].at)
	_piece("nat_1", "Z2", "GE", nat, 0, east, 88)
	_piece("nat_1b", "GE", "GS", nat, east, south, 88)
	_piece("nat_1c", "GS", "NAT", nat, south, cut_nat, 88)
	_edge("nat_2", "NAT", "O", nat.points.slice(cut_nat), nat.width, 85, 4, nat.camber.slice(cut_nat))
	_edge("sud", "SE", "NAT", r["sud"].points, r["sud"].width, 70, 1, r["sud"].camber)
	_edge("col", "NO", "COL", r["col"].points, r["col"].width, 62, 1, r["col"].camber)
	_city(street)


func _piece(id: String, a: String, b: String, road: Dictionary, from: int, to: int, limit: float) -> void:
	_edge(id, a, b, road.points.slice(from, to), road.width, limit, 4, road.camber.slice(from, to))


## Les rues de Grandval : « g<i><j> » est le carrefour de la rue i (ouest-est) et de la rue j (nord-sud).
func _city(street: Callable) -> void:
	for i in 5:
		for j in 5:
			_node("g%d%d" % [i, j], Vector3(Plan.XS[i], Plan.Y, Plan.ZS[j]))
	for i in 5:
		var rank := 3 if i in [0, 2, 4] else 2
		for j in 4:
			for pair: Array in [["g%d%d" % [i, j], "g%d%d" % [i, j + 1]], ["g%d%d" % [j, i], "g%d%d" % [j + 1, i]]]:
				_edge(pair[0] + pair[1], pair[0], pair[1], street.call(nodes[pair[0]].at, nodes[pair[1]].at), 9.0, 48.0 if rank == 3 else 40.0, rank)
	var r := world.region.roads
	for gate: Array in [["ville_n", "GN", "g10", 60], ["ville_e", "GE", "g42", 60], ["ville_s", "GS", "g24", 60]]:
		_edge(gate[0], gate[1], gate[2], r[gate[0]].points, r[gate[0]].width, gate[3], 3, r[gate[0]].camber)


## File de droite d'une route dans un sens, avec la vitesse que permet chaque virage.
func _lane(edge_id: String, forward: bool) -> Dictionary:
	var key := edge_id + ("+" if forward else "-")
	if _lanes.has(key):
		return _lanes[key]
	var e: Dictionary = edges[edge_id]
	var points: PackedVector3Array = e.points.duplicate()
	var bank: PackedFloat32Array = e.camber.duplicate()
	if not forward:
		points.reverse()
		bank.reverse()
	var way := 1.0 if forward else -1.0
	var offset := minf(float(e.width) * 0.25, 2.15)
	var side := RoadMesh.rights(points, false)
	var total := 0.0
	var walked := PackedFloat32Array([0.0])
	for i in range(1, points.size()):
		total += points[i].distance_to(points[i - 1])
		walked.append(total)
	var out := PackedVector3Array()
	var trim_a := _trim(e.a if forward else e.b)
	var trim_b := _trim(e.b if forward else e.a)
	for i in points.size():
		if walked[i] < trim_a or walked[i] > total - trim_b:
			continue
		out.append(points[i] + side[i] * offset - Vector3(0, bank[i] * way * offset, 0))
	var lane := {"points": out, "speeds": _speeds(out, float(e.limit))}
	_lanes[key] = lane
	return lane


## Place que prend un carrefour. En ville, on s'arrête derrière le passage piéton, et les coins aussi se prennent large.
func _trim(node: String) -> float:
	if node.begins_with("g"):
		return 12.5
	return 11.0 if nodes[node].edges.size() > 2 else 0.5


func _speeds(points: PackedVector3Array, limit: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var n := points.size()
	for i in n:
		var a := points[maxi(i - 2, 0)]
		var b := points[i]
		var c := points[mini(i + 2, n - 1)]
		var area := absf((b.x - a.x) * (c.z - a.z) - (b.z - a.z) * (c.x - a.x)) * 0.5
		var radius := 900.0 if area < 0.02 else a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (4.0 * area)
		out.append(minf(limit, sqrt(2.5 * radius)))
	return out


## Trajectoire dans un carrefour : une courbe douce entre la file d'arrivée et la file de départ.
func _link(from_key: String, to_key: String, a: Dictionary, b: Dictionary) -> Dictionary:
	var key := from_key + ">" + to_key
	if _links.has(key):
		return _links[key]
	var pa: PackedVector3Array = a.points
	var pb: PackedVector3Array = b.points
	var p0 := pa[-1]
	var p3 := pb[0]
	var d0 := (pa[-1] - pa[-2]).normalized()
	var d3 := (pb[1] - pb[0]).normalized()
	var turn := d0.x * d3.z - d0.z * d3.x
	var gap := p0.distance_to(p3)
	var k := gap * (0.36 if absf(turn) < 0.3 else 0.52)
	var out := PackedVector3Array()
	var count := maxi(2, int(gap / 1.8))
	for i in range(1, count):
		var t := float(i) / count
		var u := 1.0 - t
		out.append(p0 * u * u * u + (p0 + d0 * k) * 3.0 * u * u * t + (p3 - d3 * k) * 3.0 * u * t * t + p3 * t * t * t)
	var line := PackedVector3Array([p0])
	line.append_array(out)
	line.append(p3)
	var speeds := _speeds(line, 14.0 if absf(turn) < 0.3 else 7.5).slice(1, line.size() - 1)
	var link := {"points": out, "speeds": speeds, "turn": 0 if absf(turn) < 0.35 else int(signf(turn))}
	_links[key] = link
	return link


func _choose(edge_id: String, forward: bool) -> Array:
	var node: String = edges[edge_id].b if forward else edges[edge_id].a
	var options: Array = []
	var total := 0.0
	for id in nodes[node].edges:
		if id == edge_id:
			continue
		var weight := 1.0 + float(edges[id].rank) * 1.3
		if id == "col":
			weight = 2.2
		options.append([id, edges[id].a == node, weight])
		total += weight
	if options.is_empty():
		return [edge_id, not forward]
	var pick := randf() * total
	for o in options:
		pick -= o[2]
		if pick <= 0.0:
			return [o[0], o[1]]
	return [options[-1][0], options[-1][1]]


## Tracé fermé passant par plusieurs routes : [[tronçon, sens], …]. Points tous les 4 m, au milieu de la chaussée.
func circuit(steps: Array) -> PackedVector3Array:
	var pieces: Array = []
	for step in steps:
		var e: Dictionary = edges[step[0]]
		var pts: PackedVector3Array = e.points.duplicate()
		if not step[1]:
			pts.reverse()
		var total := 0.0
		for i in range(1, pts.size()):
			total += pts[i].distance_to(pts[i - 1])
		var walked := 0.0
		var kept := PackedVector3Array()
		for i in pts.size():
			if i > 0:
				walked += pts[i].distance_to(pts[i - 1])
			if walked >= 11.0 and walked <= total - 11.0:
				kept.append(pts[i])
		pieces.append(kept)
	var raw := PackedVector3Array()
	for i in pieces.size():
		var a: PackedVector3Array = pieces[i]
		var b: PackedVector3Array = pieces[(i + 1) % pieces.size()]
		raw.append_array(a)
		var d0 := (a[-1] - a[-2]).normalized()
		var d3 := (b[1] - b[0]).normalized()
		var gap := a[-1].distance_to(b[0])
		var k := gap * (0.36 if d0.dot(d3) > 0.9 else 0.5)
		for s in range(1, int(gap / 2.0)):
			var t := s / (gap / 2.0)
			var u := 1.0 - t
			raw.append(a[-1] * u * u * u + (a[-1] + d0 * k) * 3.0 * u * u * t + (b[0] - d3 * k) * 3.0 * u * t * t + b[0] * t * t * t)
	var out := PackedVector3Array([raw[0]])
	var left := 4.0
	for i in raw.size():
		var p := raw[i]
		var q := raw[(i + 1) % raw.size()]
		var d := p.distance_to(q)
		var at := 0.0
		while d - at >= left:
			at += left
			out.append(p.lerp(q, at / d))
			left = 4.0
		left -= d - at
	if out[-1].distance_to(out[0]) < 2.0:
		out.remove_at(out.size() - 1)
	return out


# --- Voitures ----------------------------------------------------------------------------------

func _random_model() -> String:
	var total := 0.0
	for id in MODELS:
		total += MODELS[id]
	var pick := randf() * total
	for id in MODELS:
		pick -= MODELS[id]
		if pick <= 0.0:
			return id
	return "citadine"


## Numéro du jour : la distribution change chaque jour, mais elle est la même chez tous les joueurs.
static func today() -> int:
	return int(Time.get_unix_time_from_system() / 86400.0) % 5000


func add_car(cast: int) -> void:
	seed(cast * 7919 + 13)
	var c := TrafficCar.new()
	c.cast = cast
	add_child(c)
	var id := _random_model()
	var paint: Color = COLORS[randi() % COLORS.size()]
	if id == "fourgon" and randf() < 0.6:
		paint = COLORS[0]
	var old := randf()
	c.setup(id, {"paint": paint, "rim": Color(0.6, 0.61, 0.64), "rim_style": Data.CARS[id]["rim"], "finish": "metal" if randf() < 0.6 else "verni",
		"seat": Color(0.1, 0.09, 0.09), "tint": 0.35, "rust": maxf(0.0, old - 0.65) * 0.9, "dirt": randf_range(0.05, 0.5), "age": old * 0.5, "plate": ""}, Humanoid.random_look())
	c.hurry = clampf(randfn(1.0, 0.10), 0.80, 1.22)
	c.gap_time = lerpf(2.1, 1.0, inverse_lerp(0.8, 1.22, c.hurry))
	c.comfort = lerpf(1.7, 3.2, inverse_lerp(0.8, 1.22, c.hurry))
	c.patience = randf_range(2.5, 7.0)
	c.think = randf() * 0.1
	cars.append(c)
	randomize()


## Trace sa route à partir d'un point d'une file.
func _route(c: TrafficCar, edge_id: String, forward: bool, at_index: int) -> void:
	var lane := _lane(edge_id, forward)
	c.pts = lane.points.duplicate()
	c.lims = lane.speeds.duplicate()
	c.dist = PackedFloat32Array([0.0])
	for i in range(1, c.pts.size()):
		c.dist.append(c.dist[i - 1] + c.pts[i].distance_to(c.pts[i - 1]))
	c.marks = []
	c.next_edge = edge_id
	c.next_forward = forward
	c.index = at_index
	c.s = c.dist[at_index]
	c.side = 0.0
	c.side_goal = 0.0
	c.passing = false
	c.retreat = false
	c.lean = 0.0
	c.back_up = 0.0
	c.wait = 0.0
	c.stuck = 0.0
	c.blocked = 0.0
	c.acc = 0.0
	_extend(c)


func _start(c: TrafficCar, edge_id: String, forward: bool, at_index: int) -> void:
	_route(c, edge_id, forward, at_index)
	c.v = c.lims[c.index] * c.hurry * 0.9          # le tracé a pu être raccourci : c.index, pas at_index
	c.model.blinker = 0
	c.model.impacts.clear()
	c.model.refresh_impacts()
	c.freeze = true
	c.show_at(true)
	c.collision_layer = 2 | GameCar.LOCAL
	c.mode = "drive"
	c.epoch = 0
	if share != null:
		c.tag = share.new_tag()
	c.global_transform = c.pose()


## Prend la suite d'un ami : la voiture est quelque part, à une certaine vitesse ; on lui trouve sa file et elle continue.
func adopt(c: TrafficCar) -> void:
	var here := c.global_position
	var ahead := -c.global_basis.z
	var best: Array = []
	var far := INF
	for id: String in edges:
		for forward: bool in [true, false]:
			var points: PackedVector3Array = _lane(id, forward).points
			for i in range(0, points.size() - 1, 2):
				var d := points[i].distance_squared_to(here)
				if d < far and (points[i + 1] - points[i]).dot(ahead) > 0.0:
					far = d
					best = [id, forward, i]
	var speed: Vector3 = c.news[3] if not c.news.is_empty() else ahead * c.v
	c.news = []
	if best.is_empty():
		c.show_at(false)
		return
	_route(c, best[0], best[1], best[2])
	c.passing = false
	var a := c.pts[c.index]
	var way := (c.pts[c.index + 1] - a).normalized()
	var off := here - a
	c.s = maxf(c.dist[c.index] + off.dot(way), 0.0)
	c.side = off.dot(way.cross(Vector3.UP))
	if speed.length() < 0.5 or absf(c.side) > 2.6 or way.dot(ahead) < 0.8:
		c.v = 0.0
		c.hit_time = 0.0
		_resume(c)
		return
	c.v = speed.length()
	c.lean = 0.0
	c.freeze = true
	c.mode = "drive"


## Prolonge la file au-delà du prochain carrefour, et oublie ce qui est loin derrière.
func _extend(c: TrafficCar) -> void:
	while c.dist[-1] - c.s < 260.0:
		var from_edge: Dictionary = edges[c.next_edge]
		var node: String = from_edge.b if c.next_forward else from_edge.a
		var pick := _choose(c.next_edge, c.next_forward)
		var a := _lane(c.next_edge, c.next_forward)
		var b := _lane(pick[0], pick[1])
		var link := _link(c.next_edge + ("+" if c.next_forward else "-"), pick[0] + ("+" if pick[1] else "-"), a, b)
		if nodes[node].edges.size() > 2:
			c.marks.append({"at": c.dist[-1], "node": node, "rank": from_edge.rank, "turn": link.turn, "stop": c.next_edge in ["col", "sud"] and node in ["COL", "NAT"], "out": pick[0], "light": _light_of(node, a.points)})
		for piece in [link, b]:
			for i in piece.points.size():
				var p: Vector3 = piece.points[i]
				c.dist.append(c.dist[-1] + p.distance_to(c.pts[-1]))
				c.pts.append(p)
				c.lims.append(piece.speeds[i])
		c.next_edge = pick[0]
		c.next_forward = pick[1]
	if c.index > 220:
		var cut := c.index - 20
		var base := c.dist[cut]
		c.pts = c.pts.slice(cut)
		c.lims = c.lims.slice(cut)
		var fresh := PackedFloat32Array()
		for i in range(cut, c.dist.size()):
			fresh.append(c.dist[i] - base)
		c.dist = fresh
		c.index -= cut
		c.s -= base
		c.stopped_at -= base
		for m in c.marks:
			m.at -= base


## Feu à respecter au bout d'une file : [i, j, axe nord-sud], vide s'il n'y en a pas.
func _light_of(node: String, points: PackedVector3Array) -> Array:
	if not node.begins_with("g") or not Plan.has_lights(int(node[1]), int(node[2])):
		return []
	var way := points[-1] - points[-2]
	return [int(node[1]), int(node[2]), absf(way.z) > absf(way.x)]


func _focus() -> Vector3:
	return camera.global_position if camera != null else player_car.global_position


## Fait réapparaître une voiture plus loin sur la route, hors de la vue du joueur.
func _place(c: TrafficCar, near: float) -> bool:
	var here := _focus()
	var look := -camera.global_basis.z if camera != null else Vector3.FORWARD
	var near_by := edges.keys().filter(func(key: String) -> bool: return _reaches(edges[key], here))
	if near_by.is_empty():
		return false
	for attempt in 14:
		var id: String = near_by[randi() % near_by.size()]
		var forward := randf() < 0.5
		var lane := _lane(id, forward)
		if lane.points.size() < 12:
			continue
		var i: int = 4 + randi() % (lane.points.size() - 8)
		var p: Vector3 = lane.points[i]
		var d := p.distance_to(here)
		if d < near or d > FAR or (d < 280.0 and near > 100.0 and look.dot((p - here) / d) > 0.55):
			continue
		var free := true
		for other in cars:
			if other != c and other.mode != "off" and other.global_position.distance_to(p) < 32.0:
				free = false
		if player_car != null and player_car.global_position.distance_to(p) < 30.0:
			free = false
		for friend in friends():
			if friend.place().distance_to(p) < 170.0:
				free = false                     # elle apparaîtrait sous son nez
		if free:
			_start(c, id, forward, i)
			return true
	return false


## Cette route passe-t-elle assez près pour y faire apparaître quelqu'un ?
func _reaches(e: Dictionary, here: Vector3) -> bool:
	if not e.has("box"):
		var box := AABB(e.points[0], Vector3.ZERO)
		for p: Vector3 in e.points:
			box = box.expand(p)
		e["box"] = box
	return (e.box as AABB).grow(FAR).has_point(here)


func fill() -> void:
	for c in cars:
		if c.mode == "off":
			for attempt in 6:
				if _place(c, 45.0):
					break


## Amis présents dans la partie : la circulation compte aussi avec eux.
func friends() -> Array:
	return share.online.players.values().filter(func(p: RemotePlayer) -> bool: return p.here()) if share != null and share.active() else []


func set_open(on: bool) -> void:
	open = on
	if not on:
		for c in cars:
			if c.mode != "off" and c.keeper == 0 and share != null:
				share.give(c)
			c.show_at(false)
	else:
		fill()


# --- Regard et décisions ----------------------------------------------------------------------------

func _add_body(node: Node3D, speed: Vector3, w: float, h: float) -> void:
	var f := -node.global_basis.z
	var forward := Vector2(f.x, f.z).normalized()
	_bodies.append([node, Vector2(node.global_position.x, node.global_position.z), forward, Vector2(speed.x, speed.z), w, h, node.global_position.y])


func _watch() -> void:
	_bodies.clear()
	for c in cars:
		if c.mode != "off":
			_add_body(c, -c.global_basis.z * c.v if c.freeze else c.linear_velocity, c.half.x, c.half.y)
	if player_car != null:
		_add_body(player_car, player_car.linear_velocity, float(player_car.info["width"]) * 0.5, float(player_car.info["half_length"]))
	if avatar != null and avatar.visible:
		_add_body(avatar, Vector3.ZERO, 0.4, 0.4)
	for friend: RemotePlayer in friends():
		_add_body(friend.car, friend.car.linear_velocity, float(friend.car.info["width"]) * 0.5, float(friend.car.info["half_length"]))
		if friend.body != null and friend.body.visible:
			_add_body(friend.body, Vector3.ZERO, 0.4, 0.4)
	for c in parked:
		if c.strayed():
			_add_body(c, c.linear_velocity, float(c.info["width"]) * 0.5, float(c.info["half_length"]))
	for w in walkers:
		_add_body(w, Vector3.ZERO, 0.35, 0.35)


## Premier obstacle sur la file, décalée de "shift" : [distance, vitesse dans mon sens, qui].
func _scan(c: TrafficCar, shift: float, start: float, reach: float, margin := 0.12) -> Array:
	var here := Vector2(c.global_position.x, c.global_position.z)
	var close: Array = []
	for b in _bodies:
		if is_instance_valid(b[0]) and b[0] != c and here.distance_to(b[1]) < reach + 12.0 and absf(b[6] - c.global_position.y) < 20.0:
			close.append(b)
	if close.is_empty():
		return []
	var at := start
	var i := c.index
	while at < reach:
		var p3 := c.point_at(c.s + at, shift, i)
		while i < c.pts.size() - 2 and c.dist[i + 1] < c.s + at:
			i += 1
		var p := Vector2(p3.x, p3.z)
		for b in close:
			var d: Vector2 = p - b[1]
			var f: Vector2 = b[2]
			var way3 := c.pts[i + 1] - c.pts[i]
			var way := Vector2(way3.x, way3.z).normalized()
			var same := absf(f.dot(way))
			var across := absf(f.x * way.y - f.y * way.x)
			var front := 0.0                     # celui qui traverse : on anticipe où il sera dans une seconde
			if same < 0.6:
				front = (b[3] as Vector2).length() * 1.0
			var u := d.dot(f)
			var more_long := 0.7 * same + (c.half.x + margin) * across
			var more_wide := (c.half.x + margin) * same + 0.7 * across
			if u > -b[5] - more_long and u < b[5] + more_long + front and absf(d.x * f.y - d.y * f.x) < b[4] + more_wide:
				var along: float = (b[3] as Vector2).dot(way)
				return [maxf(0.0, at - c.half.y), along, b[0]]
		at += 2.0
	return []


## Quelqu'un arrive-t-il au carrefour avec la priorité ?
func _must_yield(c: TrafficCar, mark: Dictionary) -> bool:
	var node: Dictionary = nodes[mark.node]
	var center := Vector2(node.at.x, node.at.z)
	var mine := -c.global_basis.z
	var way := Vector2(mine.x, mine.z)
	var lower: bool = mark.rank < node.rank and mark.light.is_empty()      # au feu, vert veut dire priorité
	if not lower and mark.turn != -1:
		return false
	var impatient := c.wait > 9.0
	for b in _bodies:
		if not is_instance_valid(b[0]) or b[0] == c or (b[4] as float) < 0.6:
			continue                             # un ami a pu quitter la partie à l'instant
		var to: Vector2 = center - b[1]
		var d := to.length()
		var speed: float = (b[3] as Vector2).length()
		if speed < 1.0 or d > 95.0:
			continue
		var heading: float = (b[2] as Vector2).dot(way)
		if not lower and heading > -0.6:
			continue                             # je tourne à gauche : seuls ceux d'en face comptent
		if heading > 0.8 and (b[1] - Vector2(c.global_position.x, c.global_position.z)).dot(way) < 0.0:
			continue                             # il est derrière moi
		var arriving: float = (b[3] as Vector2).dot(to / maxf(d, 0.1))
		if d < 9.0 or (arriving > 1.0 and d / arriving < (2.2 if impatient else 4.2)):
			if b[0] is TrafficCar and lower:
				var other: TrafficCar = b[0]
				if not other.marks.is_empty() and other.marks[0].node == mark.node and other.marks[0].rank < node.rank and d > 9.0:
					# lui aussi doit céder ; entre nous, celui qui tourne à gauche laisse passer l'autre
					if not (mark.turn == -1 and heading < -0.6 and other.marks[0].turn != -1):
						continue
			return true
	return false


func _decide(c: TrafficCar) -> void:
	var v := c.v
	var brake := 2.6
	# virages et limitations à venir
	var wish := 60.0
	var reach := 14.0 + v * v / (2.0 * brake) * 1.25 + v
	var i := c.index
	var slippery := 1.0 - 0.22 * wet
	while i < c.pts.size() and c.dist[i] - c.s < reach:
		var limit := c.lims[i] * lerpf(c.hurry, 1.0, 0.3) * slippery
		if c.passing and c.aside < -3.0:
			limit *= 1.12
		wish = minf(wish, sqrt(limit * limit + 2.0 * brake * maxf(0.0, c.dist[i] - c.s - 2.0)))
		i += 1
	if c.passing and c.aside > -3.0:
		wish = minf(wish, 3.0)                   # il se faufile au pas
	var a := clampf((wish - v) * 1.1, -4.5, c.comfort * clampf(1.0 - v / 45.0, 0.3, 1.0))
	c.model.blinker = 0
	# carrefour
	while not c.marks.is_empty() and c.marks[0].at < c.s - 4.0:
		c.marks.pop_front()
	var line_gap := INF
	if not c.marks.is_empty():
		var mark: Dictionary = c.marks[0]
		var gap: float = mark.at - c.s - c.half.y - 0.5
		if gap < 48.0 and mark.turn != 0:
			c.model.blinker = mark.turn
		if gap > -1.0 and gap < 12.0 + v * v / (2.0 * brake) * 1.3:
			var hold := _must_yield(c, mark)
			if not mark.light.is_empty():
				var state := Plan.light(mark.light[0], mark.light[1], mark.light[2], world.city.clock)
				hold = hold or state == 2 or (state == 1 and gap > v * v / 6.0)
			if mark.stop and c.stopped_at < mark.at - 0.1:
				if v < 0.4 and gap < 3.0:
					c.stopped_at = mark.at
				hold = true
			if hold:
				line_gap = maxf(gap, 0.05)
	# véhicule, piéton ou obstacle devant
	var ahead := _scan(c, lerpf(c.side, c.side_goal, 0.75) if c.passing and v < 5.0 else c.side, c.half.y + 0.4, c.half.y + 12.0 + v * 2.9)
	if not c.passing and c.side < -0.6:
		var home := _scan(c, 0.0, c.half.y + 0.4, c.half.y + 12.0 + v * 2.9)
		if not home.is_empty() and (ahead.is_empty() or home[0] < ahead[0]):
			ahead = home
	var gap_ahead: float = ahead[0] if not ahead.is_empty() else INF
	var lead: float = ahead[1] if not ahead.is_empty() else 0.0
	if gap_ahead < INF:
		var rate := v - lead
		# derrière une voiture en panne ou garée, on garde de quoi manœuvrer
		var rest := 5.5 if not c.passing and lead < 0.8 and not (ahead[2] is TrafficCar and (ahead[2] as TrafficCar).mode == "drive") else 2.2
		var want := rest + v * c.gap_time + v * rate / (2.0 * sqrt(c.comfort * brake))
		a = minf(a, c.comfort * (1.0 - pow(v / maxf(wish, 1.0), 4.0) - pow(maxf(want, rest) / maxf(gap_ahead, 0.4), 2.0)))
	if gap_ahead == INF:
		# ça passe, mais de justesse : il ralentit et serre à droite
		var tight := _scan(c, c.side, c.half.y + 0.4, c.half.y + 8.0 + v * 2.4, 0.62)
		if not tight.is_empty() and absf(tight[1]) < 4.0:
			a = minf(a, clampf((sqrt(16.0 + 2.0 * brake * maxf(0.0, tight[0] - 2.0)) - v) * 1.4, -5.0, 3.0))
	if line_gap < INF:
		var want := 0.8 + v * 0.7 + v * v / (2.0 * sqrt(c.comfort * brake))
		a = minf(a, c.comfort * (1.0 - pow(want / maxf(line_gap, 0.3), 2.0)))
	if not c.passing and c.side < -1.85:
		# à cheval sur la file d'en face : il attend un trou pour se rabattre
		c.side_goal = 0.0 if _nobody_behind(c) else c.side
		if c.side_goal < 0.0:
			a = minf(a, -3.0)
	c.acc = clampf(a, -8.5, 3.5)
	c.wait = c.wait + 0.1 if v < 0.6 and line_gap < INF else 0.0
	_overtake(c, ahead, gap_ahead, lead, line_gap)
	c.stuck = c.stuck + 0.1 if gap_ahead < 10.0 and lead < 0.8 and v < 0.6 else 0.0
	# impatience, comme tout le monde
	if gap_ahead < 9.0 and v < 0.6 and line_gap == INF:
		c.blocked += 0.1
		if c.blocked > c.patience:
			c.blocked = -randf_range(2.0, 7.0)
			if ahead[2] is GameCar or ahead[2] is Humanoid or ahead[2] == avatar or randf() < 0.25:
				c.honk(randf_range(0.2, 0.9))
	elif c.blocked > 0.0:
		c.blocked = maxf(0.0, c.blocked - 0.05)
	if gap_ahead < 45.0 and lead < -5.0 and ahead[2] is GameCar:
		c.flash()
		if gap_ahead < 28.0:
			c.honk(0.5)


func parked_lead(ahead: Array, gap: float) -> bool:
	return gap < 9.0 and ahead[1] < 0.8 and not (ahead[2] is TrafficCar and (ahead[2] as TrafficCar).mode == "drive")


## Doubler : seulement en ligne droite, loin d'un carrefour, et si personne n'arrive en face.
func _overtake(c: TrafficCar, ahead: Array, gap: float, lead: float, line_gap: float) -> void:
	var left := -4.0
	if c.passing:
		left = c.aside
		c.model.blinker = int(signf(left)) if absf(c.side - left) > 1.0 else 0
		var beside := _scan(c, 0.0, -9.0, c.half.y + 7.0)
		if is_instance_valid(c.over):
			var to := c.over.global_position - c.global_position
			if to.dot(-c.global_basis.z) > -9.0 and to.length() < 60.0:
				beside = [0.0, 0.0, c.over]
		var danger := _scan(c, left, c.half.y + 1.0, 25.0 + c.v * 3.0)
		var threatened: bool = not danger.is_empty() and danger[1] < 1.0 and danger[0] < (c.v - danger[1]) * 2.4
		if c.retreat:
			beside = _scan(c, 0.0, -c.half.y - 3.0, c.half.y + 3.0)
			if not beside.is_empty():
				if c.v > 1.5:
					c.acc = minf(c.acc, -4.5)
				elif not threatened:
					c.retreat = false            # la voie est de nouveau libre : il termine
		if beside.is_empty():
			var front := _scan(c, 0.0, c.half.y + 0.4, c.half.y + 40.0)
			if not front.is_empty() and front[0] < 7.0 + maxf(0.0, c.v - front[1]) * 2.2:
				if threatened:
					c.acc = minf(c.acc, -4.5)
				elif c.v > front[1] + 1.0:
					c.over = front[2]            # pas la place de se rabattre : il double aussi celui-là
			elif _nobody_behind(c):
				c.passing = false
				c.retreat = false
				c.stuck = 0.0
				c.side_goal = 0.0
				c.model.blinker = -int(signf(left))
		elif threatened and c.side > left * 0.6 and left < -3.0:
			c.retreat = true
		return
	if c.stuck > 3.5 and parked_lead(ahead, gap) and line_gap == INF and _squeeze(c, ahead[2], gap):
		return
	if ahead.is_empty() or line_gap < INF or gap > 26.0 or c.side < -0.3:
		return
	if ahead[2] is TrafficCar and (ahead[2] as TrafficCar).mode == "drive" and lead < 2.0:
		return                                   # il attend à un carrefour : on fait la queue
	var parked := lead < 0.8 and c.v < 2.0
	if parked and c.blocked >= 0.0 and c.blocked < 1.8:
		return
	var cruise := c.lims[c.index] * c.hurry
	if not parked and lead > cruise * 0.74:
		return
	if not c.marks.is_empty() and c.marks[0].at - c.s < ((24.0 if c.stuck < 9.0 else 8.0) if parked else 150.0):
		return
	var speed := maxf(cruise * 1.1, lead + 4.0) if not parked else 6.0
	var time := (gap + 16.0) / maxf(speed - lead, 2.0) + 1.5
	var need := speed * time + 23.0 * time if not parked else 30.0 + cruise * 7.0
	var i := c.index
	while i < c.pts.size() and c.dist[i] - c.s < minf(need * 0.6, 170.0):
		if c.lims[i] < cruise * 0.86 and not parked:
			return
		i += 1
	# il faut une place pour se rabattre devant celui qu'on double
	var body: float = c.half.y + gap + 6.0
	if not parked and not _scan(c, 0.0, body + 1.0, body + 24.0).is_empty():
		return
	if _scan(c, left, 2.0, minf(need, 240.0)).is_empty():
		_pass(c, ahead[2], left)


## Avant de se rabattre : personne n'arrive plus vite par-derrière dans la file ?
func _nobody_behind(c: TrafficCar) -> bool:
	var f := -c.global_basis.z
	var forward := Vector2(f.x, f.z).normalized()
	var home := c.point_at(c.s, 0.0)
	for b in _bodies:
		if not is_instance_valid(b[0]) or b[0] == c:
			continue
		var to: Vector2 = b[1] - Vector2(home.x, home.z)
		var back := -to.dot(forward)
		if back < -2.0 or back > 70.0 or absf(to.x * forward.y - to.y * forward.x) > 2.4:
			continue
		var faster: float = (b[3] as Vector2).dot(forward) - c.v
		if back < 8.0 or (faster > 0.5 and (back - 6.0) / faster < 3.0):
			return false
	return true


func _pass(c: TrafficCar, who: Node3D, shift: float) -> void:
	c.passing = true
	c.retreat = false
	c.over = who
	c.aside = shift
	c.side_goal = shift


## Route barrée par une voiture arrêtée : on se faufile du côté où il reste de la place.
func _squeeze(c: TrafficCar, who: Node3D, gap: float) -> bool:
	for shift in [0.9, 1.5, -1.4, 2.2, -2.4, 2.9, -4.0]:
		if gap < absf(shift - c.side) * 1.25 + 0.6:
			if c.stuck > 6.0 and _scan(c, c.side, -c.half.y - 7.0, -c.half.y - 0.4).is_empty():
				c.back_up = 4.0                  # trop près pour braquer : il recule
				c.stuck = 2.0
				return true
			continue
		var start := c.half.y + 0.4
		var way := _scan(c, shift + signf(shift) * 0.25, start, start + 26.0)
		if not way.is_empty() and (way[2] == who or way[0] < 17.0 or way[1] < -0.5):
			continue
		if _free_ground(c, shift, 20.0):
			_pass(c, who, shift)
			return true
	return false


## Pas de mur, d'arbre ni de poteau sur ce passage ?
func _free_ground(c: TrafficCar, shift: float, reach: float) -> bool:
	var space := get_world_3d().direct_space_state
	for edge in [-1.0, 0.0, 1.0]:
		var before := c.point_at(c.s + 1.0, shift + edge * (c.half.x + 0.1)) + Vector3.UP * 0.7
		var at := 5.0
		while at <= reach:
			var next := c.point_at(c.s + at, shift + edge * (c.half.x + 0.1)) + Vector3.UP * 0.7
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(before, next, 1))
			if not hit.is_empty():
				return false
			before = next
			at += 4.0
	return true


# --- Boucle ----------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not open or player_car == null:
		return
	_clock -= delta
	if _clock <= 0.0:
		_clock = 0.1
		_watch()
	var here := _focus()
	for c in cars:
		match c.mode:
			"drive":
				_drive(c, delta)
			"free":
				_loose(c, delta)
			"crashed":
				_wrecked(c, delta)
			"back":
				_rejoin(c, delta)
			"remote":
				if not share.follow(c, delta):
					c.show_at(false)
				elif share.free_to_take(c) and _touched(c):
					share.take(c)                # je lui rentre dedans : c'est à moi de calculer la suite
					c.release()
	_spawn_time -= delta
	if _spawn_time <= 0.0:
		_spawn_time = 0.35
		var around := share.coming() if share != null else 0
		var idle: TrafficCar = null
		for c in cars:
			var gone: bool = c.global_position.distance_to(here) > FAR + 50.0
			if c.mode == "off":
				idle = c if idle == null else idle
				continue
			# coincée, ou de trop quand plusieurs amis arrivent au même endroit : elle s'en va hors de vue
			var lost: bool = c.mode == "drive" and (c.stuck > 20.0 or _crowd > COUNT + 2) and _out_of_sight(c, here)
			if c.keeper == 0 and (lost or gone):
				if gone and share != null and share.give(c):
					continue
				c.show_at(false)
				idle = c
				break
			around += int(not gone)
		_crowd = around
		if idle != null and around < COUNT:
			_place(idle, NEAR)


func _out_of_sight(c: TrafficCar, here: Vector3) -> bool:
	var to := c.global_position - here
	for friend in friends():
		if friend.place().distance_to(c.global_position) < 170.0:
			return false
	if to.length() > 130.0:
		return true
	return to.length() > 35.0 and camera != null and -camera.global_basis.z.dot(to.normalized()) < 0.2


func _process(delta: float) -> void:
	if not open:
		return
	var here := _focus()
	for c in cars:
		if c.mode != "off":
			c.lit = lights
			c.update_life(delta, here)
	_light_road(here)


## Les phares des voitures les plus proches éclairent vraiment la route.
func _light_road(here: Vector3) -> void:
	var near: Array = []
	if lights:
		for c in cars:
			if c.mode != "off" and c.global_position.distance_to(here) < 115.0:
				near.append(c)
		near.sort_custom(func(a, b): return a.global_position.distance_squared_to(here) < b.global_position.distance_squared_to(here))
	for i in _beams.size():
		var beam: SpotLight3D = _beams[i]
		beam.visible = i < near.size()
		if beam.visible:
			var c: TrafficCar = near[i]
			beam.global_transform = c.global_transform * Transform3D(Basis(Vector3.RIGHT, -0.08), Vector3(0, 1.2, -c.half.y + 0.1))


func _drive(c: TrafficCar, delta: float) -> void:
	c.think -= delta
	if c.think <= 0.0:
		c.think = 0.1
		_extend(c)
		_decide(c)
	if c.back_up > 0.0:
		c.v = 0.0
		c.back_up -= 1.1 * delta
		c.s = maxf(c.s - 1.1 * delta, 3.0)
		c.advance(delta)
		return
	c.v = maxf(0.0, c.v + c.acc * delta)
	c.side = move_toward(c.side, c.side_goal, delta * (clampf(c.v * 0.8, 0.1, 1.6) if c.passing and c.aside > -3.0 else (clampf(c.v * 0.55, 0.1, 2.2) if c.v < 7.0 else clampf(c.v * 0.16, 0.6, 2.4))))
	c.s += c.v * delta
	c.advance(delta)
	if _touched(c):
		c.release()


## Le joueur va toucher cette voiture : elle devient un objet physique.
func _touched(c: TrafficCar) -> bool:
	var to := player_car.global_position - c.global_position
	if to.length_squared() > 64.0:
		return false
	var closing := player_car.linear_velocity + c.global_basis.z * c.v
	var mine := c.global_basis.inverse()
	var local := mine * to
	var turned := mine * player_car.global_basis
	var hw := float(player_car.info["width"]) * 0.5
	var hl := float(player_car.info["half_length"])
	var room := Vector2(absf(local.x) - c.half.x - absf(turned.x.x) * hw - absf(turned.z.x) * hl,
		absf(local.z) - c.half.y - absf(turned.x.z) * hw - absf(turned.z.z) * hl)
	var fast := mine * closing
	return room.x < 0.08 + absf(fast.x) * 0.06 and room.y < 0.12 + absf(fast.z) * 0.05 and closing.length() > 0.8


func _loose(c: TrafficCar, delta: float) -> void:
	var dv := c.linear_velocity - c.last_velocity
	dv.y = 0.0
	c.last_velocity = c.linear_velocity
	c.calm += delta
	if dv.length() > 0.5:
		var strength := c.crash(dv, player_car.global_position)
		if share != null:
			share.tell_dents(c)
		if strength > 0.9:
			bumped.emit(c, strength)
	elif c.calm > 0.7 and c.global_position.distance_to(player_car.global_position) > 5.6 and _clear_to_rejoin(c):
		_resume(c)


func _wrecked(c: TrafficCar, delta: float) -> void:
	c.hit_time += delta
	c.v = c.linear_velocity.length()
	var upright := c.global_basis.y.y > 0.8
	if c.hit_time > 7.0 and c.v < 0.3 and upright and player_car.linear_velocity.length() < 2.0 or c.hit_time > 7.0 and c.v < 0.3 and upright and c.global_position.distance_to(player_car.global_position) > 7.0:
		if _clear_to_rejoin(c):
			_resume(c)


## On laisse passer ceux qui arrivent avant de revenir dans la file.
func _clear_to_rejoin(c: TrafficCar) -> bool:
	for other in cars:
		if other == c or other.mode != "drive":
			continue
		var to: Vector3 = c.global_position - other.global_position
		var d := to.length()
		var closing: float = other.v * (-other.global_basis.z).dot(to / maxf(d, 0.1))
		if other.v > 1.0 and (d < 14.0 or (closing > 1.0 and d / closing < 4.5)):
			return false
	return true


## Reprend sa file en douceur.
func _resume(c: TrafficCar) -> void:
	var best := c.index
	for i in range(maxi(0, c.index - 6), mini(c.pts.size(), c.index + 30)):
		if c.pts[i].distance_squared_to(c.global_position) < c.pts[best].distance_squared_to(c.global_position):
			best = i
	c.index = clampi(best - 1, 0, c.pts.size() - 2)
	var a := c.pts[c.index]
	var way := (c.pts[c.index + 1] - a).normalized()
	var off := c.global_position - a
	c.s = maxf(c.dist[c.index] + off.dot(way), 3.0)
	c.side = off.dot(way.cross(Vector3.UP))
	if absf(c.side) > 3.2 or c.global_basis.z.dot(way) > -0.7:
		c.s += 5.0                               # loin de la route ou de travers : il y revient d'abord
		c.side = 0.0
	c.side_goal = 0.0
	c.back_up = 0.0
	c.stuck = 0.0
	c.lean = 0.0
	c.passing = false
	c.retreat = false
	c.from = c.global_transform
	c.freeze = true
	c.hit_time = 0.0
	c.v = 0.0
	c.model.blinker = -1
	c.mode = "back"


func _rejoin(c: TrafficCar, delta: float) -> void:
	c.hit_time += delta
	var goal := c.pose()
	var k := smoothstep(0.0, 1.0, c.hit_time / maxf(2.0, c.from.origin.distance_to(goal.origin) / 3.0))
	c.global_transform = c.from.interpolate_with(goal, k)
	if k >= 1.0:
		c.v = 2.0
		c.acc = 0.0
		c.mode = "drive"
