extends RefCounted
## Tuyaux, collecteurs, durites et faisceaux de l'établi, dessinés sur place d'un point à l'autre.
## Mêmes sommets que assets/moteurs : couleur = (chaleur, lumière, -, numéro de matière), UV = (longueur en mètres, tour).

static var _palette := {}
static var _table := {}                       # matière -> numéro dans la palette

var pos := PackedVector3Array()
var nor := PackedVector3Array()
var col := PackedColorArray()
var uvs := PackedVector2Array()
var tri := PackedInt32Array()


static func table() -> Dictionary:
	if _palette.is_empty():
		_palette = JSON.parse_string(FileAccess.get_file_as_string("res://assets/moteurs/palette.json"))
	return _palette


static func number(mat: String) -> int:
	if _table.is_empty():
		var names: Array = table()["noms"]
		for i in names.size():
			_table[names[i]] = i
	return _table[mat]


func empty() -> bool:
	return tri.is_empty()


func mesh() -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pos
	a[Mesh.ARRAY_NORMAL] = nor
	a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_INDEX] = tri
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out


# --- lignes ------------------------------------------------------------------------------------------------------------------------

## Tube cintré : droites et coudes de rayon constant, comme à la cintreuse.
static func bends(points: Array, radius: float, step := 0.22) -> PackedVector3Array:
	var out := PackedVector3Array([points[0]])
	for i in range(1, points.size() - 1):
		var p: Vector3 = points[i]
		var a: Vector3 = points[i - 1] - p
		var b: Vector3 = points[i + 1] - p
		var la := a.length()
		var lb := b.length()
		if la < 0.0005 or lb < 0.0005:
			continue
		a /= la
		b /= lb
		var open := a.angle_to(b)
		if open > PI - 0.04:
			out.append(p)
			continue
		var reach := minf(radius / tan(open * 0.5), minf(la * (0.5 if i > 1 else 0.96), lb * (0.5 if i < points.size() - 2 else 0.96)))
		var r := reach * tan(open * 0.5)
		var center := p + (a + b).normalized() * (r / sin(open * 0.5))
		var from := p + a * reach - center
		var sweep := PI - open
		var axis := from.cross(p + b * reach - center)
		if axis.length() < 1e-9:
			out.append(p)
			continue
		axis = axis.normalized()
		var n := maxi(2, ceili(sweep / step))
		for k in n + 1:
			out.append(center + from.rotated(axis, sweep * k / n))
	out.append(points[-1])
	return out


## Courbe souple (câble, durite) qui part et arrive dans des directions données.
static func curve(a: Vector3, da: Vector3, b: Vector3, db: Vector3, pull := 0.5, n := 14) -> PackedVector3Array:
	var k := a.distance_to(b) * pull
	var p1 := a + da.normalized() * k
	var p2 := b + db.normalized() * k
	var out := PackedVector3Array()
	for i in n + 1:
		out.append(a.bezier_interpolate(p1, p2, b, float(i) / n))
	return out


## Ligne passant par tous les points, arrondie (Catmull-Rom).
static func smooth(points: Array, n := 7) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in points.size() - 1:
		var a: Vector3 = points[maxi(i - 1, 0)]
		var b: Vector3 = points[i]
		var c: Vector3 = points[i + 1]
		var d: Vector3 = points[mini(i + 2, points.size() - 1)]
		for q in n:
			out.append(b.cubic_interpolate(c, a, d, float(q) / n))
	out.append(points[-1])
	return out


static func length(line: PackedVector3Array) -> float:
	var l := 0.0
	for i in line.size() - 1:
		l += line[i].distance_to(line[i + 1])
	return l


## Point et direction à une distance donnée le long d'une ligne.
static func along(line: PackedVector3Array, far: float) -> Array:
	var l := 0.0
	for i in line.size() - 1:
		var d := line[i].distance_to(line[i + 1])
		if l + d >= far or i == line.size() - 2:
			var way := (line[i + 1] - line[i]).normalized()
			return [line[i] + way * minf(far - l, d), way]
		l += d
	return [line[0], Vector3.BACK]


