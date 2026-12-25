class_name Shell
extends RefCounted
## Assemble la géométrie d'une maison en un seul maillage. Chaque sommet dit quelle matière lire dans la planche
## assets/facades (voir outils/facades.py), sa teinte, son ombre propre et ce que le temps lui a fait.

enum { SMOOTH, ROUGH, FLAKING, RUBBLE, POINTED, GREY_STONE, ASHLAR, BRICK, CANAL, INTERLOCK, MOSSY, FLAT_TILE, SLATE, JOINERY, PAINT, OLD_STONE,
	ASPHALT, SETTS, CONCRETE, FAN }
## Nature : lisse (rien), mur (coulures, humidité), toit, pierre d'encadrement, métal, sol (taches, flaques).
enum { PLAIN, WALL, ROOF, TRIM, METAL, GROUND }
## Taille réelle d'une couche, en mètres.
const SPAN := [4.0, 3.0, 3.0, 2.2, 2.2, 2.6, 1.6, 2.0, 2.4, 2.8, 3.3, 2.6, 2.6, 1.0, 1.2, 2.2, 4.0, 2.0, 2.0, 2.5]

var layer := SMOOTH
var tint := Color.WHITE
var kind := PLAIN
var age := 0.0
var shift := Vector2.ZERO               # décalage des images, propre à chaque maison

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _c := PackedColorArray()
var _m := PackedByteArray()
var _i := PackedInt32Array()


func use(new_layer: int, new_tint: Color, new_kind := PLAIN, new_age := 0.0) -> Shell:
	layer = new_layer
	tint = new_tint
	kind = new_kind
	age = new_age
	return self


## Parallélogramme : o en bas à gauche vu de face, a vers la droite, b vers le haut. at : position sur la façade (mètres).
## shade : ombre propre des quatre coins (bas gauche, bas droite, haut droite, haut gauche) ; drip : coulures sous le bord haut.
func face(o: Vector3, a: Vector3, b: Vector3, at := Vector2.ZERO, shade := Vector4.ONE, drip := 0.0) -> void:
	var w := a.length()
	var h := b.length()
	var s: float = SPAN[layer]
	var u := (at + shift) / s
	_corners(o, a, b, Rect2(u.x, -u.y - h / s, w / s, h / s), Rect2(at + shift, Vector2(w, h)), shade, drip)


## Même chose avec un rectangle de la planche de menuiseries (en points sur 1024).
func piece(o: Vector3, a: Vector3, b: Vector3, cell: Rect2, shade := Vector4.ONE) -> void:
	_corners(o, a, b, Rect2(cell.position / 1024.0, cell.size / 1024.0), Rect2(shift, Vector2(a.length(), b.length())), shade, 0.0)


func _corners(o: Vector3, a: Vector3, b: Vector3, uv: Rect2, spot: Rect2, shade: Vector4, drip: float) -> void:
	var n := a.cross(b).normalized()
	var k := _v.size()
	_v.append_array(PackedVector3Array([o, o + a, o + a + b, o + b]))
	_n.append_array(PackedVector3Array([n, n, n, n]))
	_uv.append_array(PackedVector2Array([Vector2(uv.position.x, uv.end.y), uv.end, Vector2(uv.end.x, uv.position.y), uv.position]))
	_uv2.append_array(PackedVector2Array([spot.position, Vector2(spot.end.x, spot.position.y), spot.end, Vector2(spot.position.x, spot.end.y)]))
	for q in 4:
		_c.append(Color(tint.r, tint.g, tint.b, shade[q]))
		_m.append_array(PackedByteArray([layer * 8 + 4, int(clampf(drip, 0, 1) * 255.0) if q > 1 else 0, int(clampf(age, 0, 1) * 255.0), kind * 32 + 16]))
	_i.append_array(PackedInt32Array([k, k + 2, k + 1, k, k + 3, k + 2]))


