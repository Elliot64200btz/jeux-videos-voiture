extends MeshInstance3D
## Le bazar du garage de Marcel : étagères, pneus, fûts, compresseur, affiches, sol taché. Un seul maillage, une seule matière.
## L'image vient de outils/garage_murs.py, qui peint aussi l'ombre au pied de chaque objet : déplacer un objet, c'est la refaire.

const SHEET := 2048.0
const RECTS := {
	"oil": Rect2(0, 0, 224, 312), "tyre_ad": Rect2(224, 0, 224, 312), "battery_ad": Rect2(448, 0, 224, 312), "rally": Rect2(672, 0, 224, 312),
	"calendar": Rect2(896, 0, 176, 312), "chart": Rect2(1072, 0, 240, 312), "pegboard": Rect2(1312, 0, 736, 312),
	"enamel_oil": Rect2(0, 316, 288, 192), "enamel_plug": Rect2(288, 316, 288, 192), "enamel_brake": Rect2(576, 316, 192, 192),
	"cabin": Rect2(768, 316, 448, 112), "drum": Rect2(1216, 316, 320, 192), "drawers": Rect2(1536, 316, 256, 192), "clock": Rect2(1792, 316, 160, 160),
	"tyre": Rect2(0, 512, 256, 224), "carton_a": Rect2(256, 512, 160, 112), "carton_b": Rect2(416, 512, 160, 112), "carton_c": Rect2(576, 512, 160, 112),
	"carton_d": Rect2(256, 624, 160, 112), "box_a": Rect2(416, 624, 96, 96), "box_b": Rect2(512, 624, 96, 96), "can_a": Rect2(736, 512, 96, 128),
	"can_b": Rect2(832, 512, 96, 128), "can_c": Rect2(928, 512, 96, 128), "battery": Rect2(1024, 512, 128, 96), "notice": Rect2(1152, 512, 144, 192),
	"extinguisher": Rect2(1296, 512, 96, 160), "plain": Rect2(1392, 512, 128, 128), "floor": Rect2(0, 768, 2048, 1280)}
## Gros objets posés au sol : centre, taille.
const SOLIDS := [[Vector3(-79.8, 1.1, 26.35), Vector3(5.7, 2.2, 0.6)], [Vector3(-87.0, 1.0, 26.45), Vector3(5.2, 2.0, 0.8)],
	[Vector3(-94.9, 0.5, 27.2), Vector3(0.62, 0.95, 0.62)], [Vector3(-93.6, 0.5, 43.6), Vector3(0.7, 1.0, 0.7)],
	[Vector3(-64.82, 0.6, 36.6), Vector3(0.7, 1.2, 1.4)], [Vector3(-64.75, 0.5, 40.57), Vector3(0.62, 0.95, 1.4)],
	[Vector3(-64.72, 0.45, 42.7), Vector3(0.7, 0.9, 0.7)]]
const FINE := 0.02                         # la version de la rue prend le relais quand 2 cm font moins d'un point à l'écran
const REACH := 56.0                        # au-delà, on ne distingue plus rien dans l'ombre de l'atelier

const NORTH := 0.0                         # murs : l'angle vers lequel regarde ce qui y est accroché
const WEST := PI / 2
const EAST := -PI / 2
const CARD := Color(0.62, 0.45, 0.28)
const STEEL := Color(0.52, 0.54, 0.57)
const DARK := Color(0.10, 0.10, 0.11)

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _tints := PackedColorArray()
var _uvs := PackedVector2Array()
var _kinds := PackedVector2Array()
var _order := PackedInt32Array()
var _far := PackedInt32Array()            # la même chose vue de la rue : rondeurs deux fois moins fines, sans les bricoles
var _small := false                       # ce qu'on pose est une bricole
var _dice := RandomNumberGenerator.new()


