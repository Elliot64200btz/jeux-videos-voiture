class_name Cockpit
extends RefCounted
## Repères d'un modèle de voiture pour ceux qui s'y assoient : plancher, pédales, siège, volant, levier de vitesses,
## toit, portière. Mesurés une fois par modèle, par des rayons tirés dans ses propres maillages : l'habitacle peut
## être redessiné sans toucher aux personnages. Tout est dans le repère de la voiture (avant = -Z, conducteur à gauche).

const SIDE := -0.36                         # axe du conducteur, si le volant ne dit rien de mieux

static var _known := {}

var x := SIDE                               # axe du siège du conducteur
var wheel := Transform3D.IDENTITY           # volant au repos (+Z vers le conducteur)
var rim := 0.178                            # rayon où se posent les mains
var seat_z := 0.0                           # milieu de l'assise
var floor_y := 0.255                        # tapis sous les talons
var throttle := Vector3.ZERO                # milieu de la face des pédales
var brake := Vector3.ZERO
var clutch := Vector3.ZERO
var rest_x := -0.565                        # axe du repose-pied
var wall := -0.68                           # paroi à gauche des pieds
var knob := Vector3.ZERO                    # pommeau du levier de vitesses
var lever := Vector3.ZERO                   # poignée du frein à main
var panel := -0.68                          # garniture de portière à hauteur de genou
var tunnel := -0.10                         # flanc du tunnel, côté conducteur
var dash_z := -0.6                          # bord du tableau de bord au-dessus des genoux
var dash_y := 0.60
# Portière
var hinge := Vector3.ZERO                   # charnière (repère de la portière fermée)
var door := AABB()                          # portière fermée
var handle := Vector3.ZERO                  # poignée extérieure
var pull := Vector3.ZERO                    # accoudoir : on tire dessus pour fermer
var latch := Vector3.ZERO                   # poignée intérieure
var sill := Vector3.ZERO                    # seuil à enjamber (x, dessus, z au milieu de l'ouverture)
var top := 1.3                              # haut de l'ouverture

var _shapes: Array = []                     # [triangles, repère de la voiture -> maillage]
var _door_shape: Array = []


static func of(model: CarModel) -> Cockpit:
	if not _known.has(model.car_id):
		_known[model.car_id] = Cockpit.new(model)
	return _known[model.car_id]


func _init(model: CarModel) -> void:
	seat_z = float(model.info["seat"][2]) if model.info.has("seat") else 0.0
	for n: String in model.nodes:
		var node: MeshInstance3D = model.nodes[n]
		if node.has_meta("dedans") and not n in ["steering", "boot"] and not n.begins_with("needle"):
			_shapes.append([node.mesh.generate_triangle_mesh(), model.rest_of(n).affine_inverse()])
	_add_lining(model)
	_measure_wheel(model)
	_measure_floor()
	_measure_pedals()
	_measure_knob()
	if model.nodes.has("door_l"):
		_measure_door(model)


# --- Rayons ------------------------------------------------------------------------------------------

## Premier point touché dans l'habitacle entre deux points, ou INF.
func hit(from: Vector3, to: Vector3) -> Vector3:
	return _cast(_shapes, from, to)


func hit_door(from: Vector3, to: Vector3) -> Vector3:
	return _cast([_door_shape], from, to) if not _door_shape.is_empty() else Vector3.INF


static func _cast(shapes: Array, from: Vector3, to: Vector3) -> Vector3:
	var best := Vector3.INF
	var nearest := INF
	for entry: Array in shapes:
		var into: Transform3D = entry[1]
		var found: Dictionary = (entry[0] as TriangleMesh).intersect_segment(into * from, into * to)
		if found.is_empty():
			continue
		var at: Vector3 = into.affine_inverse() * (found["position"] as Vector3)
		if at.distance_squared_to(from) < nearest:
			nearest = at.distance_squared_to(from)
			best = at
	return best


## Dessus de l'assise à une distance donnée (z), dossier à une hauteur donnée, garniture du toit au-dessus d'un point.
func seat_y(z: float) -> float:
	var h := hit(Vector3(x, 0.95, z), Vector3(x, floor_y, z))
	return h.y if h != Vector3.INF else floor_y + 0.23


