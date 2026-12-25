class_name Streets
extends Node3D
## Trottoirs du village : enrobé rapiécé, bordures de granit, caniveau pavé, avaloirs, plaques d'égout, et les sols
## pavés devant les maisons. Tout tient en un seul maillage, avec le matériau des maisons (house.gdshader).

const TOP := 0.08                       # hauteur du trottoir
const CURB := 0.17

var _s := Shell.new()
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.seed = 404


## Dalle vue de dessus ; age : usure et taches.
func ground(layer: int, x0: float, x1: float, z0: float, z1: float, y: float, tint := Color.WHITE, age := 0.6) -> void:
	_s.use(layer, tint, Shell.GROUND, age)
	_s.face(Vector3(x0, y, z1), Vector3(x1 - x0, 0, 0), Vector3(0, 0, z0 - z1), Vector2(x0, -z1))


## Trottoir ; curb : côté de la bordure, « n », « s », « e » ou « o » ; road : hauteur de la chaussée.
func sidewalk(x0: float, x1: float, z0: float, z1: float, curb: String, road: float) -> void:
	var long_x := curb in ["n", "s"]
	var flat := Rect2(x0, z0, x1 - x0, z1 - z0)
	match curb:
		"n":
			flat = Rect2(x0, z0 + CURB, x1 - x0, z1 - z0 - CURB)
		"s":
			flat.size.y -= CURB
		"o":
			flat = Rect2(x0 + CURB, z0, x1 - x0 - CURB, z1 - z0)
		"e":
			flat.size.x -= CURB
	ground(Shell.ASPHALT, flat.position.x, flat.end.x, flat.position.y, flat.end.y, TOP, Color(0.98, 0.95, 0.93), 0.8)
	# petits côtés et dos du trottoir
	_s.use(Shell.CONCRETE, Color(0.55, 0.54, 0.52), Shell.PLAIN)
	_s.face(Vector3(x0, 0, z0), Vector3(0, 0, z1 - z0), Vector3(0, TOP, 0))
	_s.face(Vector3(x1, 0, z1), Vector3(0, 0, z0 - z1), Vector3(0, TOP, 0))
	_s.face(Vector3(x1, 0, z0), Vector3(x0 - x1, 0, 0), Vector3(0, TOP, 0))
	_s.face(Vector3(x0, 0, z1), Vector3(x1 - x0, 0, 0), Vector3(0, TOP, 0))
	var a: Vector3                          # début de la bordure, puis sens de marche et direction de la chaussée
	var along: Vector3
	var out: Vector3
	match curb:
		"n":
			a = Vector3(x1, 0, z0)
			along = Vector3.LEFT
			out = Vector3.FORWARD
		"s":
			a = Vector3(x0, 0, z1)
			along = Vector3.RIGHT
			out = Vector3.BACK
		"o":
			a = Vector3(x0, 0, z0)
			along = Vector3.BACK
			out = Vector3.LEFT
		_:
			a = Vector3(x1, 0, z1)
			along = Vector3.FORWARD
			out = Vector3.RIGHT
	var length := x1 - x0 if long_x else z1 - z0
	_curb(a, along, out, length, road)
	_patches(flat, long_x)