func _init() -> void:
	name = "GarageDecor"
	_dice.seed = 1994
	_floor()
	_shelves()
	_tyres()
	_small = true
	_bench()
	_small = false
	_east_side()
	_hung()
	_cabin()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _tints
	arrays[Mesh.ARRAY_TEX_UV] = _uvs
	arrays[Mesh.ARRAY_TEX_UV2] = _kinds
	arrays[Mesh.ARRAY_INDEX] = _order
	var shape := ArrayMesh.new()
	shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {FINE: _far})
	mesh = shape
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/world/garage_decor.gdshader")
	mat.set_shader_parameter("sheet", load("res://assets/world/garage_murs.jpg"))
	mat.set_shader_parameter("concrete", load("res://assets/textures/gravel_diff.jpg"))
	material_override = mat
	visibility_range_end = REACH
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # les ombres au sol sont peintes


## Une voiture posée ici serait-elle dans un des gros objets ? Une partie enregistrée avant eux peut l'y avoir laissée.
static func blocks(where: Transform3D) -> bool:
	var shape := PackedVector2Array()
	for corner: Vector2 in [Vector2(-0.8, -2.0), Vector2(0.8, -2.0), Vector2(0.8, 2.0), Vector2(-0.8, 2.0)]:
		var p := where * Vector3(corner.x, 0, corner.y)
		shape.append(Vector2(p.x, p.z))
	for solid: Array in SOLIDS:
		var at := Vector2(solid[0].x, solid[0].z)
		var half := Vector2(solid[1].x, solid[1].z) * 0.5
		var foot := PackedVector2Array([at - half, at + Vector2(half.x, -half.y), at + half, at + Vector2(-half.x, half.y)])
		if not Geometry2D.intersect_polygons(shape, foot).is_empty():
			return true
	return false


# --- Formes ---------------------------------------------------------------------------

func _add(corners: Array, far: bool) -> void:
	_order.append_array(corners)
	if far:
		_far.append_array(corners)


func _vertex(p: Vector3, n: Vector3, uv: Vector2, tint: Color, metal: float, ground := 0.0) -> void:
	_points.append(p)
	_normals.append(n)
	_uvs.append(uv / SHEET)
	_tints.append(tint)
	_kinds.append(Vector2(ground, metal))


## Teinte telle qu'on la voit, avec la rugosité rangée dans l'alpha.
func _ink(c: Color, rough: float) -> Color:
	var out := c.srgb_to_linear()
	out.a = rough
	return out


## Quatre coins dans le sens inverse des aiguilles d'une montre, en partant du bas à gauche.
func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, id := "plain", tint := Color.WHITE, rough := 0.75, metal := 0.0) -> void:
	var r: Rect2 = (RECTS[id] as Rect2).grow(-1.0)
	var n := (b - a).cross(c - a).normalized()
	var k := _points.size()
	var ink := _ink(tint, rough)
	_vertex(a, n, Vector2(r.position.x, r.end.y), ink, metal)
	_vertex(b, n, r.end, ink, metal)
	_vertex(c, n, Vector2(r.end.x, r.position.y), ink, metal)
	_vertex(d, n, r.position, ink, metal)
	_add([k, k + 2, k + 1, k, k + 3, k + 2], not _small)


## Boîte posée sur "foot" : l'image devant (vers "yaw"), la teinte ailleurs. Le dessous et le dos ne se voient jamais.
func _box(foot: Vector3, size: Vector3, yaw: float, tint: Color, id := "plain", rough := 0.75, metal := 0.0, back := false) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var x := turn.x * size.x * 0.5
	var y := Vector3(0, size.y, 0)
	var z := turn.z * size.z * 0.5
	_quad(foot - x + z, foot + x + z, foot + x + z + y, foot - x + z + y, id, tint if id == "plain" else Color.WHITE, rough, metal)
	_quad(foot + x + z, foot + x - z, foot + x - z + y, foot + x + z + y, "plain", tint, rough, metal)
	_quad(foot - x - z, foot - x + z, foot - x + z + y, foot - x - z + y, "plain", tint, rough, metal)
	_quad(foot - x + z + y, foot + x + z + y, foot + x - z + y, foot - x - z + y, "plain", tint, rough, metal)
	if back:
		_quad(foot + x - z, foot - x - z, foot - x - z + y, foot + x - z + y, "plain", tint, rough, metal)