func back_z(y: float) -> float:
	var h := hit(Vector3(x, y, seat_z - 0.10), Vector3(x, y, seat_z + 0.75))
	return h.z if h != Vector3.INF else seat_z + 0.24 + (y - 0.73) * 0.3


func roof_y(z: float) -> float:
	var low := INF
	for side: float in [-0.07, 0.0, 0.07]:
		var h := hit(Vector3(x + side, 0.95, z), Vector3(x + side, 2.4, z))
		if h != Vector3.INF:
			low = minf(low, h.y)
	return low if low < 2.4 else 1.25


## Tablier en face d'un pied : profondeur à une hauteur donnée.
func board_z(at_x: float, y: float) -> float:
	var h := hit(Vector3(at_x, y, seat_z - 0.45), Vector3(at_x, y, seat_z - 1.6))
	return h.z if h != Vector3.INF else seat_z - 0.92


# --- Mesures -----------------------------------------------------------------------------------------

## Le ciel de toit et les garnitures fixes font partie de la caisse : on n'en prend que ces matières.
func _add_lining(model: CarModel) -> void:
	var body: MeshInstance3D = model.nodes["body"]
	var lining := ArrayMesh.new()
	for s in body.mesh.get_surface_count():
		var source := body.mesh.surface_get_material(s)
		if source != null and source.resource_name in ["headliner", "door_card", "liner"]:
			lining.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, body.mesh.surface_get_arrays(s))
	if lining.get_surface_count() > 0:
		_shapes.append([lining.generate_triangle_mesh(), model.rest_of("body").affine_inverse()])


func _measure_wheel(model: CarModel) -> void:
	wheel = model.rest_of("steering")
	x = wheel.origin.x if wheel.origin.x < -0.2 else SIDE
	var box: AABB = model.nodes["steering"].get_aabb()
	rim = maxf(box.size.x, box.size.y) * 0.5 - 0.0155


func _measure_floor() -> void:
	var z := seat_z - 0.62
	var low := hit(Vector3(x, 0.55, z), Vector3(x, 0.0, z))
	floor_y = low.y if low != Vector3.INF else 0.255
	var side := hit(Vector3(x, floor_y + 0.08, seat_z - 0.78), Vector3(x - 0.8, floor_y + 0.08, seat_z - 0.78))
	wall = side.x if side != Vector3.INF else -0.70
	var middle := hit(Vector3(x, floor_y + 0.10, seat_z - 0.55), Vector3(0.2, floor_y + 0.10, seat_z - 0.55))
	tunnel = middle.x if middle != Vector3.INF else -0.10
	# bas du tableau de bord : première chose rencontrée en montant devant les genoux
	dash_z = -INF
	for y: float in [floor_y + 0.36, floor_y + 0.40, floor_y + 0.44]:
		for side_x: float in [x - 0.17, x + 0.17]:
			var h := hit(Vector3(side_x, y, seat_z - 0.05), Vector3(side_x, y, seat_z - 1.3))
			if h != Vector3.INF and h.z > dash_z:
				dash_z = h.z
				dash_y = y


## Les pédales dépassent du tablier : trois reliefs côte à côte devant le conducteur.
func _measure_pedals() -> void:
	var columns: Array = []
	var from_z := seat_z - 0.45
	for i in 48:
		var px := x - 0.25 + i * 0.01
		var front := -INF
		var sum := 0.0
		var count := 0
		for j in 9:
			var y := floor_y + 0.06 + j * 0.02
			var h := hit(Vector3(px, y, from_z), Vector3(px, y, seat_z - 1.5))
			var base := board_z(rest_x if j % 2 == 0 else x + 0.17, y)
			if h != Vector3.INF and h.z - base > 0.03 and h.z < seat_z - 0.55:
				front = maxf(front, h.z)
				sum += y
				count += 1
		columns.append([px, front, sum / maxf(1.0, count), count])
	var groups: Array = []
	var open := false
	for c: Array in columns:
		if int(c[3]) >= 2:
			if not open:
				groups.append([])
				open = true
			groups[-1].append(c)
		else:
			open = false
	groups = groups.filter(func(g: Array) -> bool: return g.size() >= 2 and g.size() <= 9)
	var pads: Array = []
	for g: Array in groups:
		var at := Vector3.ZERO
		for c: Array in g:
			at += Vector3(c[0], c[2], c[1])
		pads.append(at / g.size())
	if pads.size() >= 3:
		clutch = pads[-3]
		brake = pads[-2]
		throttle = pads[-1]
	else:
		var y := floor_y + 0.12
		clutch = Vector3(x - 0.115, y, seat_z - 0.81)
		brake = Vector3(x - 0.025, y, seat_z - 0.81)
		throttle = Vector3(x + 0.085, y, seat_z - 0.81)
	rest_x = maxf(clutch.x - 0.092, wall + 0.065)


