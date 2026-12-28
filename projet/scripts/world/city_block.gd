extends Node3D
## Un îlot de Grandval : ses immeubles, leurs toits, leurs balcons et leurs enseignes. Les murs tiennent en un maillage,
## les volumes de pierre et de zinc en un autre, et les petits détails ne s'affichent que de près.

const Plan := preload("res://scripts/world/city_plan.gd")
const Walls := preload("res://scripts/world/city_walls.gd")

const NEAR := 130.0
const STONES := [Color(1.02, 0.95, 0.82), Color(0.96, 0.90, 0.78), Color(1.06, 1.00, 0.90), Color(0.92, 0.88, 0.80)]
const BRICKS := [Color(0.92, 0.72, 0.62), Color(0.80, 0.62, 0.54), Color(1.0, 0.86, 0.70)]
const PLASTERS := [Color(0.86, 0.83, 0.76), Color(0.80, 0.76, 0.66), Color(0.72, 0.74, 0.74), Color(0.88, 0.80, 0.68)]
const CONCRETES := [Color(1.10, 1.08, 1.02), Color(0.92, 0.91, 0.88), Color(1.20, 1.16, 1.06)]

var city: Node3D
var c := 0
var r := 0

var _walls := Walls.new()
var _body := Shell.new()                   # corniches, toits, dalles : visibles de loin
var _fine := Shell.new()                   # balcons, cheminées, appareils : de près seulement
var _rails := SurfaceTool.new()
var _glow := MeshBuilder.new()
var _rng := RandomNumberGenerator.new()
var _id := 0


func setup(owner_: Node3D, column: int, row: int) -> void:
	city = owner_
	c = column
	r = row
	_rng.seed = 9100 + r * 4 + c
	_id = 16 * (r * 4 + c)
	_rails.begin(Mesh.PRIMITIVE_TRIANGLES)
	var plot := Plan.plot(c, r)
	match Plan.use(c, r):
		"ancien":
			_old_block(plot)
		"bureaux":
			_offices(plot)
		"habitat":
			_flats(plot)
		"tours_a":
			_towers_a(plot)
		"tours_b":
			_towers_b(plot)
		"tours_c":
			_towers_c(plot)
		"hotel":
			_hotel(plot)
	_finish()


func _finish() -> void:
	_mount(_walls.mesh(), city.facade, 0.0)
	_mount(_body.mesh(), city.stone, 0.0)
	var fine := _mount(_fine.mesh(), city.stone, NEAR)
	if fine != null:
		fine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rails := _mount(_rails.commit(), city.railing, NEAR)
	if rails != null:
		rails.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow.commit(self)


func _mount(mesh: ArrayMesh, mat: Material, far: float) -> MeshInstance3D:
	if mesh == null or mesh.get_surface_count() == 0:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.visibility_range_end = far
	add_child(mi)
	return mi


func _pick(list: Array) -> Variant:
	return list[_rng.randi() % list.size()]


func _next() -> int:
	_id += 1
	return _id


func _look(style: int, bay: float, floor_: float, base: float, tint: Color) -> Dictionary:
	return {"style": style, "bay": bay, "floor": floor_, "base": base, "tint": tint, "id": _next()}


# --- Quartiers anciens ----------------------------------------------------------------------------------

## Immeubles serrés tout autour d'une cour. skip : côtés laissés libres (« n », « s », « e », « o »).
func _old_block(p: Rect2, skip := "") -> void:
	var deep := 12.0
	var x0 := p.position.x
	var x1 := p.end.x
	var z0 := p.position.y
	var z1 := p.end.y
	if not "s" in skip:
		_row(Vector3(x0, 0, z1), Vector3.RIGHT, p.size.x, deep, true)
	if not "n" in skip:
		_row(Vector3(x1, 0, z0), Vector3.LEFT, p.size.x, deep, true)
	var top := z0 + (0.0 if "n" in skip else deep)
	var low := z1 - (0.0 if "s" in skip else deep)
	if not "e" in skip:
		_row(Vector3(x1, 0, low), Vector3.FORWARD, low - top, deep, false)
	if not "o" in skip:
		_row(Vector3(x0, 0, top), Vector3.BACK, low - top, deep, false)
	_court(Rect2(x0 + deep, top, p.size.x - 2.0 * deep, low - top))