## Pierres de bordure une à une, caniveau de deux rangs de pavés, avaloirs.
func _curb(a: Vector3, along: Vector3, out: Vector3, length: float, road: float) -> void:
	var at := 0.0
	while at < length - 0.05:
		var stone := minf(_rng.randf_range(0.85, 1.15), length - at)
		var tone := _rng.randf_range(0.78, 1.08)
		_s.use(Shell.CONCRETE, Color(0.93, 0.93, 0.95) * tone, Shell.GROUND, 0.7)
		var o := a + along * (at + 0.004) + Vector3(0, _rng.randf_range(-0.004, 0.004), 0)
		var run := along * (stone - 0.010)
		var up := Vector3(0, TOP, 0)
		_s.face(o + out * -0.018 + up, run, -out * (CURB - 0.018), Vector2(at * 1.7, 0))
		_s.face(o + up + Vector3(0, -0.018, 0), run, -out * 0.018 + Vector3(0, 0.018, 0), Vector2(at * 1.7, 0.3))
		_s.face(o, run, Vector3(0, TOP - 0.018, 0), Vector2(at * 1.7, 0.6), Vector4(0.45, 0.45, 0.95, 0.95))
		at += stone
	_s.use(Shell.SETTS, Color(0.86, 0.86, 0.88), Shell.GROUND, 1.0)
	_s.face(a + out * 0.30 + Vector3(0, road + 0.004, 0), along * length, -out * 0.30, Vector2(a.x + a.z, 0.13), Vector4(1, 1, 0.55, 0.55))
	var drain := 9.0
	while drain < length - 4.0:
		var c := a + along * drain + out * 0.155 + Vector3(0, road + 0.008, 0)
		_s.use(Shell.PAINT, Color(0.055, 0.052, 0.050), Shell.METAL, 1.0)
		_s.face(c - along * 0.26 + out * 0.14, along * 0.52, -out * 0.28)
		_s.use(Shell.PAINT, Color(0.004, 0.004, 0.004), Shell.PLAIN)
		for k in 7:
			_s.face(c + along * (-0.215 + k * 0.066) + out * 0.10 + Vector3(0, 0.002, 0), along * 0.030, -out * 0.20)
		drain += 27.0


## Saignées rebouchées, regards et chambres du téléphone.
func _patches(flat: Rect2, long_x: bool) -> void:
	var length := flat.size.x if long_x else flat.size.y
	var wide := flat.size.y if long_x else flat.size.x
	var at := _rng.randf_range(1.0, 7.0)
	while at < length - 2.0:
		var run := minf(_rng.randf_range(0.5, 3.4), length - at - 0.5)
		var pick := _rng.randf()
		var box := Rect2(at, _rng.randf_range(0.0, wide * 0.3), run, wide * _rng.randf_range(0.35, 0.7))
		if pick > 0.55:
			box = Rect2(at, wide * 0.25, 0.62, 0.62)
		var x := flat.position.x + (box.position.x if long_x else box.position.y)
		var z := flat.position.y + (box.position.y if long_x else box.position.x)
		var size := box.size if long_x else Vector2(box.size.y, box.size.x)
		if pick > 0.55:
			ground(Shell.CONCRETE, x, x + size.x, z, z + size.y, TOP + 0.002, Color(0.62, 0.61, 0.60), 0.5)
			_s.use(Shell.PAINT, Color(0.075, 0.070, 0.066), Shell.METAL, 1.0)
			_s.face(Vector3(x + 0.05, TOP + 0.004, z + size.y - 0.05), Vector3(size.x - 0.10, 0, 0), Vector3(0, 0, 0.10 - size.y))
		else:
			ground(Shell.ASPHALT, x, x + size.x, z, z + size.y, TOP + 0.002, Color(1, 1, 1) * _rng.randf_range(0.42, 0.70), 0.3)
		at += run + _rng.randf_range(2.0, 11.0)


## Muret de pierre et sa tablette (sans collision : le village s'en charge).
func low_wall(center: Vector3, size: Vector3, tint: Color) -> void:
	_s.use(Shell.POINTED, tint, Shell.WALL, 0.7)
	_s.block(Basis.IDENTITY, center, size, "bh")
	_s.use(Shell.CONCRETE, Color(0.90, 0.86, 0.78), Shell.TRIM, 0.8)
	_s.block(Basis.IDENTITY, center + Vector3(0, size.y * 0.5 + 0.035, 0), Vector3(size.x + 0.08, 0.07, size.z + 0.08), "")


func finish(mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _s.mesh()
	mi.material_override = mat
	add_child(mi)
	_s = null