## Morceau d'une ligne, entre deux distances.
static func cut(line: PackedVector3Array, from: float, to: float) -> PackedVector3Array:
	var out := PackedVector3Array([along(line, from)[0]])
	var l := 0.0
	for i in line.size() - 1:
		l += line[i].distance_to(line[i + 1])
		if l > from + 0.0005 and l < to - 0.0005:
			out.append(line[i + 1])
	out.append(along(line, to)[0])
	return out


# --- volumes -----------------------------------------------------------------------------------------------------------------------

## Tube le long d'une ligne. radii : un rayon, ou une liste répartie sur la longueur. heat : [au départ, à l'arrivée].
func tube(line: PackedVector3Array, radii: Variant, mat: String, sides := 16, heat := [0.0, 0.0], caps := true, light := 1.0) -> void:
	var count := line.size()
	var total := maxf(length(line), 1e-5)
	var name_ := number(mat) / 255.0
	var first := pos.size()
	var side := Vector3.ZERO
	var l := 0.0
	for i in count:
		var d := (line[mini(i + 1, count - 1)] - line[maxi(i - 1, 0)]).normalized()
		var u := side - d * side.dot(d)
		if u.length() < 0.01:
			u = d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT)
		u = u.normalized()
		side = u
		var v := d.cross(u)
		if i > 0:
			l += line[i].distance_to(line[i - 1])
		var t := l / total
		var r: float = radii if radii is float else _at(radii, t)
		var slope := 0.0
		if not radii is float:
			slope = (_at(radii, minf(t + 0.01, 1.0)) - _at(radii, maxf(t - 0.01, 0.0))) / (0.02 * total)
		for k in sides + 1:
			var a := TAU * k / sides
			var n := u * cos(a) + v * sin(a)
			pos.append(line[i] + n * r)
			nor.append((n - d * slope).normalized())
			col.append(Color(lerpf(heat[0], heat[1], t), light, 0.0, name_))
			uvs.append(Vector2(l, float(k) / sides))
	for i in count - 1:
		for k in sides:
			var a := first + i * (sides + 1) + k
			var b := a + sides + 1
			tri.append_array([a, b, a + 1, a + 1, b, b + 1])
	if caps:
		_cap(line[0], (line[0] - line[1]).normalized(), first, sides, heat[0], name_, light)
		_cap(line[-1], (line[-1] - line[-2]).normalized(), first + (count - 1) * (sides + 1), sides, heat[1], name_, light)


static func _at(list: Array, t: float) -> float:
	var x := t * (list.size() - 1)
	var i := mini(int(x), list.size() - 2)
	return lerpf(list[i], list[i + 1], x - i)


func _cap(center: Vector3, way: Vector3, ring: int, sides: int, heat: float, name_: float, light: float) -> void:
	var c := pos.size()
	for k in sides:
		pos.append(pos[ring + k])
		nor.append(way)
		col.append(Color(heat, light, 0.0, name_))
		uvs.append(Vector2.ZERO)
	pos.append(center)
	nor.append(way)
	col.append(Color(heat, light, 0.0, name_))
	uvs.append(Vector2.ZERO)
	var turned := (pos[ring] - center).cross(pos[ring + 1] - center).dot(way) > 0.0
	for k in sides:
		if turned:
			tri.append_array([c + sides, c + (k + 1) % sides, c + k])
		else:
			tri.append_array([c + sides, c + k, c + (k + 1) % sides])