## Une rangée d'immeubles, de gauche à droite vue de la rue. ends : ses deux bouts donnent aussi sur une rue.
func _row(o: Vector3, right: Vector3, length: float, deep: float, ends: bool) -> void:
	var count := maxi(1, int(round(length / _rng.randf_range(13.5, 16.0))))
	var at := 0.0
	for k in count:
		var w := (length - at) / (count - k)
		if k < count - 1:
			w *= _rng.randf_range(0.90, 1.10)
		_old_house(o + right * at, right, w, deep, ends and k == 0, ends and k == count - 1)
		at += w


func _old_house(o: Vector3, right: Vector3, w: float, deep: float, left_street: bool, right_street: bool) -> void:
	var out := right.cross(Vector3.UP)
	var brick := _rng.randf() < 0.30
	var floors := _rng.randi_range(4, 6)
	var high := 3.05 if brick else 3.25
	var base := 4.3
	var top := base + floors * high
	var tint: Color = _pick(BRICKS if brick else STONES)
	var look := _look(Walls.BRICK if brick else Walls.STONE, 2.5 if brick else 2.35, high, base, tint)
	var quiet := look.duplicate()
	quiet["base"] = 0.0
	var blind := look.duplicate()
	blind["style"] = Walls.BLIND
	_walls.wall(o, right * w, top, look)
	_walls.wall(o + right * w - out * deep, -right * w, top, quiet)
	_walls.wall(o - out * deep, out * deep, top, look if left_street else blind)
	_walls.wall(o + right * w, -out * deep, top, look if right_street else blind)
	city.solid(o + right * w * 0.5 - out * deep * 0.5 + Vector3(0, top * 0.5, 0), Vector3(w, top, deep), atan2(-right.z, right.x))
	# corniche, qui tourne aux angles de rue
	var pale := tint.lerp(Color.WHITE, 0.4) * 0.98
	_body.use(Shell.CONCRETE, pale, Shell.TRIM, 0.4)
	var edge := [Vector2(0.0, -0.55), Vector2(0.10, -0.48), Vector2(0.14, -0.26), Vector2(0.42, -0.14), Vector2(0.46, 0.06), Vector2(0.0, 0.12)]
	_body.molding(o + Vector3(0, top, 0), right * w, out, edge)
	if left_street:
		_body.molding(o - out * deep + Vector3(0, top, 0), out * deep, -right, edge)
	if right_street:
		_body.molding(o + right * w + Vector3(0, top, 0), -out * deep, right, edge)
	_roof(o + Vector3(0, top, 0), right, out, w, deep, brick)
	# bandeau au-dessus des boutiques, balcons
	_fine.use(Shell.CONCRETE, pale, Shell.TRIM, 0.5)
	_fine.molding(o + Vector3(0, base + 0.02, 0), right * w, out, [Vector2(0.0, -0.18), Vector2(0.16, -0.10), Vector2(0.18, 0.02), Vector2(0.0, 0.06)])
	var columns := maxi(1, int(round(w / float(look["bay"]))))
	var bay := w / columns
	if not brick:
		for level: int in [1, floors - 1]:
			_balcony(o + Vector3(0, base + level * high, 0), right, out, 0.25, w - 0.25, pale)
		for k in columns:
			if _rng.randf() < 0.85:
				for level in range(2, floors - 1):
					_guard(o + right * ((k + 0.5) * bay - 0.62) + out * 0.10 + Vector3(0, base + level * high + 0.26, 0), right * 1.24, 0.72)
	elif _rng.randf() < 0.6:
		for level in range(1, floors):
			for k in columns:
				_guard(o + right * ((k + 0.5) * bay - 0.72) + out * 0.10 + Vector3(0, base + level * high + 0.62, 0), right * 1.44, 0.62)
	city.shop_row(self, o, right, out, w, base, look["bay"], int(look["id"]))
	_fine.use(Shell.PAINT, Color(0.40, 0.41, 0.42), Shell.METAL, 0.6)
	_fine.tube(o + right * 0.14 + out * 0.10 + Vector3(0, 0.1, 0), o + right * 0.14 + out * 0.10 + Vector3(0, top - 0.5, 0), 0.055, 6)


