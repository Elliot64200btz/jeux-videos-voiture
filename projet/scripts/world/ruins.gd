extends Node3D
## Trois lieux abandonnés, où dorment des voitures oubliées : l'autodrome des Genêts, le château de Montrevel et l'ancienne concession Mizora.
## Le terrain est aplani par outils/monde.py (aires « autodrome », « chateau », « ancienne »).

const AUTODROME := Vector3(-170, 4.45, 518)      # centre de l'anneau
const CASTLE := Vector3(-262, 28.52, -396)
const DEALER := Vector3(-864, 13.05, 162)
const STRAIGHT := 60.0                          # demi-longueur des lignes droites de l'anneau
const BEND := 36.0                              # rayon des virages, au milieu de la piste
const HALF := 4.8                               # demi-largeur de la piste
const SEEN := 520.0

var _world: World
var _places: Places
var _hand := RandomNumberGenerator.new()
var _s: Shell


func setup(world: World, places: Places) -> void:
	_world = world
	_places = places
	_hand.seed = 1931
	for site: Array in [["Autodrome", _autodrome], ["Chateau", _castle], ["Ancienne", _dealer]]:
		_s = Shell.new()
		places._place(site[0], site[1])
		var body := MeshInstance3D.new()
		body.name = site[0]
		body.mesh = _s.mesh()
		body.material_override = world.houses.wall_material()
		body.visibility_range_end = SEEN
		add_child(body)


# --- Outils ------------------------------------------------------------------------------------------------------

## Mur en ruine de a vers b (la face « avant » est celle qu'on voit avec a à gauche). tops : hauteurs réparties sur la longueur ;
## holes : ouvertures [x0, x1, bas, haut], de bas en haut. Là où le mur est tombé plus bas que son sommet, sa crête est irrégulière.
func _wall(a: Vector3, b: Vector3, thick: float, tops: Array, holes := []) -> void:
	var length := a.distance_to(b)
	var d := (b - a) / length
	var n := d.cross(Vector3.UP)
	var cuts: Array = [0.0, length]
	for k in range(1, int(length / 0.75)):
		cuts.append(k * 0.75)
	for h: Array in holes:
		cuts.append_array([float(h[0]), float(h[1])])
	cuts.sort()
	var full: float = tops.max()
	var crest := func(x: float) -> float:
		var u := clampf(x / length, 0.0, 1.0) * (tops.size() - 1)
		var i := mini(int(u), tops.size() - 2)
		var h := lerpf(tops[i], tops[i + 1], u - i)
		var broken := minf(1.0, (full - h) * 0.6)
		return maxf(0.1, h + broken * 0.55 * sin(x * 7.3 + a.x) * sin(x * 3.1 + a.z))
	var run_from := -1.0
	var run_top := 99.0
	for k in cuts.size() - 1:
		var x0: float = cuts[k]
		var x1: float = cuts[k + 1]
		if x1 - x0 < 0.02:
			continue
		var h0: float = crest.call(x0)
		var h1: float = crest.call(x1)
		var low := 0.0                                         # sommet de ce qui est déjà bâti dans cette colonne
		var open := false
		var door := false
		for hole: Array in holes:
			if (x0 + x1) * 0.5 < hole[0] or (x0 + x1) * 0.5 > hole[1] or open:
				continue
			door = door or float(hole[2]) < 0.5
			_part(a, d, n, thick, x0, x1, low, minf(hole[2], h0), minf(hole[2], h1))
			open = minf(h0, h1) <= float(hole[3]) + 0.15
			if not open:
				low = hole[3]
				_s.face(a + d * x0 - n * thick * 0.5 + Vector3(0, low, 0), d * (x1 - x0), n * thick, Vector2(x0, 0), Vector4.ONE * 0.5)
			for side in 2:
				var edge: float = [x0, x1][side]
				if absf(edge - float(hole[side])) < 0.01:
					var up := minf(hole[3], [h0, h1][side]) - float(hole[2])
					if up > 0.02:
						var out := n * (0.5 if side == 0 else -0.5) * thick
						_s.face(a + d * edge + out + Vector3(0, hole[2], 0), -out * 2.0, Vector3(0, up, 0), Vector2(0, hole[2]), Vector4.ONE * 0.8)
		if not open:
			_part(a, d, n, thick, x0, x1, low, h0, h1)
		if door:
			_stop(a, d, thick, run_from, x0, run_top)
			run_from = -1.0
		else:
			if run_from >= 0.0 and x1 - run_from > 4.5:
				_stop(a, d, thick, run_from, x0, run_top)
				run_from = -1.0
			if run_from < 0.0:
				run_from = x0
				run_top = 99.0
			run_top = minf(run_top, minf(h0, h1))
	_stop(a, d, thick, run_from, length, run_top)
	_s.face(a - n * thick * 0.5, n * thick, Vector3(0, crest.call(0.0), 0))
	_s.face(b + n * thick * 0.5, -n * thick, Vector3(0, crest.call(length), 0))