## Panneau accroché au mur, à "lean" radians de l'horizontale.
func _panel(at: Vector3, size: Vector2, yaw: float, id: String, lean := 0.0, rough := 0.8) -> void:
	var turn := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, lean)
	var x := turn.x * size.x * 0.5
	var y := turn.y * size.y * 0.5
	_quad(at - x - y, at + x - y, at + x + y, at - x + y, id, Color.WHITE, rough)


## Forme tournée autour de "axis" : profil en (rayon, hauteur), image enroulée "turns" fois.
func _lathe(foot: Vector3, axis: Vector3, profile: Array, sides: int, id: String, tint: Color, rough := 0.7, metal := 0.0, turns := 1, spin := 0.0) -> void:
	var r: Rect2 = (RECTS[id] as Rect2).grow(-1.0)
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u)
	var ink := _ink(tint, rough)
	var total := 0.0
	for j in range(1, profile.size()):
		total += (profile[j] as Vector2).distance_to(profile[j - 1])
	var first := _points.size()
	for i in sides + 1:
		var a := TAU * i / sides
		var out := u * cos(a + spin) + v * sin(a + spin)
		var across := absf(fposmod(float(i) / sides * turns * 2.0, 2.0) - 1.0) if turns > 1 else float(i) / sides
		var along := 0.0
		for j in profile.size():
			var p: Vector2 = profile[j]
			var before: Vector2 = profile[maxi(j - 1, 0)]
			var after: Vector2 = profile[mini(j + 1, profile.size() - 1)]
			along += p.distance_to(before)
			var slope := (after - before).normalized()
			_vertex(foot + out * p.x + axis * p.y, (out * slope.y - axis * slope.x).normalized(),
				Vector2(r.position.x + r.size.x * across, r.end.y - r.size.y * along / total), ink, metal)
	var n := profile.size()
	for i in sides:
		for j in n - 1:
			var k := first + i * n + j
			_add([k, k + n + 1, k + n, k, k + 1, k + n + 1], false)
			if not _small and i % 2 == 0:
				_far.append_array([k, k + n * 2 + 1, k + n * 2, k, k + 1, k + n * 2 + 1])


func _disc(at: Vector3, axis: Vector3, radius: float, sides: int, tint: Color, rough := 0.7, metal := 0.0) -> void:
	_lathe(at, axis, [Vector2(radius, 0), Vector2(0.001, 0.001)], sides, "plain", tint, rough, metal)


func _tube(path: Array, radius: float, tint: Color, rough := 0.6, metal := 0.0, sides := 5) -> void:
	var ink := _ink(tint, rough)
	var uv := (RECTS["plain"] as Rect2).get_center()
	var first := _points.size()
	var u := Vector3.ZERO
	for i in path.size():
		var along: Vector3 = ((path[mini(i + 1, path.size() - 1)] as Vector3) - path[maxi(i - 1, 0)]).normalized()
		# le repère suit le tuyau : sans ça, il se vrille dans les coudes
		u = (u - along * u.dot(along)).normalized() if i > 0 else along.cross(Vector3.UP if absf(along.y) < 0.95 else Vector3.RIGHT).normalized()
		var v := along.cross(u)
		for k in sides:
			var out := u * cos(TAU * k / sides) + v * sin(TAU * k / sides)
			_vertex((path[i] as Vector3) + out * radius, out, uv, ink, metal)
	for i in path.size() - 1:
		for k in sides:
			var a := first + i * sides + k
			var b := first + i * sides + (k + 1) % sides
			_add([a, b + sides, b, a, a + sides, b + sides], false)


# --- Ce qu'on y trouve ------------------------------------------------------------------

func _floor() -> void:
	var r: Rect2 = RECTS["floor"]
	var ink := _ink(Color(0.92, 0.92, 0.90), 0.6)
	# juste au-dessus de la dalle de world.gd (0,045), sous celle de la cabine (0,052)
	for p: Vector2 in [Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)]:
		_vertex(Vector3(-96.0 + 32.0 * p.x, 0.049, 26.0 + 20.0 * p.y), Vector3.UP, r.position + r.size * p, ink, 0.0, 1.0)
	_add([0, 2, 1, 0, 3, 2], true)