func _measure_knob() -> void:
	knob = Vector3(0.0, 0.59, seat_z - 0.335)
	var best := floor_y + 0.18
	for i in 12:
		var z := seat_z - 0.50 + i * 0.025
		for px: float in [-0.03, -0.015, 0.0, 0.015, 0.03]:
			var h := hit(Vector3(px, 0.82, z), Vector3(px, floor_y, z))
			if h != Vector3.INF and h.y > best:
				best = h.y
				knob = h
	lever = Vector3(0.015, 0.42, seat_z + 0.03)
	best = floor_y + 0.10
	for i in 12:
		var z := seat_z - 0.10 + i * 0.02
		var h := hit(Vector3(0.015, 0.75, z), Vector3(0.015, floor_y, z))
		if h != Vector3.INF and h.y > best:
			best = h.y
			lever = h


func _measure_door(model: CarModel) -> void:
	var node: MeshInstance3D = model.nodes["door_l"]
	var rest := model.rest_of("door_l")
	_door_shape = [node.mesh.generate_triangle_mesh(), rest.affine_inverse()]
	hinge = rest.origin
	door = rest * node.mesh.get_aabb()
	var knee_z := seat_z - 0.35
	panel = -0.70
	for y: float in [0.45, 0.55, 0.62]:
		var h := hit_door(Vector3(x, y, knee_z), Vector3(x - 0.8, y, knee_z))
		if h != Vector3.INF:
			panel = maxf(panel, h.x) if y > 0.45 else h.x
	# poignées : pièces chromées ou noires de l'arrière de la portière, la plus en dehors est celle du dehors
	var outer: Array[Vector3] = []
	var inner: Array[Vector3] = []
	var rear := door.position.z + door.size.z * 0.62
	var skin := INF
	var found: Array[Vector3] = []
	var arm := AABB()
	for s in node.mesh.get_surface_count():
		var source := node.mesh.surface_get_material(s)
		var kind := source.resource_name if source else ""
		if kind == "interior":
			var pts: PackedVector3Array = node.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for p in pts:
				var q := rest * p
				if q.y > 0.5:
					arm = AABB(q, Vector3.ZERO) if arm == AABB() else arm.expand(q)
		if kind != "chrome":
			continue
		var pts: PackedVector3Array = node.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for p in pts:
			var q := rest * p
			found.append(q)
			skin = minf(skin, q.x)
	for q in found:
		if q.x < skin + 0.03 and q.z > rear:
			outer.append(q)
		elif q.x > skin + 0.05:
			inner.append(q)
	var belt := door.position.y + door.size.y * 0.50
	handle = _middle(outer, Vector3(door.position.x + 0.13, belt, door.end.z - 0.06)) + Vector3(-0.012, 0.005, -0.10)
	latch = _middle(inner, Vector3(panel, belt - 0.04, seat_z - 0.10))
	pull = Vector3(arm.end.x, arm.end.y, arm.get_center().z) if arm != AABB() else Vector3(panel, belt - 0.10, seat_z - 0.10)
	top = door.end.y
	sill = Vector3(door.position.x + 0.18, floor_y + 0.05, seat_z - 0.25)
	var high := -INF
	for i in 10:
		var at := Vector3(-0.50 - i * 0.03, 0.62, seat_z - 0.25)
		var h := hit(at, at + Vector3.DOWN * 0.5)
		if h != Vector3.INF and h.y > high:
			high = h.y
			sill = h
	_door_shape = []


static func _middle(points: Array[Vector3], fallback: Vector3) -> Vector3:
	if points.is_empty():
		return fallback
	var sum := Vector3.ZERO
	for p in points:
		sum += p
	return sum / points.size()