## Un morceau de mur entre deux abscisses, au sommet en pente.
func _part(a: Vector3, d: Vector3, n: Vector3, thick: float, x0: float, x1: float, low: float, h0: float, h1: float) -> void:
	var w := x1 - x0
	var m := minf(h0, h1)
	if m <= low + 0.01:
		return
	var front := a + d * x0 + n * thick * 0.5
	var back := a + d * x1 - n * thick * 0.5
	_s.face(front + Vector3(0, low, 0), d * w, Vector3(0, m - low, 0), Vector2(x0, low))
	_s.face(back + Vector3(0, low, 0), -d * w, Vector3(0, m - low, 0), Vector2(x0, low))
	if absf(h0 - h1) > 0.01:
		for side: Array in [[front, front + d * w, h0, h1], [back, back - d * w, h1, h0]]:
			var high: Vector3 = (side[0] if side[2] > side[3] else side[1]) + Vector3(0, maxf(h0, h1), 0)
			_s.triangle(side[0] + Vector3(0, m, 0), side[1] + Vector3(0, m, 0), high, Vector3.UP, Vector2(x0, m))
	_s.face(front + Vector3(0, h0, 0), d * w + Vector3(0, h1 - h0, 0), -n * thick, Vector2(x0, 0))


func _stop(a: Vector3, d: Vector3, thick: float, x0: float, x1: float, top: float) -> void:
	if x0 < 0.0 or x1 - x0 < 0.1 or top < 0.3:
		return
	_places.solid_box(a + d * (x0 + x1) * 0.5 + Vector3(0, top * 0.5, 0), Vector3(x1 - x0, top, thick), atan2(-d.z, d.x))


## Bloc visible et solide, dans la matière courante.
func _block(center: Vector3, size: Vector3, yaw := 0.0, solid := true) -> void:
	_s.block(Basis(Vector3.UP, yaw), center, size, "")
	if solid:
		_places.solid_box(center, size, yaw)


## Pan de toit vu des deux côtés.
func _sheet(o: Vector3, a: Vector3, b: Vector3) -> void:
	_s.face(o, a, b)
	_s.face(o + a, -a, b, Vector2.ZERO, Vector4.ONE * 0.45)


## Lierre sur un mur : foot au pied, along le long du mur, out vers l'extérieur.
func _ivy(foot: Vector3, along: Vector3, out: Vector3, top: float, leaves: int) -> void:
	var long := along.length()
	var d := along / long
	for k in leaves:
		var y := pow(_hand.randf(), 0.8) * top
		var at := foot + d * (_hand.randf() * long * lerpf(1.0, 0.65, y / top) + long * 0.17 * y / top) + Vector3(0, y, 0) + out * _hand.randf_range(0.04, 0.2)
		var size := _hand.randf_range(0.36, 0.64)
		var roll := _hand.randf() * TAU
		var tilt := out * _hand.randf_range(-0.12, 0.16)
		var r := (d * cos(roll) + Vector3.UP * sin(roll)) * size + tilt
		var u := (-d * sin(roll) + Vector3.UP * cos(roll)) * size + tilt
		if r.cross(u).dot(out) < 0.0:
			r = -r
		_places._mb.quad(_places._mat("ivy"), at - r - u, at + r - u, at + r + u, at - r + u)


func _bush(x: float, y: float, z: float, size: float) -> void:
	_world.region.add_plant("bush", Vector3(x, y - 0.05, z), size, _hand.randf() * TAU, _hand.randf_range(0.7, 1.0))


## Mauvaises herbes semées dans un rectangle, hors des passages (rectangles à laisser libres).
func _weeds(zone: Rect2, y: float, count: int, free: Array, low := 0.35, high := 0.9) -> void:
	for k in count:
		var p := Vector2(_hand.randf_range(zone.position.x, zone.end.x), _hand.randf_range(zone.position.y, zone.end.y))
		if not free.any(func(r: Rect2) -> bool: return r.has_point(p)):
			_bush(p.x, y, p.y, _hand.randf_range(low, high))


## Enseigne aux lettres tombées : un « _ » laisse un trou.
func _letters(text: String, at: Vector3, yaw: float, size: float, color: Color) -> void:
	var tag := JobProps.text(self, text.replace("_", " "), at, yaw - PI, size, color, 260.0, "large")
	tag.outline_size = 0
	tag.shaded = true


func _wreck(kind: String, at: Vector3, yaw: float) -> void:
	var color: Color = Scrapyard.PAINTS[_hand.randi() % Scrapyard.PAINTS.size()]
	var node := Scrapyard.shell(kind, color, _hand.randf_range(0.7, 0.95), _hand.randf_range(0.7, 1.0), _hand.randf() * 9.0)
	node.position = at
	node.rotation.y = yaw
	add_child(node)
	_places.solid_box(at + Vector3(0, 0.6, 0), Vector3(1.7, 1.2, 4.1), yaw)


# --- L'autodrome des Genêts ----------------------------------------------------------------------------------------