## Comble brisé : une pente raide d'ardoise ou de zinc percée de lucarnes, puis un toit presque plat et des cheminées.
func _roof(o: Vector3, right: Vector3, out: Vector3, w: float, deep: float, brick: bool) -> void:
	var rise := 2.9
	var back := 1.15
	var slate := brick or _rng.randf() < 0.45
	_body.use(Shell.SLATE if slate else Shell.PAINT, Color(0.92, 0.95, 1.0) if slate else Color(0.36, 0.39, 0.42), Shell.ROOF if slate else Shell.METAL, 0.5)
	var up := Vector3(0, rise, 0)
	var a := o - out * 0.1
	var b := o - out * (deep - 0.1)
	_body.face(a, right * w, up - out * back)
	_body.face(b + right * w, -right * w, up + out * back)
	_body.use(Shell.PAINT, Color(0.40, 0.43, 0.46), Shell.METAL, 0.6)
	var crest := up - out * (deep * 0.5) + Vector3(0, 0.9, 0)
	_body.face(a + up - out * back, right * w, crest - up + out * (back + 0.1))
	_body.face(b + up + out * back + right * w, -right * w, crest - up + out * (deep - back - 0.1))
	# pignons
	var tone: Color = _pick(STONES)
	_body.use(Shell.SMOOTH, tone * 0.85, Shell.WALL, 0.7)
	for side: float in [0.0, 1.0]:
		var s := right * w * side
		var p := [a + s, b + s, b + s + up + out * back, o + s + crest, a + s + up - out * back]
		if side < 0.5:
			p.reverse()
		for k in range(1, 4):
			_body.triangle(p[0], p[k], p[k + 1])
	# lucarnes
	var n := maxi(2, int(w / 3.4))
	for k in n:
		var m := o + right * (w * (k + 0.5) / n) - out * 0.62 + Vector3(0, 1.35, 0)
		var f := Basis(right, Vector3.UP, out)
		_body.use(Shell.PAINT, Color(0.36, 0.39, 0.42), Shell.METAL, 0.5)
		_body.block(f, m, Vector3(1.25, 1.9, 1.15), "rb")
		_fine.use(Shell.PAINT, Color(0.62, 0.61, 0.57), Shell.PLAIN)
		_fine.face(m + right * -0.46 + out * 0.585 + Vector3(0, -0.80, 0), right * 0.92, Vector3(0, 1.55, 0))
		_fine.use(Shell.PAINT, Color(0.035, 0.045, 0.055), Shell.PLAIN)
		for x: float in [-0.40, 0.03]:
			_fine.face(m + right * x + out * 0.595 + Vector3(0, -0.72, 0), right * 0.37, Vector3(0, 1.38, 0))
	# souches de cheminée au mitoyen
	_body.use(Shell.BRICK, Color(0.85, 0.72, 0.62), Shell.WALL, 0.8)
	var stack := o + right * 0.35 - out * deep * 0.5 + Vector3(0, rise + 1.0, 0)
	_body.block(Basis(right, Vector3.UP, out), stack, Vector3(0.6, 2.6, 3.4), "b")
	_fine.use(Shell.PAINT, Color(0.48, 0.20, 0.11), Shell.PLAIN)
	for k in 6:
		_fine.tube(stack + out * (-1.35 + k * 0.54) + Vector3(0, 1.3, 0), stack + out * (-1.35 + k * 0.54) + Vector3(0, 1.75, 0), 0.12, 6)