## Trois travées de tôle grise contre le mur du fond, chargées de cartons, d'huile et de batteries.
func _shelves() -> void:
	const X0 := -82.6
	const BAY := 1.86
	const TOP := [0.12, 0.72, 1.30, 1.88]
	for k in 4:
		for z: float in [26.11, 26.57]:
			_box(Vector3(X0 + 0.02 + k * BAY, 0.045, z), Vector3(0.045, 2.2, 0.045), NORTH, STEEL * 0.8, "plain", 0.5, 0.3)
	for k in 3:
		for h: float in TOP:
			_box(Vector3(X0 + 0.02 + (k + 0.5) * BAY, h - 0.03, 26.34), Vector3(BAY - 0.05, 0.03, 0.5), NORTH, STEEL * 0.8, "plain", 0.5, 0.3)
	# le dessus des tablettes hautes passe au-dessus des yeux : on n'y met que des cartons
	for k in 3:
		for row in TOP.size():
			var x := X0 + 0.10 + k * BAY
			var stop := X0 + (k + 1) * BAY - 0.06
			var what := (k * 2 + row * 3) % 5
			while x < stop - 0.12:
				x += _goods(what if row < 3 else 0, Vector3(x, TOP[row], 26.36), stop - x) + _dice.randf_range(0.01, 0.05)


## Pose un article contre "at" (son bord gauche) et rend la place qu'il a prise.
func _goods(what: int, at: Vector3, room: float) -> float:
	var skew := _dice.randf_range(-0.10, 0.10)
	match what:
		0, 1:
			var w := _dice.randf_range(0.34, 0.46)
			var h := w * 0.7
			if room < w:
				return room
			var id: String = ["carton_a", "carton_b", "carton_c", "carton_d"][_dice.randi() % 4]
			_box(at + Vector3(w * 0.5, 0, 0), Vector3(w - 0.03, h, 0.36), skew * 0.5, CARD, id, 0.9)
			return w
		2:
			_can(at + Vector3(0.09, 0, 0.08), skew, ["can_a", "can_a", "can_b", "can_c"][_dice.randi() % 4])
			return 0.18
		3:
			_box(at + Vector3(0.13, 0, 0.06), Vector3(0.24, 0.18, 0.17), skew * 0.5, DARK, "battery", 0.5)
			return 0.26
	var id: String = ["box_a", "box_b"][_dice.randi() % 2]
	for k in _dice.randi_range(1, 3):
		_box(at + Vector3(0.08, k * 0.142, 0.10), Vector3(0.14, 0.14, 0.14), skew, CARD, id, 0.9)
	return 0.16


func _can(foot: Vector3, yaw: float, id: String) -> void:
	var tint: Color = {"can_a": Color(0.19, 0.20, 0.21), "can_b": Color(0.70, 0.53, 0.12), "can_c": Color(0.75, 0.76, 0.75)}[id]
	_box(foot, Vector3(0.17, 0.23, 0.11), yaw, tint, id, 0.45)
	var before := _small
	_small = true
	_box(foot + Basis(Vector3.UP, yaw) * Vector3(0.05, 0.23, 0), Vector3(0.045, 0.035, 0.045), yaw, Color(0.6, 0.1, 0.08), "plain", 0.5)
	_small = before


## Un pneu ; "open" : celui du dessus, dont on voit l'intérieur et les flancs bombés.
func _tyre(foot: Vector3, axis: Vector3, spin: float, open := false, sides := 12) -> void:
	var profile := [Vector2(0.19, 0.012), Vector2(0.298, 0.022), Vector2(0.298, 0.148), Vector2(0.19, 0.158)]
	if open:
		profile = [Vector2(0.268, 0.0), Vector2(0.303, 0.035), Vector2(0.303, 0.135), Vector2(0.268, 0.17), Vector2(0.185, 0.158), Vector2(0.20, 0.02)]
	_lathe(foot, axis, profile, sides, "tyre", Color(1.5, 1.5, 1.5), 0.85, 0.0, 4, spin)


