class_name Houses
extends Node3D
## Les maisons : murs percés, encadrements, volets, portes, toits débordants, cheminées, et des vitres qui donnent sur
## une vraie pièce. Trois maillages par maison : le gros œuvre, les petits détails vus de près, une version simple au loin.
## Toutes les vitres tiennent en un seul maillage, et les ombres simplifiées en un autre.

## Selon la qualité : distance où la version simple prend le relais, puis celle des petits détails (tuiles de rive, chevrons, antennes).
const NEAR := [130.0, 95.0, 62.0, 45.0, 36.0]
const DETAIL := [60.0, 42.0, 26.0, 18.0, 14.0]
const RECESS := 0.17                    # profondeur des fenêtres dans le mur

## Teintes d'enduit, de volets et de portes, telles qu'on les voit à l'écran.
const RENDERS := {"plaster_cream": [Color(0.95, 0.88, 0.74), Color(0.93, 0.84, 0.66), Color(0.90, 0.85, 0.76)],
	"plaster_ochre": [Color(0.90, 0.74, 0.50), Color(0.86, 0.69, 0.47), Color(0.88, 0.77, 0.58)],
	"plaster_pink": [Color(0.90, 0.75, 0.66), Color(0.84, 0.62, 0.52), Color(0.92, 0.80, 0.70)],
	"plaster_white": [Color(0.96, 0.94, 0.89), Color(0.88, 0.87, 0.83), Color(0.94, 0.90, 0.82)]}
const PAINTS := {"shutter_blue": [Color(0.42, 0.55, 0.66), Color(0.30, 0.42, 0.55), Color(0.55, 0.60, 0.72)],
	"shutter_green": [Color(0.28, 0.42, 0.34), Color(0.52, 0.63, 0.50), Color(0.22, 0.34, 0.27)],
	"shutter_red": [Color(0.50, 0.19, 0.15), Color(0.42, 0.24, 0.17), Color(0.56, 0.28, 0.20)],
	"shutter_grey": [Color(0.74, 0.76, 0.75), Color(0.60, 0.63, 0.63), Color(0.86, 0.85, 0.81)]}
const DOORS := [Color(0.34, 0.20, 0.12), Color(0.20, 0.33, 0.25), Color(0.24, 0.34, 0.47), Color(0.45, 0.14, 0.12), Color(0.52, 0.38, 0.25), Color(0.66, 0.68, 0.64)]
const SHOP_PAINTS := [Color(0.085, 0.012, 0.010), Color(0.012, 0.045, 0.030)]
const STONES := [Color(0.95, 0.90, 0.80), Color(0.90, 0.87, 0.80), Color(0.97, 0.90, 0.74)]

## Rectangles de la planche des menuiseries, en points.
const DOOR_PANELS := Rect2(0, 0, 256, 512)
const DOOR_PLANKS := Rect2(256, 0, 256, 512)
const DOOR_DOUBLE := Rect2(512, 0, 320, 512)
const DOOR_GLAZED := Rect2(832, 0, 192, 512)
const LEAVES := [Rect2(0, 512, 160, 512), Rect2(160, 512, 160, 512), Rect2(320, 512, 160, 512)]
const BARN_DOOR := Rect2(480, 512, 352, 512)
const ROLLER := Rect2(832, 512, 192, 256)

var _rng := RandomNumberGenerator.new()
var _wall_mat: ShaderMaterial
var _glass_mat: ShaderMaterial
var _shop_mats: Array = []
var _near: Array = []
var _fine: Array = []
var _far: Array = []
var _panes := Panes.new()
var _shade_v := [PackedVector3Array(), PackedVector3Array()]
var _shade_i := [PackedInt32Array(), PackedInt32Array()]
var _shades: Array = []
var styles: Array = []                  # caractère de chaque maison, dans l'ordre du plan
var _before := {}                       # caractère de la maison précédente
var _count := 0


## Vitres d'une maison : un rectangle par fenêtre, avec ce qu'il faut pour deviner la pièce derrière.
class Panes:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var size := PackedVector2Array()
	var look := PackedColorArray()
	var i := PackedInt32Array()

	## look : hasard de la pièce, rideaux, teinte du bois, heure où la lampe s'allume (chacun de 0 à 1).
	func add(o: Vector3, a: Vector3, b: Vector3, info: Color) -> void:
		var k := v.size()
		var out := a.cross(b).normalized()
		v.append_array(PackedVector3Array([o, o + a, o + a + b, o + b]))
		n.append_array(PackedVector3Array([out, out, out, out]))
		uv.append_array(PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]))
		var s := Vector2(a.length(), b.length())
		size.append_array(PackedVector2Array([s, s, s, s]))
		look.append_array(PackedColorArray([info, info, info, info]))
		i.append_array(PackedInt32Array([k, k + 2, k + 1, k, k + 3, k + 2]))

	## Reprend les vitres d'une maison à leur place dans le village.
	func join(other: Panes, place: Transform3D) -> void:
		var k := v.size()
		v.append_array(place * other.v)
		n.append_array(Transform3D(place.basis, Vector3.ZERO) * other.n)
		uv.append_array(other.uv)
		size.append_array(other.size)
		look.append_array(other.look)
		for q in other.i:
			i.append(q + k)

	func mesh() -> ArrayMesh:
		var out := ArrayMesh.new()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = n
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = size
		arrays[Mesh.ARRAY_COLOR] = look
		arrays[Mesh.ARRAY_INDEX] = i
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return out


## Un pan de façade : son coin bas gauche vu de la rue et ses axes (droite, haut, dehors).
class Flank:
	var o: Vector3
	var b: Basis
	var length: float

	func _init(corner: Vector3, right: Vector3, wide: float) -> void:
		o = corner
		b = Basis(right, Vector3.UP, right.cross(Vector3.UP))
		length = wide

	func at(x: float, y: float, out := 0.0) -> Vector3:
		return o + b.x * x + Vector3(0, y, 0) + b.z * out


func setup(noise: Texture2D) -> void:
	add_to_group("qualite")
	_wall_mat = ShaderMaterial.new()
	_wall_mat.shader = load("res://scripts/world/house.gdshader")
	_wall_mat.set_shader_parameter("diff", load("res://assets/facades/matieres_diff.jpg"))
	_wall_mat.set_shader_parameter("nor", load("res://assets/facades/matieres_nor.jpg"))
	_wall_mat.set_shader_parameter("noise", noise)
	_glass_mat = ShaderMaterial.new()
	_glass_mat.shader = load("res://scripts/world/pane.gdshader")
	_glass_mat.set_shader_parameter("rooms", load("res://assets/facades/pieces.jpg"))
	_glass_mat.set_shader_parameter("noise", noise)


func wall_material() -> ShaderMaterial:
	return _wall_mat


func glass_material() -> ShaderMaterial:
	return _glass_mat


## Fenêtres allumées : dark va de 0 le jour à 1 la nuit ; après minuit, la moitié du village dort.
func set_night(dark: float, hour: float) -> void:
	var late := hour if hour > 12.0 else hour + 24.0
	var asleep := smoothstep(22.8, 24.6, late) * (1.0 - smoothstep(29.4, 30.6, late))
	_glass_mat.set_shader_parameter("lit", dark * lerpf(0.66, 0.34, asleep))
	for mat: ShaderMaterial in _shop_mats:
		mat.set_shader_parameter("lit", dark)


func _pick(list: Array) -> Variant:
	return list[_rng.randi() % list.size()]


static func _lin(c: Color) -> Color:
	return c.srgb_to_linear()