## Point de l'anneau : s va de 0 à 1, off est l'écart au milieu de la piste (vers l'extérieur).
static func lap(s: float, off := 0.0) -> Vector3:
	var arc := PI * BEND
	var total := 4.0 * STRAIGHT + 2.0 * arc
	var d := fposmod(s, 1.0) * total
	var r := BEND + off
	if d < 2.0 * STRAIGHT:
		return AUTODROME + Vector3(-STRAIGHT + d, 0, -r)
	d -= 2.0 * STRAIGHT
	if d < arc:
		return AUTODROME + Vector3(STRAIGHT + sin(d / BEND) * r, 0, -cos(d / BEND) * r)
	d -= arc
	if d < 2.0 * STRAIGHT:
		return AUTODROME + Vector3(STRAIGHT - d, 0, r)
	d -= 2.0 * STRAIGHT
	return AUTODROME + Vector3(-STRAIGHT - sin(d / BEND) * r, 0, cos(d / BEND) * r)


func _autodrome() -> void:
	var y := AUTODROME.y
	var p := _places
	var n := 72
	for k in n:
		var a := lap(float(k) / n, -HALF)
		var b := lap(float(k) / n, HALF)
		var c := lap(float(k + 1) / n, HALF)
		var d := lap(float(k + 1) / n, -HALF)
		p._mb.quad(p._mat("asphalt"), a, d, c, b)
		p._flat_faces.append_array(PackedVector3Array([a, d, c, a, c, b]))
		if k % 3 != 1:                                        # bordure peinte, effacée par endroits
			var up := Vector3(0, 0.012, 0)
			var e := lap(float(k) / n, HALF - 0.35) + up
			var f := lap(float(k + 1) / n, HALF - 0.35) + up
			p._mb.quad(p._mat("line" if k % 2 == 0 else "red"), e, f, c + up, b + up)
	p.slab("asphalt", -214, -106, 455, 478.5, y - 0.012)
	for k in 10:                                              # damier de l'arrivée, aux trois quarts parti
		if k % 4 != 2:
			p.line(-170.4 + 0.8 * (k % 2), 477.4 + k * 0.92, -169.6 + 0.8 * (k % 2), 477.4 + k * 0.92, y + 0.004, 0.86)
	# tribune de béton : six gradins sur des refends, un toit de tôle à moitié tombé ; dessous, un abri
	_s.use(Shell.CONCRETE, Color(0.74, 0.73, 0.69), Shell.WALL, 1.0)
	for k in 6:
		var top := 2.7 + k * 0.45
		_block(Vector3(-200, y + top - 0.12, 470.6 - k * 0.95), Vector3(40, 0.24, 0.98))
		_block(Vector3(-200, y + top - 0.42, 470.2 - k * 0.95), Vector3(40, 0.44, 0.14), 0.0, false)
	for x: float in [-219.8, -211.8, -203.8, -195.8, -187.8, -180.2]:
		_wall(Vector3(x, y, 471.0), Vector3(x, y, 465.4), 0.3, [2.5, 4.7])
	_wall(Vector3(-180, y, 465.2), Vector3(-220, y, 465.2), 0.3, [6.2, 6.2, 5.4, 6.2, 6.2, 6.2], [[6.0, 7.4, 0, 2.2], [14.5, 17.0, 1.0, 2.2], [30.0, 32.5, 1.0, 2.2]])
	for x in 6:
		_places._mb.beam(p._mat("old_rust"), Vector3(-219 + x * 7.6, y + 4.6, 465.5), Vector3(-219 + x * 7.6, y + 9.0, 465.7), 0.16)
		_places._mb.beam(p._mat("old_rust"), Vector3(-219 + x * 7.6, y + 9.0, 465.7), Vector3(-219 + x * 7.6, y + 9.7, 472.4), 0.14)
	for x in 13:
		if x in [4, 5, 9]:
			continue
		p._mb.box(p._mat("old_rust"), Vector3(-218.4 + x * 3.05, y + 9.45, 469.0), Vector3(3.0, 0.05, 7.0), 0.0)
	p._mb.beam(p._mat("old_rust"), Vector3(-206.0, y + 9.0, 466.4), Vector3(-203.6, y + 4.6, 471.0), 0.5)
	_letters("AUTO_ROME DES GEN_TS", Vector3(-200, y + 8.55, 472.6), 0.0, 1.05, Color(0.70, 0.62, 0.50))
	# stands : sept boxes ouverts sur la piste, un mur du fond, un toit-terrasse
	_s.use(Shell.SMOOTH, Color(0.80, 0.78, 0.70), Shell.WALL, 1.0)
	_wall(Vector3(-114, y, 458.6), Vector3(-156, y, 458.6), 0.25, [3.4, 3.4, 3.4, 2.2, 3.4, 3.4], [[3.0, 4.2, 0, 2.1]])
	for k in 8:
		_wall(Vector3(-156 + k * 6.0, y, 468.0), Vector3(-156 + k * 6.0, y, 458.7), 0.22, [3.4, 3.4])
	_s.use(Shell.CONCRETE, Color(0.70, 0.69, 0.65), Shell.WALL, 1.0)
	for part: Array in [[-143.0, 27.0], [-119.0, 11.0]]:
		_block(Vector3(part[0], y + 3.55, 463.3), Vector3(part[1], 0.3, 10.6))
	_block(Vector3(-127.0, y + 1.9, 465.6), Vector3(5.6, 0.28, 5.4), 0.12)      # la dalle tombée dans le box
	for k in 7:
		if k != 4:
			_letters(str(k + 1), Vector3(-153 + k * 6.0, y + 3.55, 468.68), 0.0, 0.34, Color(0.16, 0.18, 0.24))
		if k in [0, 2, 5]:                                    # rideaux de fer encore baissés, de travers
			p.box("old_rust", Vector3(-153 + k * 6.0, y + 1.6, 467.8), Vector3(5.7, 3.1, 0.06))
	# tour de contrôle
	_s.use(Shell.CONCRETE, Color(0.80, 0.78, 0.72), Shell.WALL, 0.9)
	for level in 3:
		var w := 5.0 + 1.6 * int(level == 2)
		_block(Vector3(-168.5 + 0.0, y + 0.15 + level * 3.2, 463), Vector3(w + 0.5, 0.3, w + 0.5))
		for side in 4:
			var b := Basis(Vector3.UP, side * PI / 2)
			var from := Vector3(-168.5, y + 0.3 + level * 3.2, 463) + b * Vector3(-w * 0.5, 0, w * 0.5)
			var hole := [[1.7, 2.9, 0.0, 2.2]] if level == 0 and side == 2 else ([[0.5, w - 0.5, 1.0, 2.4]] if level == 2 else [[1.6, 3.4, 1.0, 2.2]])
			_wall(from, from + b * Vector3(w, 0, 0), 0.22, [2.9, 2.9], hole)
	_block(Vector3(-168.5, y + 9.9, 463), Vector3(7.6, 0.3, 7.6))
	_letters("CHRONO", Vector3(-168.5, y + 5.9, 465.7), 0.0, 0.6, Color(0.55, 0.12, 0.09))
	# rails de sécurité rouillés, couchés par endroits, et murs de pneus
	for k in 72:
		if k % 9 in [3, 4] or k < 17:
			continue
		var a := lap(float(k) / n, HALF + 2.4)
		var b := lap(float(k + 1) / n, HALF + 2.4)
		var fall := 0.30 if k % 9 == 5 else 0.0
		p._mb.beam(p._mat("old_rust"), a + Vector3(0, 0.62 - fall, 0), b + Vector3(0, 0.62, 0), 0.22)
		p._mb.box(p._mat("old_rust"), a + Vector3(0, 0.32, 0), Vector3(0.12, 0.64, 0.12))
		p.solid_box((a + b) * 0.5 + Vector3(0, 0.35, 0), Vector3(a.distance_to(b), 0.7, 0.2), -atan2(b.z - a.z, b.x - a.x))
	for k in 16:
		var at := lap(0.31 + k * 0.0045, HALF + 1.2)
		_world.scenery.prop("old_tyre", at + Vector3(0, 0.12 + 0.19 * (k % 2), 0), _hand.randf() * TAU, Vector3(PI / 2, 0, 0), 1.25)
	# la nature revient : bosquets dans l'anneau, herbes dans les fissures
	for k in 11:
		_world.scenery.tree("tree_a" if k % 3 else "tree_b", Vector3(_hand.randf_range(-232, -108), y - 0.1, _hand.randf_range(500, 536)), _hand.randf_range(0.45, 0.95))
	_weeds(Rect2(-240, 494, 140, 48), y - 0.07, 90, [], 0.5, 1.5)
	for k in 70:
		var edge := lap(_hand.randf(), [-HALF - 0.4, HALF + 0.7, HALF + 1.6][k % 3])
		_bush(edge.x, y - 0.07, edge.z, _hand.randf_range(0.35, 0.8))
	_weeds(Rect2(-222, 456, 112, 21), y, 60, [Rect2(-178, 450, 20, 30), Rect2(-160, 457, 48, 13), Rect2(-221, 464, 42, 9)], 0.25, 0.6)
	for spot: Array in [[-228.0, 463.0, 0.4], [-103.0, 461.0, 2.2], [-196.0, 508.0, 1.1]]:
		_wreck(["berline_0", "coupe_1", "citadine_1"][int(spot[2]) % 3], Vector3(spot[0], y - 0.05, spot[1]), spot[2])