func _tyres() -> void:
	for k in 5:
		var off := Vector3(_dice.randf_range(-0.025, 0.025), 0.05 + k * 0.172, _dice.randf_range(-0.025, 0.025))
		_tyre(Vector3(-93.6, 0, 43.6) + off, Vector3.UP, _dice.randf() * TAU, k == 4, 14)
	for k in 4:
		var off := Vector3(_dice.randf_range(-0.02, 0.02), 0.05 + k * 0.172, _dice.randf_range(-0.02, 0.02))
		_tyre(Vector3(-64.72, 0, 42.7) + off, Vector3.UP, _dice.randf() * TAU, k == 3, 14)
	# râtelier derrière la cabine : deux barres par étage, les pneus debout
	const X0 := -89.6
	for k in 3:
		for z: float in [26.14, 26.78]:
			_box(Vector3(X0 + k * 2.6, 0.045, z), Vector3(0.05, 1.95, 0.05), NORTH, Color(0.12, 0.25, 0.48), "plain", 0.5)
	for h: float in [0.38, 1.28]:
		for z: float in [26.27, 26.65]:
			_box(Vector3(X0 + 2.6, h, z), Vector3(5.2, 0.045, 0.045), NORTH, Color(0.12, 0.25, 0.48), "plain", 0.5)
		var x := X0 + 0.12
		while x < X0 + 4.95:
			if _dice.randf() < 0.8 and absf(x + 0.085 - X0 - 2.6) > 0.12:
				_tyre(Vector3(x, h + 0.275, 26.46), Vector3.RIGHT, _dice.randf() * TAU)
			x += _dice.randf_range(0.20, 0.27)


## Sur l'établi et dessous. Le coffre à outils et l'étau sont posés par world.gd.
func _bench() -> void:
	const TOP := 0.965
	_can(Vector3(-70.55, TOP, 27.12), 0.15, "can_a")
	_can(Vector3(-70.34, TOP, 27.05), -0.2, "can_b")
	_box(Vector3(-69.85, TOP, 27.0), Vector3(0.40, 0.27, 0.32), 0.08, CARD, "carton_c", 0.9)
	_box(Vector3(-69.42, TOP, 27.05), Vector3(0.24, 0.18, 0.17), -0.25, DARK, "battery", 0.5)
	# la fameuse cafetière en panne
	var cup := Vector3(-67.0, TOP, 27.05)
	_box(cup, Vector3(0.20, 0.03, 0.26), 0.2, DARK, "plain", 0.35)
	_box(cup + Basis(Vector3.UP, 0.2) * Vector3(0, 0.03, -0.08), Vector3(0.20, 0.30, 0.10), 0.2, DARK, "plain", 0.35)
	_box(cup + Basis(Vector3.UP, 0.2) * Vector3(0, 0.25, 0.04), Vector3(0.20, 0.09, 0.16), 0.2, DARK, "plain", 0.35)
	_lathe(cup + Basis(Vector3.UP, 0.2) * Vector3(0, 0.032, 0.05), Vector3.UP, [Vector2(0.055, 0), Vector2(0.068, 0.06), Vector2(0.045, 0.13), Vector2(0.001, 0.13)], 10,
		"plain", Color(0.20, 0.12, 0.08), 0.08)
	# le poste de radio
	var radio := Vector3(-73.0, TOP, 27.05)
	_box(radio, Vector3(0.46, 0.22, 0.12), 0.25, Color(0.30, 0.31, 0.33), "plain", 0.4)
	var turn := Basis(Vector3.UP, 0.25)
	for side: float in [-0.14, 0.14]:
		_disc(radio + turn * Vector3(side, 0.10, 0.061), turn.z, 0.075, 12, DARK, 0.9)
	_box(radio + turn * Vector3(0, 0.05, 0.061), Vector3(0.10, 0.07, 0.006), 0.25, Color(0.62, 0.63, 0.62), "plain", 0.3)
	_tube([radio + turn * Vector3(0.2, 0.22, -0.03), radio + turn * Vector3(0.42, 0.62, -0.05)], 0.004, STEEL, 0.3, 0.6, 3)
	_rag(Vector3(-69.0, TOP + 0.002, 27.42), 0.5, Color(0.42, 0.13, 0.10))
	_rag(Vector3(-72.35, TOP + 0.002, 27.5), -0.3, Color(0.42, 0.44, 0.48))
	# sous l'établi
	_box(Vector3(-72.4, 0.05, 27.25), Vector3(0.52, 0.36, 0.42), 0.06, CARD, "carton_d", 0.9)
	_box(Vector3(-71.75, 0.05, 27.2), Vector3(0.48, 0.34, 0.42), -0.1, CARD, "carton_b", 0.9)
	_box(Vector3(-71.8, 0.39, 27.2), Vector3(0.40, 0.28, 0.36), 0.12, CARD, "carton_a", 0.9)
	_box(Vector3(-69.2, 0.05, 27.3), Vector3(0.24, 0.18, 0.17), 0.3, DARK, "battery", 0.5)
	_box(Vector3(-68.85, 0.05, 27.25), Vector3(0.24, 0.18, 0.17), -0.1, DARK, "battery", 0.5)
	for k in 3:
		_can(Vector3(-68.2 + k * 0.24, 0.05, 27.4), _dice.randf_range(-0.3, 0.3), ["can_a", "can_c", "can_a"][k])