## Pièce tournée autour d'un axe : profil [[rayon, hauteur], …] du bas vers le haut. sides = 6 : écrou.
func turned(at: Vector3, way: Vector3, profile: Array, mat: String, sides := 24, heat := 0.0, spin := 0.0) -> void:
	var d := way.normalized()
	var u := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized().rotated(d, spin)
	var v := d.cross(u)
	var c := Color(heat, 1.0, 0.0, number(mat) / 255.0)
	for i in profile.size() - 1:
		var a: Array = profile[i]
		var b: Array = profile[i + 1]
		var run := Vector2(float(b[1]) - float(a[1]), float(a[0]) - float(b[0]))
		if run.length() < 1e-6:
			continue
		run = run.normalized()
		var first := pos.size()
		for k in sides:
			# deux coins par face : arêtes vives sur les six pans, lisse sur les ronds
			for e in 2:
				var angle := TAU * (k + e) / sides
				var out := u * cos(angle) + v * sin(angle)
				var look := out if sides > 8 else u * cos(TAU * (k + 0.5) / sides) + v * sin(TAU * (k + 0.5) / sides)
				for q: Array in [a, b]:
					pos.append(at + out * float(q[0]) + d * float(q[1]))
					nor.append((look * run.x + d * run.y).normalized())
					col.append(c)
					uvs.append(Vector2(float(q[1]), float(k + e) / sides))
			var s := first + k * 4
			tri.append_array([s, s + 1, s + 2, s + 2, s + 1, s + 3])


func bolt(at: Vector3, way: Vector3, r := 0.006, mat := "zinc_jaune") -> void:
	turned(at, way, [[r * 1.75, 0.0], [r * 1.75, 0.0013], [0.0, 0.0014]], mat, 12)
	turned(at, way, [[r * 1.12, 0.0012], [r * 1.12, r * 0.85], [0.0, r * 0.9]], mat, 6)


## Collier à vis autour d'une durite.
func clamp_(at: Vector3, way: Vector3, r: float, mat := "zinc") -> void:
	var d := way.normalized()
	turned(at, d, [[r + 0.0004, -0.0048], [r + 0.0020, -0.0046], [r + 0.0020, 0.0046], [r + 0.0004, 0.0048]], mat, 24)
	var s := (Vector3.UP - d * d.y)
	s = s.normalized() if s.length() > 0.2 else d.cross(Vector3.RIGHT).normalized()
	box(at + s * (r + 0.0045), Basis(d.cross(s), s, d), Vector3(0.013, 0.007, 0.010), mat)
	turned(at + s * (r + 0.0045) + d.cross(s) * 0.0065, d.cross(s), [[0.0036, 0.0], [0.0036, 0.0055], [0.0, 0.0056]], mat, 6)


## Cordon de soudure.
func bead(at: Vector3, way: Vector3, r: float, heat := 0.0, mat := "inox") -> void:
	turned(at, way, [[r - 0.0004, -0.0024], [r + 0.0013, -0.0014], [r + 0.0017, 0.0], [r + 0.0013, 0.0014], [r - 0.0004, 0.0024]], mat, 24, heat)


func box(center: Vector3, basis: Basis, size: Vector3, mat: String, heat := 0.0) -> void:
	var c := Color(heat, 1.0, 0.0, number(mat) / 255.0)
	var h := size * 0.5
	for axis in 3:
		for way: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = way
			var a := Vector3.ZERO
			a[(axis + 1) % 3] = 1.0
			var b := Vector3.ZERO
			b[(axis + 2) % 3] = 1.0
			var first := pos.size()
			for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p := (n + a * q.x + b * q.y) * h
				pos.append(center + basis * p)
				nor.append((basis * n).normalized())
				col.append(c)
				uvs.append(q * 0.5)
			if way * signf(basis.determinant()) > 0.0:
				tri.append_array([first, first + 2, first + 1, first, first + 3, first + 2])
			else:
				tri.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