# --- Le château de Montrevel ------------------------------------------------------------------------------------------

func _castle() -> void:
	var y := CASTLE.y
	var p := _places
	var stone := Color(0.86, 0.80, 0.68)
	p.slab("gravel", -274, -254, -410, -362, y - 0.03, true)
	_s.use(Shell.OLD_STONE, stone, Shell.WALL, 0.95)
	# corps de logis : quatre murs, la moitié est du premier étage par terre
	var holes: Array = []
	for k in 8:
		if k in [3, 4]:
			continue
		holes.append([2.6 + k * 5.2, 4.1 + k * 5.2, 1.1, 3.4])
		holes.append([2.6 + k * 5.2, 4.1 + k * 5.2, 5.4, 7.6])
	holes.append([19.2, 23.6, 0.0, 3.6])                         # grande porte : on y passerait en voiture
	_wall(Vector3(-284, y, -410), Vector3(-241, y, -410), 0.8, [9.2, 9.2, 9.2, 8.6, 7.0, 4.2, 3.0, 4.6], holes)
	holes = []
	for k in 7:
		holes.append([3.0 + k * 5.6, 4.6 + k * 5.6, 1.1, 3.4])
		holes.append([3.0 + k * 5.6, 4.6 + k * 5.6, 5.4, 7.6])
	_wall(Vector3(-241, y, -424), Vector3(-284, y, -424), 0.8, [2.4, 1.2, 3.8, 6.4, 9.2, 9.2, 9.2], holes)
	_wall(Vector3(-241, y, -410), Vector3(-241, y, -424), 0.8, [4.6, 3.2, 1.0, 2.4])
	_wall(Vector3(-284, y, -424), Vector3(-284, y, -410), 0.8, [9.2, 12.6, 9.2], [[6.2, 7.8, 5.4, 7.6]])
	_wall(Vector3(-268, y, -410.4), Vector3(-268, y, -423.6), 0.5, [8.8, 9.6, 8.8], [[5.0, 7.2, 0.0, 2.8]])
	p.slab("stone", -283.6, -241.4, -423.6, -410.4, y + 0.02)
	# plancher de l'étage et charpente : il en reste l'ouest
	for k in 9:
		p._mb.beam(p._mat("wood"), Vector3(-283 + k * 1.8, y + 4.3, -423.4), Vector3(-283 + k * 1.8, y + 4.3, -410.6), 0.24)
	p._mb.box(p._mat("wood"), Vector3(-278.4, y + 4.45, -417), Vector3(10.4, 0.06, 13.0))
	for k in 13:
		var x := -283.4 + k * 1.75
		for side: float in [-1.0, 1.0]:
			if k > 8 and side > 0.0:
				continue
			p._mb.beam(p._mat("wood"), Vector3(x, y + 8.95, -417 + side * 7.2), Vector3(x, y + 14.15, -417), 0.18)
	p._mb.beam(p._mat("wood"), Vector3(-284, y + 14.4, -417), Vector3(-261, y + 14.4, -417), 0.24)
	_s.use(Shell.SLATE, Color(0.72, 0.74, 0.80), Shell.ROOF, 1.0)
	for part: Array in [[-284.6, 9.0, 1.0, 1.0], [-275.6, 4.0, 1.0, 0.62], [-284.6, 15.0, -1.0, 1.0], [-269.6, 5.0, -1.0, 0.45]]:
		var side: float = part[2]
		var up := Vector3(0, 5.5, -7.65 * side) * float(part[3])
		if side > 0.0:
			_sheet(Vector3(part[0], y + 9.05, -409.35), Vector3(part[1], 0, 0), up)
		else:
			_sheet(Vector3(part[0] + part[1], y + 9.05, -424.65), Vector3(-part[1], 0, 0), up)
	# tours : l'ouest debout avec son toit pointu, l'est écroulée
	_tower(Vector3(-286, y, -408), 4.0, [15.0, 15.0], true)
	_tower(Vector3(-240, y, -408), 4.0, [6.5, 2.0, 1.2, 3.4, 7.5, 6.5], false)
	# éboulis
	for spot: Array in [[-245.0, -413.5, 3.6, 1.5], [-242.5, -404.5, 3.0, 1.3], [-250.5, -420.5, 3.0, 1.2], [-236.0, -416.0, 3.4, 1.4]]:
		p._heap(Vector3(spot[0], y - 0.05, spot[1]), spot[2], spot[3], "rock")
	for k in 26:
		var at := Vector3(_hand.randf_range(-252, -232), y, _hand.randf_range(-424, -400))
		_s.use(Shell.OLD_STONE, stone, Shell.WALL, 1.0)
		_s.block(Basis(Vector3.UP, _hand.randf() * TAU) * Basis(Vector3.RIGHT, _hand.randf_range(-0.5, 0.5)), at + Vector3(0, 0.15, 0), Vector3(0.7, 0.4, 0.45) * _hand.randf_range(0.7, 1.3), "")
	# écuries, à droite de la cour : portes ouvertes, toit de tuiles à trous
	_s.use(Shell.RUBBLE, Color(0.86, 0.80, 0.70), Shell.WALL, 0.9)
	_wall(Vector3(-231, y, -380), Vector3(-231, y, -400), 0.5, [3.4, 3.4], [[2.2, 5.8, 0.0, 2.9], [8.2, 11.8, 0.0, 2.9], [14.2, 17.8, 0.0, 2.9]])
	_wall(Vector3(-223, y, -400), Vector3(-223, y, -380), 0.5, [3.4, 3.4, 2.0, 3.4])
	_wall(Vector3(-231, y, -400), Vector3(-223, y, -400), 0.5, [3.4, 6.0, 3.4])
	_wall(Vector3(-223, y, -380), Vector3(-231, y, -380), 0.5, [3.4, 6.0, 3.4])
	p.slab("concrete", -231, -223, -400, -380, y + 0.01)
	for k in 12:
		for side: float in [-1.0, 1.0]:
			p._mb.beam(p._mat("wood"), Vector3(-227 + side * 4.4, y + 3.1, -399.4 + k * 1.76), Vector3(-227, y + 6.0, -399.4 + k * 1.76), 0.14)
	_s.use(Shell.MOSSY, Color(0.86, 0.72, 0.62), Shell.ROOF, 1.0)
	_sheet(Vector3(-231.8, y + 3.05, -400.4), Vector3(0, 0, 13.0), Vector3(4.8, 3.2, 0))
	_sheet(Vector3(-231.8, y + 3.05, -384.4), Vector3(0, 0, 4.8), Vector3(4.8, 3.2, 0))
	_sheet(Vector3(-222.2, y + 3.05, -379.6), Vector3(0, 0, -9.0), Vector3(-4.8, 3.2, 0))
	_sheet(Vector3(-222.2, y + 3.05, -393.6), Vector3(0, 0, -6.8), Vector3(-4.8, 3.2, 0))
	# mur d'enceinte, piliers et grille de travers
	_s.use(Shell.RUBBLE, stone, Shell.WALL, 1.0)
	_wall(Vector3(-304, y, -364), Vector3(-268.6, y, -364), 0.5, [2.2, 2.2, 1.2, 0.5, 2.0, 2.2])
	_wall(Vector3(-259.4, y, -364), Vector3(-220, y, -364), 0.5, [2.2, 2.2, 2.2, 0.8, 0.3, 1.6, 2.2])
	_wall(Vector3(-304, y, -428), Vector3(-304, y, -364), 0.5, [2.2, 1.0, 2.2, 2.2, 0.4, 2.2, 2.2])
	_s.use(Shell.ASHLAR, stone, Shell.WALL, 0.8)
	for x: float in [-268.2, -259.8]:
		_block(Vector3(x, y + 1.6, -364), Vector3(0.95, 3.2, 0.95))
		_s.block(Basis.IDENTITY, Vector3(x, y + 3.3, -364), Vector3(1.2, 0.2, 1.2), "")
		p._mb.ball(p._mat("stone"), Vector3(x, y + 3.75, -364), 0.36)
	for k in 9:                                              # un vantail ouvert, l'autre couché dans l'herbe
		p._mb.beam(p._mat("old_rust"), Vector3(-267.6 + k * 0.14, y + 0.15, -364.6 - k * 0.38), Vector3(-267.6 + k * 0.14, y + 2.3 + 0.3 * sin(k * 0.4), -364.6 - k * 0.38), 0.035)
		p._mb.beam(p._mat("old_rust"), Vector3(-258.0 + k * 0.38, y + 0.06, -360.4), Vector3(-258.0 + k * 0.38, y + 0.2, -358.2), 0.035)
	for h: float in [0.4, 1.9]:
		p._mb.beam(p._mat("old_rust"), Vector3(-267.6, y + h, -364.6), Vector3(-266.4, y + h, -367.8), 0.045)
	# bassin à sec au milieu de la cour
	var c := Vector3(-280, y, -390)
	for k in 20:
		var a := TAU * k / 20.0
		var q := c + Vector3(cos(a), 0, sin(a)) * 4.4
		if k != 6:
			p.box("stone", q + Vector3(0, 0.25, 0), Vector3(1.42, 0.5, 0.4), -a + PI / 2)
	p._mb.cylinder(p._mat("stone"), c, 0.5, 1.6, 12)
	p._mb.cylinder(p._mat("stone"), c + Vector3(0, 1.6, 0), 1.1, 0.22, 16)
	p.solid_box(c + Vector3(0, 0.8, 0), Vector3(1.0, 1.6, 1.0))
	# lierre et broussailles
	_ivy(Vector3(-283, y, -409.5), Vector3(9, 0, 0), Vector3.BACK, 8.0, 150)
	_ivy(Vector3(-259.6, y, -409.5), Vector3(4.6, 0, 0), Vector3.BACK, 5.0, 60)
	_ivy(Vector3(-231.35, y, -399), Vector3(0, 0, 3.4), Vector3.LEFT, 3.2, 40)
	_ivy(Vector3(-296, y, -363.7), Vector3(9, 0, 0), Vector3.BACK, 2.0, 60)
	_ivy(Vector3(-255, y, -363.7), Vector3(12, 0, 0), Vector3.BACK, 2.1, 80)
	for k in 26:
		var a := TAU * k / 26.0
		_ivy(Vector3(-286, y, -408) + Vector3(cos(a), 0, sin(a)) * 4.45 - Vector3(-sin(a), 0, cos(a)) * 0.6, Vector3(-sin(a), 0, cos(a)) * 1.2, Vector3(cos(a), 0, sin(a)), 4.0 + 5.0 * absf(sin(a * 1.5)), 7)
	var free := [Rect2(-275, -412, 22, 52), Rect2(-285, -425, 45, 16), Rect2(-242, -402, 21, 24), Rect2(-285, -395, 10, 10)]
	_weeds(Rect2(-303, -428, 84, 63), y - 0.07, 190, free, 0.4, 1.3)
	_weeds(Rect2(-258, -423, 16, 12), y, 14, [Rect2(-260, -419, 10, 9)], 0.3, 0.7)
	for spot: Array in [[-296.0, -376.0, 1.15], [-298.0, -402.0, 1.3], [-236.0, -372.0, 0.9], [-292.0, -424.0, 1.2], [-222.0, -420.0, 1.25], [-250.0, -417.0, 0.5]]:
		_world.scenery.tree("tree_a", Vector3(spot[0], y - 0.1, spot[1]), spot[2])