## Un chiffon jeté : neuf points froissés.
func _rag(at: Vector3, yaw: float, tint: Color) -> void:
	var turn := Basis(Vector3.UP, yaw)
	var p := []
	for i in 3:
		for j in 3:
			p.append(at + turn * Vector3((i - 1) * 0.17 + _dice.randf_range(-0.04, 0.04), _dice.randf_range(0.004, 0.05), (j - 1) * 0.13 + _dice.randf_range(-0.03, 0.03)))
	for i in 2:
		for j in 2:
			var k := i * 3 + j
			_quad(p[k + 1], p[k + 4], p[k + 3], p[k], "plain", tint, 1.0)


func _drum(foot: Vector3, tint: Color, spin: float) -> void:
	_lathe(foot, Vector3.UP, [Vector2(0.29, 0), Vector2(0.29, 0.88)], 16, "drum", tint, 0.5, 0.15, 1, spin)
	_disc(foot + Vector3(0, 0.865, 0), Vector3.UP, 0.29, 16, tint * 0.8, 0.5, 0.15)
	_box(foot + Vector3(0.16, 0.865, 0.05), Vector3(0.06, 0.02, 0.06), 0.4, STEEL, "plain", 0.4, 0.5)


func _east_side() -> void:
	const WALL := -64.24
	# façade de l'armoire rouge, puis ce qui traîne dessus
	_quad(Vector3(-65.455, 0.05, 29.92), Vector3(-65.455, 0.05, 32.08), Vector3(-65.455, 1.5, 32.08), Vector3(-65.455, 1.5, 29.92), "drawers", Color.WHITE, 0.4)
	_box(Vector3(-64.95, 1.5, 30.4), Vector3(0.46, 0.32, 0.36), EAST + 0.1, CARD, "carton_b", 0.9)
	_box(Vector3(-64.95, 1.5, 31.0), Vector3(0.42, 0.30, 0.36), EAST - 0.12, CARD, "carton_a", 0.9)
	_can(Vector3(-65.1, 1.5, 31.5), EAST + 0.2, "can_a")
	_can(Vector3(-65.05, 1.5, 31.75), EAST - 0.1, "can_a")
	# compresseur : cuve couchée, moteur, carter de courroie
	var tank := Vector3(-64.82, 0.45, 36.0)
	var blue := Color(0.10, 0.27, 0.52)
	_lathe(tank, Vector3.BACK, [Vector2(0.001, 0), Vector2(0.17, 0.03), Vector2(0.24, 0.11), Vector2(0.24, 1.09), Vector2(0.17, 1.17), Vector2(0.001, 1.2)], 16, "plain", blue, 0.4)
	for dz: float in [0.2, 1.0]:
		_box(tank + Vector3(0, -0.41, dz), Vector3(0.36, 0.22, 0.05), NORTH, DARK, "plain", 0.7, 0.0, true)
	_box(tank + Vector3(0, 0.22, 0.6), Vector3(0.80, 0.04, 0.30), EAST, blue * 0.8, "plain", 0.5)
	_lathe(tank + Vector3(0.0, 0.38, 0.22), Vector3.BACK, [Vector2(0.001, 0), Vector2(0.11, 0.0), Vector2(0.11, 0.34), Vector2(0.001, 0.34)], 12, "plain", Color(0.42, 0.44, 0.46), 0.5, 0.3)
	_box(tank + Vector3(0, 0.26, 0.83), Vector3(0.22, 0.34, 0.20), EAST, Color(0.30, 0.31, 0.33), "plain", 0.6, 0.3, true)
	_lathe(tank + Vector3(-0.17, 0.42, 0.62), Vector3.LEFT, [Vector2(0.21, 0), Vector2(0.21, 0.06), Vector2(0.001, 0.07)], 16, "plain", Color(0.75, 0.32, 0.06), 0.5)
	_disc(tank + Vector3(-0.245, 0.08, 0.35), Vector3.LEFT, 0.05, 10, Color(0.88, 0.88, 0.84), 0.2)
	# enrouleur d'air et son tuyau, qui retombe et traîne le long du mur
	var reel := Vector3(WALL, 1.75, 38.6)
	_lathe(reel, Vector3.LEFT, [Vector2(0.24, 0.05), Vector2(0.24, 0.09), Vector2(0.17, 0.10), Vector2(0.17, 0.19), Vector2(0.24, 0.20), Vector2(0.24, 0.23), Vector2(0.001, 0.24)], 16,
		"plain", Color(0.72, 0.52, 0.06), 0.5)
	var hose: Array = []
	for k in 13:
		var f := k / 12.0
		hose.append(Vector3(WALL - 0.16 - 0.10 * f, 1.60 - 1.53 * sin(minf(f * 1.9, 1.0) * PI / 2), 38.42 + 1.1 * f * f - 0.05 * sin(f * 9.0)))
	_tube(hose, 0.013, Color(0.62, 0.10, 0.06), 0.5)
	_tube([tank + Vector3(0.2, 0.2, 1.1), Vector3(WALL - 0.03, 1.2, 37.5), Vector3(WALL - 0.03, 1.75, 38.4)], 0.013, DARK, 0.6)
	_drum(Vector3(-64.75, 0.05, 40.2), Color(0.16, 0.33, 0.58), 2.0)
	_drum(Vector3(-64.75, 0.05, 40.95), Color(0.62, 0.16, 0.10), 2.7)
	# la pompe à main sur le fût bleu, un balai contre le mur
	_tube([Vector3(-64.75, 0.9, 40.1), Vector3(-64.75, 1.28, 40.1), Vector3(-64.92, 1.34, 40.1), Vector3(-65.08, 1.2, 40.1)], 0.02, STEEL, 0.4, 0.5)
	_tube([Vector3(-64.62, 0.1, 39.35), Vector3(-64.29, 1.55, 39.5)], 0.014, Color(0.58, 0.40, 0.22), 0.8, 0.0, 4)
	_box(Vector3(-64.62, 0.05, 39.35), Vector3(0.34, 0.09, 0.07), EAST, Color(0.36, 0.10, 0.08), "plain", 0.9)