## Caractère d'une maison : matières, couleurs et manies, tirés de sa place dans le village.
func style_of(center: Vector3, wall: String, shutter: String) -> Dictionary:
	_rng.seed = hash(Vector2i(int(round(center.x * 10.0)), int(round(center.z * 10.0))))
	var s := {"age": _rng.randf_range(0.25, 1.0)}
	if wall == "stone":
		s["layer"] = _other("layer", [Shell.RUBBLE, Shell.POINTED, Shell.GREY_STONE, Shell.POINTED])
		s["tint"] = _lin(_pick([Color(1.0, 0.97, 0.92), Color(0.98, 0.94, 0.86), Color(1.0, 1.0, 0.97)]))
		s["trim"] = _pick(["stone", "stone", "brick"])
	else:
		s["layer"] = _other("layer", [Shell.SMOOTH, Shell.SMOOTH, Shell.ROUGH, Shell.ROUGH, Shell.FLAKING])
		s["tint"] = _lin(_pick(RENDERS[wall]))
		s["trim"] = _pick(["stone", "band", "band", "stone", "brick"])
	s["stone"] = _lin(_pick(STONES))
	s["leaf"] = _other("leaf", [0, 1, 2])
	s["paint"] = _lin(_pick(PAINTS[shutter]))
	s["door"] = _rng.randi() % 3
	s["door_paint"] = _lin(_pick(DOORS)) if _rng.randf() < 0.6 else s["paint"]
	s["frames"] = _pick([0.05, 0.05, 0.05, 0.35, 0.65, 0.95])
	s["roof"] = _other("roof", [Shell.INTERLOCK, Shell.INTERLOCK, Shell.MOSSY, Shell.FLAT_TILE, Shell.CANAL, Shell.CANAL])
	s["pitch"] = _rng.randf_range(0.26, 0.37)
	s["roof_tint"] = _lin(Color.WHITE.lerp(_pick([Color(1.0, 0.92, 0.84), Color(0.86, 0.85, 0.84), Color(1.0, 0.97, 0.90)]), _rng.randf()))
	s["quoins"] = _rng.randf() < 0.45 or wall == "stone"
	s["cornice"] = wall != "stone" and _rng.randf() < 0.55
	s["course"] = wall != "stone" and _rng.randf() < 0.4
	s["plinth"] = _rng.randf_range(0.42, 0.85)
	s["plinth_layer"] = _pick([Shell.OLD_STONE, Shell.ROUGH, Shell.ASHLAR])
	s["dormers"] = _rng.randf() < 0.30
	s["chimneys"] = 1 + int(_rng.randf() < 0.45)
	s["tall"] = _rng.randf_range(1.36, 1.56)
	_before = s
	return s


## Tire dans la liste autre chose que la maison précédente : deux voisines ne se ressemblent pas.
func _other(what: String, list: Array) -> Variant:
	return _pick(list.filter(func(v: Variant) -> bool: return v != _before.get(what)))


## Bâtit une maison ; center au sol, façade vers +Z avant rotation. extra : ce qui est propre aux commerces et à la mairie.
func add(center: Vector3, width: float, depth: float, floors: int, yaw: float, wall: String, shutter: String, extra := {}) -> Node3D:
	var style := style_of(center, wall, shutter)
	style.merge(extra, true)
	styles.append(style)
	var root := Node3D.new()
	root.position = center
	root.rotation.y = yaw
	add_child(root)
	_count += 1
	var body := Shell.new()
	var fine := Shell.new()
	var far := Shell.new()
	var glass := Panes.new()
	for shell: Shell in [body, fine, far]:
		shell.shift = Vector2(fposmod(center.x * 1.37 + center.z * 0.53, 40.0), 0.0)
	var h := floors * 2.8 + 0.4
	var sides := [Flank.new(Vector3(-width / 2, 0, depth / 2), Vector3.RIGHT, width), Flank.new(Vector3(width / 2, 0, -depth / 2), Vector3.LEFT, width),
		Flank.new(Vector3(width / 2, 0, depth / 2), Vector3.FORWARD, depth), Flank.new(Vector3(-width / 2, 0, -depth / 2), Vector3.BACK, depth)]
	var columns := maxi(2, int(width / 2.6))
	for k in 4:
		var side: Flank = sides[k]
		var holes := _openings(k, side, floors, columns, style)
		_facade(body, side, h, holes, style, k < 2)
		_facade(far, side, h, [], style, k < 2)
		for hole: Dictionary in holes:
			_fill(body, fine, far, glass, side, hole, style)
		if k < 2:
			_dress(body, fine, far, side, h, floors, holes, style)
	_corners(body, sides, h, style)
	if style.has("hall"):
		_hall(body, fine, far, glass, sides[0], h, style)
	if style.has("shop"):
		_shop(body, fine, far, root, sides[0], style)
	_roof(body, fine, far, width, depth, h, style)
	_chimneys(body, fine, far, width, depth, h, style)
	if style["dormers"] and floors > 1:
		_dormers(body, far, glass, width, depth, h, columns, style)
	_gutters(body, fine, width, depth, h, style)
	_near.append(_mount(root, body.mesh(), _wall_mat))
	_fine.append(_mount(root, fine.mesh(), _wall_mat))
	_far.append(_mount(root, far.mesh(), _wall_mat))
	_panes.join(glass, root.transform)
	far.join_shape(_shade_v[int(center.y > 5.0)], _shade_i[int(center.y > 5.0)], root.transform)
	return root