## Tour ronde. tops : hauteurs autour du cercle ; avec son toit d'ardoise si elle est debout.
func _tower(at: Vector3, radius: float, tops: Array, roofed: bool) -> void:
	_s.use(Shell.OLD_STONE, Color(0.86, 0.80, 0.68), Shell.WALL, 0.95)
	var sides := 14
	var high := func(k: int) -> float:
		var u := fposmod(float(k), sides) / sides * tops.size()
		return lerpf(tops[int(u) % tops.size()], tops[(int(u) + 1) % tops.size()], u - floorf(u))
	for k in sides:
		var a := at + Vector3(sin(TAU * k / sides), 0, cos(TAU * k / sides)) * radius
		var b := at + Vector3(sin(TAU * (k + 1) / sides), 0, cos(TAU * (k + 1) / sides)) * radius
		var holes := []
		if roofed and k % 4 == 1:
			holes = [[0.65, 1.1, 3.0, 4.6], [0.65, 1.1, 7.6, 9.2], [0.45, 1.3, 11.8, 13.4]]
		_wall(a, b, 0.8, [high.call(k), high.call(k + 1)], holes)
	if not roofed:
		return
	_s.use(Shell.SLATE, Color(0.70, 0.72, 0.80), Shell.ROOF, 0.9)
	var top: float = tops[0]
	for k in sides:
		if k in [4, 5]:                                       # un trou dans les ardoises
			continue
		var p := at + Vector3(sin(TAU * k / sides), 0, cos(TAU * k / sides)) * (radius + 0.75) + Vector3(0, top - 0.2, 0)
		var q := at + Vector3(sin(TAU * (k + 1) / sides), 0, cos(TAU * (k + 1) / sides)) * (radius + 0.75) + Vector3(0, top - 0.2, 0)
		_s.triangle(p, q, at + Vector3(0, top + 7.5, 0))
		_s.triangle(q, p, at + Vector3(0, top + 7.45, 0), Vector3.UP, Vector2.ZERO, Vector3.ONE * 0.4)
	_places._mb.beam(_places._mat("old_rust"), at + Vector3(0, top + 7.3, 0), at + Vector3(0.15, top + 9.0, 0), 0.05)