## Balcon filant : dalle de pierre et garde-corps de fer.
func _balcony(o: Vector3, right: Vector3, out: Vector3, x0: float, x1: float, tint: Color) -> void:
	var f := Basis(right, Vector3.UP, out)
	_fine.use(Shell.CONCRETE, tint, Shell.TRIM, 0.6)
	_fine.block(f, o + right * (x0 + x1) * 0.5 + out * 0.36 + Vector3(0, 0.02, 0), Vector3(x1 - x0, 0.16, 0.72), "r")
	var x := x0 + 0.5
	while x < x1 - 0.3:
		_fine.block(f, o + right * x + out * 0.24 + Vector3(0, -0.22, 0), Vector3(0.16, 0.34, 0.44), "rh")
		x += 2.35
	var a := o + right * x0 + out * 0.68 + Vector3(0, 0.10, 0)
	_guard(a, right * (x1 - x0), 0.95)
	_guard(a - out * 0.66, out * 0.66, 0.95)
	_guard(a + right * (x1 - x0), -out * 0.66, 0.95)


## Garde-corps : un panneau dont city_rail.gdshader découpe les barreaux.
func _guard(o: Vector3, a: Vector3, tall: float) -> void:
	var up := Vector3(0, tall, 0)
	var n := a.cross(up).normalized()
	var w := a.length()
	for p: Array in [[o, Vector2.ZERO], [o + a + up, Vector2(w, tall)], [o + a, Vector2(w, 0)], [o, Vector2.ZERO], [o + up, Vector2(0, tall)], [o + a + up, Vector2(w, tall)]]:
		_rails.set_normal(n)
		_rails.set_uv(p[1])
		_rails.set_uv2(Vector2(w, tall))
		_rails.add_vertex(p[0])


func _court(area: Rect2) -> void:
	if area.size.x < 2.0 or area.size.y < 2.0:
		return
	_body.use(Shell.CONCRETE, Color(0.66, 0.65, 0.62), Shell.GROUND, 0.8)
	_body.face(Vector3(area.position.x, 0.06, area.end.y), Vector3(area.size.x, 0, 0), Vector3(0, 0, -area.size.y))


# --- Immeubles modernes -----------------------------------------------------------------------------------

## Volume droit, toit plat, acrotère et machines sur le toit.
func _volume(points: PackedVector2Array, low: float, high: float, look: Dictionary, solid := true, busy := true) -> void:
	_walls.prism(points, low, high, look)
	var roof := high - 0.9
	_body.use(Shell.CONCRETE, Color(0.42, 0.42, 0.41), Shell.GROUND, 0.7)
	var middle := Vector2.ZERO
	for p in points:
		middle += p / points.size()
	for k in points.size():
		var p := points[k]
		var q := points[(k + 1) % points.size()]
		_body.triangle(Vector3(middle.x, roof, middle.y), Vector3(p.x, roof, p.y), Vector3(q.x, roof, q.y))
		# dos et dessus de l'acrotère
		var a := Vector3(p.x, roof, p.y)
		var b := Vector3(q.x, roof, q.y)
		var inn := (Vector3(middle.x, roof, middle.y) - (a + b) * 0.5).normalized() * 0.25
		_body.face(b + inn, a - b, Vector3(0, 0.9, 0))
		_body.face(a + Vector3(0, 0.9, 0), b - a, inn)
	var box := _bounds(points)
	if solid:
		city.solid(Vector3(box.get_center().x, (low + high) * 0.5, box.get_center().y), Vector3(box.size.x, high - low, box.size.y), 0.0)
	if busy:
		_machines(box.grow(-2.5), roof)


static func _bounds(points: PackedVector2Array) -> Rect2:
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	return box