## Bride plate : contour dans le plan de la face, percée d'un trou peint en sombre ; vis aux points donnés.
func flange(at: Vector3, way: Vector3, side: Vector3, half: Vector2, thick: float, hole: float, mat: String, heat: float, bolts: Array, bolt_mat := "bronze") -> void:
	var d := way.normalized()
	var u := (side - d * side.dot(d)).normalized()
	var v := d.cross(u)
	var c := Color(heat, 1.0, 0.0, number(mat) / 255.0)
	var ring := PackedVector2Array()
	var n := 24
	for i in n:                             # rectangle arrondi
		var a := TAU * i / n
		var q := Vector2(cos(a), sin(a))
		var k := pow(pow(absf(q.x), 5.0) + pow(absf(q.y), 5.0), -0.2)
		ring.append(q * k * half)
	for face: float in [0.0, 1.0]:
		var first := pos.size()
		var out := d if face > 0.5 else -d
		pos.append(at + d * thick * face)
		nor.append(out)
		col.append(c)
		uvs.append(Vector2.ZERO)
		for q in ring:
			pos.append(at + u * q.x + v * q.y + d * thick * face)
			nor.append(out)
			col.append(c)
			uvs.append(Vector2.ZERO)
		for i in n:
			var a := first + 1 + i
			var b := first + 1 + (i + 1) % n
			tri.append_array([first, b, a] if face > 0.5 else [first, a, b])
	var base := pos.size()
	for i in n + 1:
		var q := ring[i % n]
		var out := (u * q.x / (half.x * half.x) + v * q.y / (half.y * half.y)).normalized()
		for face: float in [0.0, 1.0]:
			pos.append(at + u * q.x + v * q.y + d * thick * face)
			nor.append(out)
			col.append(c)
			uvs.append(Vector2.ZERO)
	for i in n:
		var a := base + i * 2
		tri.append_array([a, a + 1, a + 2, a + 2, a + 1, a + 3])
	if hole > 0.0:
		turned(at + d * thick, d, [[hole, 0.0002], [0.0, 0.0003]], "ombre", 20)
	for q: Vector2 in bolts:
		bolt(at + u * q.x + v * q.y + d * thick, d, 0.0062, bolt_mat)


## Ruban plat (courroie) le long d'une ligne du plan xy, large selon z.
func ribbon(line: PackedVector3Array, wide: float, thick: float, mat: String) -> void:
	var c := Color(0.0, 1.0, 0.0, number(mat) / 255.0)
	var n := line.size()
	var l := 0.0
	var first := pos.size()
	for i in n:
		var d := (line[mini(i + 1, n - 1)] - line[maxi(i - 1, 0)]).normalized()
		var out := Vector3(d.y, -d.x, 0)
		l += line[i].distance_to(line[i - 1]) if i > 0 else 0.0
		for q: Array in [[thick, -0.5, out], [thick, 0.5, out], [0.0, 0.5, -out], [0.0, -0.5, -out]]:
			pos.append(line[i] + out * float(q[0]) + Vector3(0, 0, wide * float(q[1])))
			nor.append(q[2])
			col.append(c)
			uvs.append(Vector2(l, float(q[1]) + 0.5))
	for i in n - 1:
		var a := first + i * 4
		for q: Array in [[0, 1], [1, 2], [2, 3], [3, 0]]:
			var u := a + int(q[0])
			var v := a + int(q[1])
			tri.append_array([u, v, u + 4, u + 4, v, v + 4])


# --- ensembles ---------------------------------------------------------------------------------------------------------------------

## Durite : gonflée aux bouts, serrée par des colliers.
func hose(line: PackedVector3Array, r: float, mat := "durite", clamps := true, sides := 16) -> void:
	tube(line, [r * 1.08, r * 1.08, r, r, r, r, r, r, r, r * 1.08, r * 1.08], mat, sides)
	if clamps:
		var l := length(line)
		for far: float in [0.013, l - 0.013]:
			var q := along(line, far)
			clamp_(q[0], q[1], r * 1.08)


## Tuyau rigide raccordé aux deux bouts par un manchon souple et ses colliers.
func duct(line: PackedVector3Array, r: float, mat: String, sleeve: String, sides := 20, ends := [true, true]) -> void:
	var l := length(line)
	var s := clampf(l * 0.16, 0.030, 0.060)
	tube(cut(line, s * 0.35 if ends[0] else 0.0, l - (s * 0.35 if ends[1] else 0.0)), r, mat, sides)
	for i in 2:
		if ends[i]:
			var from := 0.0 if i == 0 else l - s
			var piece := cut(line, from, from + s)
			tube(piece, r * 1.10, sleeve, sides)
			for far: float in [0.010, s - 0.010]:
				var q := along(piece, far)
				clamp_(q[0], q[1], r * 1.10)


## Faisceau de fils dans sa gaine annelée.
func loom(line: PackedVector3Array, r := 0.0055) -> void:
	tube(line, r, "gaine", 8)
