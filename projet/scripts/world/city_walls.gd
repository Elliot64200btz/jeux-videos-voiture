extends RefCounted
## Les murs de Grandval : de grands panneaux plats que city_facade.gdshader habille de fenêtres. Un seul maillage par îlot.

enum { BLIND, STONE, BRICK, FLATS, GRID, CURTAIN, RIBBON, FINS }

var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _uv := PackedVector2Array()
var _size := PackedVector2Array()
var _c := PackedColorArray()
var _plan := PackedFloat32Array()
var _i := PackedInt32Array()


## Mur vu de face : o en bas à gauche, a vers la droite, haut de tall mètres. look : {style, bay, floor, base, tint, id}.
func wall(o: Vector3, a: Vector3, tall: float, look: Dictionary) -> void:
	var up := Vector3(0, tall, 0)
	var n := a.cross(up).normalized()
	var w := a.length()
	var k := _v.size()
	var tint: Color = look["tint"]
	_v.append_array(PackedVector3Array([o, o + a, o + a + up, o + up]))
	_uv.append_array(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, tall), Vector2(0, tall)]))
	for q in 4:
		_n.append(n)
		_size.append(Vector2(w, tall))
		_c.append(Color(tint.r, tint.g, tint.b, float(int(look["id"]) % 256) / 255.0))
		_plan.append_array(PackedFloat32Array([look["style"], look["bay"], look["floor"], look["base"]]))
	_i.append_array(PackedInt32Array([k, k + 2, k + 1, k, k + 3, k + 2]))


## Tous les murs d'un volume droit. points : le tour vu du ciel, du sud-ouest vers le sud-est, puis le nord.
func prism(points: PackedVector2Array, low: float, high: float, look: Dictionary) -> void:
	for k in points.size():
		var p := points[k]
		var q := points[(k + 1) % points.size()]
		wall(Vector3(p.x, low, p.y), Vector3(q.x - p.x, 0, q.y - p.y), high - low, look)


static func rect(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([Vector2(r.position.x, r.end.y), r.end, Vector2(r.end.x, r.position.y), r.position])


func mesh() -> ArrayMesh:
	var out := ArrayMesh.new()
	if _v.is_empty():
		return out
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_NORMAL] = _n
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _size
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_CUSTOM0] = _plan
	arrays[Mesh.ARRAY_INDEX] = _i
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return out