## Climatisations, édicule d'ascenseur, antennes.
func _machines(area: Rect2, y: float) -> void:
	if area.size.x < 5.0 or area.size.y < 5.0:
		return
	var m := Vector3(area.get_center().x, y, area.get_center().y)
	_body.use(Shell.CONCRETE, Color(0.62, 0.61, 0.58), Shell.PLAIN)
	_body.block(Basis.IDENTITY, m + Vector3(0, 1.5, 0), Vector3(minf(7.0, area.size.x * 0.5), 3.0, minf(5.0, area.size.y * 0.45)), "b")
	for k in 5:
		var at := Vector3(_rng.randf_range(area.position.x, area.end.x), y + 0.65, _rng.randf_range(area.position.y, area.end.y))
		_fine.use(Shell.PAINT, Color(0.52, 0.53, 0.53), Shell.METAL, 0.5)
		_fine.block(Basis.IDENTITY, at, Vector3(2.2, 1.3, 1.4), "b")
		_fine.use(Shell.PAINT, Color(0.06, 0.06, 0.065), Shell.PLAIN)
		_fine.tube(at + Vector3(0, 0.62, 0), at + Vector3(0, 0.70, 0), 0.52, 10)


static func _rect(x0: float, z0: float, x1: float, z1: float) -> PackedVector2Array:
	return Walls.rect(Rect2(x0, z0, x1 - x0, z1 - z0))


## Rectangle aux angles coupés.
static func _cut(x0: float, z0: float, x1: float, z1: float, k: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0 + k, z1), Vector2(x1 - k, z1), Vector2(x1, z1 - k), Vector2(x1, z0 + k), Vector2(x1 - k, z0), Vector2(x0 + k, z0), Vector2(x0, z0 + k), Vector2(x0, z1 - k)])