func triangle(p: Vector3, q: Vector3, r: Vector3, up := Vector3.UP, at := Vector2.ZERO, shade := Vector3.ONE) -> void:
	var n := (q - p).cross(r - p).normalized()
	var right := up.cross(n).normalized() if absf(n.dot(up)) < 0.99 else Vector3.RIGHT
	var rise := n.cross(right)
	var k := _v.size()
	var s: float = SPAN[layer]
	var corner := 0
	for c: Vector3 in [p, q, r]:
		var d := Vector2((c - p).dot(right), (c - p).dot(rise)) + at + shift
		_v.append(c)
		_n.append(n)
		_uv.append(Vector2(d.x, -d.y) / s)
		_uv2.append(d)
		_c.append(Color(tint.r, tint.g, tint.b, shade[corner]))
		_m.append_array(PackedByteArray([layer * 8 + 4, 0, int(clampf(age, 0, 1) * 255.0), kind * 32 + 16]))
		corner += 1
	_i.append_array(PackedInt32Array([k, k + 2, k + 1]))


## Boîte dans le repère x (droite), y (haut), z (vers l'avant). skip : faces cachées, parmi « g d b h v r »
## (gauche, droite, bas, haut, avant, arrière).
func block(frame: Basis, center: Vector3, size: Vector3, skip := "r", shade := 1.0) -> void:
	var x := frame.x * size.x
	var y := frame.y * size.y
	var z := frame.z * size.z
	var o := center - x * 0.5 - y * 0.5 - z * 0.5
	var at := Vector2(center.dot(frame.x), center.dot(frame.y)) - Vector2(size.x, size.y) * 0.5
	var all := Vector4.ONE * shade
	if not "v" in skip:
		face(o + z, x, y, at, all)
	if not "r" in skip:
		face(o + x, -x, y, at, all)
	if not "d" in skip:
		face(o + x + z, -z, y, at, all)
	if not "g" in skip:
		face(o, z, y, at, all)
	if not "h" in skip:
		face(o + y + z, x, -z, at, all)
	if not "b" in skip:
		face(o, x, z, at, all * 0.55)


## Tube droit à quelques pans ; from et to dans le repère de la maison.
func tube(from: Vector3, to: Vector3, radius: float, sides := 6, shade := 1.0) -> void:
	var along := to - from
	var r := along.cross(Vector3.UP)
	r = (Vector3.RIGHT if r.length() < 0.001 else r).normalized()
	var u := r.cross(along).normalized()
	for k in sides:
		var a0 := TAU * k / sides
		var a1 := TAU * (k + 1) / sides
		var p := (r * cos(a0) + u * sin(a0)) * radius
		var q := (r * cos(a1) + u * sin(a1)) * radius
		face(from + q, p - q, along, Vector2(a0 * radius, 0), Vector4.ONE * shade)


## Moulure : profil (avancée, hauteur) étiré le long de a, à partir de o ; out pointe vers l'extérieur du mur.
func molding(o: Vector3, a: Vector3, out: Vector3, profile: Array, at := Vector2.ZERO) -> void:
	for k in profile.size() - 1:
		var p: Vector2 = profile[k]
		var q: Vector2 = profile[k + 1]
		var b := out * (q.x - p.x) + Vector3(0, q.y - p.y, 0)
		var dark := 0.62 if q.x > p.x + 0.01 and absf(q.y - p.y) < (q.x - p.x) else 1.0
		face(o + out * p.x + Vector3(0, p.y, 0), a, b, at + Vector2(0, p.y), Vector4.ONE * dark)


## Ajoute la seule forme (sommets et triangles) à une ombre commune.
func join_shape(v: PackedVector3Array, i: PackedInt32Array, place: Transform3D) -> void:
	var k := v.size()
	v.append_array(place * _v)
	for q in _i:
		i.append(q + k)


func mesh() -> ArrayMesh:
	var out := ArrayMesh.new()
	if _v.is_empty():
		return out
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_CUSTOM0] = _m
	arrays[Mesh.ARRAY_INDEX] = _i
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return out