func _mount(root: Node3D, mesh: ArrayMesh, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	return mi


## Une fois toutes les maisons posées : les vitres, puis les formes simples qui font l'ombre (village et hameau à part).
func finish() -> void:
	_mount(self, _panes.mesh(), _glass_mat)
	for k in 2:
		if _shade_v[k].is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _shade_v[k]
		arrays[Mesh.ARRAY_INDEX] = _shade_i[k]
		var shape := ArrayMesh.new()
		shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var shade := _mount(self, shape, StandardMaterial3D.new())
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		_shades.append(shade)
	set_quality(Graphics.level)


## Distances de détail et finesse des ombres. L'ombre vient des formes simples, sauf dans les deux plus beaux niveaux.
func set_quality(level: int) -> void:
	var detailed := level <= Graphics.HIGH
	var shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if detailed else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in _near.size():
		_near[k].visibility_range_end = NEAR[level]
		_near[k].cast_shadow = shadow
		_far[k].visibility_range_begin = NEAR[level]
		_far[k].cast_shadow = shadow
		_fine[k].visibility_range_end = DETAIL[level]
	for mi: MeshInstance3D in _shades:
		mi.visible = not detailed
	_glass_mat.set_shader_parameter("flat_from", NEAR[level] - 14.0)


# --- Plan des façades ---------------------------------------------------------------------------------

## Fenêtres et portes d'un côté : x0, x1, y0, y1 en mètres depuis le coin bas gauche.
func _openings(k: int, side: Flank, floors: int, columns: int, style: Dictionary) -> Array:
	var out: Array = []
	var tall: float = style["tall"]
	if k >= 2:
		# pignons : parfois une ou deux fenêtres, décalées
		if style.get("mural", 0) & (1 << (k - 2)) or _rng.randf() < 0.45:
			return out
		for f in floors:
			if _rng.randf() < 0.7:
				var x := side.length * (0.32 if (f + k) % 2 == 0 else 0.62)
				out.append(_window(x, 0.92 + f * 2.8, 0.82, minf(tall, 1.3), style))
		return out
	for f in floors:
		for c in columns:
			var x := side.length * (c + 0.5) / columns
			if k == 0 and c == columns / 2 and style.has("hall"):
				var mid := side.length / 2       # le mur de pierre s'ouvre derrière la porte et la fenêtre de l'avancée
				if f == 0:
					out.append({"x0": mid - 0.75, "x1": mid + 0.75, "y0": 0.17, "y1": 2.62, "sill": false, "behind": true})
				elif f == 1:
					out.append({"x0": mid - 0.55, "x1": mid + 0.55, "y0": 3.62, "y1": 5.20, "sill": false, "behind": true})
				continue
			if f == 0 and k == 0 and c == columns / 2:
				var wide: float = [1.0, 1.0, 1.4][style["door"]] if not style.has("shop") else 1.05
				out.append({"x0": x - wide / 2, "x1": x + wide / 2, "y0": 0.17, "y1": 2.42 if wide > 1.2 else 2.34, "door": true, "sill": false})
				continue
			if f == 0 and k == 0 and style.has("shop"):
				var half := side.length / columns / 2 - 0.30
				out.append({"x0": x - half, "x1": x + half, "y0": 0.56, "y1": 2.36, "shop": true, "sill": false})
				continue
			if k == 1 and f == 0 and c == 0 and _rng.randf() < 0.6:
				out.append({"x0": x - 0.48, "x1": x + 0.48, "y0": 0.12, "y1": 2.2, "door": true, "back": true, "sill": false})
				continue
			if k == 1 and _rng.randf() < 0.18:
				continue
			out.append(_window(x, (0.88 if f == 0 else 0.80) + f * 2.8, 0.98, tall if f < 2 else minf(tall, 1.34), style))
	return out


func _window(x: float, y: float, w: float, h: float, style: Dictionary) -> Dictionary:
	var luck := _rng.randf()
	# volets : ouverts, tirés, entrouverts
	var pose: Array = [178.0, 178.0]
	if luck < 0.10:
		pose = [0.0, 0.0]
	elif luck < 0.20:
		pose = [178.0, _rng.randf_range(95.0, 150.0)]
	elif luck < 0.27:
		pose = [22.0, 24.0]
	return {"x0": x - w / 2, "x1": x + w / 2, "y0": y, "y1": y + h, "sill": true, "leaves": pose,
		"look": Color(_rng.randf(), _rng.randf(), style["frames"], _rng.randf())}


# --- Murs -----------------------------------------------------------------------------------------------

static func _dark(y: float, top: float, eaves: bool) -> float:
	var foot := lerpf(0.66, 1.0, smoothstep(0.0, 0.55, y))
	return foot * (lerpf(0.50, 1.0, smoothstep(0.0, 0.95, top - y)) if eaves else 1.0)


## Mur percé : bandes horizontales entre les lignes des ouvertures, découpées autour d'elles.
func _facade(s: Shell, side: Flank, top: float, holes: Array, style: Dictionary, eaves: bool) -> void:
	s.use(style["layer"], style["tint"], Shell.WALL, style["age"])
	var lines: Array = [0.0, 0.55, top]
	if eaves:
		lines.append(top - 0.95)
	for hole: Dictionary in holes:
		lines.append(hole["y0"])
		lines.append(hole["y1"])
	lines.sort()
	var y0: float = 0.0
	for y1: float in lines:
		if y1 - y0 < 0.03:
			continue
		var middle := (y0 + y1) * 0.5
		var cuts: Array = []
		var under: Array = []
		for hole: Dictionary in holes:
			if hole["y0"] < middle and hole["y1"] > middle:
				cuts.append(Vector2(hole["x0"], hole["x1"]))
			elif hole["sill"] and hole["y0"] - y1 < 0.03 and hole["y0"] >= y1 - 0.03:
				under.append(Vector2(hole["x0"] - 0.10, hole["x1"] + 0.10))
		cuts.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
		cuts.append(Vector2(side.length, side.length))
		var x0 := 0.0
		for cut: Vector2 in cuts:
			var marks: Array = [x0, cut.x]
			for u: Vector2 in under:
				for x: float in [u.x, u.y]:
					if x > x0 + 0.02 and x < cut.x - 0.02:
						marks.append(x)
			marks.sort()
			for m in marks.size() - 1:
				var a: float = marks[m]
				var b: float = marks[m + 1]
				if b - a < 0.005:
					continue
				var drip := 0.0
				for u: Vector2 in under:
					if (a + b) * 0.5 > u.x and (a + b) * 0.5 < u.y:
						drip = 1.0
				var low := _dark(y0, top, eaves)
				var high := _dark(y1, top, eaves)
				s.face(side.at(a, y0), side.b.x * (b - a), Vector3(0, y1 - y0, 0), Vector2(a, y0), Vector4(low, low, high, high), drip)
			x0 = cut.y
		y0 = y1


## Tableaux : l'épaisseur du mur autour de l'ouverture.
func _reveal(s: Shell, side: Flank, hole: Dictionary, style: Dictionary, deep: float) -> void:
	var x0: float = hole["x0"]
	var y0: float = hole["y0"]
	var w: float = hole["x1"] - x0
	var h: float = hole["y1"] - y0
	var b := side.b
	s.use(Shell.ASHLAR if style["trim"] == "stone" else (style["layer"] if style["layer"] < 3 else Shell.ROUGH), style["stone"] if style["trim"] != "band" else style["tint"], Shell.PLAIN)
	s.face(side.at(x0, y0), -b.z * deep, Vector3(0, h, 0), Vector2.ZERO, Vector4(0.80, 0.42, 0.42, 0.80))
	s.face(side.at(x0 + w, y0, -deep), b.z * deep, Vector3(0, h, 0), Vector2.ZERO, Vector4(0.42, 0.80, 0.80, 0.42))
	s.face(side.at(x0, y0 + h, -deep), b.x * w, b.z * deep, Vector2.ZERO, Vector4(0.34, 0.34, 0.60, 0.60))
	if hole["sill"]:
		s.face(side.at(x0, y0), b.x * w, -b.z * deep, Vector2.ZERO, Vector4(0.90, 0.90, 0.55, 0.55))


## Remplit une ouverture : tableaux, encadrement, appui, volets, vitre ou porte.
func _fill(s: Shell, fine: Shell, far: Shell, glass: Panes, side: Flank, hole: Dictionary, style: Dictionary) -> void:
	var x0: float = hole["x0"]
	var x1: float = hole["x1"]
	var y0: float = hole["y0"]
	var y1: float = hole["y1"]
	var w := x1 - x0
	var h := y1 - y0
	var deep := RECESS + (0.07 if hole.has("door") else 0.0)
	if hole.has("shop") or hole.has("behind"):
		return
	var b := side.b
	_reveal(s, side, hole, style, deep)
	_surround(s, side, hole, style)
	if hole.has("door"):
		_door(s, fine, far, side, hole, style, deep)
		return
	var o := side.at(x0, y0, -deep)
	glass.add(o, b.x * w, Vector3(0, h, 0), hole["look"])
	_leaves(s, far, side, hole, style)


func _surround(s: Shell, side: Flank, hole: Dictionary, style: Dictionary) -> void:
	var x0: float = hole["x0"]
	var x1: float = hole["x1"]
	var y0: float = hole["y0"] if hole["sill"] else 0.0
	var y1: float = hole["y1"]
	var w := x1 - x0
	var middle := (x0 + x1) * 0.5
	match style["trim"]:
		"band":
			s.use(Shell.SMOOTH, _lin(Color(0.96, 0.94, 0.88)).lerp(style["tint"], 0.18), Shell.TRIM, style["age"])
			for k in 2:
				var x := x0 - 0.075 if k == 0 else x1 + 0.075
				s.block(side.b, side.at(x, (y0 + y1) * 0.5, 0.011), Vector3(0.15, y1 - y0, 0.022), "rbh")
			s.block(side.b, side.at(middle, y1 + 0.09, 0.013), Vector3(w + 0.30, 0.18, 0.026), "r")
		"stone", "brick":
			var brick: bool = style["trim"] == "brick"
			var step := 0.30 if not brick else 0.225
			var rows := maxi(3, int(round((y1 - y0) / step)))
			step = (y1 - y0) / rows
			for r in rows:
				var long := r % 2 == 0
				var wide := 0.27 if long else 0.15
				var shade: Color = Color.WHITE if brick else style["stone"] * _rng.randf_range(0.86, 1.05)
				s.use(Shell.BRICK if brick else Shell.ASHLAR, shade, Shell.TRIM, style["age"])
				var at := Vector2(_rng.randf() * 3.0, y0 + r * step)
				s.face(side.at(x0 - wide, y0 + r * step, 0.012), side.b.x * wide, Vector3(0, step - 0.006, 0), at)
				s.face(side.at(x1, y0 + r * step, 0.012), side.b.x * wide, Vector3(0, step - 0.006, 0), at + Vector2(1.1, 0.4))
			s.use(Shell.BRICK if brick else Shell.ASHLAR, Color.WHITE if brick else style["stone"], Shell.TRIM, style["age"])
			s.block(side.b, side.at(middle, y1 + 0.115, 0.012), Vector3(w + 0.40, 0.23, 0.024), "r")
	if hole["sill"]:
		s.use(Shell.ASHLAR, style["stone"] * 0.95, Shell.TRIM, style["age"])
		s.block(side.b, side.at(middle, y0 - 0.045, 0.045), Vector3(w + 0.26, 0.09, 0.13), "r")


func _leaves(s: Shell, far: Shell, side: Flank, hole: Dictionary, style: Dictionary) -> void:
	var x0: float = hole["x0"]
	var x1: float = hole["x1"]
	var y0: float = hole["y0"] + 0.012
	var h: float = hole["y1"] - y0 - 0.012
	var wide := (x1 - x0) * 0.5
	var cell: Rect2 = LEAVES[style["leaf"]]
	s.use(Shell.JOINERY, style["paint"], Shell.PLAIN)
	far.use(Shell.JOINERY, style["paint"], Shell.PLAIN)
	for k in 2:
		var turn := deg_to_rad(float(hole["leaves"][k]))
		var hand := 1.0 if k == 0 else -1.0
		var dir := side.b.x * cos(turn) * hand + side.b.z * sin(turn)
		var hinge := side.at(x0 if k == 0 else x1, y0, 0.035 if turn > 1.0 else -0.02)
		var flip := cell if k == 0 else Rect2(cell.end.x, cell.position.y, -cell.size.x, cell.size.y)
		var back := Rect2(flip.end.x, flip.position.y, -flip.size.x, flip.size.y)
		var thick := dir.cross(Vector3.UP).normalized() * 0.034
		var up := Vector3(0, h, 0)
		if k == 0:
			if turn < 2.9:
				s.piece(hinge + thick * 0.5, dir * wide, up, flip)
			s.piece(hinge - thick * 0.5 + dir * wide, -dir * wide, up, back)
		else:
			if turn < 2.9:
				s.piece(hinge - thick * 0.5 + dir * wide, -dir * wide, up, back)
			s.piece(hinge + thick * 0.5, dir * wide, up, flip)
		s.use(Shell.PAINT, style["paint"], Shell.PLAIN)
		s.face(hinge + dir * wide + thick * 0.5, -thick, up, Vector2.ZERO, Vector4.ONE * 0.8)
		s.face(hinge - thick * 0.5, thick, up, Vector2.ZERO, Vector4.ONE * 0.6)
		s.face(hinge + up + thick * 0.5, dir * wide, -thick)
		s.face(hinge - thick * 0.5, dir * wide, thick, Vector2.ZERO, Vector4.ONE * 0.5)
		s.use(Shell.JOINERY, style["paint"], Shell.PLAIN)
		if turn > 1.4:
			var x := x0 - wide if k == 0 else x1
			far.piece(side.at(x, y0, 0.03), side.b.x * wide, up, back if k == 0 else flip)
		else:
			far.piece(side.at(x0 + wide * k, y0, 0.03), side.b.x * wide, up, flip)


func _door(s: Shell, fine: Shell, far: Shell, side: Flank, hole: Dictionary, style: Dictionary, deep: float) -> void:
	var x0: float = hole["x0"]
	var w: float = hole["x1"] - x0
	var y0: float = hole["y0"]
	var h: float = hole["y1"] - y0
	var back := hole.has("back")
	var model: int = 1 if back else style["door"]
	var cell: Rect2 = [DOOR_PANELS, DOOR_PLANKS, DOOR_DOUBLE][model] if not style.has("shop") or back else DOOR_GLAZED
	var paint: Color = style["paint"] if back else style["door_paint"]
	for shell: Shell in [s, far]:
		shell.use(Shell.JOINERY, paint, Shell.PLAIN)
		shell.piece(side.at(x0, y0, -deep if shell == s else 0.014), side.b.x * w, Vector3(0, h, 0), cell, Vector4(0.75, 0.75, 0.62, 0.62))
	# seuil et marche de pierre, creusée par les passages
	s.use(Shell.ASHLAR, style["stone"] * 0.82, Shell.TRIM, 1.0)
	s.block(side.b, side.at(x0 + w / 2, y0 / 2, 0.15), Vector3(w + 0.44, y0, 0.36 + deep), "rb")
	if back:
		return
	# numéro émaillé (celui des rues à livrer est posé par les petits boulots), boîte aux lettres
	if style.get("number", false):
		_plate(fine, side, hole)
	var x := x0 - 0.52 if _rng.randf() < 0.5 else x0 + w + 0.52
	fine.use(Shell.PAINT, _lin(_pick([Color(0.20, 0.30, 0.24), Color(0.72, 0.70, 0.64), Color(0.24, 0.20, 0.17), Color(0.45, 0.13, 0.11)])), Shell.METAL)
	fine.block(side.b, side.at(x, 1.22, 0.065), Vector3(0.27, 0.34, 0.11), "r")
	fine.use(Shell.PAINT, Color(0.02, 0.02, 0.02), Shell.PLAIN)
	fine.block(side.b, side.at(x, 1.32, 0.123), Vector3(0.19, 0.022, 0.006), "r")


func _plate(fine: Shell, side: Flank, hole: Dictionary) -> void:
	var n := (_count * 2 - 1) % 32
	fine.use(Shell.JOINERY, Color.WHITE, Shell.PLAIN)
	fine.piece(side.at(hole["x1"] + 0.30, 1.92, 0.018), side.b.x * 0.17, Vector3(0, 0.115, 0), Rect2(832 + (n % 4) * 48 + 1, 768 + (n / 4) * 32 + 1, 46, 30))


## Soubassement, bandeau, corniche, coffrets et câbles d'une grande façade.
func _dress(s: Shell, fine: Shell, far: Shell, side: Flank, h: float, floors: int, holes: Array, style: Dictionary) -> void:
	var tall: float = style["plinth"]
	var gaps: Array = []
	for hole: Dictionary in holes:
		if hole["y0"] < tall:
			gaps.append(Vector2(hole["x0"] - (0.0 if hole["y0"] > 0.2 else 0.16), hole["x1"] + (0.0 if hole["y0"] > 0.2 else 0.16)))
	gaps.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	gaps.append(Vector2(side.length + 0.03, side.length + 0.03))
	var layer: int = style["plinth_layer"]
	var shade: Color = style["stone"] * (1.0 if layer != Shell.ROUGH else 0.72)
	var x := -0.03
	for gap: Vector2 in gaps:
		var wide := gap.x - x
		if wide > 0.04:
			for shell: Shell in [s, far]:
				shell.use(layer, shade, Shell.WALL, minf(1.0, style["age"] + 0.35))
				shell.face(side.at(x, 0, 0.035), side.b.x * wide, Vector3(0, tall, 0), Vector2(x, 0), Vector4(0.62, 0.62, 1.0, 1.0))
			s.face(side.at(x, tall, 0.035), side.b.x * wide, Vector3(0, 0.03, 0) - side.b.z * 0.035)
		x = gap.y
	if style["course"]:
		for f in range(1, floors):
			s.use(Shell.ASHLAR, style["stone"], Shell.TRIM, style["age"])
			s.molding(side.at(0, f * 2.8 + 0.12), side.b.x * side.length, side.b.z, [Vector2(0.0, 0.0), Vector2(0.045, 0.015), Vector2(0.045, 0.13), Vector2(0.0, 0.17)])
	if style["cornice"]:
		s.use(Shell.ASHLAR, style["stone"], Shell.TRIM, style["age"])
		s.molding(side.at(-0.02, h - 0.52), side.b.x * (side.length + 0.04), side.b.z,
			[Vector2(0.0, 0.0), Vector2(0.05, 0.02), Vector2(0.05, 0.10), Vector2(0.13, 0.19), Vector2(0.13, 0.26), Vector2(0.20, 0.30), Vector2(0.20, 0.36)])
	# coffret du compteur, câble le long du mur
	fine.use(Shell.PAINT, _lin(Color(0.86, 0.83, 0.75)), Shell.METAL)
	var spot := 0.78 if _rng.randf() < 0.5 else side.length - 0.40
	fine.block(side.b, side.at(spot, 0.50, 0.075), Vector3(0.36, 0.50, 0.10), "r")
	fine.use(Shell.PAINT, Color(0.012, 0.012, 0.013), Shell.PLAIN)
	var level := h - (0.62 if style["cornice"] else 0.38)
	fine.tube(side.at(0.0, level, 0.03), side.at(side.length, level - 0.05, 0.03), 0.011, 3)
	fine.tube(side.at(spot - 0.55, level, 0.03), side.at(spot - 0.55, 0.62, 0.05), 0.009, 3)
	fine.tube(side.at(spot - 0.55, 0.62, 0.05), side.at(spot - 0.17, 0.62, 0.05), 0.009, 3)


## Chaînes d'angle : pierres longues et courtes en alternance.
func _corners(s: Shell, sides: Array, h: float, style: Dictionary) -> void:
	if not style["quoins"]:
		return
	var step := 0.34
	var rows := int((h - 0.02) / step)
	step = (h - 0.02) / rows
	for k in 4:
		var side: Flank = sides[k]
		for r in rows:
			var y := r * step
			s.use(Shell.ASHLAR, style["stone"] * _rng.randf_range(0.86, 1.06), Shell.TRIM, style["age"])
			var wide := 0.26 if (r + int(k < 2)) % 2 == 0 else 0.46
			var low := _dark(y, h, k < 2)
			var high := _dark(y + step, h, k < 2)
			var shade := Vector4(low, low, high, high)
			var at := Vector2(_rng.randf() * 2.0, y)
			s.face(side.at(-0.012, y, 0.013), side.b.x * wide, Vector3(0, step - 0.008, 0), at, shade)
			s.face(side.at(side.length - wide + 0.012, y, 0.013), side.b.x * wide, Vector3(0, step - 0.008, 0), at + Vector2(0.9, 0.3), shade)


# --- Mairie et boutiques -------------------------------------------------------------------------------------

## Avancée centrale de la mairie : perron, grande porte, balcon, fronton. L'horloge et les textes sont posés par le village.
func _hall(s: Shell, fine: Shell, far: Shell, glass: Panes, front: Flank, h: float, style: Dictionary) -> void:
	var wide := 3.9
	var out := 0.125
	var x := (front.length - wide) * 0.5
	var bay := Flank.new(front.at(x, 0.0, out), front.b.x, wide)
	var tall := h + 1.5
	var look := Color(0.55, 0.2, 0.05, 0.1)
	var holes := [{"x0": 1.2, "x1": 2.7, "y0": 0.17, "y1": 2.62, "door": true, "sill": false},
		{"x0": 1.40, "x1": 2.50, "y0": 3.62, "y1": 5.20, "sill": true, "leaves": [178.0, 178.0], "look": look}]
	var skin := style.duplicate()
	skin["layer"] = Shell.ASHLAR
	skin["tint"] = style["stone"]
	skin["trim"] = "stone"
	skin["door"] = 2
	_facade(s, bay, tall, holes, skin, false)
	_facade(far, bay, tall, [], skin, false)
	for shell: Shell in [s, far]:
		shell.use(Shell.ASHLAR, style["stone"], Shell.WALL, style["age"] * 0.6)
		for k in 2:
			var foot := bay.at(0.0, 0.0, -0.95) if k == 0 else bay.at(wide, 0.0, 0.0)
			shell.face(foot, front.b.z * (0.95 if k == 0 else -0.95), Vector3(0, tall, 0))
		shell.triangle(bay.at(0, tall), bay.at(wide, tall), bay.at(wide / 2, tall + 1.15))
	_door(s, fine, far, bay, holes[0], skin, RECESS + 0.07)
	_reveal(s, bay, holes[0], skin, RECESS + 0.07)
	_reveal(s, bay, holes[1], skin, RECESS)
	_surround(s, bay, holes[0], skin)
	_surround(s, bay, holes[1], skin)
	glass.add(bay.at(1.40, 3.62, -RECESS), bay.b.x * 1.10, Vector3(0, 1.58, 0), look)
	# pilastres, bandeaux, fronton mouluré
	s.use(Shell.ASHLAR, style["stone"] * 1.04, Shell.TRIM, style["age"] * 0.5)
	for px in [0.17, wide - 0.17]:
		s.block(bay.b, bay.at(px, tall / 2, 0.04), Vector3(0.34, tall, 0.08), "rbh")
	for band in [[2.98, 0.10], [tall - 0.30, 0.16]]:
		var y: float = band[0]
		var deep: float = band[1]
		s.molding(bay.at(-0.08, y), bay.b.x * (wide + 0.16), bay.b.z, [Vector2(0.0, 0.0), Vector2(deep * 0.5, 0.05), Vector2(deep * 0.5, 0.12), Vector2(deep, 0.18), Vector2(deep, 0.26), Vector2(0.0, 0.30)])
	for k in 2:
		var low := bay.at(-0.16 if k == 0 else wide + 0.16, tall - 0.02)
		var peak := bay.at(wide / 2, tall + 1.24)
		var a := peak - low if k == 0 else low - peak
		var o := low if k == 0 else peak
		s.use(Shell.ASHLAR, style["stone"], Shell.TRIM, style["age"])
		s.face(o + bay.b.z * 0.16, a, Vector3(0, 0.20, 0))
		s.face(o, a, bay.b.z * 0.16, Vector2.ZERO, Vector4.ONE * 0.5)
		for shell: Shell in [s, far]:
			shell.use(style["roof"], style["roof_tint"], Shell.ROOF, style["age"])
			var lift := Vector3(0, 0.20, 0)
			var back := -bay.b.z * 2.6
			if k == 0:
				shell.triangle(o + bay.b.z * 0.18 + lift, o + a + bay.b.z * 0.18 + lift, o + a + back + lift)
				shell.triangle(o + bay.b.z * 0.18 + lift, o + a + back + lift, o + back + lift)
			else:
				shell.triangle(o + bay.b.z * 0.18 + lift, o + a + bay.b.z * 0.18 + lift, o + back + lift)
				shell.triangle(o + a + bay.b.z * 0.18 + lift, o + a + back + lift, o + back + lift)
	s.use(Shell.ASHLAR, style["stone"] * 0.85, Shell.TRIM, 1.0)
	s.block(bay.b, bay.at(wide / 2, 0.055, 0.62), Vector3(2.9, 0.12, 1.1), "rb")


## Devanture peinte : soubassement à panneaux, pilastres, bandeau de l'enseigne, vitres devant l'étalage.
func _shop(s: Shell, fine: Shell, far: Shell, root: Node3D, front: Flank, style: Dictionary) -> void:
	var kind: int = style["shop"]
	var paint: Color = SHOP_PAINTS[kind]
	var panes := Panes.new()
	var third := front.length / 3.0
	var half := third * 0.5 - 0.30
	for c in 2:
		var x := third * (0.5 if c == 0 else 2.5)
		s.use(Shell.PAINT, paint * 0.7, Shell.PLAIN)
		s.face(front.at(x - half, 0.56, 0.05), front.b.x * half * 2.0, -front.b.z * 0.13, Vector2.ZERO, Vector4.ONE * 0.8)
		panes.add(front.at(x - half, 0.56, -0.03), front.b.x * half * 2.0, Vector3(0, 1.80, 0), Color(c, (x - front.length / 2) / 20.0 + 0.5, 0.28, 0))
		for shell: Shell in [s, far]:
			shell.use(Shell.PAINT, paint, Shell.PLAIN)
			shell.face(front.at(x - half - 0.02, 0.0, 0.06), front.b.x * (half * 2.0 + 0.04), Vector3(0, 0.56, 0), Vector2(x, 0), Vector4(0.6, 0.6, 1, 1))
		s.use(Shell.JOINERY, paint, Shell.PLAIN)
		for p in 3:
			s.piece(front.at(x - half + 0.05 + p * half * 0.667, 0.08, 0.063), front.b.x * (half * 0.667 - 0.10), Vector3(0, 0.42, 0), Rect2(529, 374, 126, 102))
		s.use(Shell.PAINT, paint, Shell.PLAIN)
		s.block(front.b, front.at(x, 0.575, 0.075), Vector3(half * 2.0 + 0.10, 0.045, 0.09), "rb")
	s.use(Shell.PAINT, paint, Shell.PLAIN)
	for x in [third * 0.5 - half - 0.12, third * 0.5 + half + 0.12, third * 2.5 - half - 0.12, third * 2.5 + half + 0.12]:
		s.block(front.b, front.at(x, 1.24, 0.055), Vector3(0.24, 2.48, 0.11), "rb")
		s.block(front.b, front.at(x, 0.12, 0.065), Vector3(0.28, 0.24, 0.13), "rb")
		s.block(front.b, front.at(x, 2.40, 0.065), Vector3(0.28, 0.10, 0.13), "r")
	for shell: Shell in [s, far]:
		shell.use(Shell.PAINT, paint, Shell.PLAIN)
		shell.block(front.b, front.at(front.length / 2, 2.72, 0.045), Vector3(front.length * 0.95, 0.56, 0.09), "r")
		shell.block(front.b, front.at(front.length / 2, 3.27, 0.045), Vector3(front.length * 0.95, 0.56, 0.09), "r")
	s.molding(front.at(front.length * 0.02, 3.54), front.b.x * front.length * 0.96, front.b.z, [Vector2(0.09, 0.0), Vector2(0.14, 0.03), Vector2(0.14, 0.07), Vector2(0.20, 0.12), Vector2(0.20, 0.17), Vector2(0.0, 0.20)])
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/world/shop_pane.gdshader")
	mat.set_shader_parameter("rooms", load("res://assets/facades/boutiques.jpg"))
	mat.set_shader_parameter("stalls", load("res://assets/facades/etalages.png"))
	mat.set_shader_parameter("noise", _glass_mat.get_shader_parameter("noise"))
	mat.set_shader_parameter("kind", float(kind))
	mat.set_shader_parameter("paint", paint.linear_to_srgb())
	_shop_mats.append(mat)
	_mount(root, panes.mesh(), mat)


# --- Toits -------------------------------------------------------------------------------------------------

const EAVES := 0.46
const VERGE := 0.14
const THICK := 0.11


func _roof(s: Shell, fine: Shell, far: Shell, width: float, depth: float, h: float, style: Dictionary) -> void:
	var rise := depth * float(style.get("pitch", 0.28))
	var slope := rise / (depth / 2)
	var layer: int = style["roof"]
	var tint: Color = style["roof_tint"]
	var edge := _lin(Color(0.60, 0.42, 0.33)) if layer != Shell.SLATE else Color(0.17, 0.18, 0.19)
	# pignons
	for shell: Shell in [s, far]:
		shell.use(style["layer"], style["tint"], Shell.WALL, style["age"])
		for e in [1.0, -1.0]:
			shell.triangle(Vector3(e * width / 2, h, e * depth / 2), Vector3(e * width / 2, h, -e * depth / 2), Vector3(e * width / 2, h + rise, 0), Vector3.UP, Vector2(0, h))
	# versants, un peu affaissés entre les murs
	var parts := 5
	var x0 := -width / 2 - VERGE
	var span := width + VERGE * 2
	var sag := _rng.randf_range(0.01, 0.07)
	var ridge: Array = []
	var foot: Array = []
	for k in parts + 1:
		var f := float(k) / parts
		ridge.append(-sag * sin(PI * f) + _rng.randf_range(-0.012, 0.012))
		foot.append(-sag * 0.4 * sin(PI * f) + _rng.randf_range(-0.010, 0.010))
	for face in [1.0, -1.0]:
		var run: float = depth / 2 + EAVES
		for k in parts:
			var a := x0 + span * k / parts
			var b := x0 + span * (k + 1) / parts
			if face < 0:
				var c := a
				a = b
				b = c
			var i := k if face > 0 else k + 1
			var j := k + 1 if face > 0 else k
			var p := Vector3(a, h - slope * EAVES + THICK + foot[i], face * run)
			var q := Vector3(b, h - slope * EAVES + THICK + foot[j], face * run)
			var r := Vector3(b, h + rise + THICK + ridge[j], 0)
			var t := Vector3(a, h + rise + THICK + ridge[i], 0)
			s.use(layer, tint, Shell.ROOF, style["age"])
			_slope_quad(s, p, q, r, t, Vector2(k * span / parts if face > 0 else (parts - k - 1) * span / parts, 0))
			s.use(Shell.PAINT, tint * edge * 0.8, Shell.PLAIN)
			s.face(p - Vector3(0, THICK * 0.8, 0), q - p, Vector3(0, THICK * 0.8, 0), Vector2.ZERO, Vector4.ONE * 0.75)
		far.use(layer, tint, Shell.ROOF, style["age"])
		var u := Vector3(face * x0, h - slope * EAVES + THICK, face * run)
		var w := Vector3(-face * x0, u.y, u.z)
		_slope_quad(far, u, w, Vector3(w.x, h + rise + THICK, 0), Vector3(u.x, h + rise + THICK, 0), Vector2.ZERO)
		far.use(Shell.PAINT, tint * edge * 0.75, Shell.PLAIN)
		far.face(u - Vector3(0, THICK, 0), w - u, Vector3(0, THICK, 0), Vector2.ZERO, Vector4.ONE * 0.7)
		# sous-face en voliges, chevrons apparents
		s.use(Shell.PAINT, _lin(Color(0.42, 0.31, 0.22)), Shell.PLAIN)
		var low := Vector3(face * -(width / 2 + VERGE), h - slope * EAVES, face * run)
		s.face(Vector3(low.x, h + 0.01, face * depth / 2), Vector3(face * span, 0, 0), Vector3(0, -slope * EAVES - 0.01, face * EAVES), Vector2.ZERO, Vector4(0.30, 0.30, 0.55, 0.55))
		var n := int(width / 0.62)
		for k in n + 1:
			var x := lerpf(-width / 2 + 0.06, width / 2 - 0.06, float(k) / n)
			var c0 := Vector3(x - 0.035 * face, h - 0.10, face * depth / 2)
			var way := Vector3(0, -slope * (EAVES - 0.05), face * (EAVES - 0.05))
			fine.use(Shell.PAINT, _lin(Color(0.38, 0.27, 0.19)), Shell.PLAIN)
			fine.face(c0, Vector3(0.07 * face, 0, 0), way, Vector2(k * 0.3, 0), Vector4(0.35, 0.35, 0.6, 0.6))
			fine.face(c0 + way, Vector3(0.07 * face, 0, 0), Vector3(0, 0.10, 0), Vector2(k * 0.3, 0), Vector4.ONE * 0.8)
			fine.face(c0 + way + Vector3(0.07 * face, 0, 0), -way, Vector3(0, 0.10, 0), Vector2(k * 0.3, 0), Vector4.ONE * 0.5)
			fine.face(c0, way, Vector3(0, 0.10, 0), Vector2(k * 0.3, 0), Vector4.ONE * 0.5)
		if layer in [Shell.CANAL, Shell.INTERLOCK, Shell.MOSSY]:
			_tile_ends(fine, x0, span, foot, h - slope * EAVES + THICK, face, run, slope, tint, 0.20 if layer == Shell.CANAL else 0.27)
	# rives : planche et tuiles de bord le long des pignons
	for e in [1.0, -1.0]:
		var x: float = e * (width / 2 + VERGE)
		for face in [1.0, -1.0]:
			var p := Vector3(x, h - slope * EAVES - 0.02, face * (depth / 2 + EAVES))
			var q := Vector3(x, h + rise - 0.02, 0)
			var up := Vector3(0, THICK + 0.05, 0)
			var turn: bool = e * face > 0
			s.use(Shell.PAINT, tint * edge, Shell.PLAIN)
			s.face(p if turn else q, (q - p) if turn else (p - q), up, Vector2.ZERO, Vector4.ONE * 0.85)
			s.use(Shell.PAINT, _lin(Color(0.42, 0.31, 0.22)), Shell.PLAIN)
			var inner := Vector3(-e * VERGE, 0, 0)
			s.face(q if turn else p, (p - q) if turn else (q - p), inner, Vector2.ZERO, Vector4.ONE * 0.45)
	# faîtage de tuiles rondes
	if layer == Shell.SLATE:
		s.use(Shell.PAINT, Color(0.17, 0.18, 0.19), Shell.METAL, style["age"])          # faîtage de zinc
	else:
		s.use(layer, tint * 0.92, Shell.ROOF, style["age"])
	for k in parts:
		var a := Vector3(x0 + span * k / parts, h + rise + THICK + ridge[k], 0)
		var b := Vector3(x0 + span * (k + 1) / parts, h + rise + THICK + ridge[k + 1], 0)
		var arc := [Vector2(0.17, -0.09), Vector2(0.10, 0.05), Vector2(0.0, 0.095), Vector2(-0.10, 0.05), Vector2(-0.17, -0.09)]
		for m in 4:
			var u: Vector2 = arc[m]
			var v: Vector2 = arc[m + 1]
			s.face(a + Vector3(0, u.y, u.x), b - a, Vector3(0, v.y - u.y, v.x - u.x), Vector2(k * 2.0, m * 0.3))


func _slope_quad(s: Shell, p: Vector3, q: Vector3, r: Vector3, t: Vector3, at: Vector2) -> void:
	# deux triangles : le versant n'est pas tout à fait plan
	s.triangle(p, q, r, Vector3.UP, at)
	var side := (q - p).normalized()
	var d := t - p
	s.triangle(p, r, t, Vector3.UP, at)
	if d.dot(side) > 9.0:
		push_warning("versant tordu")


## Bouts de tuiles arrondis au bord du toit.
func _tile_ends(fine: Shell, x0: float, span: float, foot: Array, y: float, face: float, run: float, slope: float, tint: Color, pitch: float) -> void:
	var n := int(span / pitch)
	pitch = span / n
	var parts := foot.size() - 1
	fine.use(Shell.PAINT, tint * _lin(Color(0.66, 0.42, 0.31)), Shell.PLAIN)
	var out := Vector3(0, -slope * 0.05, face * 0.05)
	for k in n:
		var x := x0 + (k + 0.5) * pitch
		var f := (x - x0) / span * parts
		var i := mini(int(f), parts - 1)
		var c := Vector3(x, y + lerpf(foot[i], foot[i + 1], f - i) - 0.035, face * run) + out
		var r := pitch * 0.47
		var tone := _rng.randf_range(0.72, 1.12)
		fine.tint = tint * _lin(Color(0.68, 0.43, 0.32)) * tone
		var arc := [Vector2(-r, 0), Vector2(-r * 0.62, r * 0.62), Vector2(0, r * 0.82), Vector2(r * 0.62, r * 0.62), Vector2(r, 0)]
		for m in 4:
			var u: Vector2 = arc[m] * Vector2(face, 1)
			var v: Vector2 = arc[m + 1] * Vector2(face, 1)
			fine.face(c + Vector3(v.x, v.y, 0), Vector3(u.x - v.x, u.y - v.y, 0), -out * 4.0, Vector2(k * 0.4, 0))
			if m < 3:
				fine.triangle(c + Vector3(-r * face, 0, 0), c + Vector3(arc[m + 2].x * face, arc[m + 2].y, 0), c + Vector3(v.x, v.y, 0), Vector3.UP, Vector2.ZERO, Vector3.ONE * 0.30)


func _chimneys(s: Shell, fine: Shell, far: Shell, width: float, depth: float, h: float, style: Dictionary) -> void:
	var rise := depth * float(style.get("pitch", 0.28))
	for k in int(style["chimneys"]):
		var x := width * (0.5 if k == 0 else -0.5) - (0.42 if k == 0 else -0.42)
		var z := _rng.randf_range(-0.9, 0.9)
		var size := Vector3(_rng.randf_range(0.46, 0.60), 0, _rng.randf_range(0.62, 1.05))
		var low := h + rise * (1.0 - (absf(z) + size.z * 0.5) / (depth / 2)) - 0.05
		var top := h + rise + _rng.randf_range(0.65, 1.05)
		var brick := _rng.randf() < 0.6
		for shell: Shell in [s, far]:
			shell.use(Shell.BRICK if brick else Shell.ROUGH, Color.WHITE if brick else style["tint"] * 0.85, Shell.WALL, 0.6)
			shell.block(Basis.IDENTITY, Vector3(x, (low + top) * 0.5, z), Vector3(size.x, top - low, size.z), "bh")
			shell.use(Shell.ROUGH, _lin(Color(0.74, 0.71, 0.66)), Shell.PLAIN)
			shell.block(Basis.IDENTITY, Vector3(x, top + 0.04, z), Vector3(size.x + 0.12, 0.09, size.z + 0.12), "")
		var pots := 1 if size.z < 0.8 else 2
		for p in pots:
			var pz := z + (0.0 if pots == 1 else (p - 0.5) * size.z * 0.52)
			s.use(Shell.PAINT, _lin(Color(0.62, 0.36, 0.25)), Shell.PLAIN)
			s.tube(Vector3(x, top + 0.08, pz), Vector3(x, top + 0.42, pz), 0.105, 7)
			s.use(Shell.PAINT, Color(0.015, 0.012, 0.01), Shell.PLAIN)
			s.face(Vector3(x - 0.075, top + 0.40, pz + 0.075), Vector3(0.15, 0, 0), Vector3(0, 0, -0.15))
		if k == 0 and _rng.randf() < 0.75:
			_aerial(fine, Vector3(x, top - 0.7, z + size.z * 0.5 + 0.04))


## Antenne râteau, tournée vers l'émetteur.
func _aerial(fine: Shell, foot: Vector3) -> void:
	fine.use(Shell.PAINT, _lin(Color(0.60, 0.61, 0.62)), Shell.METAL)
	var top := foot + Vector3(0, 2.5, 0)
	fine.tube(foot, top, 0.017, 4)
	var aim := Basis(Vector3.UP, 0.6 + _rng.randf_range(-0.15, 0.15))
	var along := aim * Vector3(0, 0, 0.62)
	fine.tube(top - along - Vector3(0, 0.12, 0), top + along - Vector3(0, 0.12, 0), 0.010, 3)
	for k in 9:
		var c := top + along * (-0.95 + k * 0.235) - Vector3(0, 0.12, 0)
		var half := aim * Vector3(0.26 - 0.012 * k, 0, 0)
		fine.tube(c - half, c + half, 0.006, 3)
	for y in [-0.10, 0.10]:
		var half := aim * Vector3(0.27, 0, 0)
		var c := top - along * 1.05 + Vector3(0, -0.12 + y, 0)
		fine.tube(c - half, c + half, 0.006, 3)


## Lucarnes sur le versant de la rue.
func _dormers(s: Shell, far: Shell, glass: Panes, width: float, depth: float, h: float, columns: int, style: Dictionary) -> void:
	var rise := depth * float(style.get("pitch", 0.28))
	var slope := rise / (depth / 2)
	for c in columns:
		if columns > 2 and c == columns / 2 and _rng.randf() < 0.4:
			continue
		var x := -width / 2 + width * (c + 0.5) / columns
		var z := depth / 2 - 0.75
		var y := h + rise - slope * absf(z) + THICK
		var w := 1.05
		var tall := 0.86
		var long: float = tall / slope
		for shell: Shell in [s, far]:
			shell.use(style["layer"] if style["layer"] < 3 else Shell.ROUGH, style["tint"], Shell.WALL, style["age"] * 0.6)
			for k in 2:
				var wx := x - w / 2 if k == 0 else x + w / 2
				var a := Vector3(wx, y - 0.05, z)
				var b := Vector3(wx, y + tall, z)
				var e := Vector3(wx, y + tall, z - long)
				if k == 0:
					shell.triangle(e, a, b)
				else:
					shell.triangle(a, e, b)
			shell.use(Shell.ASHLAR, style["stone"], Shell.TRIM, 0.6)
			shell.face(Vector3(x - w / 2, y - 0.05, z), Vector3(0.14, 0, 0), Vector3(0, tall + 0.05, 0))
			shell.face(Vector3(x + w / 2 - 0.14, y - 0.05, z), Vector3(0.14, 0, 0), Vector3(0, tall + 0.05, 0))
			shell.face(Vector3(x - w / 2 + 0.14, y + tall - 0.14, z), Vector3(w - 0.28, 0, 0), Vector3(0, 0.14, 0))
			shell.triangle(Vector3(x - w / 2, y + tall, z), Vector3(x + w / 2, y + tall, z), Vector3(x, y + tall + 0.36, z))
			shell.use(style["roof"], style["roof_tint"], Shell.ROOF, style["age"])
			var far_back := (tall + 0.36 + 0.06) / slope
			for k in [1.0, -1.0]:
				var low := Vector3(x + k * (w / 2 + 0.13), y + tall - 0.05, z + 0.16)
				var peak := Vector3(x, y + tall + 0.42, z + 0.16)
				var low2 := low - Vector3(0, 0, long + 0.10)
				var peak2 := peak - Vector3(0, 0, far_back + 0.12)
				if k > 0:
					shell.triangle(low, low2, peak2)
					shell.triangle(low, peak2, peak)
				else:
					shell.triangle(low2, low, peak)
					shell.triangle(low2, peak, peak2)
			s.use(Shell.PAINT, _lin(Color(0.44, 0.32, 0.23)), Shell.PLAIN)
		glass.add(Vector3(x - w / 2 + 0.14, y, z - 0.03), Vector3(w - 0.28, 0, 0), Vector3(0, tall - 0.14, 0), Color(_rng.randf(), _rng.randf(), style["frames"], _rng.randf()))


func _gutters(s: Shell, fine: Shell, width: float, depth: float, h: float, style: Dictionary) -> void:
	var slope := float(style.get("pitch", 0.28)) * 2.0
	var y := h - slope * EAVES + 0.015
	s.use(Shell.PAINT, _lin(Color(0.55, 0.57, 0.58)), Shell.METAL, style["age"])
	var arc := [Vector2(0.0, 0.0), Vector2(0.018, -0.055), Vector2(0.070, -0.078), Vector2(0.122, -0.055), Vector2(0.142, 0.0)]
	for face in [1.0, -1.0]:
		var a := Vector3(-face * (width / 2 + VERGE), y, face * (depth / 2 + EAVES - 0.02))
		var along := Vector3(face * (width + VERGE * 2), 0, 0)
		for k in 4:
			var p: Vector2 = arc[k]
			var q: Vector2 = arc[k + 1]
			s.face(a + Vector3(0, p.y, face * p.x), along, Vector3(0, q.y - p.y, face * (q.x - p.x)), Vector2(0, k * 0.1), Vector4.ONE * (0.6 if k < 2 else 1.0))
		s.face(a + Vector3(0, -0.02, face * 0.13), along, Vector3(0, 0, -face * 0.12), Vector2.ZERO, Vector4.ONE * 0.30)
		# descente avec ses coudes et ses colliers
		var x: float = face * (width / 2 - 0.16)
		var wall: float = face * (depth / 2 + 0.075)
		var top := Vector3(x, y - 0.06, face * (depth / 2 + EAVES + 0.05))
		var bend := Vector3(x, y - 0.42, wall)
		s.tube(top, bend, 0.042, 6, 0.8)
		s.tube(bend, Vector3(x, 0.24, wall), 0.042, 6, 0.9)
		s.tube(Vector3(x, 0.24, wall), Vector3(x, 0.10, wall + face * 0.12), 0.042, 6, 0.8)
		for c in [0.9, 2.6, 4.6]:
			if c < h - 1.0:
				fine.use(Shell.PAINT, _lin(Color(0.42, 0.43, 0.44)), Shell.METAL)
				fine.tube(Vector3(x, c, wall), Vector3(x, c + 0.05, wall), 0.052, 6)