static func _oval(m: Vector2, rx: float, rz: float, count: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in count:
		var a := TAU * (k + 0.5) / count
		out.append(m + Vector2(sin(a) * rx, cos(a) * rz))
	return out


func _offices(p: Rect2) -> void:
	var x := p.position.x
	var z := p.position.y
	var half := p.size.x * 0.5
	var grid := _look(Walls.GRID, 2.7, 3.5, 4.6, _pick(CONCRETES))
	_volume(_rect(x, z, x + half - 3.0, p.end.y), 0.0, 4.6 + 3.5 * _rng.randi_range(6, 8) + 0.9, grid)
	var ribbon := _look(Walls.RIBBON, 1.6, 3.6, 4.6, Color(0.42, 0.43, 0.44) if _rng.randf() < 0.5 else Color(0.62, 0.61, 0.57))
	_volume(_cut(x + half + 3.0, z, p.end.x, z + p.size.y * 0.55, 3.0), 0.0, 4.6 + 3.6 * _rng.randi_range(8, 10) + 0.9, ribbon)
	var glass := _look(Walls.CURTAIN, 1.5, 3.5, 4.6, Color(0.05, 0.075, 0.08))
	_volume(_rect(x + half + 3.0, z + p.size.y * 0.55 + 4.0, p.end.x, p.end.y), 0.0, 4.6 + 3.5 * _rng.randi_range(4, 6) + 0.9, glass)


## Deux barres d'habitation autour d'un jardin.
func _flats(p: Rect2) -> void:
	var tones: Array = [_pick(PLASTERS), _pick(PLASTERS)]
	for k in 2:
		var z := p.position.y if k == 0 else p.end.y - 14.0
		var look := _look(Walls.FLATS, 3.4, 2.75, 3.6 if k == 1 else 0.0, tones[k])
		_volume(_rect(p.position.x + 6.0 * k, z, p.end.x - 8.0 * (1 - k), z + 14.0), 0.0, float(look["base"]) + 2.75 * (13 if k == 0 else 9) + 1.0, look)
	city.garden(Rect2(p.position.x, p.position.y + 15.5, p.size.x, p.size.y - 31.0))


# --- Tours ----------------------------------------------------------------------------------------------

## Couronne lumineuse, balises rouges et flèche au sommet d'une tour.
func _crown(points: PackedVector2Array, y: float, mast: float, beacons := true) -> void:
	var box := _bounds(points)
	for k in points.size():
		var p := points[k]
		var q := points[(k + 1) % points.size()]
		var out := Vector3(q.y - p.y, 0, p.x - q.x).normalized() * -0.06
		var a := Vector3(p.x, y, p.y) + out
		var b := Vector3(q.x, y, q.y) + out
		_glow.quad(city.crown, a, b, b + Vector3(0, 0.5, 0), a + Vector3(0, 0.5, 0))
	var m := Vector3(box.get_center().x, y, box.get_center().y)
	if mast > 0.0:
		_body.use(Shell.PAINT, Color(0.60, 0.61, 0.62), Shell.METAL, 0.3)
		_body.tube(m, m + Vector3(0, mast * 0.55, 0), 0.45, 8)
		_body.tube(m + Vector3(0, mast * 0.55, 0), m + Vector3(0, mast, 0), 0.16, 6)
		_glow.ball(city.beacon, m + Vector3(0, mast + 0.3, 0), 0.7)
	for p in points:
		if points.size() < 9 and beacons:
			_glow.ball(city.beacon, Vector3(p.x, y + 1.3, p.y), 0.35)


## La tour Horizon, la plus haute, sur son socle de boutiques.
func _towers_a(p: Rect2) -> void:
	var m := p.get_center()
	var foot := _look(Walls.CURTAIN, 1.5, 4.2, 5.4, Color(0.05, 0.07, 0.075))
	_volume(_rect(p.position.x, p.position.y, p.end.x, p.end.y), 0.0, 10.5, foot, true, false)
	var look := _look(Walls.CURTAIN, 1.5, 3.7, 0.0, Color(0.055, 0.085, 0.105))
	var a := _cut(m.x - 19.0, m.y - 18.0, m.x + 19.0, m.y + 18.0, 5.0)
	var b := _cut(m.x - 15.5, m.y - 14.5, m.x + 15.5, m.y + 14.5, 4.0)
	var d := _cut(m.x - 11.0, m.y - 10.0, m.x + 11.0, m.y + 10.0, 3.0)
	_volume(a, 9.6, 9.6 + 3.7 * 30 + 0.9, look, true, false)
	_volume(b, 9.6 + 3.7 * 30, 9.6 + 3.7 * 43 + 0.9, look, true, false)
	_volume(d, 9.6 + 3.7 * 43, 9.6 + 3.7 * 48 + 0.9, look, true, false)
	_crown(b, 9.6 + 3.7 * 43 + 0.35, 0.0, false)          # le toit du belvédère (city_tower.gd)
	_crown(d, 9.6 + 3.7 * 48 + 0.35, 34.0)
	_crown(a, 9.6 + 3.7 * 30 + 0.35, 0.0)
	city.tower_sign(self, "HORIZON", Vector3(m.x, 9.6 + 3.7 * 42.0, m.y + 14.56), 0.0, 3.4)
	city.tower_sign(self, "HORIZON", Vector3(m.x, 9.6 + 3.7 * 42.0, m.y - 14.56), PI, 3.4)


## Une tour ovale et une dalle de béton aux fenêtres profondes.
func _towers_b(p: Rect2) -> void:
	var x := p.position.x
	var z := p.position.y
	var foot := _look(Walls.CURTAIN, 1.5, 4.2, 5.4, Color(0.05, 0.07, 0.075))
	_volume(_rect(x, z, p.end.x, p.end.y), 0.0, 5.4 + 0.9, foot, true, false)
	var round_ := _look(Walls.RIBBON, 1.55, 3.6, 0.0, Color(0.64, 0.64, 0.62))
	var o := _oval(Vector2(x + 21.0, z + p.size.y * 0.5), 18.0, 16.0, 28)
	_walls_only(o, 5.4, 5.4 + 3.6 * 33 + 0.9, round_)
	_crown(o, 5.4 + 3.6 * 33 + 0.35, 14.0)
	var slab := _look(Walls.GRID, 2.8, 3.5, 0.0, Color(1.16, 1.10, 0.98))
	_volume(_rect(p.end.x - 22.0, z + 4.0, p.end.x - 2.0, p.end.y - 4.0), 5.4, 5.4 + 3.5 * 23 + 0.9, slab)


## Tour ronde : sa collision est une boîte un peu plus petite que son tour.
func _walls_only(points: PackedVector2Array, low: float, high: float, look: Dictionary) -> void:
	_volume(points, low, high, look, false, false)
	var box := _bounds(points)
	for part: Vector2 in [Vector2(0.72, 0.72), Vector2(0.94, 0.36), Vector2(0.36, 0.94)]:
		city.solid(Vector3(box.get_center().x, (low + high) * 0.5, box.get_center().y), Vector3(box.size.x * part.x, high - low, box.size.y * part.y), 0.0)


## La tour Magellan : deux lames sombres décalées ; à côté, un prisme de verre au sommet en biseau.
func _towers_c(p: Rect2) -> void:
	var x := p.position.x
	var z := p.position.y
	var foot := _look(Walls.CURTAIN, 1.5, 4.2, 5.4, Color(0.05, 0.07, 0.075))
	_volume(_rect(x, z, p.end.x, p.end.y), 0.0, 5.4 + 0.9, foot, true, false)
	var dark := _look(Walls.FINS, 1.8, 3.6, 0.0, Color(0.10, 0.10, 0.108))
	var a := _rect(p.end.x - 34.0, z + 4.0, p.end.x - 4.0, z + 20.0)
	var b := _rect(p.end.x - 30.0, z + 20.0, p.end.x - 2.0, z + 36.0)
	_volume(a, 5.4, 5.4 + 3.6 * 40 + 0.9, dark)
	_volume(b, 5.4, 5.4 + 3.6 * 34 + 0.9, dark)
	_crown(a, 5.4 + 3.6 * 40 + 0.35, 10.0)
	city.tower_sign(self, "MAGELLAN", Vector3(p.end.x - 19.0, 5.4 + 3.6 * 39.0, z + 3.94), PI, 2.8)
	var glass := _look(Walls.CURTAIN, 1.5, 3.6, 0.0, Color(0.075, 0.095, 0.085))
	var e := _cut(x + 3.0, z + 5.0, x + 25.0, p.end.y - 5.0, 4.0)
	_volume(e, 5.4, 5.4 + 3.6 * 24 + 0.9, glass)
	_crown(e, 5.4 + 3.6 * 24 + 0.35, 0.0)


func _hotel(p: Rect2) -> void:
	var x := p.position.x
	var z := p.position.y
	var look := _look(Walls.RIBBON, 1.7, 3.3, 4.8, Color(0.50, 0.40, 0.28))
	var tall := 4.8 + 3.3 * 20 + 0.9
	_volume(_rect(x, z, x + 26.0, z + 22.0), 0.0, tall, look)
	city.tower_sign(self, "HÔTEL MISTRAL", Vector3(x + 13.0, tall - 3.4, z + 22.06), 0.0, 2.2)
	city.tower_sign(self, "HÔTEL MISTRAL", Vector3(x - 0.06, tall - 3.4, z + 11.0), -PI / 2, 2.0)
	_row(Vector3(x + 26.0, 0, p.end.y), Vector3.RIGHT, p.size.x - 26.0, 12.0, true)
	var grid := _look(Walls.GRID, 2.6, 3.4, 4.4, _pick(CONCRETES))
	_volume(_rect(x + 32.0, z, p.end.x, z + 22.0), 0.0, 4.4 + 3.4 * 7 + 0.9, grid)
	city.garden(Rect2(x, z + 23.5, 24.5, p.size.y - 25.0))