## L'horloge est ronde : un panneau carré montrerait le fond de l'image dans ses coins.
func _clock(at: Vector3, radius: float) -> void:
	const SIDES := 16
	var r: Rect2 = (RECTS["clock"] as Rect2).grow(-1.0)
	var ink := _ink(Color.WHITE, 0.35)
	var first := _points.size()
	for i in SIDES:
		var a := TAU * i / SIDES
		var out := Vector2(cos(a), sin(a))
		_vertex(at + Vector3(out.x, out.y, 0) * radius, Vector3.BACK, r.get_center() + Vector2(out.x, -out.y) * r.size * 0.5, ink, 0.0)
	for i in range(1, SIDES - 1):
		_order.append_array([first, first + i + 1, first + i])


## Ce qui est accroché aux murs.
func _hung() -> void:
	const N := 26.05
	_panel(Vector3(-69.95, 1.98, N + 0.02), Vector2(3.6, 1.53), NORTH, "pegboard", 0.0, 0.85)
	_panel(Vector3(-74.75, 2.0, N), Vector2(0.44, 0.78), NORTH, "calendar", 0.012)
	_clock(Vector3(-74.8, 3.45, N + 0.03), 0.28)
	_panel(Vector3(-67.2, 2.1, N), Vector2(0.62, 0.86), NORTH, "oil", -0.02)
	_panel(Vector3(-66.3, 2.15, N), Vector2(0.42, 0.56), NORTH, "notice")
	_panel(Vector3(-79.8, 3.4, N + 0.01), Vector2(2.1, 1.40), NORTH, "enamel_oil", 0.0, 0.3)
	_panel(Vector3(-82.0, 3.25, N), Vector2(0.88, 1.22), NORTH, "tyre_ad", 0.02)
	_panel(Vector3(-77.7, 3.25, N), Vector2(0.88, 1.22), NORTH, "battery_ad", -0.015)
	_panel(Vector3(-85.4, 3.0, N + 0.01), Vector2(1.2, 0.80), NORTH, "enamel_plug", 0.0, 0.3)
	# extincteur et son crochet
	var red := Vector3(-76.1, 0.75, N + 0.10)
	_lathe(red, Vector3.UP, [Vector2(0.075, 0), Vector2(0.08, 0.02), Vector2(0.08, 0.42)], 12, "extinguisher", Color.WHITE, 0.3, 0.0, 1, 0.4)
	_lathe(red + Vector3(0, 0.42, 0), Vector3.UP, [Vector2(0.08, 0), Vector2(0.03, 0.06), Vector2(0.025, 0.12), Vector2(0.001, 0.12)], 12, "plain", Color(0.6, 0.06, 0.04), 0.3)
	_tube([red + Vector3(0.02, 0.5, 0), red + Vector3(0.12, 0.47, 0.03), red + Vector3(0.12, 0.2, 0.04)], 0.011, DARK)
	# lignes d'échappement pendues au-dessus du râtelier
	for k in 3:
		var p := Vector3(-89.4 + k * 1.35, 2.62 + 0.10 * (k % 2), N + 0.14)
		_lathe(p, Vector3.RIGHT, [Vector2(0.03, 0), Vector2(0.09, 0.03), Vector2(0.09, 0.47), Vector2(0.03, 0.5)], 10, "plain", STEEL * 0.8, 0.45, 0.5)
		_tube([p + Vector3(0.49, 0, 0), p + Vector3(0.8, 0.0, 0), p + Vector3(0.95, 0.12, 0), p + Vector3(1.15, 0.12, 0)], 0.026, STEEL * 0.7, 0.5, 0.5)
	const E := -64.25
	_panel(Vector3(E - 0.01, 2.75, 34.4), Vector2(1.0, 1.0), EAST, "enamel_brake", 0.0, 0.3)
	_panel(Vector3(E, 2.75, 31.0), Vector2(0.95, 1.32), EAST, "rally", 0.015)
	_panel(Vector3(E, 2.5, 36.7), Vector2(0.85, 1.18), EAST, "battery_ad", 0.012)
	_panel(Vector3(E, 2.5, 40.6), Vector2(0.95, 1.32), EAST, "tyre_ad", -0.02)
	const W := -95.75
	_panel(Vector3(W, 1.95, 31.0), Vector2(0.92, 1.2), WEST, "chart", 0.01)
	_panel(Vector3(W, 2.05, 33.2), Vector2(0.95, 1.32), WEST, "rally", -0.02)
	_panel(Vector3(W + 0.01, 2.3, 36.4), Vector2(1.5, 1.0), WEST, "enamel_plug", 0.0, 0.3)
	_panel(Vector3(W, 2.05, 39.0), Vector2(0.95, 1.32), WEST, "oil", 0.02)
	_drum(Vector3(-94.9, 0.05, 27.2), Color(0.70, 0.52, 0.14), 1.0)


## Le cadre de la cabine de peinture et sa plaque, à la place d'un texte flottant.
func _cabin() -> void:
	for z: float in [28.0, 41.0]:
		_box(Vector3(-88.75, 3.14, z), Vector3(11.5, 0.07, 0.07), NORTH, STEEL, "plain", 0.45, 0.4, true)
	for x: float in [-94.5, -83.0]:
		_box(Vector3(x, 3.14, 34.5), Vector3(13.0, 0.07, 0.07), WEST, STEEL, "plain", 0.45, 0.4, true)
	_panel(Vector3(-88.75, 2.9, 41.05), Vector2(2.2, 0.55), NORTH, "cabin", 0.0, 0.35)