# --- L'ancienne concession, au bord de la nationale ----------------------------------------------------------------------

func _dealer() -> void:
	var y := DEALER.y
	var p := _places
	p.slab("asphalt", -889, -838.5, 140, 184, y - 0.02)
	# hall : dalle, trois murs, poteaux, toit plat dont un coin s'est effondré, vitrine en miettes
	p.slab("floor", -886, -865, 147, 171, y + 0.02)
	_s.use(Shell.SMOOTH, Color(0.80, 0.80, 0.76), Shell.WALL, 1.0)
	_wall(Vector3(-886, y, 147), Vector3(-886, y, 171), 0.25, [4.6, 4.6], [[17.0, 18.2, 0.0, 2.2]])
	_wall(Vector3(-865, y, 147), Vector3(-886, y, 147), 0.25, [4.6, 4.6])
	_wall(Vector3(-886, y, 171), Vector3(-865, y, 171), 0.25, [4.6, 4.6], [[7.0, 10.6, 0.0, 3.2]])
	_s.use(Shell.CONCRETE, Color(0.66, 0.65, 0.62), Shell.WALL, 1.0)
	for z: float in [147.3, 153.0, 159.0, 165.0, 170.7]:
		_block(Vector3(-865.2, y + 2.3, z), Vector3(0.34, 4.6, 0.34))
	_block(Vector3(-875.5, y + 4.75, 156.2), Vector3(22.6, 0.34, 19.2))
	_block(Vector3(-880.4, y + 4.75, 168.7), Vector3(12.8, 0.34, 5.8))
	_s.block(Basis(Vector3.UP, 0.1) * Basis(Vector3.FORWARD, -0.62), Vector3(-869.6, y + 2.0, 168.4), Vector3(8.4, 0.3, 5.0), "")
	p.solid_box(Vector3(-869.6, y + 1.2, 168.4), Vector3(7.0, 2.4, 5.0), 0.1)
	p._mb.box(p._mat("shop_red"), Vector3(-864.15, y + 5.2, 159), Vector3(0.16, 1.2, 24.4))
	_letters("MIZ_RA", Vector3(-864.02, y + 5.2, 152.6), PI / 2, 0.95, Color(0.92, 0.90, 0.84))
	_letters("GARA_E  DE LA NATI_NALE", Vector3(-864.02, y + 5.2, 163.4), PI / 2, 0.42, Color(0.92, 0.90, 0.84))
	for z in 12:                                              # montants tordus, éclats de verre restés dans les cadres
		var at := Vector3(-865.2, y, 148.4 + z * 1.95)
		p._mb.beam(p._mat("steel"), at, at + Vector3(0.12 * sin(z * 2.1), 4.5, 0.1 * cos(z * 1.7)), 0.06)
		if z % 3 == 0:
			_places._mb.tri(p._mat("zinc"), at + Vector3(0, 0.02, 0), at + Vector3(0, 0.02, 1.4), at + Vector3(0, 1.1, 0.2))
			_places._mb.tri(p._mat("zinc"), at + Vector3(0, 0.02, 1.4), at + Vector3(0, 0.02, 0), at + Vector3(0, 1.1, 0.2))
	p.solid_box(Vector3(-865.2, y + 0.6, 151.0), Vector3(0.2, 1.2, 7.4))
	# estrade ronde où trônait la nouveauté, comptoir renversé, faux plafond qui pend
	p._mb.cylinder(p._mat("concrete"), Vector3(-874.5, y + 0.02, 156.5), 3.3, 0.16, 28)
	p.solid_box(Vector3(-874.5, y + 0.08, 156.5), Vector3(4.6, 0.2, 4.6))
	p.box("wood", Vector3(-883.0, y + 0.5, 164.0), Vector3(0.7, 0.96, 3.0), 0.25)
	for k in 9:
		var at := Vector3(_hand.randf_range(-884, -868), y + _hand.randf_range(3.2, 4.3), _hand.randf_range(149, 165))
		p._mb.beam(p._mat("steel"), at, at + Vector3(_hand.randf_range(-1.6, 1.6), 0.35, _hand.randf_range(-1.6, 1.6)), 0.03)
	for k in 5:
		p._mb.box(p._mat("curtain"), Vector3(_hand.randf_range(-884, -868), y + 0.05, _hand.randf_range(149, 165)), Vector3(1.2, 0.03, 0.6), _hand.randf() * TAU)
	# atelier au nord, tôle rouillée
	for wall: Array in [[-876.0, 141.2, 18.0, 0.1], [-885.0, 144.0, 0.1, 5.6]]:
		p.box("old_rust", Vector3(wall[0], y + 1.7, wall[1]), Vector3(wall[2], 3.4, wall[3]))
	p._mb.box(p._mat("old_rust"), Vector3(-876, y + 3.5, 144.0), Vector3(18.4, 0.08, 6.0))
	# totem de la marque, cuve et pompe arrachée, carcasses de l'arrière-cour
	p.box("steel", Vector3(-842.5, y + 3.2, 170.5), Vector3(0.3, 6.4, 0.3), 0.0)
	p._mb.box(p._mat("shop_red"), Vector3(-842.5, y + 7.2, 170.5), Vector3(0.3, 2.0, 3.0), 0.0)
	_letters("MIZO_A", Vector3(-842.33, y + 7.2, 170.5), PI / 2, 0.55, Color(0.92, 0.90, 0.84))
	_letters("MIZO_A", Vector3(-842.67, y + 7.2, 170.5), -PI / 2, 0.55, Color(0.92, 0.90, 0.84))
	_wreck("berline_1", Vector3(-881.0, y - 0.02, 179.6), 1.7)
	_wreck("coupe_0", Vector3(-873.0, y - 0.02, 181.0), 1.3)
	_wreck("citadine_0", Vector3(-848.0, y - 0.02, 147.0), 0.5)
	for spot: Array in [[-866.8, 174.2], [-867.6, 174.8], [-845.0, 178.0]]:
		_world.scenery.prop("barrel_03", Vector3(spot[0], y, spot[1]), _hand.randf() * TAU, Vector3.ZERO, 1.0, true)
	for k in 7:
		_world.scenery.prop("old_tyre", Vector3(-862.5 + 0.7 * (k % 3), y + 0.12 + 0.19 * floorf(k / 3.0), 175.6), k * 1.3, Vector3(PI / 2, 0, 0), 1.2)
	p.fence(Vector3(-889, y, 184.4), Vector3(-846, y, 184.4))
	_ivy(Vector3(-886.15, y, 147), Vector3(0, 0, 14), Vector3.LEFT, 4.4, 90)
	_ivy(Vector3(-884, y, 171.15), Vector3(4.6, 0, 0), Vector3.BACK, 4.2, 60)
	_ivy(Vector3(-864.9, y, 147.0), Vector3(0, 0, 3.2), Vector3.RIGHT, 4.6, 50)
	_weeds(Rect2(-888, 140, 49, 44), y, 110, [Rect2(-886, 141, 21.6, 30.5), Rect2(-864, 156, 26, 12), Rect2(-866, 172, 9, 7)], 0.2, 0.75)
	_weeds(Rect2(-885, 148, 19, 20), y + 0.02, 10, [Rect2(-880, 151, 11, 11)], 0.2, 0.4)
	_world.scenery.tree("tree_b", Vector3(-880.5, y - 0.1, 175.0), 0.75)
	_world.scenery.tree("tree_a", Vector3(-845.0, y - 0.1, 181.5), 0.9)
